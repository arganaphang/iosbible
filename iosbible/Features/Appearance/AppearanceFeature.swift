import Foundation

struct AppearanceState: Equatable {
    var settings: ReaderSettings
    /// Live pinch scale; folded into `settings.textSize` when the pinch ends.
    var pinchScale = 1.0

    /// Text size including an in-progress pinch, kept within the allowed range.
    var displayedTextSize: Double {
        let range = ReaderSettings.textSizeRange
        return min(max(settings.textSize * pinchScale, range.lowerBound), range.upperBound)
    }

    var style: ReaderStyle { ReaderStyle(settings, textSize: displayedTextSize) }
}

enum AppearanceIntent {
    case setTheme(ReaderTheme)
    case setFont(ReaderFont)
    case setTextSize(Double)
    case setLineSpacing(Double)
    case pinchChanged(Double)
    case pinchEnded
}

struct AppearanceFeature: Feature {
    var save: (ReaderSettings) -> Void

    func reduce(_ state: inout AppearanceState, _ intent: AppearanceIntent) -> Effect<AppearanceIntent> {
        switch intent {
        case .setTheme(let theme):
            state.settings.theme = theme
        case .setFont(let font):
            state.settings.font = font
        case .setTextSize(let size):
            state.settings.textSize = clamp(size, ReaderSettings.textSizeRange)
        case .setLineSpacing(let spacing):
            state.settings.lineSpacing = clamp(spacing, ReaderSettings.lineSpacingRange)
        case .pinchChanged(let scale):
            state.pinchScale = scale
            return .none
        case .pinchEnded:
            state.settings.textSize = state.displayedTextSize.rounded()
            state.pinchScale = 1
        }
        let settings = state.settings
        return .run { _ in save(settings) }
    }

    private func clamp(_ value: Double, _ range: ClosedRange<Double>) -> Double {
        min(max(value, range.lowerBound), range.upperBound)
    }
}
