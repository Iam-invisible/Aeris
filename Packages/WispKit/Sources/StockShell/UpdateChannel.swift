import Foundation
import Security

/// Local, single-use connection to the relaunched Aeris. Only the random rendezvous name
/// travels in the launch configuration. Neither URLs nor WebKit state are written to disk.
struct UpdateChannel: Sendable {
    static let key = "AERIS_UPDATE_RESTART"
    static let limit = 128 * 1024 * 1024
    let token = UUID().uuidString
    private let listener: Int32

    init() throws {
        listener = try Self.makeSocket()
        do {
            try Self.address(token) { bind(listener, $0, $1) }
            guard listen(listener, 1) == 0 else { throw UpdateFailure.handoff }
        } catch {
            close(listener)
            throw error
        }
    }

    func finish() {
        close(listener)
        unlink(Self.path(token))
    }

    private static func path(_ token: String) -> String {
        FileManager.default.temporaryDirectory.appending(path: token).path
    }

    private static func address(_ token: String, _ operation: (UnsafePointer<sockaddr>, socklen_t) -> Int32) throws {
        guard UUID(uuidString: token)?.uuidString == token else { throw UpdateFailure.handoff }
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        addr.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        let bytes = path(token).utf8CString
        guard bytes.count <= MemoryLayout.size(ofValue: addr.sun_path) else { throw UpdateFailure.handoff }
        withUnsafeMutableBytes(of: &addr.sun_path) { $0.copyBytes(from: bytes.map { UInt8(bitPattern: $0) }) }
        let result = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { operation($0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard result == 0 else { throw UpdateFailure.handoff }
    }

    private static func makeSocket() throws -> Int32 {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw UpdateFailure.handoff }
        return fd
    }

    private static func peer(_ fd: Int32) throws -> pid_t {
        var pid: pid_t = 0
        var length = socklen_t(MemoryLayout.size(ofValue: pid))
        var timeout = timeval(tv_sec: 30, tv_usec: 0)
        var noSignal: Int32 = 1
        guard getsockopt(fd, SOL_LOCAL, LOCAL_PEERPID, &pid, &length) == 0, pid > 1,
              setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSignal, 4) == 0,
              setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size)) == 0,
              setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size)) == 0
        else { throw UpdateFailure.handoff }
        return pid
    }

    func waitForLaunch(_ pid: pid_t) throws {
        // macOS may be waiting for the user to approve the new app.
        var event = pollfd(fd: listener, events: Int16(POLLIN), revents: 0)
        for _ in 0..<240 {
            let status = poll(&event, 1, 500)
            if status > 0 && event.revents & Int16(POLLIN) != 0 { return }
            guard status == 0, kill(pid, 0) == 0 else { throw UpdateFailure.handoff }
        }
        throw UpdateFailure.handoff
    }

    func deliver(_ data: Data, to pid: pid_t) throws {
        let fd = accept(listener, nil, nil)
        guard fd >= 0 else { throw UpdateFailure.handoff }
        let stream = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? stream.close() }
        guard try Self.peer(fd) == pid else { throw UpdateFailure.handoff }
        try stream.write(contentsOf: data)
        shutdown(fd, SHUT_WR)
        guard try stream.read(upToCount: 1) == Data([1]) else { throw UpdateFailure.handoff }
    }

    static func receive(_ token: String) throws -> UpdateSession {
        let fd = try makeSocket()
        let stream = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? stream.close() }
        try address(token) { connect(fd, $0, $1) }
        let pid = try peer(fd)
        // Never accept interaction states from an unrelated process.
        let attributes = [kSecGuestAttributePid as String: pid] as CFDictionary
        var code: SecCode?
        guard SecCodeCopyGuestWithAttributes(nil, attributes, [], &code) == errSecSuccess, let code,
              SecCodeCheckValidity(code, [], try UpdateSignature.runningRequirement()) == errSecSuccess
        else { throw UpdateFailure.handoff }
        var data = Data()
        while let chunk = try stream.read(upToCount: 64 * 1024), !chunk.isEmpty {
            guard data.count + chunk.count <= limit else { throw UpdateFailure.handoff }
            data.append(chunk)
        }
        let session = try PropertyListDecoder().decode(UpdateSession.self, from: data)
        guard session.valid, session.parent == pid else { throw UpdateFailure.handoff }
        try stream.write(contentsOf: Data([1]))
        return session
    }
}
