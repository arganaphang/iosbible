import BibleKitCatalog
import SwiftUI

/// Shown while no version is installed: first-launch download progress, errors, or a prompt.
struct WelcomeView: View {
    let versionName: String
    let download: VersionLibrary.DownloadState?
    let onDownload: () -> Void
    let onChooseVersion: () -> Void

    var body: some View {
        let name = versionName
        switch download {
        case .downloading(let progress):
            ContentUnavailableView {
                Label("Downloading \(name)", systemImage: "arrow.down.circle")
            } description: {
                VStack(spacing: 12) {
                    Text("This happens once. After that you can read offline.")
                    if let progress {
                        ProgressView(value: progress).frame(maxWidth: 240)
                    } else {
                        ProgressView()
                    }
                }
            }
        case .installing:
            ContentUnavailableView {
                Label("Preparing \(name)", systemImage: "book.closed")
            } description: {
                ProgressView()
            }
        case .failed(let message):
            ContentUnavailableView {
                Label("Couldn’t Download \(name)", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Try Again") { onDownload() }
                    .buttonStyle(.borderedProminent)
                Button("Choose Another Version", action: onChooseVersion)
            }
        case nil:
            ContentUnavailableView {
                Label("No Bible Yet", systemImage: "book.closed")
            } description: {
                Text("Download a version to start reading. It stays on this device, so you can read offline.")
            } actions: {
                Button("Download \(name)") { onDownload() }
                    .buttonStyle(.borderedProminent)
                Button("Choose Another Version", action: onChooseVersion)
            }
        }
    }
}
