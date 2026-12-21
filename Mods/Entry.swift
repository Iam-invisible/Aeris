import SwiftUI
import WebKit

// A single retained +1 controller crosses the C boundary. Keep the module mapped while Swift
// may still hold its metadata. Closing the pane releases the view, its state and its tasks.
@MainActor
@_cdecl("WispMakeToolV1")
public func makeTool(_ page: WKWebView?, _ directory: NSURL, _ input: NSString) -> UnsafeMutableRawPointer {
    #if ASKBAR
    let view = Tool(page: page, directory: directory as URL, initialQuestion: input as String)
    #else
    let view = Tool(page: page, directory: directory as URL)
    #endif
    let host = NSHostingController(rootView: view.padding(16).frame(maxWidth: .infinity, maxHeight: .infinity))
    return Unmanaged<NSViewController>.passRetained(host).toOpaque()
}
