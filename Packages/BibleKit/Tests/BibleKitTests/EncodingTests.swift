import Foundation
import Testing
@testable import BibleKit

struct EncodingTests {
    @Test func varUintPrefixForms() throws {
        var r = ByteReader([0x05, 0x81, 0x02, 0xC1, 0x02, 0x03, 0xE1, 0x02, 0x03, 0x04, 0xF0, 0x12, 0x34, 0x56, 0x78])
        #expect(try r.varUint() == 5)
        #expect(try r.varUint() == 0x0102)
        #expect(try r.varUint() == 0x010203)
        #expect(try r.varUint() == 0x01020304)
        #expect(try r.varUint() == 0x12345678)
        #expect(r.isAtEnd)
    }

    @Test func valueInts() throws {
        var r = ByteReader([0x0E, 0x07, 0x0F, 0x10, 0xFF, 0x11, 0x05, 0x20, 0x12, 0x34, 0x31, 0x00, 0x00, 0x01, 0x40, 0xFF, 0xFF, 0xFF, 0xFE])
        #expect(try r.value() == .int(0))
        #expect(try r.value() == .int(7))
        #expect(try r.value() == .int(-1))
        #expect(try r.value() == .int(255))
        #expect(try r.value() == .int(~5))
        #expect(try r.value() == .int(0x1234))
        #expect(try r.value() == .int(~1))
        #expect(try r.value() == .int(-2))
    }

    @Test func valueStringsAreLatin1AndUTF16BE() throws {
        var r = ByteReader([0x0C, 0x0D, 0x53, 0x41, 0xE9, 0x43, 0x62, 0x00, 0x48, 0x20, 0xAC, 0x70, 0x02, 0x68, 0x69])
        #expect(try r.value() == .null)
        #expect(try r.value() == .string(""))
        #expect(try r.value() == .string("AéC"))
        #expect(try r.value() == .string("H€"))
        #expect(try r.value() == .string("hi"))
    }

    @Test func valueArraysAndMaps() throws {
        var r = ByteReader([0xC0, 0x02, 0x01, 0x02, 0xC1, 0x01, 0x01, 0x00, 0x91, 0x01, 0x01, 0x6B, 0x03])
        #expect(try r.value() == .intArray([1, 2]))
        #expect(try r.value() == .intArray([256]))
        #expect(try r.value() == .map(["k": .int(3)]))
    }

    @Test func snappyLiteralAndOverlappingCopy() throws {
        // "abc" literal, then copy 9 bytes from offset 3.
        let out = try Snappy.decompress([0x0C, 0x08, 0x61, 0x62, 0x63, 0x15, 0x03])
        #expect(String(decoding: out, as: UTF8.self) == "abcabcabcabc")
    }

    @Test func snappyRejectsBadOffset() {
        #expect(throws: BibleError.self) { try Snappy.decompress([0x04, 0x15, 0x03]) }
    }

    @Test func gzipRoundTripOfFixture() throws {
        let gz = try Data(contentsOf: Fixtures.kjv)
        #expect(Gzip.isGzip(gz))
        let raw = try Gzip.decompress(gz)
        #expect(raw.count == 1_941_000)
        #expect(try Gzip.decompressIfNeeded(raw) == raw)
    }
}

enum Fixtures {
    static let kjv = Bundle.module.url(forResource: "en-kjv.yes", withExtension: "gz", subdirectory: "Fixtures")!
}
