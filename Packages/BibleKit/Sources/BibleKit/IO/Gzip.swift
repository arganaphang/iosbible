import Compression
import Foundation

/// Minimal gzip (RFC 1952) reader for `.yes.gz` downloads, built on Apple's raw DEFLATE decoder.
public enum Gzip {
    public static func isGzip(_ data: Data) -> Bool {
        data.count >= 2 && data[data.startIndex] == 0x1F && data[data.startIndex + 1] == 0x8B
    }

    /// Returns `data` unchanged when it is not gzip, otherwise its decompressed contents.
    public static func decompressIfNeeded(_ data: Data) throws -> Data {
        isGzip(data) ? try decompress(data) : data
    }

    public static func decompress(_ data: Data) throws -> Data {
        let bytes = [UInt8](data)
        guard bytes.count >= 18, bytes[0] == 0x1F, bytes[1] == 0x8B, bytes[2] == 8 else {
            throw BibleError.corrupt("not a gzip stream")
        }
        let flags = bytes[3]
        var pos = 10
        if flags & 0x04 != 0 { // FEXTRA
            guard pos + 2 <= bytes.count else { throw BibleError.corrupt("gzip header") }
            pos += 2 + (Int(bytes[pos]) | Int(bytes[pos + 1]) << 8)
        }
        if flags & 0x08 != 0 { pos = try skipZeroTerminated(bytes, from: pos) } // FNAME
        if flags & 0x10 != 0 { pos = try skipZeroTerminated(bytes, from: pos) } // FCOMMENT
        if flags & 0x02 != 0 { pos += 2 } // FHCRC
        guard pos < bytes.count - 8 else { throw BibleError.corrupt("gzip header") }

        let n = bytes.count
        let expectedSize = Int(bytes[n - 4]) | Int(bytes[n - 3]) << 8 | Int(bytes[n - 2]) << 16 | Int(bytes[n - 1]) << 24
        let out = try inflate(Array(bytes[pos ..< n - 8]), sizeHint: expectedSize)
        // ISIZE is the size modulo 2^32.
        guard out.count & 0xFFFF_FFFF == expectedSize else { throw BibleError.corrupt("gzip size mismatch") }
        return out
    }

    private static func skipZeroTerminated(_ bytes: [UInt8], from start: Int) throws -> Int {
        var p = start
        while p < bytes.count, bytes[p] != 0 { p += 1 }
        guard p < bytes.count else { throw BibleError.corrupt("gzip header") }
        return p + 1
    }

    private static func inflate(_ input: [UInt8], sizeHint: Int) throws -> Data {
        let stream = UnsafeMutablePointer<compression_stream>.allocate(capacity: 1)
        defer { stream.deallocate() }
        guard compression_stream_init(stream, COMPRESSION_STREAM_DECODE, COMPRESSION_ZLIB) == COMPRESSION_STATUS_OK else {
            throw BibleError.corrupt("inflate init")
        }
        defer { compression_stream_destroy(stream) }

        let chunk = 64 * 1024
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: chunk)
        defer { buffer.deallocate() }
        var out = Data()
        out.reserveCapacity(sizeHint)

        try input.withUnsafeBufferPointer { src in
            stream.pointee.src_ptr = src.baseAddress!
            stream.pointee.src_size = src.count
            while true {
                stream.pointee.dst_ptr = buffer
                stream.pointee.dst_size = chunk
                let status = compression_stream_process(stream, Int32(COMPRESSION_STREAM_FINALIZE.rawValue))
                out.append(buffer, count: chunk - stream.pointee.dst_size)
                switch status {
                case COMPRESSION_STATUS_OK: continue
                case COMPRESSION_STATUS_END: return
                default: throw BibleError.corrupt("inflate failed")
                }
            }
        }
        return out
    }
}
