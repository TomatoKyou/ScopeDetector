import CoreImage
import CoreMedia
import Foundation
import ImageIO
import ReplayKit

final class SampleHandler: RPBroadcastSampleHandler {
    private let ocrEngine = OCREngine()
    private let processingQueue = DispatchQueue(label: "com.local.scopedetector.ocr", qos: .userInitiated)

    private var lastProcessedTimestamp: CFAbsoluteTime = 0
    private var isProcessingFrame: Bool = false
    private var framesProcessedCount: Int = 0
    private var cachedSettings: MonitorSettings = .defaultSettings
    private var lastSettingsReloadTimestamp: CFAbsoluteTime = 0

    private var activeBiomeName: String?
    private var pendingBiomeName: String?
    private var pendingBiomeStreak: Int = 0
    private var lastWebhookSentByBiome: [String: CFAbsoluteTime] = [:]

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        cachedSettings = SharedStore.loadSettings()
        lastSettingsReloadTimestamp = CFAbsoluteTimeGetCurrent()
        lastProcessedTimestamp = 0
        framesProcessedCount = 0
        activeBiomeName = nil
        pendingBiomeName = nil
        pendingBiomeStreak = 0
        lastWebhookSentByBiome.removeAll()

        var status = SharedStore.loadStatus()
        status.isBroadcasting = true
        status.lastUpdatedAt = Date()
        status.lastError = nil
        status.currentBiomeName = nil
        status.lastMatchReason = nil
        status.framesProcessed = 0
        SharedStore.saveStatus(status)
    }

    override func broadcastPaused() {
        var status = SharedStore.loadStatus()
        status.lastUpdatedAt = Date()
        SharedStore.saveStatus(status)
    }

    override func broadcastResumed() {
        cachedSettings = SharedStore.loadSettings()
        var status = SharedStore.loadStatus()
        status.isBroadcasting = true
        status.lastUpdatedAt = Date()
        SharedStore.saveStatus(status)
    }

    override func broadcastFinished() {
        var status = SharedStore.loadStatus()
        status.isBroadcasting = false
        status.lastUpdatedAt = Date()
        SharedStore.saveStatus(status)
    }

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        guard sampleBufferType == .video else { return }

        let now = CFAbsoluteTimeGetCurrent()

        if now - lastSettingsReloadTimestamp >= 5.0 {
            cachedSettings = SharedStore.loadSettings()
            lastSettingsReloadTimestamp = now
        }

        let interval = max(cachedSettings.intervalSeconds, 0.5)
        guard !isProcessingFrame, (now - lastProcessedTimestamp) >= interval else {
            return
        }

        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            return
        }

        let orientation = extractOrientation(from: sampleBuffer)
        let settingsSnapshot = cachedSettings

        isProcessingFrame = true
        lastProcessedTimestamp = now

        let croppedCGImage: CGImage? = autoreleasepool {
            ocrEngine.cropROI(
                pixelBuffer: pixelBuffer,
                orientation: orientation,
                roi: settingsSnapshot.roi
            )
        }

        guard let cgImage = croppedCGImage else {
            isProcessingFrame = false
            return
        }

        processingQueue.async { [weak self] in
            guard let self else { return }
            defer { self.isProcessingFrame = false }

            autoreleasepool {
                self.handleCroppedImage(cgImage, settings: settingsSnapshot, timestamp: now)
            }
        }
    }

    private func handleCroppedImage(
        _ cgImage: CGImage,
        settings: MonitorSettings,
        timestamp: CFAbsoluteTime
    ) {
        do {
            let result = try ocrEngine.recognizeText(in: cgImage, mode: settings.recognitionMode)
            framesProcessedCount += 1

            var status = SharedStore.loadStatus()
            status.isBroadcasting = true
            status.lastUpdatedAt = Date()
            status.lastRecognizedText = result.fullText
            status.framesProcessed = framesProcessedCount
            status.lastError = nil

            if let match = BiomeCatalog.detectBiomeMatch(
                in: result.fullText,
                catalog: settings.biomes,
                minSimilarity: settings.minMatchSimilarity
            ) {
                let detected = match.biome
                status.lastMatchReason = match.reason

                if detected.name == activeBiomeName {
                    pendingBiomeName = nil
                    pendingBiomeStreak = 0
                } else {
                    if pendingBiomeName == detected.name {
                        pendingBiomeStreak += 1
                    } else {
                        pendingBiomeName = detected.name
                        pendingBiomeStreak = 1
                    }

                    let requiredStreak = max(settings.confirmFrames, 1)
                    if pendingBiomeStreak >= requiredStreak {
                        activeBiomeName = detected.name
                        pendingBiomeName = nil
                        pendingBiomeStreak = 0
                        status.currentBiomeName = detected.name

                        let lastSent = lastWebhookSentByBiome[detected.name] ?? 0
                        let cooldown = max(settings.cooldownSeconds, 5.0)

                        if detected.notifyEnabled && (timestamp - lastSent) >= cooldown {
                            lastWebhookSentByBiome[detected.name] = timestamp
                            status.lastNotifiedBiomeName = detected.name
                            SharedStore.saveStatus(status)

                            DiscordWebhookClient.sendBiomeStarted(
                                webhookURLString: settings.webhookURL,
                                biome: detected,
                                privateServerURL: settings.trimmedPrivateServerURL
                            ) { sendResult in
                                var updated = SharedStore.loadStatus()
                                switch sendResult {
                                case .success:
                                    updated.lastWebhookSentAt = Date()
                                    updated.lastError = nil
                                case .failure(let error):
                                    updated.lastError = error.localizedDescription
                                }
                                SharedStore.saveStatus(updated)
                            }
                            return
                        }
                    }
                }
            }

            SharedStore.saveStatus(status)
        } catch {
            var status = SharedStore.loadStatus()
            status.lastUpdatedAt = Date()
            status.lastError = "OCRエラー: \(error.localizedDescription)"
            SharedStore.saveStatus(status)
        }
    }

    private func extractOrientation(from sampleBuffer: CMSampleBuffer) -> CGImagePropertyOrientation {
        guard let attachment = CMGetAttachment(
            sampleBuffer,
            key: RPVideoSampleOrientationKey as CFString,
            attachmentModeOut: nil
        ) as? NSNumber,
              let orientation = CGImagePropertyOrientation(rawValue: attachment.uint32Value) else {
            return .up
        }
        return orientation
    }
}
