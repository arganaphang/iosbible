import Foundation

public enum BibleError: Error, Equatable, Sendable {
    /// The file does not start with the YES magic bytes.
    case notABibleFile
    /// A YES file whose format version this reader does not handle (e.g. YES1).
    case unsupportedFormat(version: Int)
    /// A required section is absent from the file.
    case missingSection(String)
    /// The bytes do not decode as the format expects.
    case corrupt(String)
    /// The requested book or chapter does not exist in this version.
    case notFound
}

extension BibleError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .notABibleFile: "The file is not a Bible file."
        case .unsupportedFormat(let v): "This Bible file uses format version \(v), which is not supported."
        case .missingSection(let name): "The Bible file has no \(name) section."
        case .corrupt(let detail): "The Bible file is damaged (\(detail))."
        case .notFound: "That passage is not in this version."
        }
    }
}
