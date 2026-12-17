import SwiftUI

struct SettingsView: View {
    @Environment(MonitorStore.self) private var store

    @State private var webhookFeedback: WebhookFeedback?
    @State private var isSendingTest: Bool = false
    @State private var webhookSuccessTrigger: Int = 0

    private struct WebhookFeedback {
        let message: String
        let isSuccess: Bool
    }

    private var enabledBiomeCount: Int {
        store.settings.biomes.filter(\.notifyEnabled).count
    }

    var body: some View {
        @Bindable var store = store

        NavigationStack {
            Form {
                Section {
                    TextField("https://discord.com/api/webhooks/...", text: $store.settings.webhookURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .textContentType(.URL)

                    Button {
                        Task { await runWebhookTest() }
                    } label: {
                        HStack {
                            if isSendingTest {
                                ProgressView()
                            } else {
                                Image(systemName: "paperplane")
                            }
                            Text("テスト Embed を送信 (STARFALL)")
                        }
                    }
                    .disabled(!store.settings.hasValidWebhookURL || isSendingTest)

                    if let feedback = webhookFeedback {
                        Label(
                            feedback.message,
                            systemImage: feedback.isSuccess ? "checkmark.circle.fill" : "exclamationmark.circle.fill"
                        )
                        .font(.footnote)
                        .foregroundStyle(feedback.isSuccess ? .green : .red)
                    }
                } header: {
                    Text("Discord Webhook")
                }

                Section {
                    TextField("https://www.roblox.com/share?code=...", text: $store.settings.privateServerURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .textContentType(.URL)
                } header: {
                    Text("Private Server")
                } footer: {
                    Text("設定すると Embed の Private Server フィールドに [Click here to join server] リンクを追加します。")
                }

                Section("検知バイオーム") {
                    NavigationLink {
                        BiomeListView()
                    } label: {
                        LabeledContent("バイオーム別通知・@everyone") {
                            Text("\(enabledBiomeCount)/\(store.settings.biomes.count) 有効")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section {
                    Picker("認識モード", selection: $store.settings.recognitionMode) {
                        ForEach(OCRRecognitionMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }

                    Stepper(
                        value: $store.settings.minMatchSimilarity,
                        in: 0.60...1.00,
                        step: 0.05
                    ) {
                        LabeledContent("一致率しきい値") {
                            Text(String(format: "%.0f%%", store.settings.minMatchSimilarity * 100))
                                .monospacedDigit()
                        }
                    }

                    Stepper(
                        value: $store.settings.intervalSeconds,
                        in: 0.5...5.0,
                        step: 0.5
                    ) {
                        LabeledContent("取得間隔") {
                            Text(String(format: "%.1f 秒", store.settings.intervalSeconds))
                                .monospacedDigit()
                        }
                    }

                    Stepper(
                        value: $store.settings.confirmFrames,
                        in: 1...3,
                        step: 1
                    ) {
                        LabeledContent("確定までの連続一致") {
                            Text("\(store.settings.confirmFrames) 回")
                                .monospacedDigit()
                        }
                    }

                    Stepper(
                        value: $store.settings.cooldownSeconds,
                        in: 5...120,
                        step: 5
                    ) {
                        LabeledContent("同一バイオーム再通知間隔") {
                            Text(String(format: "%.0f 秒", store.settings.cooldownSeconds))
                                .monospacedDigit()
                        }
                    }
                } header: {
                    Text("OCR と検知設定")
                } footer: {
                    Text("通常バイオームは一致率しきい値（初期値 80%）以上で判定します。GLITCHED は ERRORWHILERETRIEVINGTIMEDATA の一部が読めただけでも検知します。")
                }
            }
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.large)
            .sensoryFeedback(.success, trigger: webhookSuccessTrigger)
        }
    }

    private func runWebhookTest() async {
        isSendingTest = true
        webhookFeedback = nil
        let result = await store.sendTestBiomeEmbed()
        isSendingTest = false

        switch result {
        case .success:
            webhookFeedback = WebhookFeedback(message: "テスト Embed を送信しました。", isSuccess: true)
            webhookSuccessTrigger += 1
        case .failure(let error):
            webhookFeedback = WebhookFeedback(message: error.localizedDescription, isSuccess: false)
        }
    }
}
