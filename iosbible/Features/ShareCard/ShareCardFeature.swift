import Foundation

/// The verses and reference shown on a share card.
struct ShareCardContent: Equatable, Hashable {
    struct Verse: Equatable, Hashable {
        var number: Int
        var text: String
    }

    var verses: [Verse]
    var reference: String
    var versionName: String

    /// Numbers are shown only when there is more than one verse; the reference covers a single verse.
    var showsVerseNumbers: Bool { verses.count > 1 }

    /// The passage as plain text, numbered when there are several verses.
    var text: String {
        verses.map { showsVerseNumbers ? "\($0.number) \($0.text)" : $0.text }.joined(separator: " ")
    }

    /// Text for sharing as a message: the passage, then the reference and version.
    var shareText: String {
        let version = versionName.isEmpty ? "" : " (\(versionName))"
        return "\(text)\n— \(reference)\(version)"
    }
}

/// Background and ink for a share card.
enum ShareCardStyle: String, CaseIterable, Identifiable {
    case paper, night, sage, dusk

    var id: String { rawValue }
}

struct ShareCardState: Equatable {
    let content: ShareCardContent
    var style: ShareCardStyle = .paper
    /// Set when the Instagram app could not be opened.
    var instagramFailed = false
}

enum ShareCardIntent {
    case load
    case selectStyle(ShareCardStyle)
    /// PNG of the rendered card, 1080 × 1920.
    case shareToInstagram(Data)
    case instagramFinished(opened: Bool)
}

/// Builds a story-sized image of the selected verses and sends it to Instagram Stories or the share sheet.
struct ShareCardFeature: Feature {
    struct Dependencies {
        var loadStyle: () -> ShareCardStyle?
        var saveStyle: (ShareCardStyle) -> Void
        /// Opens Instagram's story composer with the image. Returns false when Instagram is not installed.
        var shareToInstagram: (Data) async -> Bool
    }

    let dependencies: Dependencies

    func reduce(_ state: inout ShareCardState, _ intent: ShareCardIntent) -> Effect<ShareCardIntent> {
        let deps = dependencies
        switch intent {
        case .load:
            if let style = deps.loadStyle() { state.style = style }
            return .none
        case .selectStyle(let style):
            state.style = style
            return .run { _ in deps.saveStyle(style) }
        case .shareToInstagram(let png):
            state.instagramFailed = false
            return .run { send in send(.instagramFinished(opened: await deps.shareToInstagram(png))) }
        case .instagramFinished(let opened):
            state.instagramFailed = !opened
            return .none
        }
    }
}

extension ShareCardContent {
    /// Body text size for the card, smaller for longer passages.
    var fontSize: Double {
        switch verses.reduce(0, { $0 + $1.text.count }) {
        case ..<90: 30
        case ..<170: 25
        case ..<280: 21
        case ..<450: 18
        default: 15
        }
    }
}
