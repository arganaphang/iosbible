import UIKit

/// Opens Instagram's story composer with a background image, using Meta's "Sharing to Stories"
/// pasteboard API. Meta requires a Facebook App ID for this; without one, use the share sheet.
enum InstagramStories {
    /// Puts the PNG on the pasteboard for Instagram and opens it. Returns false if Instagram could not be opened.
    static func share(png: Data, facebookAppID: String) async -> Bool {
        guard let url = URL(string: "instagram-stories://share?source_application=\(facebookAppID)") else { return false }
        UIPasteboard.general.setItems(
            [["com.instagram.sharedSticker.backgroundImage": png]],
            options: [.expirationDate: Date().addingTimeInterval(5 * 60)]
        )
        return await UIApplication.shared.open(url)
    }
}
