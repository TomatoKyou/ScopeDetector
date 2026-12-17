import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import Vision

struct OCRResult: Sendable {
    let fullText: String
    let lines: [String]
}

final class OCREngine {
    private let ciContext: CIContext

    init() {
        self.ciContext = CIContext(options: [
            .cacheIntermediates: false,
            .priorityRequestLow: true
        ])
    }

    func cropROI(
        pixelBuffer: CVPixelBuffer,
        orientation: CGImagePropertyOrientation,
        roi: NormalizedRect,
        maxSide: CGFloat = 640
    ) -> CGImage? {
        let baseImage = CIImage(cvPixelBuffer: pixelBuffer)
        let oriented = baseImage.oriented(orientation)
        return cropROI(ciImage: oriented, roi: roi, maxSide: maxSide)
    }

    func cropROI(cgImage: CGImage, roi: NormalizedRect, maxSide: CGFloat = 1280) -> CGImage? {
        let ciImage = CIImage(cgImage: cgImage)
        return cropROI(ciImage: ciImage, roi: roi, maxSide: maxSide)
    }

    private func cropROI(ciImage: CIImage, roi: NormalizedRect, maxSide: CGFloat) -> CGImage? {
        let cropRect = roi.toCoreImageRect(in: ciImage.extent)
        guard !cropRect.isEmpty, cropRect.width >= 4, cropRect.height >= 4 else {
            return nil
        }

        let cropped = ciImage.cropped(to: cropRect)
        let longest = max(cropped.extent.width, cropped.extent.height)
        let finalImage: CIImage
        if longest > maxSide {
            let scale = maxSide / longest
            finalImage = cropped.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        } else {
            finalImage = cropped
        }

        return ciContext.createCGImage(finalImage, from: finalImage.extent)
    }

    /// Vision によるオンデバイス OCR（英語バイオーム名に最適化）
    func recognizeText(
        in cgImage: CGImage,
        mode: OCRRecognitionMode
    ) throws -> OCRResult {
        var recognizedLines: [String] = []
        var requestError: Error?

        let request = VNRecognizeTextRequest { request, error in
            if let error {
                requestError = error
                return
            }
            guard let observations = request.results as? [VNRecognizedTextObservation] else {
                return
            }
            recognizedLines = observations.compactMap { $0.topCandidates(1).first?.string }
        }

        request.recognitionLevel = (mode == .fast) ? .fast : .accurate
        request.usesLanguageCorrection = false
        request.recognitionLanguages = ["en-US"]

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try handler.perform([request])

        if let requestError {
            throw requestError
        }

        let fullText = recognizedLines.joined(separator: "\n")
        return OCRResult(fullText: fullText, lines: recognizedLines)
    }
}

enum DiscordWebhookClient {
    enum WebhookError: LocalizedError {
        case invalidURL
        case httpError(Int)

        var errorDescription: String? {
            switch self {
            case .invalidURL:
                return "Webhook URL の形式が正しくありません。Discord の https://... URL を入力してください。"
            case .httpError(let code):
                return "Discord への送信に失敗しました（HTTP \(code)）。URL やチャンネル権限を確認してください。"
            }
        }
    }

    /// バイオーム開始 Embed を Discord Webhook へ送信する
    static func sendBiomeStarted(
        webhookURLString: String,
        biome: BiomeDefinition,
        privateServerURL: String,
        timestamp: Date = Date(),
        completion: @escaping (Result<Void, Error>) -> Void
    ) {
        let trimmed = webhookURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              (scheme == "https" || scheme == "http"),
              url.host != nil else {
            completion(.failure(WebhookError.invalidURL))
            return
        }

        let unix = Int(timestamp.timeIntervalSince1970)
        // <t:UNIX:T> = 00:00:00 PM 形式, <t:UNIX:R> = 相対時間
        let descriptionText = "<t:\(unix):T> (<t:\(unix):R>)"

        var embed: [String: Any] = [
            "title": "Biome Started - \(biome.name)",
            "description": descriptionText,
            "color": biome.colorInt,
            "thumbnail": [
                "url": biome.imageURL
            ],
            "footer": [
                "text": BiomeCatalog.footerText
            ]
        ]

        let trimmedServer = privateServerURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedServer.isEmpty {
            embed["fields"] = [
                [
                    "name": "Private Server",
                    "value": "[Click here to join server](\(trimmedServer))",
                    "inline": false
                ]
            ]
        }

        var payload: [String: Any] = [
            "embeds": [embed]
        ]

        if biome.pingEveryone {
            payload["content"] = "@everyone"
            payload["allowed_mentions"] = ["parse": ["everyone"]]
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 10
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: payload, options: [])
        } catch {
            completion(.failure(error))
            return
        }

        let task = URLSession.shared.dataTask(with: request) { _, response, error in
            if let error {
                completion(.failure(error))
                return
            }
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                completion(.failure(WebhookError.httpError(http.statusCode)))
                return
            }
            completion(.success(()))
        }
        task.resume()
    }
}
