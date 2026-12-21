import CryptoKit
import Foundation
import Security
import Testing
@testable import Extensions

/// Builds real CRX3 packages signed with a fresh key, the same way Chrome's packager does.
enum TestCRX {
    static func folder(files: [String: String]) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("crx-src-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (name, text) in files { try Data(text.utf8).write(to: folder.appendingPathComponent(name)) }
        return folder
    }

    static func zip(_ folder: URL) throws -> Data {
        let zip = FileManager.default.temporaryDirectory.appendingPathComponent("crx-\(UUID().uuidString).zip")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = ["-c", "-k", folder.path, zip.path]
        try process.run()
        process.waitUntilExit()
        defer { try? FileManager.default.removeItem(at: zip) }
        return try Data(contentsOf: zip)
    }

    /// Returns the package bytes and the id it was signed for.
    static func package(archive: Data) throws -> (Data, String) {
        let attributes: [CFString: Any] = [kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeySizeInBits: 2048]
        let privateKey = SecKeyCreateRandomKey(attributes as CFDictionary, nil)!
        let pkcs1 = SecKeyCopyExternalRepresentation(SecKeyCopyPublicKey(privateKey)!, nil)! as Data
        let spki = spkiWrapping(pkcs1)
        let crxID = Array(SHA256.hash(data: spki).prefix(16))
        let signedHeaderData = field(1, crxID)
        var message = Array("CRX3 SignedData".utf8) + [0] + le32(signedHeaderData.count) + signedHeaderData
        message += [UInt8](archive)
        let signature = SecKeyCreateSignature(privateKey, .rsaSignatureMessagePKCS1v15SHA256, Data(message) as CFData, nil)! as Data
        let header = field(2, field(1, [UInt8](spki)) + field(2, [UInt8](signature))) + field(10000, signedHeaderData)
        let bytes = Array("Cr24".utf8) + le32(3) + le32(header.count) + header + [UInt8](archive)
        return (Data(bytes), CRXPackage.extensionID(fromHash: crxID))
    }

    static func field(_ number: UInt64, _ value: [UInt8]) -> [UInt8] {
        varint(number << 3 | 2) + varint(UInt64(value.count)) + value
    }

    static func varint(_ value: UInt64) -> [UInt8] {
        var value = value, out: [UInt8] = []
        repeat {
            var byte = UInt8(value & 0x7f)
            value >>= 7
            if value != 0 { byte |= 0x80 }
            out.append(byte)
        } while value != 0
        return out
    }

    static func le32(_ value: Int) -> [UInt8] { (0..<4).map { UInt8((value >> (8 * $0)) & 0xff) } }

    /// SubjectPublicKeyInfo for an RSA key: SEQUENCE { rsaEncryption, BIT STRING { 0, key } }.
    static func spkiWrapping(_ pkcs1: Data) -> Data {
        let algorithm: [UInt8] = [0x30, 0x0d, 0x06, 0x09, 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x01, 0x05, 0x00]
        let bitString = [0x03] + length(pkcs1.count + 1) + [0x00] + [UInt8](pkcs1)
        let body = algorithm + bitString
        return Data([0x30] + length(body.count) + body)
    }

    static func length(_ count: Int) -> [UInt8] {
        if count < 0x80 { return [UInt8(count)] }
        if count < 0x100 { return [0x81, UInt8(count)] }
        return [0x82, UInt8(count >> 8), UInt8(count & 0xff)]
    }
}

@Suite("CRX packages")
struct CRXPackageTests {
    let manifest = #"{"manifest_version": 3, "name": "Test", "version": "1.0"}"#

    @Test func opensAValidPackageAndUnpacksIt() async throws {
        let source = try TestCRX.folder(files: ["manifest.json": manifest, "content.js": "1"])
        defer { try? FileManager.default.removeItem(at: source) }
        let (bytes, id) = try TestCRX.package(archive: try TestCRX.zip(source))
        let package = try CRXPackage(data: bytes, expectedID: id)
        #expect(package.extensionID == id)

        let destination = FileManager.default.temporaryDirectory.appendingPathComponent("crx-out-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: destination) }
        try await ExtensionArchive.unpack(package.archive, to: destination)
        // ditto puts a zipped folder's contents under the folder's name.
        let root = try ExtensionArchive.root(of: destination)
        #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("content.js").path))
    }

    @Test func refusesAlteredOrMislabeledPackages() throws {
        let source = try TestCRX.folder(files: ["manifest.json": manifest])
        defer { try? FileManager.default.removeItem(at: source) }
        let (bytes, id) = try TestCRX.package(archive: try TestCRX.zip(source))
        var altered = bytes
        altered[altered.count - 5] ^= 0xff
        #expect(throws: CRXPackage.Failure.badSignature) { try CRXPackage(data: altered) }
        let other = String(repeating: "a", count: 32)
        #expect(throws: CRXPackage.Failure.wrongID(expected: other, found: id)) {
            try CRXPackage(data: bytes, expectedID: other)
        }
        #expect(throws: CRXPackage.Failure.notAPackage) { try CRXPackage(data: Data("PK\u{3}\u{4}not a crx".utf8)) }
    }

    @Test func refusesArchivesWithLinks() async throws {
        let source = try TestCRX.folder(files: ["manifest.json": manifest])
        defer { try? FileManager.default.removeItem(at: source) }
        try FileManager.default.createSymbolicLink(atPath: source.appendingPathComponent("secrets").path,
                                                   withDestinationPath: NSHomeDirectory())
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent("crx-out-\(UUID().uuidString)")
        await #expect(throws: ExtensionArchive.Failure.containsLinks) {
            try await ExtensionArchive.unpack(try TestCRX.zip(source), to: destination)
        }
        #expect(!FileManager.default.fileExists(atPath: destination.path))
    }
}

/// Opt-in check against a real Chrome Web Store package: set WISP_REAL_CRX to a downloaded .crx file
/// (named after nothing in particular) and WISP_REAL_CRX_ID to its extension id.
@Suite("Real CRX packages")
struct RealCRXTests {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["WISP_REAL_CRX"] != nil))
    func opensAStorePackage() async throws {
        let environment = ProcessInfo.processInfo.environment
        let data = try Data(contentsOf: URL(fileURLWithPath: environment["WISP_REAL_CRX"]!))
        let package = try CRXPackage(data: data, expectedID: environment["WISP_REAL_CRX_ID"])
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent("crx-real-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: destination) }
        try await ExtensionArchive.unpack(package.archive, to: destination)
        #expect(FileManager.default.fileExists(atPath: try ExtensionArchive.root(of: destination)
            .appendingPathComponent("manifest.json").path))
    }
}
