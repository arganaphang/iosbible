import Foundation

/// Settings that differ per deployment of the app.
enum AppConfiguration {
    /// Meta (Facebook) App ID for sharing straight to Instagram Stories. Create one at
    /// developers.facebook.com and put it here to show the "Instagram Story" button; until then,
    /// cards are shared through the system share sheet.
    static let facebookAppID: String? = nil
}
