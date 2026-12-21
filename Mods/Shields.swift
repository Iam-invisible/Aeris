import BrowserCore
import Foundation
import WebKit

// Run only in the short-lived helper so filter conversion memory exits with it.
@MainActor
@_cdecl("WispCompileRulesV1")
public func compileRules(_ folder: NSURL) {
    let files = ShieldsFiles(directory: folder as URL)
    let groups = [ShieldsGroup.blocking: FilterListCatalog.sources(for: .blocking, level: .standard)]
    Task {
        do {
            try FileManager.default.createDirectory(at: files.compiledDirectory, withIntermediateDirectories: true)
            let request = ShieldsUpdateRequest(directory: files.directory, groups: groups, force: false)
            let session = URLSession(configuration: .ephemeral)
            let state = try await ShieldsUpdater.run(request, session: session)
            exit(state.identifiers(for: groups).isEmpty ? 1 : 0)
        } catch { exit(1) }
    }
}
