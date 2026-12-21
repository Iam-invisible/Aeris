import BrowserCore
import WebKit

/// Measures and clears what WebKit keeps for Wisp's profiles: cache, cookies and site data, for Clean up.
///
/// Why: WebKit has the public calls to list and remove this data, but not to say how big it is, and a cleaner that
/// can't say "210 MB" isn't much of one. WebKit's own Safari settings use
/// `-[WKWebsiteDataStore _fetchDataRecordsOfTypes:withOptions:completionHandler:]` with its "compute sizes" option,
/// and each record's `_dataSize`. That's private API, so it sits behind `responds(to:)` checks; without it the page
/// shows how many sites instead of sizes. See DECISIONS.md "Clean up".
@MainActor
public enum WebsiteDataCleaner {
    /// WebKit's data types behind each item. Site data is everything that isn't cache or cookies.
    public static func dataTypes(for item: CleanupItem) -> Set<String> {
        switch item {
        case .cache: cacheTypes
        case .cookies: [WKWebsiteDataTypeCookies]
        case .siteData: WKWebsiteDataStore.allWebsiteDataTypes().subtracting(cacheTypes).subtracting([WKWebsiteDataTypeCookies])
        case .history, .downloads: []
        }
    }

    private static let cacheTypes: Set<String> = [
        WKWebsiteDataTypeDiskCache, WKWebsiteDataTypeMemoryCache, WKWebsiteDataTypeFetchCache,
        WKWebsiteDataTypeOfflineWebApplicationCache,
    ]

    // MARK: Measuring

    /// How much cache, cookies and site data `stores` hold together. Sites are counted once per store.
    public static func measure(_ stores: [WKWebsiteDataStore]) async -> [CleanupItem: CleanupEstimate.Amount] {
        let items = CleanupItem.allCases.filter(\.isWebsiteData)
        var result: [CleanupItem: CleanupEstimate.Amount] = [:]
        for item in items { result[item] = .init(bytes: SizeSPI.isAvailable ? 0 : nil, count: 0) }
        for store in stores {
            let records = await fetch(store)
            for record in records {
                for item in items where !record.types.isDisjoint(with: dataTypes(for: item)) {
                    result[item]?.count += 1
                    if let bytes = record.sizes[item] { result[item]?.bytes? += bytes }
                }
            }
        }
        // URLSession's shared cache (favicons and other small fetches Wisp makes itself) is cache too.
        if let cache = result[.cache], cache.bytes != nil {
            result[.cache]?.bytes = (cache.bytes ?? 0) + Int64(URLCache.shared.currentDiskUsage)
        }
        return result
    }

    /// One record's data types and, if WebKit says, each item's bytes. Plain values, so they can leave WebKit's
    /// completion block.
    private struct Record: Sendable {
        let types: Set<String>
        let sizes: [CleanupItem: Int64]
    }

    private static func fetch(_ store: WKWebsiteDataStore) async -> [Record] {
        let all = WKWebsiteDataStore.allWebsiteDataTypes()
        if SizeSPI.isAvailable(on: store) {
            return await withCheckedContinuation { continuation in
                SizeSPI.fetch(store, types: all) { records in
                    continuation.resume(returning: records.map { record in
                        var sizes: [CleanupItem: Int64] = [:]
                        if let size = SizeSPI.dataSize(of: record) {
                            for item in CleanupItem.allCases where item.isWebsiteData {
                                sizes[item] = SizeSPI.bytes(in: size, types: dataTypes(for: item))
                            }
                        }
                        return Record(types: record.dataTypes, sizes: sizes)
                    })
                }
            }
        }
        let records = await store.dataRecords(ofTypes: all)
        return records.map { Record(types: $0.dataTypes, sizes: [:]) }
    }

    // MARK: Clearing

    /// Removes everything `stores` keep for `sites` (cookies, site data and cache), matched by registrable site. For
    /// "Forget this site when I close it" (`ForgetOnClose`).
    public static func forget(sites: Set<String>, in stores: [WKWebsiteDataStore]) async {
        guard !sites.isEmpty else { return }
        let all = WKWebsiteDataStore.allWebsiteDataTypes()
        for store in stores {
            let records = await store.dataRecords(ofTypes: all)
            let leaving = records.filter { ForgetOnClose.covers(domain: $0.displayName, in: sites) }
            if !leaving.isEmpty { await store.removeData(ofTypes: all, for: leaving) }
            // As in `clear`: removing by record can leave cookies behind, so finish them one by one.
            for cookie in await store.httpCookieStore.allCookies() where ForgetOnClose.covers(domain: cookie.domain, in: sites) {
                await store.httpCookieStore.deleteCookie(cookie)
            }
        }
    }

    /// Clears `items` (cache, cookies, site data; others are ignored) changed at or after `since` (everything when
    /// nil) from each of `stores`. Cookies and site data of `keeping`'s sites stay.
    ///
    /// Keeping works by site when clearing everything (records for kept sites are left alone). With a shorter range
    /// WebKit can only clear by date, so kept sites' cookies are read first and put back afterwards; their site data
    /// from that range is cleared.
    public static func clear(_ items: Set<CleanupItem>, since: Date?, keeping: CleanupKeepList,
                             in stores: [WKWebsiteDataStore]) async {
        let cacheTypes = items.contains(.cache) ? dataTypes(for: .cache) : []
        var siteTypes = Set<String>()
        if items.contains(.cookies) { siteTypes.formUnion(dataTypes(for: .cookies)) }
        if items.contains(.siteData) { siteTypes.formUnion(dataTypes(for: .siteData)) }
        let from = since ?? .distantPast
        for store in stores {
            if !cacheTypes.isEmpty { await store.removeData(ofTypes: cacheTypes, modifiedSince: from) }
            guard !siteTypes.isEmpty else { continue }
            if keeping.isEmpty {
                await store.removeData(ofTypes: siteTypes, modifiedSince: from)
            } else if since == nil {
                let records = await store.dataRecords(ofTypes: siteTypes)
                let leaving = records.filter { !keeping.keeps(domain: $0.displayName) }
                await store.removeData(ofTypes: siteTypes, for: leaving)
                // Removing by record sometimes leaves cookies behind in memory-only stores; finish them one by one.
                if siteTypes.contains(WKWebsiteDataTypeCookies) {
                    for cookie in await store.httpCookieStore.allCookies() where !keeping.keeps(domain: cookie.domain) {
                        await store.httpCookieStore.deleteCookie(cookie)
                    }
                }
            } else {
                let cookies = siteTypes.contains(WKWebsiteDataTypeCookies)
                    ? await store.httpCookieStore.allCookies().filter { keeping.keeps(domain: $0.domain) }
                    : []
                await store.removeData(ofTypes: siteTypes, modifiedSince: from)
                for cookie in cookies { await store.httpCookieStore.setCookie(cookie) }
            }
        }
        if items.contains(.cache) { URLCache.shared.removeAllCachedResponses() }
    }
}

/// The private size calls, each checked before use. See `WebsiteDataCleaner`.
@MainActor
private enum SizeSPI {
    static let fetchSelector = NSSelectorFromString("_fetchDataRecordsOfTypes:withOptions:completionHandler:")
    static let dataSizeSelector = NSSelectorFromString("_dataSize")
    static let sizeOfTypesSelector = NSSelectorFromString("sizeOfDataTypes:")
    /// `_WKWebsiteDataStoreFetchOptionComputeSizes`.
    static let computeSizes: UInt = 1 << 0

    typealias FetchFunction = @convention(c) (AnyObject, Selector, NSSet, UInt,
                                              @escaping @convention(block) (NSArray) -> Void) -> Void
    typealias SizeFunction = @convention(c) (AnyObject, Selector, NSSet) -> UInt64

    static var isAvailable: Bool {
        WKWebsiteDataStore.instancesRespond(to: fetchSelector) && WKWebsiteDataRecord.instancesRespond(to: dataSizeSelector)
    }

    static func isAvailable(on store: WKWebsiteDataStore) -> Bool {
        isAvailable && store.responds(to: fetchSelector)
    }

    static func fetch(_ store: WKWebsiteDataStore, types: Set<String>,
                      completion: @escaping @MainActor ([WKWebsiteDataRecord]) -> Void) {
        let function = unsafeBitCast(store.method(for: fetchSelector), to: FetchFunction.self)
        function(store, fetchSelector, types as NSSet, computeSizes) { records in
            // WebKit calls back on the main thread, like its public fetch.
            let list = records.compactMap { $0 as? WKWebsiteDataRecord }
            MainActor.assumeIsolated { completion(list) }
        }
    }

    /// The record's `_WKWebsiteDataSize`, if WebKit computed one.
    static func dataSize(of record: WKWebsiteDataRecord) -> NSObject? {
        guard record.responds(to: dataSizeSelector) else { return nil }
        return record.perform(dataSizeSelector)?.takeUnretainedValue() as? NSObject
    }

    static func bytes(in size: NSObject, types: Set<String>) -> Int64? {
        guard size.responds(to: sizeOfTypesSelector) else { return nil }
        let function = unsafeBitCast(size.method(for: sizeOfTypesSelector), to: SizeFunction.self)
        return Int64(clamping: function(size, sizeOfTypesSelector, types as NSSet))
    }
}
