import Foundation

/// Fills small gaps in WebKit's `chrome.*` APIs before a store extension's background script runs.
///
/// WebKit leaves out a few events Chrome has, such as `webNavigation.onHistoryStateUpdated`. An extension
/// that adds a listener to one when it starts (Vimium does) throws, its whole background fails to load,
/// and its pages get no answers. The shim adds do-nothing versions of those events, so the extension starts
/// and only the missing events stay silent. It's written into the extension's own files when it's loaded,
/// because WebKit has no hook to run code before an extension's background. Pure, so it's unit-tested;
/// the Extensions module reads and writes the files.
public enum ExtensionCompatShim {
    /// The file the shim lives in, at the extension's root (module backgrounds import it from there).
    public static let fileName = "_wisp_compat.js"
    /// The first line of a background script that already has the shim.
    static let marker = "/* wisp-compat */"

    /// Events Chrome has that WebKit may not, by namespace. Only events that are missing are added,
    /// and only to namespaces the extension can use.
    static let events: [String: [String]] = [
        "webNavigation": ["onBeforeNavigate", "onCommitted", "onDOMContentLoaded", "onCompleted", "onErrorOccurred",
                          "onCreatedNavigationTarget", "onReferenceFragmentUpdated", "onTabReplaced",
                          "onHistoryStateUpdated"],
        "tabs": ["onReplaced", "onHighlighted", "onAttached", "onDetached", "onZoomChange"],
        "windows": ["onBoundsChanged"],
        "runtime": ["onSuspend", "onSuspendCanceled", "onUpdateAvailable", "onRestartRequired"],
    ]

    /// The shim itself. It runs once, first, in the background.
    public static var source: String {
        let table = events.keys.sorted().map { name in
            "\(name): [\(events[name]!.map { "\"\($0)\"" }.joined(separator: ", "))]"
        }.joined(separator: ", ")
        return """
        \(marker)
        (() => {
          const api = globalThis.chrome ?? globalThis.browser;
          if (!api) return;
          const quiet = () => ({ addListener() {}, removeListener() {}, hasListener() { return false; }, hasListeners() { return false; } });
          const events = { \(table) };
          for (const [space, names] of Object.entries(events)) {
            const target = api[space];
            if (!target) continue;
            for (const name of names) {
              if (target[name] !== undefined) continue;
              try { Object.defineProperty(target, name, { value: quiet(), configurable: true }); } catch {}
            }
          }
        })();

        """
    }

    /// The files to write so the shim runs before the extension's background, as path → new contents.
    /// Empty when there's no background script, it already has the shim, or the manifest can't be read.
    /// - Parameter read: the text of a file in the extension, by path from its root.
    public static func edits(manifest: Data, read: (String) -> String?) -> [String: String] {
        guard let json = try? JSONSerialization.jsonObject(with: manifest) as? [String: Any],
              let background = json["background"] as? [String: Any] else { return [:] }
        let script: String
        let isModule: Bool
        if let worker = background["service_worker"] as? String {
            script = worker
            isModule = (background["type"] as? String) == "module"
        } else if let first = (background["scripts"] as? [String])?.first {
            script = first
            isModule = (background["type"] as? String) == "module"
        } else {
            return [:] // no background, or a background page (rare; left alone)
        }
        let path = normalized(script)
        guard !path.isEmpty, !path.contains(".."), let contents = read(path), !contents.hasPrefix(marker) else { return [:] }
        if isModule {
            // Imports run before the module's own code, in order, so the shim has to be the first import.
            return [fileName: source, path: "\(marker) import \"/\(fileName)\";\n" + contents]
        }
        return [path: source + contents]
    }

    /// "./background.js" and "/background.js" are both "background.js".
    static func normalized(_ path: String) -> String {
        var path = path
        while path.hasPrefix("./") { path.removeFirst(2) }
        while path.hasPrefix("/") { path.removeFirst() }
        return path
    }
}
