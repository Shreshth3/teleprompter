import SwiftUI

@main
struct TeleprompterApp: App {
    @State private var store = SettingsStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(store)
                .preferredColorScheme(.dark)
        }
    }
}
