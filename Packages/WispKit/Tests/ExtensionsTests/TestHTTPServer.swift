import Foundation
import Network

/// A tiny local web server for tests: answers every request with the same HTML page.
/// Content scripts only run on http(s) pages, so tests need a real one.
final class TestHTTPServer: @unchecked Sendable {
    // @unchecked: `listener` is set once in init and only used to cancel; NWListener is thread-safe.
    private let listener: NWListener
    let port: UInt16

    init(html: String = "<!doctype html><title></title><p>hi</p>") async throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = NWEndpoint.hostPort(host: "127.0.0.1", port: .any)
        let listener = try NWListener(using: parameters)
        self.listener = listener
        let body = Data(html.utf8)
        listener.newConnectionHandler = { connection in
            connection.start(queue: .global())
            connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { _, _, _, _ in
                let head = "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n"
                connection.send(content: Data(head.utf8) + body, completion: .contentProcessed { _ in connection.cancel() })
            }
        }
        let ready = AsyncStream<UInt16?> { continuation in
            listener.stateUpdateHandler = { [listener] state in
                switch state {
                case .ready: continuation.yield(listener.port?.rawValue); continuation.finish()
                case .failed, .cancelled: continuation.yield(nil); continuation.finish()
                default: break
                }
            }
        }
        listener.start(queue: .global())
        var found: UInt16?
        for await value in ready { found = value }
        guard let found else { throw URLError(.cannotConnectToHost) }
        port = found
    }

    var url: URL { URL(string: "http://127.0.0.1:\(port)/")! }

    func stop() { listener.cancel() }
}
