import Foundation

/// OSIS book abbreviations indexed by bookId (upstream `OsisBookNames`).
public enum OsisBookNames {
    static let names: [String?] = [
        "Gen", "Exod", "Lev", "Num", "Deut", "Josh", "Judg", "Ruth", "1Sam", "2Sam",
        "1Kgs", "2Kgs", "1Chr", "2Chr", "Ezra", "Neh", "Esth", "Job", "Ps", "Prov",
        "Eccl", "Song", "Isa", "Jer", "Lam", "Ezek", "Dan", "Hos", "Joel", "Amos",
        "Obad", "Jonah", "Mic", "Nah", "Hab", "Zeph", "Hag", "Zech", "Mal", "Matt",
        "Mark", "Luke", "John", "Acts", "Rom", "1Cor", "2Cor", "Gal", "Eph", "Phil",
        "Col", "1Thess", "2Thess", "1Tim", "2Tim", "Titus", "Phlm", "Heb", "Jas", "1Pet",
        "2Pet", "1John", "2John", "3John", "Jude", "Rev",
        "1Esd", "2Esd", "Tob", "Jdt", "1Macc", "2Macc", "3Macc", "4Macc", nil,
        "Odes", "Wis", "Sir", "PssSol", "EpJer", "Bar", "Sus", "PrAzar", "Bel", "PrMan",
        "AddEsth", "AddPs", "EpLao", "AddDan",
    ]

    private static let idsByName: [String: Int] = {
        var map = [String: Int]()
        for (i, name) in names.enumerated() {
            if let name { map[name.lowercased()] = i }
        }
        return map
    }()

    public static func name(forBookId id: Int) -> String? {
        id >= 0 && id < names.count ? names[id] : nil
    }

    public static func bookId(forName name: String) -> Int? { idsByName[name.lowercased()] }

    /// Parses "Gen.1" or "Gen.1.5". Returns nil when it does not match.
    public static func ari(fromOsis osis: String) -> Ari? {
        let parts = osis.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 2 || parts.count == 3,
              let book = bookId(forName: String(parts[0])),
              let chapter = Int(parts[1]), (1 ... 999).contains(chapter) else { return nil }
        var verse = 0
        if parts.count == 3 {
            guard let v = Int(parts[2]), (1 ... 999).contains(v) else { return nil }
            verse = v
        }
        return Ari(book: book, chapter: chapter, verse: verse)
    }
}

/// Decodes cross-reference targets (upstream `TargetDecoder`):
/// `a:` / `ari:` (decimal or 0x hex aris), `o:` (OSIS), `lid:` (KJV linear verse ids),
/// each a comma-separated list of single verses or `start-end` ranges.
public enum TargetDecoder {
    public static func decode(_ encoded: String) -> [AriRange] {
        let kind: Character
        let body: Substring
        if encoded.hasPrefix("o:") { kind = "o"; body = encoded.dropFirst(2) }
        else if encoded.hasPrefix("a:") { kind = "a"; body = encoded.dropFirst(2) }
        else if encoded.hasPrefix("ari:") { kind = "a"; body = encoded.dropFirst(4) }
        else if encoded.hasPrefix("lid:") { kind = "l"; body = encoded.dropFirst(4) }
        else { return [] }

        func single(_ s: Substring) -> Ari? {
            switch kind {
            case "o": return OsisBookNames.ari(fromOsis: String(s))
            case "a": return parseInt(s).flatMap { $0 == 0 ? nil : Ari(rawValue: $0) }
            default:
                let ari = parseInt(s).map(LidToAri.ari(forLid:)) ?? 0
                return ari == 0 ? nil : Ari(rawValue: ari)
            }
        }

        var result = [AriRange]()
        for range in body.split(separator: ",", omittingEmptySubsequences: false) {
            let ends = range.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
            if ends.count == 1 {
                if let a = single(ends[0]) { result.append(AriRange(start: a, end: a)) }
            } else if let a = single(ends[0]), let b = single(ends[1]) {
                result.append(AriRange(start: a, end: b))
            }
        }
        return result
    }

    private static func parseInt(_ s: Substring) -> Int? {
        let t = s.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("0x") || t.hasPrefix("0X") { return Int(t.dropFirst(2), radix: 16) }
        return Int(t)
    }
}
