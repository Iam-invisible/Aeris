import CryptoKit
import Foundation
import Security

/// A Chrome extension package (`.crx`, version 3): a small signed header followed by a ZIP archive.
/// Opening one checks that every signature in the header is valid for the archive and that the
/// developer key matches the extension id, so a package can't be swapped or altered on the way.
/// Format: "Cr24", version 3, header length, a protobuf `CrxFileHeader`, then the ZIP.
public struct CRXPackage: Sendable {
    public enum Failure: Error, Equatable {
        case notAPackage
        case unsupportedVersion(UInt32)
        case malformedHeader
        case badSignature
        case wrongID(expected: String, found: String)
    }

    /// The id the package was signed for (32 letters a–p).
    public let extensionID: String
    /// The ZIP archive with the extension's files.
    public let archive: Data

    public init(data: Data, expectedID: String? = nil) throws {
        let bytes = [UInt8](data)
        guard bytes.count > 12, Array(bytes[0..<4]) == Array("Cr24".utf8) else { throw Failure.notAPackage }
        let version = Self.uint32(bytes, at: 4)
        guard version == 3 else { throw Failure.unsupportedVersion(version) }
        let headerLength = Int(Self.uint32(bytes, at: 8))
        guard 12 + headerLength <= bytes.count else { throw Failure.malformedHeader }
        let header = Array(bytes[12..<(12 + headerLength)])
        let archive = Array(bytes[(12 + headerLength)...])

        var rsaProofs: [(key: [UInt8], signature: [UInt8])] = []
        var ecdsaProofs: [(key: [UInt8], signature: [UInt8])] = []
        var signedHeaderData: [UInt8]?
        var reader = ProtobufReader(header)
        while let field = try reader.next() {
            switch (field.number, field.bytes) {
            case (2, let value?): rsaProofs.append(try Self.proof(value))
            case (3, let value?): ecdsaProofs.append(try Self.proof(value))
            case (10000, let value?): signedHeaderData = value
            default: break
            }
        }
        guard let signedHeaderData else { throw Failure.malformedHeader }
        var crxID: [UInt8]?
        var signedReader = ProtobufReader(signedHeaderData)
        while let field = try signedReader.next() {
            if field.number == 1 { crxID = field.bytes }
        }
        guard let crxID, crxID.count == 16, !rsaProofs.isEmpty || !ecdsaProofs.isEmpty else {
            throw Failure.malformedHeader
        }

        // What every proof signs: a fixed prefix, the signed header data's length and bytes, then the archive.
        var message = Array("CRX3 SignedData".utf8) + [0]
        message += Self.littleEndian(UInt32(signedHeaderData.count)) + signedHeaderData + archive
        let messageData = Data(message)
        var developerKeyFound = false
        for proof in rsaProofs {
            guard Self.verifyRSA(key: proof.key, signature: proof.signature, message: messageData) else {
                throw Failure.badSignature
            }
            if Array(SHA256.hash(data: Data(proof.key)).prefix(16)) == crxID { developerKeyFound = true }
        }
        for proof in ecdsaProofs {
            guard let key = try? P256.Signing.PublicKey(derRepresentation: proof.key),
                  let signature = try? P256.Signing.ECDSASignature(derRepresentation: proof.signature),
                  key.isValidSignature(signature, for: messageData) else { throw Failure.badSignature }
            if Array(SHA256.hash(data: Data(proof.key)).prefix(16)) == crxID { developerKeyFound = true }
        }
        // The id is derived from the developer's key, so a valid package for one id can't claim another.
        guard developerKeyFound else { throw Failure.badSignature }
        let id = Self.extensionID(fromHash: crxID)
        if let expectedID, expectedID != id { throw Failure.wrongID(expected: expectedID, found: id) }
        extensionID = id
        self.archive = Data(archive)
    }

    /// Chrome's id alphabet: each hex digit 0–f of the first 16 hash bytes becomes a letter a–p.
    public static func extensionID(fromHash bytes: [UInt8]) -> String {
        let a = UInt8(ascii: "a")
        return String(decoding: bytes.prefix(16).flatMap { [a + ($0 >> 4), a + ($0 & 0x0f)] }, as: UTF8.self)
    }

    /// The id for a public key (DER SubjectPublicKeyInfo), as Chrome computes it.
    public static func extensionID(forPublicKey key: Data) -> String {
        extensionID(fromHash: Array(SHA256.hash(data: key)))
    }

    private static func proof(_ bytes: [UInt8]) throws -> (key: [UInt8], signature: [UInt8]) {
        var key: [UInt8]?, signature: [UInt8]?
        var reader = ProtobufReader(bytes)
        while let field = try reader.next() {
            if field.number == 1 { key = field.bytes }
            if field.number == 2 { signature = field.bytes }
        }
        guard let key, let signature else { throw Failure.malformedHeader }
        return (key, signature)
    }

    private static func verifyRSA(key spki: [UInt8], signature: [UInt8], message: Data) -> Bool {
        // Security wants the bare RSA key (PKCS #1), which sits inside the SubjectPublicKeyInfo.
        let pkcs1 = DER.rsaPublicKey(fromSPKI: spki) ?? spki
        let attributes: [CFString: Any] = [kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeyClass: kSecAttrKeyClassPublic]
        guard let key = SecKeyCreateWithData(Data(pkcs1) as CFData, attributes as CFDictionary, nil) else { return false }
        return SecKeyVerifySignature(key, .rsaSignatureMessagePKCS1v15SHA256, message as CFData,
                                     Data(signature) as CFData, nil)
    }

    private static func uint32(_ bytes: [UInt8], at offset: Int) -> UInt32 {
        (0..<4).reduce(UInt32(0)) { $0 | UInt32(bytes[offset + $1]) << (8 * $1) }
    }

    private static func littleEndian(_ value: UInt32) -> [UInt8] {
        (0..<4).map { UInt8((value >> (8 * $0)) & 0xff) }
    }
}

/// Just enough protobuf to read the CRX header: varint keys, length-delimited fields; other wire types
/// are skipped.
struct ProtobufReader {
    struct Field {
        let number: UInt64
        let bytes: [UInt8]?
    }

    private let bytes: [UInt8]
    private var offset = 0

    init(_ bytes: [UInt8]) {
        self.bytes = bytes
    }

    mutating func next() throws -> Field? {
        guard offset < bytes.count else { return nil }
        let key = try varint()
        let number = key >> 3
        switch key & 7 {
        case 0:
            _ = try varint()
            return Field(number: number, bytes: nil)
        case 1:
            try skip(8)
            return Field(number: number, bytes: nil)
        case 2:
            let length = Int(try varint())
            guard length >= 0, offset + length <= bytes.count else { throw CRXPackage.Failure.malformedHeader }
            let value = Array(bytes[offset..<(offset + length)])
            offset += length
            return Field(number: number, bytes: value)
        case 5:
            try skip(4)
            return Field(number: number, bytes: nil)
        default:
            throw CRXPackage.Failure.malformedHeader
        }
    }

    private mutating func skip(_ count: Int) throws {
        guard offset + count <= bytes.count else { throw CRXPackage.Failure.malformedHeader }
        offset += count
    }

    private mutating func varint() throws -> UInt64 {
        var result: UInt64 = 0
        var shift: UInt64 = 0
        while offset < bytes.count, shift < 64 {
            let byte = bytes[offset]
            offset += 1
            result |= UInt64(byte & 0x7f) << shift
            if byte & 0x80 == 0 { return result }
            shift += 7
        }
        throw CRXPackage.Failure.malformedHeader
    }
}

/// Minimal DER reading for public keys.
enum DER {
    /// The RSAPublicKey inside a SubjectPublicKeyInfo: SEQUENCE { SEQUENCE { algorithm }, BIT STRING { 0, key } }.
    static func rsaPublicKey(fromSPKI bytes: [UInt8]) -> [UInt8]? {
        var offset = 0
        guard let outer = element(bytes, &offset, tag: 0x30) else { return nil }
        var inner = outer.lowerBound
        guard element(bytes, &inner, tag: 0x30) != nil, let bitString = element(bytes, &inner, tag: 0x03),
              bitString.count > 1, bytes[bitString.lowerBound] == 0 else { return nil }
        return Array(bytes[(bitString.lowerBound + 1)..<bitString.upperBound])
    }

    /// Reads one element with the given tag at `offset`, moves past it, and returns its contents' range.
    private static func element(_ bytes: [UInt8], _ offset: inout Int, tag: UInt8) -> Range<Int>? {
        guard offset + 2 <= bytes.count, bytes[offset] == tag else { return nil }
        var index = offset + 1
        var length = Int(bytes[index])
        index += 1
        if length & 0x80 != 0 {
            let count = length & 0x7f
            guard count > 0, count <= 4, index + count <= bytes.count else { return nil }
            length = bytes[index..<(index + count)].reduce(0) { $0 << 8 | Int($1) }
            index += count
        }
        guard index + length <= bytes.count else { return nil }
        offset = index + length
        return index..<(index + length)
    }
}
