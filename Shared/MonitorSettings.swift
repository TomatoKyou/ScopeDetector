import CoreGraphics
import Foundation

/// 画面上の正規化矩形 (左上原点: 0.0 ... 1.0)
struct NormalizedRect: Codable, Equatable, Sendable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double

    /// デフォルトは画面左下エリア
    static let defaultBottomLeft = NormalizedRect(
        x: 0.0,
        y: 0.72,
        width: 0.45,
        height: 0.25
    )

    var clamped: NormalizedRect {
        let minSize = 0.05
        let w = min(max(width, minSize), 1.0)
        let h = min(max(height, minSize), 1.0)
        let clampedX = min(max(x, 0.0), 1.0 - w)
        let clampedY = min(max(y, 0.0), 1.0 - h)
        return NormalizedRect(x: clampedX, y: clampedY, width: w, height: h)
    }

    /// 左上原点の正規化矩形を、CoreImage（左下原点）のピクセル座標に変換する
    func toCoreImageRect(in extent: CGRect) -> CGRect {
        let c = self.clamped
        let cropX = extent.origin.x + CGFloat(c.x) * extent.width
        let cropW = CGFloat(c.width) * extent.width
        let cropH = CGFloat(c.height) * extent.height
        let cropY = extent.origin.y + CGFloat(1.0 - c.y - c.height) * extent.height
        return CGRect(x: cropX, y: cropY, width: cropW, height: cropH)
            .intersection(extent)
            .integral
    }
}

enum OCRRecognitionMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case fast
    case accurate

    var id: String { rawValue }

    var label: String {
        switch self {
        case .fast: return "高速（省メモリ）"
        case .accurate: return "高精度"
        }
    }
}

struct MonitorSettings: Codable, Equatable, Sendable {
    var roi: NormalizedRect = .defaultBottomLeft
    var webhookURL: String = ""
    var privateServerURL: String = ""
    var biomes: [BiomeDefinition] = BiomeCatalog.defaults
    var intervalSeconds: Double = 1.0
    var confirmFrames: Int = 1
    var cooldownSeconds: Double = 30.0
    var minMatchSimilarity: Double = 0.80
    var recognitionMode: OCRRecognitionMode = .accurate

    static let defaultSettings = MonitorSettings()

    var hasValidWebhookURL: Bool {
        let trimmed = webhookURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              url.host != nil else {
            return false
        }
        return true
    }

    var trimmedPrivateServerURL: String {
        privateServerURL.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct MonitorStatus: Codable, Equatable, Sendable {
    var isBroadcasting: Bool = false
    var lastUpdatedAt: Date?
    var lastRecognizedText: String = ""
    var currentBiomeName: String?
    var lastMatchReason: String?
    var lastNotifiedBiomeName: String?
    var lastWebhookSentAt: Date?
    var lastError: String?
    var framesProcessed: Int = 0
}

enum SharedStore {
    private static let settingsKey = "scope_detector_settings_v1"
    private static let statusKey = "scope_detector_status_v1"

    static func loadSettings() -> MonitorSettings {
        guard let data = AppGroupConfig.sharedDefaults.data(forKey: settingsKey),
              var decoded = try? JSONDecoder().decode(MonitorSettings.self, from: data) else {
            return .defaultSettings
        }
        if decoded.biomes.isEmpty {
            decoded.biomes = BiomeCatalog.defaults
        }
        return decoded
    }

    static func saveSettings(_ settings: MonitorSettings) {
        if let data = try? JSONEncoder().encode(settings) {
            AppGroupConfig.sharedDefaults.set(data, forKey: settingsKey)
        }
    }

    static func loadStatus() -> MonitorStatus {
        guard let data = AppGroupConfig.sharedDefaults.data(forKey: statusKey),
              let decoded = try? JSONDecoder().decode(MonitorStatus.self, from: data) else {
            return MonitorStatus()
        }
        return decoded
    }

    static func saveStatus(_ status: MonitorStatus) {
        if let data = try? JSONEncoder().encode(status) {
            AppGroupConfig.sharedDefaults.set(data, forKey: statusKey)
        }
    }
}
