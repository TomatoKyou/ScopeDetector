import SwiftUI

struct MonitorView: View {
    @Environment(MonitorStore.self) private var store

    var body: some View {
        NavigationStack {
            List {
                broadcastSection

                if !store.settings.hasValidWebhookURL {
                    setupChecklistSection
                }

                statusSection
                recognizedTextSection
                diagnosticsSection
            }
            .listStyle(.insetGrouped)
            .navigationTitle("監視")
            .navigationBarTitleDisplayMode(.large)
            .refreshable {
                store.refreshStatus()
            }
        }
    }

    private var broadcastSection: some View {
        Section {
            HStack(spacing: 16) {
                ZStack {
                    Circle()
                        .fill(store.status.isBroadcasting ? Color.red : Color.accentColor)
                        .frame(width: 56, height: 56)

                    BroadcastPickerView(
                        preferredExtension: AppGroupConfig.broadcastExtensionBundleID
                    )
                    .frame(width: 56, height: 56)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(store.status.isBroadcasting ? "監視を停止" : "監視を開始")

                VStack(alignment: .leading, spacing: 4) {
                    Text(store.status.isBroadcasting ? "監視中" : "待機中")
                        .font(.headline)
                        .foregroundStyle(store.status.isBroadcasting ? .red : .primary)

                    Text("ブロードキャストを開始すると、指定範囲を毎秒 OCR してバイオーム変化時に Discord へ通知します。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.vertical, 4)
        } header: {
            Text("ブロードキャスト")
        }
    }

    private var setupChecklistSection: some View {
        Section("開始前の確認") {
            Button {
                store.selectedTab = .settings
            } label: {
                Label {
                    Text("Discord Webhook URL を設定")
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
            }
        }
    }

    private var statusSection: some View {
        Section("ステータス") {
            LabeledContent("現在のバイオーム") {
                if let biome = store.biome(named: store.status.currentBiomeName) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(Color(hex: biome.colorHex))
                            .overlay(Circle().stroke(Color(.separator), lineWidth: 0.5))
                            .frame(width: 10, height: 10)
                        Text(biome.name)
                            .fontWeight(.semibold)
                    }
                } else {
                    Text("未検出")
                        .foregroundStyle(.secondary)
                }
            }

            if let reason = store.status.lastMatchReason, !reason.isEmpty {
                LabeledContent("一致判定", value: reason)
            }

            if let notified = store.status.lastNotifiedBiomeName {
                LabeledContent("最終通知バイオーム", value: notified)
            }

            if let sent = store.status.lastWebhookSentAt {
                LabeledContent("最終 Webhook 送信") {
                    Text(sent.formatted(date: .omitted, time: .standard))
                        .monospacedDigit()
                }
            }

            LabeledContent("処理フレーム数") {
                Text("\(store.status.framesProcessed)")
                    .monospacedDigit()
            }

            if let updated = store.status.lastUpdatedAt {
                LabeledContent("最終更新") {
                    Text(updated.formatted(date: .omitted, time: .standard))
                        .monospacedDigit()
                }
            }

            if let err = store.status.lastError, !err.isEmpty {
                Label(err, systemImage: "xmark.octagon.fill")
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
    }

    private var recognizedTextSection: some View {
        Section("直近の OCR 認識結果") {
            if store.status.lastRecognizedText.isEmpty {
                ContentUnavailableView(
                    "認識結果なし",
                    systemImage: "text.viewfinder",
                    description: Text("ブロードキャストを開始すると、切り抜き範囲のテキストがここに表示されます。")
                )
                .listRowBackground(Color.clear)
            } else {
                Text(store.status.lastRecognizedText)
                    .font(.system(.footnote, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var diagnosticsSection: some View {
        Section {
            LabeledContent("App Group") {
                Text(AppGroupConfig.resolvedGroupID)
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
            }
            LabeledContent("共有コンテナ") {
                Text(AppGroupConfig.isSharedContainerAvailable ? "利用可能" : "未接続（再署名を確認）")
                    .font(.footnote)
                    .foregroundStyle(AppGroupConfig.isSharedContainerAvailable ? .green : .red)
            }
            LabeledContent("拡張 Bundle ID") {
                Text(AppGroupConfig.broadcastExtensionBundleID)
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
            }
        } header: {
            Text("診断情報")
        } footer: {
            Text(BiomeCatalog.footerText)
        }
    }
}
