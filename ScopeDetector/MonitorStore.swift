import Foundation
import Observation

enum AppTab: Hashable {
    case monitor
    case calibration
    case settings
}

@MainActor
@Observable
final class MonitorStore {
    var selectedTab: AppTab = .monitor
    var settings: MonitorSettings {
        didSet {
            SharedStore.saveSettings(settings)
        }
    }
    var status: MonitorStatus

    init() {
        self.settings = SharedStore.loadSettings()
        self.status = SharedStore.loadStatus()
    }

    func refreshStatus() {
        self.status = SharedStore.loadStatus()
    }

    func resetROIToBottomLeft() {
        settings.roi = .defaultBottomLeft
    }

    func resetBiomesToDefault() {
        settings.biomes = BiomeCatalog.defaults
    }

    func biome(named name: String?) -> BiomeDefinition? {
        guard let name else { return nil }
        return settings.biomes.first(where: { $0.name == name })
    }

    func sendTestBiomeEmbed() async -> Result<Void, Error> {
        let sampleBiome = settings.biomes.first(where: { $0.name == "STARFALL" })
            ?? BiomeCatalog.defaults[0]
        let url = settings.webhookURL
        let serverURL = settings.trimmedPrivateServerURL

        return await withCheckedContinuation { continuation in
            DiscordWebhookClient.sendBiomeStarted(
                webhookURLString: url,
                biome: sampleBiome,
                privateServerURL: serverURL
            ) { result in
                continuation.resume(returning: result)
            }
        }
    }
}
