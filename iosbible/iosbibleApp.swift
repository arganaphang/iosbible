import SwiftData
import SwiftUI

@main
struct iosbibleApp: App {
    @State private var model = ReaderModel()

    var body: some Scene {
        WindowGroup {
            ReaderView()
                .environment(model)
        }
        .modelContainer(for: Marker.self)
    }
}
