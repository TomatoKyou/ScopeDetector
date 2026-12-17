import SwiftUI

struct BiomeListView: View {
    @Environment(MonitorStore.self) private var store

    var body: some View {
        @Bindable var store = store

        List {
            ForEach($store.settings.biomes) { $biome in
                VStack(alignment: .leading, spacing: 8) {
                    Toggle(isOn: $biome.notifyEnabled) {
                        HStack(spacing: 10) {
                            Circle()
                                .fill(Color(hex: biome.colorHex))
                                .overlay(Circle().stroke(Color(.separator), lineWidth: 0.75))
                                .frame(width: 14, height: 14)

                            Text(biome.name)
                                .font(.body.weight(.medium))
                        }
                    }

                    if biome.notifyEnabled {
                        Toggle("@everyone でメンション", isOn: $biome.pingEveryone)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("バイオーム通知")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("初期設定に戻す") {
                    store.resetBiomesToDefault()
                }
            }
        }
    }
}
