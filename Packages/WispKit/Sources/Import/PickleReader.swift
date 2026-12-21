import Foundation

/// Reads Chromium's `base::Pickle` format: a little-endian uint32 payload size, then fields each padded to
/// 4 bytes. Strings are an int32 byte count + bytes; UTF-16 strings are an int32 unit count + UTF-16LE.
/// Every read is bounds-checked and returns nil past the end, so truncated input can't crash.
struct PickleReader {
    private let bytes: [UInt8]
    private var offset: Int
    private let end: Int

    init?(_ data: some Collection<UInt8>) {
        let bytes = Array(data)
        guard bytes.count >= 4 else { return nil }
        let size = Int(Self.uint32(bytes, at: 0))
        self.bytes = bytes
        offset = 4
        end = min(bytes.count, 4 + size)
    }

    mutating func int32() -> Int32? {
        guard offset + 4 <= end else { return nil }
        defer { offset += 4 }
        return Int32(bitPattern: Self.uint32(bytes, at: offset))
    }

    mutating func bool() -> Bool? {
        int32().map { $0 != 0 }
    }

    mutating func string() -> String? {
        guard let length = int32(), length >= 0, let raw = take(Int(length)) else { return nil }
        return String(decoding: raw, as: UTF8.self)
    }

    mutating func string16() -> String? {
        guard let units = int32(), units >= 0, units <= Int32.max / 2, let raw = take(Int(units) * 2) else { return nil }
        var utf16: [UInt16] = []
        utf16.reserveCapacity(Int(units))
        for index in stride(from: raw.startIndex, to: raw.endIndex, by: 2) {
            utf16.append(UInt16(raw[index]) | UInt16(raw[index + 1]) << 8)
        }
        return String(decoding: utf16, as: UTF16.self)
    }

    /// Takes `count` bytes and skips the padding to the next 4-byte boundary.
    private mutating func take(_ count: Int) -> ArraySlice<UInt8>? {
        let padded = (count + 3) & ~3
        guard count <= end - offset else { return nil }
        let slice = bytes[offset ..< offset + count]
        offset = min(end, offset + padded)
        return slice
    }

    static func uint32(_ bytes: [UInt8], at offset: Int) -> UInt32 {
        UInt32(bytes[offset]) | UInt32(bytes[offset + 1]) << 8 | UInt32(bytes[offset + 2]) << 16 | UInt32(bytes[offset + 3]) << 24
    }
}
