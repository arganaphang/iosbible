import SwiftUI

@main
struct iosbibleApp: App {
    @State private var dependencies = AppDependencies()

    var body: some Scene {
        WindowGroup {
            ReaderScreen(
                reader: dependencies.reader,
                appearance: dependencies.appearance,
                dependencies: dependencies
            )
            .task {
                #if DEBUG
                DebugLaunchOptions.apply(to: dependencies)
                #endif
            }
        }
    }
}
