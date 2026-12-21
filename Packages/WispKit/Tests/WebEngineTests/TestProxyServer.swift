import Foundation
import Network

/// A tiny local proxy for tests, speaking SOCKS5 or HTTP CONNECT. It records what it was asked to connect to
/// and, instead of connecting anywhere, answers every request through the tunnel with the same page. So a
/// page that loads proves it came through the proxy, and the recorded name shows whether the browser looked
/// the name up itself (a DNS leak) or left it to the proxy.
final class TestProxyServer: @unchecked Sendable {
    // @unchecked: `listener` is set once in init and only used to cancel; `asked` is behind `lock`.
    enum Mode: Sendable { case socks5, httpConnect }

    /// One request to connect somewhere: the name or address as the client sent it.
    struct Ask: Equatable, Sendable {
        let host: String
        /// A SOCKS5 request by name (address type 3) or an HTTP CONNECT to a name, not an IP address.
        let byName: Bool
        let port: Int
    }

    static let page = "<!doctype html><title>Through the proxy</title><p>proxied</p>"

    /// What the proxy was asked for, shared with the connection handlers.
    final class Recorder: @unchecked Sendable {
        // @unchecked: `asked` is only touched behind `lock`.
        private let lock = NSLock()
        private var asked: [Ask] = []
        var asks: [Ask] { lock.withLock { asked } }
        func record(_ ask: Ask) { lock.withLock { asked.append(ask) } }
    }

    private let listener: NWListener
    private let recorder: Recorder
    let port: Int

    var asks: [Ask] { recorder.asks }

    /// `credentials`: a SOCKS5 username and password the client has to give.
    /// `keepAlive`: tunnels stay open and answer request after request, the way real sites' connections do,
    /// so a test can see whether the browser keeps using a tunnel after the proxy changed.
    /// `unreachable`: a SOCKS5 proxy that answers "host unreachable" to every request, like a real one asked for a
    /// site it can't reach.
    init(_ mode: Mode, credentials: (user: String, password: String)? = nil, keepAlive: Bool = false,
         unreachable: Bool = false) async throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = NWEndpoint.hostPort(host: "127.0.0.1", port: .any)
        let listener = try NWListener(using: parameters)
        self.listener = listener
        let recorder = Recorder()
        self.recorder = recorder
        let ready = AsyncStream<UInt16?> { continuation in
            listener.stateUpdateHandler = { [listener] state in
                switch state {
                case .ready: continuation.yield(listener.port?.rawValue); continuation.finish()
                case .failed, .cancelled: continuation.yield(nil); continuation.finish()
                default: break
                }
            }
        }
        listener.newConnectionHandler = { [recorder] connection in
            connection.start(queue: .global())
            Task { await Self.serve(connection, mode: mode, credentials: credentials, keepAlive: keepAlive,
                                    unreachable: unreachable, recorder: recorder) }
        }
        listener.start(queue: .global())
        var found: UInt16?
        for await value in ready { found = value }
        guard let found else { throw URLError(.cannotConnectToHost) }
        port = Int(found)
    }

    func stop() { listener.cancel() }

    private static func serve(_ connection: NWConnection, mode: Mode, credentials: (user: String, password: String)?,
                              keepAlive: Bool, unreachable: Bool, recorder: Recorder) async {
        func record(_ ask: Ask) { recorder.record(ask) }
        defer { connection.cancel() }
        switch mode {
        case .socks5:
            guard let greeting = await read(connection), greeting.count >= 2, greeting[0] == 5 else { return }
            let methods = Set(greeting.dropFirst(2))
            if let credentials {
                guard methods.contains(2) else { await send([5, 0xFF], on: connection); return }
                await send([5, 2], on: connection)
                guard let auth = await read(connection), auth.count >= 3 else { return }
                let bytes = [UInt8](auth)
                let userLength = Int(bytes[1])
                guard bytes.count >= 3 + userLength else { return }
                let user = String(decoding: bytes[2..<(2 + userLength)], as: UTF8.self)
                let passwordLength = Int(bytes[2 + userLength])
                let password = String(decoding: bytes[(3 + userLength)..<min(bytes.count, 3 + userLength + passwordLength)], as: UTF8.self)
                let ok = user == credentials.user && password == credentials.password
                await send([1, ok ? 0 : 1], on: connection)
                guard ok else { return }
            } else {
                await send([5, 0], on: connection)
            }
            guard let request = await read(connection), request.count >= 7 else { return }
            let bytes = [UInt8](request)
            let host: String
            var index: Int
            switch bytes[3] {
            case 1:
                host = bytes[4..<8].map(String.init).joined(separator: ".")
                index = 8
            case 3:
                let length = Int(bytes[4])
                host = String(decoding: bytes[5..<(5 + length)], as: UTF8.self)
                index = 5 + length
            case 4:
                host = stride(from: 4, to: 20, by: 2).map { String(format: "%02x%02x", bytes[$0], bytes[$0 + 1]) }.joined(separator: ":")
                index = 20
            default: return
            }
            let port = Int(bytes[index]) << 8 | Int(bytes[index + 1])
            record(Ask(host: host, byName: bytes[3] == 3, port: port))
            if unreachable {
                await send([5, 4, 0, 1, 0, 0, 0, 0, 0, 0], on: connection)
                return
            }
            await send([5, 0, 0, 1, 0, 0, 0, 0, 0, 0], on: connection)
            await answerHTTP(on: connection, keepAlive: keepAlive)
        case .httpConnect:
            guard let head = await readHead(connection, startingWith: Data()) else { return }
            let line = head.split(separator: "\r\n").first.map(String.init) ?? ""
            let parts = line.split(separator: " ")
            guard parts.count >= 2 else { return }
            if parts[0] == "CONNECT" {
                let target = String(parts[1])
                let colon = target.lastIndex(of: ":") ?? target.endIndex
                let host = String(target[..<colon]).trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
                let port = Int(target[target.index(after: min(colon, target.index(before: target.endIndex)))...]) ?? 0
                record(Ask(host: host, byName: IPv4Address(host) == nil && IPv6Address(host) == nil, port: port))
                await send(Array("HTTP/1.1 200 Connection established\r\n\r\n".utf8), on: connection)
                await answerHTTP(on: connection, keepAlive: keepAlive)
            } else if let url = URL(string: String(parts[1])), let host = url.host() {
                // A plain-HTTP request sent to the proxy as a whole URL.
                record(Ask(host: host, byName: IPv4Address(host) == nil, port: url.port ?? 80))
                await sendPage(on: connection, keepAlive: false)
            }
        }
    }

    /// Answers HTTP requests inside the tunnel with the test page: one, or with `keepAlive` until it closes.
    private static func answerHTTP(on connection: NWConnection, keepAlive: Bool) async {
        repeat {
            guard await readHead(connection, startingWith: Data()) != nil else { return }
            await sendPage(on: connection, keepAlive: keepAlive)
        } while keepAlive
    }

    private static func sendPage(on connection: NWConnection, keepAlive: Bool) async {
        let body = Data(Self.page.utf8)
        let head = "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(body.count)\r\nConnection: \(keepAlive ? "keep-alive" : "close")\r\n\r\n"
        await send(Array(head.utf8) + Array(body), on: connection)
    }

    /// Reads until the end of an HTTP header block.
    private static func readHead(_ connection: NWConnection, startingWith start: Data) async -> String? {
        var data = start
        while !data.contains(Data("\r\n\r\n".utf8)) {
            guard data.count < 64 * 1024, let more = await read(connection) else { return nil }
            data += more
        }
        return String(decoding: data, as: UTF8.self)
    }

    private static func read(_ connection: NWConnection) async -> Data? {
        await withCheckedContinuation { continuation in
            connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { data, _, _, error in
                continuation.resume(returning: error == nil && !(data ?? Data()).isEmpty ? data : nil)
            }
        }
    }

    private static func send(_ bytes: [UInt8], on connection: NWConnection) async {
        await withCheckedContinuation { continuation in
            connection.send(content: Data(bytes), completion: .contentProcessed { _ in continuation.resume() })
        }
    }
}
