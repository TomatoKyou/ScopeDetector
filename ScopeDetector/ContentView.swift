import SwiftUI

struct ContentView: View {
    @Environment(MonitorStore.self) private var store

    var body: some View {
        @Bindable var store = store

        TabView(selection: $store.selectedTab) {
            MonitorView()
                .tabItem {
                    Label("監視", systemImage: "record.circle")
                }
                .tag(AppTab.monitor)

            CalibrationView()
                .tabItem {
                    Label("範囲設定", systemImage: "viewfinder")
                }
                .tag(AppTab.calibration)

            SettingsView()
                .tabItem {
                    Label("設定", systemImage: "slider.horizontal.3")
                }
                .tag(AppTab.settings)
        }
        .task {
            while !Task.isCancelled {
                store.refreshStatus()
                try? await Task.sleep(for: .seconds(1.5))
            }
        }
    }
}
