import BibleKit
import Foundation
import Testing
import UIKit
@testable import iosbible

@MainActor
struct ShareCardFeatureTests {
    final class Spy {
        var saved: [ShareCardStyle] = []
        var shared: [Data] = []
        var instagramOpens = true
    }

    let spy = Spy()
    let content = ShareCardContent(verses: [.init(number: 1, text: "In the beginning")], reference: "Genesis 1:1", versionName: "KJV")

    private var feature: ShareCardFeature {
        ShareCardFeature(dependencies: .init(
            loadStyle: { .night },
            saveStyle: { self.spy.saved.append($0) },
            shareToInstagram: { self.spy.shared.append($0); return self.spy.instagramOpens }
        ))
    }

    @Test func loadsAndSavesStyle() async {
        var state = ShareCardState(content: content)
        _ = feature.reduce(&state, .load)
        #expect(state.style == .night)
        _ = await feature.reduce(&state, .selectStyle(.dusk)).run()
        #expect(state.style == .dusk)
        #expect(spy.saved == [.dusk])
    }

    @Test func instagramFailureIsShown() async {
        spy.instagramOpens = false
        var state = ShareCardState(content: content)
        for intent in await feature.reduce(&state, .shareToInstagram(Data([1]))).run() {
            _ = feature.reduce(&state, intent)
        }
        #expect(state.instagramFailed)
        #expect(spy.shared == [Data([1])])
    }

    @Test func longerTextGetsSmallerFont() {
        let short = ShareCardContent(verses: [.init(number: 1, text: String(repeating: "a", count: 50))], reference: "", versionName: "")
        let long = ShareCardContent(verses: [.init(number: 1, text: String(repeating: "a", count: 600))], reference: "", versionName: "")
        #expect(short.fontSize > long.fontSize)
    }

    @Test func rendersStorySizedImage() throws {
        let image = try #require(ShareCardRenderer.image(content, style: .paper))
        #expect(image.size.width * image.scale == 1080)
        #expect(image.size.height * image.scale == 1920)
    }

    @Test func readerBuildsCardFromSelection() {
        let spy = ReaderSpy()
        spy.status.installed = [TestFixtures.version("in-tb")]
        let reader = spy.feature()
        var state = ReaderState()
        _ = reader.reduce(&state, .start)
        _ = reader.reduce(&state, .toggleVerse(2))
        _ = reader.reduce(&state, .toggleVerse(1))
        _ = reader.reduce(&state, .shareSelection)
        let card = ShareCardContent(
            verses: [.init(number: 1, text: "Gen 1:1"), .init(number: 2, text: "Gen 1:2")],
            reference: "Kejadian 1:1-2", versionName: "IN-TB"
        )
        #expect(state.destination == .shareCard(card))
        #expect(card.showsVerseNumbers)
        #expect(card.shareText == "1 Gen 1:1 2 Gen 1:2\n— Kejadian 1:1-2 (IN-TB)")
    }

    @Test func singleVerseHasNoNumber() {
        #expect(!content.showsVerseNumbers)
        #expect(content.shareText == "In the beginning\n— Genesis 1:1 (KJV)")
    }
}
