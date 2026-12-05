import Foundation

/// A tagged value as written by upstream `BintexWriter.writeValue*`.
enum BintexValue: Equatable, Sendable {
    case null
    case int(Int)
    case string(String)
    case intArray([Int])
    case map([String: BintexValue])

    var intValue: Int? { if case .int(let v) = self { v } else { nil } }
    var stringValue: String? { if case .string(let v) = self { v } else { nil } }
    var intArrayValue: [Int]? { if case .intArray(let v) = self { v } else { nil } }
    var mapValue: [String: BintexValue]? { if case .map(let v) = self { v } else { nil } }
}

extension Dictionary where Key == String, Value == BintexValue {
    func int(_ key: String, default value: Int = 0) -> Int { self[key]?.intValue ?? value }
    func string(_ key: String) -> String? { self[key]?.stringValue }
    func intArray(_ key: String) -> [Int]? { self[key]?.intArrayValue }
    func map(_ key: String) -> [String: BintexValue]? { self[key]?.mapValue }
}

extension ByteReader {
    mutating func value() throws -> BintexValue {
        let t = try uint8()
        switch t {
        case 0x0E: return .int(0)
        case 0x01 ... 0x07: return .int(Int(t))
        case 0x0F: return .int(-1)
        case 0x10: return .int(Int(try uint8()))
        case 0x11: return .int(~Int(try uint8()))
        case 0x20: return .int(try uint16())
        case 0x21: return .int(~(try uint16()))
        case 0x30: return .int(try uint24())
        case 0x31: return .int(~(try uint24()))
        case 0x40: return .int(try int())
        case 0x41: return .int(Int(~(try int32())))
        case 0x0C: return .null
        case 0x0D: return .string("")
        case 0x51 ... 0x5F: return .string(String(latin1: try bytes(Int(t & 0x0F))))
        case 0x61 ... 0x6F: return .string(String(utf16BE: try bytes(Int(t & 0x0F) * 2)))
        case 0x70: return .string(String(latin1: try bytes(Int(try uint8()))))
        case 0x71: return .string(String(utf16BE: try bytes(Int(try uint8()) * 2)))
        case 0x72: return .string(String(latin1: try bytes(try length32())))
        case 0x73: return .string(String(utf16BE: try bytes(try length32() * 2)))
        case 0xC0, 0xC8: return .intArray(try intArray(count: t == 0xC0 ? Int(try uint8()) : length32(), width: 1))
        case 0xC1, 0xC9: return .intArray(try intArray(count: t == 0xC1 ? Int(try uint8()) : length32(), width: 2))
        case 0xC4, 0xCC: return .intArray(try intArray(count: t == 0xC4 ? Int(try uint8()) : length32(), width: 4))
        case 0x90: return .map([:])
        case 0x91:
            let n = Int(try uint8())
            var dict = [String: BintexValue](minimumCapacity: n)
            for _ in 0 ..< n {
                let key = String(latin1: try bytes(Int(try uint8())))
                dict[key] = try value()
            }
            return .map(dict)
        default:
            throw BibleError.corrupt("unknown value type 0x\(String(t, radix: 16)) at \(position - 1)")
        }
    }

    mutating func valueString() throws -> String? {
        switch try value() {
        case .null: return nil
        case .string(let s): return s
        default: throw BibleError.corrupt("expected string value")
        }
    }

    mutating func valueMap() throws -> [String: BintexValue] {
        guard let m = try value().mapValue else { throw BibleError.corrupt("expected map value") }
        return m
    }

    private mutating func length32() throws -> Int {
        let n = try int()
        guard n >= 0 else { throw BibleError.corrupt("negative length") }
        return n
    }

    private mutating func intArray(count: Int, width: Int) throws -> [Int] {
        let raw = try bytes(count * width)
        var out = [Int]()
        out.reserveCapacity(count)
        for i in 0 ..< count {
            let o = i * width
            switch width {
            case 1: out.append(Int(raw[o]))
            case 2: out.append(Int(raw[o]) << 8 | Int(raw[o + 1]))
            default:
                let u = UInt32(raw[o]) << 24 | UInt32(raw[o + 1]) << 16 | UInt32(raw[o + 2]) << 8 | UInt32(raw[o + 3])
                out.append(Int(Int32(bitPattern: u)))
            }
        }
        return out
    }
}
