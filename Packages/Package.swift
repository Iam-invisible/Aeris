// swift-tools-version: 6.0
// Shipping graph. The nested WispKit manifest builds the complete developer and test graph.
// Use explicit source lists so even a Debug app cannot accidentally include a new optional tool.
import Foundation
import PackageDescription

func stock(_ name: String, _ dependencies: [Target.Dependency] = [], units: String? = nil) -> Target {
    let path = "WispKit/Sources/" + name
    let sources = units?.split(whereSeparator: \.isWhitespace).map { String($0) + ".swift" }
    let directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: path)
    let files = FileManager.default.enumerator(atPath: directory.path)?.allObjects as? [String] ?? []
    let exclude = files.filter { $0.hasSuffix(".swift") && sources?.contains($0) == false }
    return .target(name: name, dependencies: dependencies, path: path, exclude: exclude, sources: sources,
                   swiftSettings: [.define("STOCK_WISP")])
}

let package = Package(
    name: "StockKit", platforms: [.macOS("15.4")],
    products: [.library(name: "StockWisp", targets: ["StockShell"])],
    targets: [
        stock("BrowserCore", units: """
            Updates/AerisRelease StartPage/SiteIconSource Brand BrowserTab BrowserSettings ExternalAppLinkPolicy PrefetchPolicy URLInputResolver Everyday/TabTools
            Space Places/SpacePlace Mods/StoreListing Performance/SleepSnapshotStore Proxy/ProxyServer
            Performance/BatterySaver TabSleepPolicy Library/HistoryRanker Library/LibraryDatabase Library/LibraryModels Library/PageTextPolicy
            Privacy/PrivacyPreferences Downloads/DownloadRecord Downloads/DownloadsFile Downloads/DownloadsRetention
            Extensions/ChromeWebStore Extensions/ExtensionCompatShim Extensions/ExtensionRecord Extensions/ExtensionPermissionSummary
            Shields/FilterListCatalog Shields/GenericHidingIndex Shields/HTTPSOnlyState Shields/LinkCleaner Shields/PageTrackers
            Shields/ScriptletIndex Shields/ShieldsCompiledState Shields/SiteHardening Shields/TrackerCompanies
            Permissions/SitePermissions Passwords/LoginSite Passwords/SavedLogin
            """),
        stock("DesignSystem", ["BrowserCore"], units: """
            Motion Surfaces Theme Brand/WispMark Brand/SoarArtwork Brand/WispPalette Brand/WispPaper Brand/WispSage Brand/WispType Brand/WispSilver Brand/WispStreamlines
            """),
        stock("Extensions", ["BrowserCore"]),
        stock("WebEngine", ["BrowserCore"], units: """
            AutoplayHold DownloadManager ExternalAppLinks FaviconLoader FocusBlocking FormEdits GlobalPrivacyControl PageIcons
            PreconnectScript ServerPreconnector ShieldsCosmeticScript ShieldsResponseScriptlets ShieldsScriptlets
            SiteHardeningWebKit SiteIconImage TabWebController WebProfile WebViewMemory WispPageTemplate WispWebView
            """),
        stock("StockShell", ["BrowserCore", "WebEngine", "DesignSystem", "Extensions"])
    ]
)
