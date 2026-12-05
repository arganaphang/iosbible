import Foundation

/// Decoder for raw (unframed) Snappy blocks, as produced by upstream `SnappyImplJava.compress`.
enum Snappy {
    /// Reads the preamble: the uncompressed length as a little-endian base-128 varint.
    static func uncompressedLength(_ input: [UInt8]) throws -> Int {
        var pos = 0
        return try preamble(input, &pos)
    }

    private static func preamble(_ input: [UInt8], _ pos: inout Int) throws -> Int {
        var length = 0
        var shift = 0
        while true {
            guard pos < input.count, shift < 35 else { throw BibleError.corrupt("snappy length") }
            let b = Int(input[pos])
            pos += 1
            length |= (b & 0x7F) << shift
            if b & 0x80 == 0 { return length }
            shift += 7
        }
    }

    static func decompress(_ input: [UInt8]) throws -> [UInt8] {
        var pos = 0
        let length = try preamble(input, &pos)

        var out = [UInt8]()
        out.reserveCapacity(length)

        func littleEndian(_ n: Int) throws -> Int {
            guard pos + n <= input.count else { throw BibleError.corrupt("snappy truncated") }
            var v = 0
            for i in 0 ..< n { v |= Int(input[pos + i]) << (8 * i) }
            pos += n
            return v
        }

        while pos < input.count {
            let tag = Int(input[pos])
            pos += 1
            switch tag & 3 {
            case 0:
                var len = tag >> 2
                if len >= 60 { len = try littleEndian(len - 59) }
                len += 1
                guard pos + len <= input.count else { throw BibleError.corrupt("snappy literal") }
                out.append(contentsOf: input[pos ..< pos + len])
                pos += len
            case 1:
                let len = 4 + ((tag >> 2) & 7)
                let offset = ((tag & 0xE0) << 3) | (try littleEndian(1))
                try copy(&out, offset: offset, length: len)
            case 2:
                let len = (tag >> 2) + 1
                try copy(&out, offset: try littleEndian(2), length: len)
            default:
                let len = (tag >> 2) + 1
                try copy(&out, offset: try littleEndian(4), length: len)
            }
        }

        guard out.count == length else { throw BibleError.corrupt("snappy size mismatch") }
        return out
    }

    private static func copy(_ out: inout [UInt8], offset: Int, length: Int) throws {
        guard offset > 0, offset <= out.count else { throw BibleError.corrupt("snappy offset") }
        let start = out.count - offset
        // Byte by byte: the source may overlap what is being written.
        for i in 0 ..< length { out.append(out[start + i]) }
    }
}

/// The uncompressed view of a `snappy-blocks` section: fixed-size blocks, each compressed alone.
final class SnappyBlockSource: ByteSource, @unchecked Sendable {
    let count: Int
    private let base: any ByteSource
    private let blockSize: Int
    private let blockOffsets: [Int]   // compressed start of each block, plus one past the end
    private let lock = NSLock()
    private var cache: [Int: [UInt8]] = [:]

    /// - Parameters:
    ///   - base: the section content (compressed blocks back to back).
    ///   - info: the `compression.info` map from the section attributes.
    init(base: any ByteSource, info: [String: BintexValue]) throws {
        let blockSize = info.int("block_size")
        guard blockSize > 0, let sizes = info.intArray("compressed_block_sizes") else {
            throw BibleError.corrupt("snappy-blocks info")
        }
        var offsets = [0]
        for s in sizes { offsets.append(offsets.last! + s) }
        self.base = base
        self.blockSize = blockSize
        self.blockOffsets = offsets
        if sizes.isEmpty {
            self.count = 0
        } else {
            // The last block may be short; its size is the varint preamble of its compressed bytes.
            let lastStart = offsets[offsets.count - 2]
            let head = try base.bytes(at: lastStart, length: min(5, sizes[sizes.count - 1]))
            self.count = (sizes.count - 1) * blockSize + (try Snappy.uncompressedLength(head))
        }
    }

    func byte(at offset: Int) throws -> UInt8 {
        let b = try block(offset / blockSize)
        let i = offset % blockSize
        guard i < b.count else { throw BibleError.corrupt("read past end of compressed section") }
        return b[i]
    }

    func bytes(at offset: Int, length: Int) throws -> [UInt8] {
        var out = [UInt8]()
        out.reserveCapacity(length)
        var pos = offset
        let end = offset + length
        while pos < end {
            let b = try block(pos / blockSize)
            let i = pos % blockSize
            let n = min(end - pos, b.count - i)
            guard n > 0 else { throw BibleError.corrupt("read past end of compressed section") }
            out.append(contentsOf: b[i ..< i + n])
            pos += n
        }
        return out
    }

    private func block(_ index: Int) throws -> [UInt8] {
        guard index >= 0, index + 1 < blockOffsets.count else {
            throw BibleError.corrupt("read past end of compressed section")
        }
        lock.lock()
        defer { lock.unlock() }
        if let cached = cache[index] { return cached }
        let start = blockOffsets[index]
        let compressed = try base.bytes(at: start, length: blockOffsets[index + 1] - start)
        let block = try Snappy.decompress(compressed)
        if cache.count >= 8 { cache.removeAll(keepingCapacity: true) }
        cache[index] = block
        return block
    }
}
