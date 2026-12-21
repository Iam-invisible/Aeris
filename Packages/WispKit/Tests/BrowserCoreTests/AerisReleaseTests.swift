import Foundation
import Testing
@testable import BrowserCore

struct AerisReleaseTests {
    @Test func numericOrderAndStableChannel() throws {
        let tags = ["v0.1.0-preview.2", "0.1.0-preview.10", "v0.1.0", "v0.2.0-preview.1", "1.0.0"]
        let versions = tags.compactMap(AerisVersion.init)
        #expect(versions.count == tags.count)
        #expect(versions.reversed().sorted() == versions)
        #expect(versions[1].label == "0.1.0 Preview 10")
        #expect(versions[1].tag == "v0.1.0-preview.10")
        for bad in ["latest", "v1.0.0/other", "1.2", "1.2.3.4", "1.2.-1", "v0.1.0-preview.0",
                    "v1.02.3", "v1.0.0-preview.1?x", "v1.0.0-preview.1-preview.2"] {
            #expect(AerisVersion(bad) == nil)
        }
    }

    @Test func onlyOffersReadyMacBuilds() throws {
        func row(_ tag: String, _ name: String = "Aeris-macOS.zip", draft: Bool = false,
                 preview: Bool = false, state: String = "uploaded") -> [String: Any] {
            ["tag_name": tag, "draft": draft, "prerelease": preview,
             "assets": [["name": name, "state": state, "size": 123, "browser_download_url": "https://example.com/"]]]
        }
        let rows = [row("v0.1.0-preview.10", preview: true), row("v0.1.0-preview.6"),
                    row("v0.1.0", "Aeris-0.1.0.dmg"), row("v1.0.0", draft: true),
                    row("v2.0.0", "malicious.zip"), row("v3.0.0", state: "starter"),
                    row("invalid"), row("v4.0.0", preview: true)]
        let releases = try AerisRelease.decode(JSONSerialization.data(withJSONObject: rows))
        #expect(releases.count == 3)
        let stable = try #require(AerisVersion("v0.1.0"))
        #expect(AerisRelease.newest(in: releases, after: stable) == nil)
        let preview = try #require(AerisVersion("v0.1.0-preview.4"))
        #expect(AerisRelease.newest(in: releases, after: preview)?.version == stable)
        let onlyPreviews = releases.filter { $0.version.preview != nil }
        #expect(AerisRelease.newest(in: onlyPreviews, after: preview)?.version.preview == 10)
        #expect(releases[0].download.absoluteString == "https://github.com/Iam-invisible/Aeris/releases/download/v0.1.0-preview.10/Aeris-macOS.zip")
    }

    @Test func readableNotes() {
        let body = "## Aeris 1.0.0\nIntro\n## What’s New\n- **Tabs** reopen faster.\n- [History](https://example.com) is searchable.\n## Installation\nDownload"
        #expect(AerisRelease.highlights(body) == "• Tabs reopen faster.\n\n• History is searchable.")
        #expect(AerisRelease.highlights("A small fix.\nSHA-256 for ZIP\n123") == "A small fix.")
    }
}
