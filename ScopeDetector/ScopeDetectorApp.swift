import SwiftUI

@main
struct ScopeDetectorApp: App {
    @State private var store = MonitorStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(store)
                .tint(.blue)
        }
    }
}
