import Foundation

/// Where the internet sees you while the VPN is on: the address, city, country and network sites get.
///
/// Why these services: Proton's own location service refuses to answer over its VPN ("cannot be calculated when
/// connected to a VPN server") and its server list needs Proton's app credentials. So Wisp asks ipinfo.io (city,
/// country, network), or Cloudflare's trace page (address and country) if that fails. Wisp asks only while the VPN is
/// on, so they only ever see the VPN server's address, never the user's own; no cookies, nothing else sent.
public struct VPNLocation: Equatable, Sendable {
    public var ip: String
    /// Two-letter region code, e.g. "CH".
    public var countryCode: String
    /// The network's name, e.g. "M247 Europe SRL".
    public var network: String?
    public var city: String?

    public init(ip: String, countryCode: String, network: String? = nil, city: String? = nil) {
        self.ip = ip
        self.countryCode = countryCode
        self.network = network
        self.city = city
    }

    public static let ipInfoURL = URL(string: "https://ipinfo.io/json")!
    public static let cloudflareTraceURL = URL(string: "https://www.cloudflare.com/cdn-cgi/trace")!

    /// ipinfo.io's answer: `{"ip": "…", "city": "Zurich", "country": "CH", "org": "AS9009 M247 Europe SRL", …}`.
    public static func parseIPInfo(_ data: Data) -> VPNLocation? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let ip = object["ip"] as? String, !ip.isEmpty,
              let country = object["country"] as? String, country.count == 2 else { return nil }
        var network = (object["org"] as? String).map { org in
            // "AS9009 M247 Europe SRL" → "M247 Europe SRL"
            org.range(of: #"^AS\d+\s+"#, options: .regularExpression).map { String(org[$0.upperBound...]) } ?? org
        }
        if network?.isEmpty == true { network = nil }
        let city = (object["city"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        return VPNLocation(ip: ip, countryCode: country.uppercased(), network: network, city: city)
    }

    /// Cloudflare's trace page: `key=value` lines, with `ip=` and `loc=` (the country).
    public static func parseCloudflareTrace(_ data: Data) -> VPNLocation? {
        guard let text = String(data: data, encoding: .utf8) else { return nil }
        var fields: [String: String] = [:]
        for line in text.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: "=", maxSplits: 1)
            if parts.count == 2 { fields[String(parts[0])] = String(parts[1]) }
        }
        guard let ip = fields["ip"], !ip.isEmpty, let country = fields["loc"], country.count == 2, country != "XX"
        else { return nil }
        return VPNLocation(ip: ip, countryCode: country.uppercased())
    }

    /// "Switzerland" in the user's language.
    public func countryName(locale: Locale = .current) -> String {
        locale.localizedString(forRegionCode: countryCode) ?? countryCode
    }

    /// "Zurich, Switzerland", or just the country.
    public func placeName(locale: Locale = .current) -> String {
        let country = countryName(locale: locale)
        guard let city, !city.isEmpty, city != country else { return country }
        return "\(city), \(country)"
    }

    /// The country's flag ("🇨🇭"), from its two letters.
    public var flag: String {
        let base: UInt32 = 0x1F1E6 - 65
        let scalars = countryCode.unicodeScalars.compactMap { scalar -> Unicode.Scalar? in
            guard (65...90).contains(scalar.value) else { return nil }
            return Unicode.Scalar(base + scalar.value)
        }
        guard scalars.count == 2 else { return "" }
        return String(String.UnicodeScalarView(scalars))
    }
}
