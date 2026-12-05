import Testing
@testable import BibleKit

struct MarkupTests {
    @Test func plainVerse() {
        let f = VerseFormatter.format("In the beginning")
        #expect(f.paragraphs == [.init(style: .continuation, runs: [.text("In the beginning", [])])])
        #expect(!f.numberInGutter)
    }

    @Test func italicAndRedLetter() {
        let f = VerseFormatter.format("@@@6Blessed @9are@7 the poor@5 indeed")
        #expect(f.paragraphs.count == 1)
        #expect(f.paragraphs[0].runs == [
            .text("Blessed ", [.redLetter]),
            .text("are", [.redLetter, .italic]),
            .text(" the poor", [.redLetter]),
            .text(" indeed", []),
        ])
    }

    @Test func paragraphs() {
        let f = VerseFormatter.format("@@@^First para@1Indented@8line")
        #expect(f.numberInGutter)
        #expect(f.paragraphs.map(\.style) == [.paragraphStart, .indent(1)])
        #expect(f.paragraphs[1].runs == [.text("Indented", []), .lineBreak, .text("line", [])])
        #expect(!VerseFormatter.format("@@@0Flush").numberInGutter)
        #expect(!VerseFormatter.format("@@Text @^more").numberInGutter)
    }

    @Test func footnoteAndXrefMarkers() {
        let f = VerseFormatter.format("@@word@<f2@>@/ next@<x1@>@/")
        #expect(f.paragraphs[0].runs == [.text("word", []), .footnote(field: 2), .text(" next", []), .xref(field: 1)])
    }

    @Test func unknownTagKeepsItsText() {
        let f = VerseFormatter.format("@@a@<zz@>b@/c")
        #expect(f.paragraphs[0].runs == [.text("abc", [])])
    }

    @Test func noteLinks() {
        let f = VerseFormatter.formatNote("See @<to:Gen.2.1@>Dest 1@/ and @9more@7")
        #expect(f.paragraphs[0].runs == [
            .text("See ", []), .link(target: "o:Gen.2.1", label: "Dest 1", []), .text(" and ", []), .text("more", [.italic]),
        ])
    }

    @Test func plainTextStripsCodes() {
        #expect(VerseFormatter.plainText("@@@^Hello@9 world@7@<f1@>@/@8next") == "Hello world next")
        #expect(VerseFormatter.plainText("No codes") == "No codes")
    }
}

struct ReferenceTests {
    @Test func ariPacking() {
        let a = Ari(book: 42, chapter: 3, verse: 16)
        #expect(a.rawValue == 0x2A0310)
        #expect((a.book, a.chapter, a.verse) == (42, 3, 16))
        #expect(a.chapterStart == Ari(book: 42, chapter: 3))
        #expect(a.field(2) == 0x2A031002)
    }

    // Same cases as upstream TargetDecoderTest.
    @Test func decodeAri() {
        #expect(TargetDecoder.decode("a:0x123-777,888888") == [
            AriRange(start: Ari(rawValue: 0x123), end: Ari(rawValue: 777)),
            AriRange(start: Ari(rawValue: 888888), end: Ari(rawValue: 888888)),
        ])
        #expect(TargetDecoder.decode("ari:0x123-777,888888").count == 2)
    }

    @Test func decodeLid() {
        #expect(TargetDecoder.decode("lid:1-32,33") == [
            AriRange(start: Ari(rawValue: 0x000101), end: Ari(rawValue: 0x000201)),
            AriRange(start: Ari(rawValue: 0x000202), end: Ari(rawValue: 0x000202)),
        ])
        #expect(LidToAri.ari(forLid: 31102) == Ari(book: 65, chapter: 22, verse: 21).rawValue)
        #expect(LidToAri.ari(forLid: 0) == 0)
    }

    @Test func decodeOsis() {
        #expect(TargetDecoder.decode("o:Gen.1.5-Gen.2,Gen.4.4,Gen.5.5") == [
            AriRange(start: Ari(rawValue: 0x000105), end: Ari(rawValue: 0x000200)),
            AriRange(start: Ari(rawValue: 0x000404), end: Ari(rawValue: 0x000404)),
            AriRange(start: Ari(rawValue: 0x000505), end: Ari(rawValue: 0x000505)),
        ])
        #expect(TargetDecoder.decode("o:john.3.16").first?.start == Ari(book: 42, chapter: 3, verse: 16))
        #expect(TargetDecoder.decode("x:1").isEmpty)
    }
}
