import Foundation
import Testing
@testable import BrowserCore
@testable import WebApps

/// Making the copy of the runner (before signing), with a stand-in template. The real runner has no
/// Contents/Resources folder, which once made every web app with an icon fail.
@Suite("Web app installer")
struct WebAppInstallerTests {
    @Test func existingInstallationFolderSurvivesRename() {
        #expect(WebAppInstaller.folder.lastPathComponent == "Wisp Apps")
    }

    private func template() throws -> URL {
        let bundle = FileManager.default.temporaryDirectory
            .appendingPathComponent("wisp-runner-\(UUID().uuidString).app")
        let contents = bundle.appendingPathComponent("Contents")
        try FileManager.default.createDirectory(at: contents.appendingPathComponent("MacOS"),
                                                withIntermediateDirectories: true)
        let info: [String: Any] = ["CFBundleIdentifier": "com.wisp.webapp.runner", "CFBundleIconName": "AppIcon"]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: contents.appendingPathComponent("Info.plist"))
        return bundle
    }

    @Test func stagesInfoAndIconEvenWithoutAResourcesFolder() throws {
        let template = try template()
        defer { try? FileManager.default.removeItem(at: template) }
        let app = WebApp(name: "Example", startURL: URL(string: "https://example.com/")!)
        let staged = try WebAppInstaller.stage(app, from: template, iconData: Data("icns".utf8))
        defer { try? FileManager.default.removeItem(at: staged) }

        let icon = staged.appendingPathComponent("Contents/Resources/AppIcon.icns")
        #expect(try Data(contentsOf: icon) == Data("icns".utf8))
        let data = try Data(contentsOf: staged.appendingPathComponent("Contents/Info.plist"))
        let info = try #require(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        #expect(info["CFBundleIdentifier"] as? String == app.bundleIdentifier)
        #expect(info["WispWebAppURL"] as? String == "https://example.com/")
        #expect(info["CFBundleIconFile"] as? String == "AppIcon")
        #expect(info["CFBundleIconName"] == nil)
        // The template itself is untouched.
        #expect(!FileManager.default.fileExists(atPath: template.appendingPathComponent("Contents/Resources").path))
    }

    /// Files Wisp writes are quarantined; a quarantined ad-hoc app won't open, so the flag comes off.
    @Test func clearsQuarantineFromTheWholeBundle() throws {
        let bundle = try template()
        defer { try? FileManager.default.removeItem(at: bundle) }
        let plist = bundle.appendingPathComponent("Contents/Info.plist")
        let flag = Array("0081;00000000;Wisp;".utf8)
        for url in [bundle, plist] {
            #expect(setxattr(url.path, "com.apple.quarantine", flag, flag.count, 0, 0) == 0)
        }
        WebAppInstaller.clearQuarantine(bundle)
        for url in [bundle, plist] {
            #expect(getxattr(url.path, "com.apple.quarantine", nil, 0, 0, 0) == -1)
        }
    }
}
