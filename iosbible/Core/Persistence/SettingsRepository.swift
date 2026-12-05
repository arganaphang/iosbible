import BibleKit
import Foundation

/// Reading appearance chosen by the user.
struct ReaderSettings: Equatable, Sendable {
    var theme: ReaderTheme = .system
    var font: ReaderFont = .newYork
    var textSize: Double = 19
    /// Extra space between lines, as a fraction of the text size.
    var lineSpacing: Double = 0.35

    static let textSizeRange = 12.0 ... 40.0
    static let lineSpacingRange = 0.0 ... 1.2
}

/// UserDefaults storage for settings and the reading position.
/// Keys can also be set as launch arguments, e.g. `-reader.theme sepia`.
struct SettingsRepository {
    let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    private enum Key {
        static let theme = "reader.theme"
        static let font = "reader.font"
        static let textSize = "reader.textSize"
        static let lineSpacing = "reader.lineSpacing"
        static let preset = "reader.preset"
        static let ari = "reader.ari"
        static let shareCardStyle = "share.cardStyle"
    }

    /// The last style picked for share images.
    var shareCardStyle: ShareCardStyle? {
        defaults.string(forKey: Key.shareCardStyle).flatMap(ShareCardStyle.init(rawValue:))
    }

    func saveShareCardStyle(_ style: ShareCardStyle) {
        defaults.set(style.rawValue, forKey: Key.shareCardStyle)
    }

    func loadSettings() -> ReaderSettings {
        var s = ReaderSettings()
        if let raw = defaults.string(forKey: Key.theme), let theme = ReaderTheme(rawValue: raw) { s.theme = theme }
        if let raw = defaults.string(forKey: Key.font), let font = ReaderFont(rawValue: raw) { s.font = font }
        if defaults.object(forKey: Key.textSize) != nil { s.textSize = defaults.double(forKey: Key.textSize) }
        if defaults.object(forKey: Key.lineSpacing) != nil { s.lineSpacing = defaults.double(forKey: Key.lineSpacing) }
        return s
    }

    func save(_ s: ReaderSettings) {
        defaults.set(s.theme.rawValue, forKey: Key.theme)
        defaults.set(s.font.rawValue, forKey: Key.font)
        defaults.set(s.textSize, forKey: Key.textSize)
        defaults.set(s.lineSpacing, forKey: Key.lineSpacing)
    }

    /// The last version and chapter the user had open.
    var lastPresetName: String? { defaults.string(forKey: Key.preset) }

    var lastPosition: Ari? {
        let raw = defaults.integer(forKey: Key.ari)
        return raw == 0 ? nil : Ari(rawValue: raw).chapterStart
    }

    func savePosition(_ position: Ari, presetName: String?) {
        defaults.set(position.rawValue, forKey: Key.ari)
        if let presetName { defaults.set(presetName, forKey: Key.preset) }
    }
}
