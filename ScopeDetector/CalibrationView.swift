import PhotosUI
import SwiftUI
import UIKit

struct CalibrationView: View {
    @Environment(MonitorStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var referenceImage: UIImage?
    @State private var isLandscapePlaceholder: Bool = true

    @State private var ocrTestOutput: String = ""
    @State private var detectedMatch: BiomeDetectionMatch?
    @State private var isTestingOCR: Bool = false
    @State private var resetTrigger: Int = 0
    @State private var testCompletedTrigger: Int = 0

    private let ocrEngine = OCREngine()

    var body: some View {
        @Bindable var store = store

        NavigationStack {
            List {
                Section {
                    if referenceImage == nil {
                        Picker("仮画面の向き", selection: $isLandscapePlaceholder) {
                            Text("横画面").tag(true)
                            Text("縦画面").tag(false)
                        }
                        .pickerStyle(.segmented)
                        .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 8, trailing: 16))
                    }

                    ROICalibrationCanvas(
                        image: referenceImage,
                        isLandscapePlaceholder: isLandscapePlaceholder,
                        roi: $store.settings.roi
                    )
                    .frame(height: 320)
                    .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 12, trailing: 12))
                } header: {
                    Text("OCR 対象エリア")
                } footer: {
                    Text("枠内をドラッグで移動、4隅のハンドルでサイズを変更できます。")
                }

                Section("現在の座標（画面比）") {
                    LabeledContent("左端 (X)") {
                        Text(percentString(store.settings.roi.x))
                            .monospacedDigit()
                    }
                    LabeledContent("上端 (Y)") {
                        Text(percentString(store.settings.roi.y))
                            .monospacedDigit()
                    }
                    LabeledContent("幅 (W)") {
                        Text(percentString(store.settings.roi.width))
                            .monospacedDigit()
                    }
                    LabeledContent("高さ (H)") {
                        Text(percentString(store.settings.roi.height))
                            .monospacedDigit()
                    }
                }

                Section {
                    Button {
                        runOCRTestOnReferenceImage()
                    } label: {
                        HStack {
                            if isTestingOCR {
                                ProgressView()
                            } else {
                                Image(systemName: "text.viewfinder")
                            }
                            Text("この範囲でバイオーム判定テスト")
                        }
                    }
                    .disabled(referenceImage == nil || isTestingOCR)

                    if !ocrTestOutput.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("認識テキスト")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                if let match = detectedMatch {
                                    HStack(spacing: 5) {
                                        Circle()
                                            .fill(Color(hex: match.biome.colorHex))
                                            .overlay(Circle().stroke(Color(.separator), lineWidth: 0.5))
                                            .frame(width: 10, height: 10)
                                        Text("\(match.biome.name) (\(match.reason))")
                                            .font(.caption.weight(.semibold))
                                    }
                                } else {
                                    Text("バイオーム未一致")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Text(ocrTestOutput)
                                .font(.system(.footnote, design: .monospaced))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.vertical, 4)
                    }
                } header: {
                    Text("精度テスト")
                } footer: {
                    if referenceImage == nil {
                        Text("右上の写真ボタンからゲーム画面のスクリーンショットを読み込むと、枠合わせと同時にバイオーム判定テストができます。")
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("範囲設定")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("左下リセット") {
                        if reduceMotion {
                            store.resetROIToBottomLeft()
                        } else {
                            withAnimation(.snappy) {
                                store.resetROIToBottomLeft()
                            }
                        }
                        resetTrigger += 1
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        Label("スクショ選択", systemImage: "photo.on.rectangle")
                    }
                }
            }
            .sensoryFeedback(.selection, trigger: resetTrigger)
            .sensoryFeedback(.success, trigger: testCompletedTrigger)
            .onChange(of: selectedPhotoItem) { _, newItem in
                Task {
                    guard let newItem,
                          let data = try? await newItem.loadTransferable(type: Data.self),
                          let uiImage = UIImage(data: data) else {
                        return
                    }
                    await MainActor.run {
                        self.referenceImage = uiImage.normalizedUpImage()
                        self.ocrTestOutput = ""
                        self.detectedMatch = nil
                    }
                }
            }
        }
    }

    private func percentString(_ value: Double) -> String {
        String(format: "%.0f%%", value * 100)
    }

    private func runOCRTestOnReferenceImage() {
        guard let cgImage = referenceImage?.cgImage else { return }
        isTestingOCR = true
        let roiSnapshot = store.settings.roi
        let modeSnapshot = store.settings.recognitionMode
        let biomesSnapshot = store.settings.biomes
        let minSimSnapshot = store.settings.minMatchSimilarity

        DispatchQueue.global(qos: .userInitiated).async {
            let outputText: String
            var matched: BiomeDetectionMatch?

            if let cropped = ocrEngine.cropROI(cgImage: cgImage, roi: roiSnapshot) {
                do {
                    let result = try ocrEngine.recognizeText(in: cropped, mode: modeSnapshot)
                    outputText = result.fullText.isEmpty ? "（文字が検出されませんでした）" : result.fullText
                    matched = BiomeCatalog.detectBiomeMatch(
                        in: result.fullText,
                        catalog: biomesSnapshot,
                        minSimilarity: minSimSnapshot
                    )
                } catch {
                    outputText = "エラー: \(error.localizedDescription)"
                }
            } else {
                outputText = "切り抜きに失敗しました。"
            }

            DispatchQueue.main.async {
                self.ocrTestOutput = outputText
                self.detectedMatch = matched
                self.isTestingOCR = false
                self.testCompletedTrigger += 1
            }
        }
    }
}

private struct ROICalibrationCanvas: View {
    let image: UIImage?
    let isLandscapePlaceholder: Bool
    @Binding var roi: NormalizedRect

    @State private var dragStartROI: NormalizedRect?

    private var aspectRatio: CGFloat {
        if let image, image.size.height > 0 {
            return image.size.width / image.size.height
        }
        return isLandscapePlaceholder ? (19.5 / 9.0) : (9.0 / 19.5)
    }

    var body: some View {
        GeometryReader { geo in
            let fitted = fittedRect(containerSize: geo.size, aspect: aspectRatio)
            let boxX = fitted.minX + CGFloat(roi.x) * fitted.width
            let boxY = fitted.minY + CGFloat(roi.y) * fitted.height
            let boxW = CGFloat(roi.width) * fitted.width
            let boxH = CGFloat(roi.height) * fitted.height

            ZStack(alignment: .topLeading) {
                Group {
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                    } else {
                        ZStack {
                            Color(.tertiarySystemFill)
                            Text("画面プレビュー")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(width: fitted.width, height: fitted.height)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color(.separator), lineWidth: 1)
                )
                .position(x: fitted.midX, y: fitted.midY)

                Rectangle()
                    .fill(Color.accentColor.opacity(0.2))
                    .overlay(
                        Rectangle()
                            .stroke(Color.accentColor, lineWidth: 2)
                    )
                    .frame(width: max(boxW, 16), height: max(boxH, 16))
                    .position(x: boxX + boxW / 2, y: boxY + boxH / 2)
                    .accessibilityLabel("OCR 監視範囲")
                    .accessibilityHint("ドラッグして監視位置を移動します")
                    .gesture(
                        DragGesture()
                            .onChanged { value in
                                if dragStartROI == nil { dragStartROI = roi }
                                guard let start = dragStartROI, fitted.width > 0, fitted.height > 0 else { return }
                                let dx = Double(value.translation.width / fitted.width)
                                let dy = Double(value.translation.height / fitted.height)
                                var next = start
                                next.x = min(max(start.x + dx, 0.0), 1.0 - start.width)
                                next.y = min(max(start.y + dy, 0.0), 1.0 - start.height)
                                roi = next
                            }
                            .onEnded { _ in
                                dragStartROI = nil
                            }
                    )

                cornerHandle(x: boxX, y: boxY, fitted: fitted, corner: .topLeft, label: "左上のリサイズハンドル")
                cornerHandle(x: boxX + boxW, y: boxY, fitted: fitted, corner: .topRight, label: "右上のリサイズハンドル")
                cornerHandle(x: boxX, y: boxY + boxH, fitted: fitted, corner: .bottomLeft, label: "左下のリサイズハンドル")
                cornerHandle(x: boxX + boxW, y: boxY + boxH, fitted: fitted, corner: .bottomRight, label: "右下のリサイズハンドル")
            }
        }
    }

    private enum Corner {
        case topLeft, topRight, bottomLeft, bottomRight
    }

    private func cornerHandle(
        x: CGFloat,
        y: CGFloat,
        fitted: CGRect,
        corner: Corner,
        label: String
    ) -> some View {
        ZStack {
            Circle()
                .fill(Color(.systemBackground))
                .overlay(Circle().stroke(Color.accentColor, lineWidth: 2.5))
                .frame(width: 18, height: 18)
                .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
        }
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
        .position(x: x, y: y)
        .accessibilityLabel(label)
        .accessibilityHint("ドラッグして範囲のサイズを変更します")
        .gesture(
            DragGesture()
                .onChanged { value in
                    if dragStartROI == nil { dragStartROI = roi }
                    guard let start = dragStartROI, fitted.width > 0, fitted.height > 0 else { return }

                    let minSize = 0.05
                    let dx = Double(value.translation.width / fitted.width)
                    let dy = Double(value.translation.height / fitted.height)

                    var left = start.x
                    var top = start.y
                    var right = start.x + start.width
                    var bottom = start.y + start.height

                    switch corner {
                    case .topLeft:
                        left = min(max(0.0, start.x + dx), right - minSize)
                        top = min(max(0.0, start.y + dy), bottom - minSize)
                    case .topRight:
                        right = max(min(1.0, right + dx), left + minSize)
                        top = min(max(0.0, start.y + dy), bottom - minSize)
                    case .bottomLeft:
                        left = min(max(0.0, start.x + dx), right - minSize)
                        bottom = max(min(1.0, bottom + dy), top + minSize)
                    case .bottomRight:
                        right = max(min(1.0, right + dx), left + minSize)
                        bottom = max(min(1.0, bottom + dy), top + minSize)
                    }

                    roi = NormalizedRect(
                        x: left,
                        y: top,
                        width: right - left,
                        height: bottom - top
                    ).clamped
                }
                .onEnded { _ in
                    dragStartROI = nil
                }
        )
    }

    private func fittedRect(containerSize: CGSize, aspect: CGFloat) -> CGRect {
        let padding: CGFloat = 16
        let availW = max(containerSize.width - padding * 2, 1)
        let availH = max(containerSize.height - padding * 2, 1)

        let targetW: CGFloat
        let targetH: CGFloat
        if availW / availH > aspect {
            targetH = availH
            targetW = availH * aspect
        } else {
            targetW = availW
            targetH = availW / aspect
        }

        return CGRect(
            x: (containerSize.width - targetW) / 2,
            y: (containerSize.height - targetH) / 2,
            width: targetW,
            height: targetH
        )
    }
}

private extension UIImage {
    func normalizedUpImage() -> UIImage {
        guard imageOrientation != .up else { return self }
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { _ in
            draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
