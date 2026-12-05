import Foundation

/// Anything a `ByteReader` can pull bytes from: a plain buffer, or a decompressing view.
protocol ByteSource: Sendable {
    var count: Int { get }
    /// Copies `length` bytes starting at `offset`. Throws if the range is out of bounds.
    func bytes(at offset: Int, length: Int) throws -> [UInt8]
    func byte(at offset: Int) throws -> UInt8
}

/// A contiguous in-memory buffer (usually a memory-mapped file).
struct DataSource: ByteSource {
    let data: Data

    var count: Int { data.count }

    func byte(at offset: Int) throws -> UInt8 {
        guard offset >= 0, offset < data.count else { throw BibleError.corrupt("read past end") }
        return data[data.startIndex + offset]
    }

    func bytes(at offset: Int, length: Int) throws -> [UInt8] {
        guard offset >= 0, length >= 0, offset + length <= data.count else {
            throw BibleError.corrupt("read past end")
        }
        let start = data.startIndex + offset
        return [UInt8](data[start ..< start + length])
    }
}

/// A sub-range of another source, addressed from 0.
struct SliceSource: ByteSource {
    let base: any ByteSource
    let start: Int
    let count: Int

    func byte(at offset: Int) throws -> UInt8 {
        guard offset >= 0, offset < count else { throw BibleError.corrupt("read past end") }
        return try base.byte(at: start + offset)
    }

    func bytes(at offset: Int, length: Int) throws -> [UInt8] {
        guard offset >= 0, length >= 0, offset + length <= count else {
            throw BibleError.corrupt("read past end")
        }
        return try base.bytes(at: start + offset, length: length)
    }
}

/// Sequential big-endian reader with a movable position, mirroring upstream `BintexReader`.
struct ByteReader {
    let source: any ByteSource
    var position: Int

    init(_ source: any ByteSource, position: Int = 0) {
        self.source = source
        self.position = position
    }

    init(_ bytes: [UInt8]) {
        self.init(DataSource(data: Data(bytes)))
    }

    var isAtEnd: Bool { position >= source.count }

    mutating func uint8() throws -> UInt8 {
        let b = try source.byte(at: position)
        position += 1
        return b
    }

    mutating func bytes(_ n: Int) throws -> [UInt8] {
        let b = try source.bytes(at: position, length: n)
        position += n
        return b
    }

    mutating func skip(_ n: Int) { position += n }

    mutating func uint16() throws -> Int {
        let b = try bytes(2)
        return Int(b[0]) << 8 | Int(b[1])
    }

    mutating func uint24() throws -> Int {
        let b = try bytes(3)
        return Int(b[0]) << 16 | Int(b[1]) << 8 | Int(b[2])
    }

    /// Signed big-endian 32-bit integer, as Java's `readInt`.
    mutating func int32() throws -> Int32 {
        let b = try bytes(4)
        let u = UInt32(b[0]) << 24 | UInt32(b[1]) << 16 | UInt32(b[2]) << 8 | UInt32(b[3])
        return Int32(bitPattern: u)
    }

    mutating func int() throws -> Int { Int(try int32()) }

    /// Bintex prefix varint: the high bits of the first byte give the length, the rest is big-endian.
    mutating func varUint() throws -> Int {
        let first = Int(try uint8())
        if first & 0x80 == 0 { return first }
        if first & 0xC0 == 0x80 { return (first & 0x3F) << 8 | Int(try uint8()) }
        if first & 0xE0 == 0xC0 { return (first & 0x1F) << 16 | (try uint16()) }
        if first & 0xF0 == 0xE0 { return (first & 0x0F) << 24 | (try uint24()) }
        if first == 0xF0 { return Int(UInt32(bitPattern: try int32())) }
        throw BibleError.corrupt("bad varuint prefix 0x\(String(first, radix: 16))")
    }
}

extension String {
    /// Bintex 8-bit strings: each byte is one Latin-1 character.
    init(latin1 bytes: [UInt8]) {
        self = String(bytes.map { Character(Unicode.Scalar($0)) })
    }

    /// Bintex 16-bit strings: big-endian UTF-16 code units.
    init(utf16BE bytes: [UInt8]) {
        var units = [UInt16]()
        units.reserveCapacity(bytes.count / 2)
        var i = 0
        while i + 1 < bytes.count {
            units.append(UInt16(bytes[i]) << 8 | UInt16(bytes[i + 1]))
            i += 2
        }
        self = String(decoding: units, as: UTF16.self)
    }
}
