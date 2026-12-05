#if DEBUG
import BibleKit
import BibleKitCatalog
import Foundation

/// Launch arguments that set up the app without tapping, for testing and screenshots.
///
/// - `-debug.download <preset>`: download a version.
/// - `-debug.select 5,6`: select verses in the current chapter.
/// - `-debug.seedMarks YES`: add sample marks to Genesis 1.
/// - `-debug.show appearance|marks|versions|share`: open that screen (`share` needs `-debug.select`).
enum DebugLaunchOptions {
    static func apply(to app: AppDependencies) {
        let defaults = UserDefaults.standard
        let reader = app.reader

        if let name = defaults.string(forKey: "debug.download"),
           app.library.installedVersion(named: name) == nil,
           let preset = app.library.catalog.preset(named: name) {
            app.library.download(preset)
        }
        if defaults.bool(forKey: "debug.seedMarks"), app.markers.items(.highlight).isEmpty {
            let gen1 = { (verse: Int) in Ari(book: 0, chapter: 1, verse: verse) }
            app.markers.setHighlight(.yellow, on: [gen1(1)])
            app.markers.setHighlight(.green, on: [gen1(3), gen1(4)])
            app.markers.toggleBookmarks([gen1(2)])
            app.markers.setNote("Terang adalah ciptaan pertama.", on: gen1(3))
        }
        if let list = defaults.string(forKey: "debug.select") {
            reader.send(.start)
            for verse in list.split(separator: ",").compactMap({ Int($0) }) { reader.send(.toggleVerse(verse)) }
        }
        switch defaults.string(forKey: "debug.show") {
        case "appearance": reader.send(.present(.appearance))
        case "marks": reader.send(.present(.marks))
        case "versions": reader.send(.present(.versions))
        case "share": reader.send(.shareSelection)
        default: break
        }
    }
}
#endif
