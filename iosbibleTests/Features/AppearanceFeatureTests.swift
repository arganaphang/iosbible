import Testing
@testable import iosbible

@MainActor
struct AppearanceFeatureTests {
    final class Saved { var values: [ReaderSettings] = [] }

    @Test func pinchScalesLiveThenCommitsRounded() async {
        let saved = Saved()
        let feature = AppearanceFeature(save: { saved.values.append($0) })
        var state = AppearanceState(settings: ReaderSettings(textSize: 20))
        _ = feature.reduce(&state, .pinchChanged(1.26))
        #expect(state.displayedTextSize == 25.2)
        #expect(state.settings.textSize == 20)
        _ = await feature.reduce(&state, .pinchEnded).run()
        #expect(state.settings.textSize == 25)
        #expect(state.pinchScale == 1)
        #expect(saved.values.last?.textSize == 25)
    }

    @Test func sizesAreClamped() {
        let feature = AppearanceFeature(save: { _ in })
        var state = AppearanceState(settings: ReaderSettings(textSize: 30))
        _ = feature.reduce(&state, .pinchChanged(5))
        #expect(state.displayedTextSize == 40)
        _ = feature.reduce(&state, .setTextSize(2))
        #expect(state.settings.textSize == 12)
        _ = feature.reduce(&state, .setLineSpacing(9))
        #expect(state.settings.lineSpacing == ReaderSettings.lineSpacingRange.upperBound)
    }

    @Test func themeAndFontAreSaved() async {
        let saved = Saved()
        let feature = AppearanceFeature(save: { saved.values.append($0) })
        var state = AppearanceState(settings: ReaderSettings())
        _ = await feature.reduce(&state, .setTheme(.sepia)).run()
        _ = await feature.reduce(&state, .setFont(.georgia)).run()
        #expect(saved.values.last == ReaderSettings(theme: .sepia, font: .georgia))
        #expect(state.style.theme == .sepia)
    }
}
