import Foundation

/// AltStore / SideStore / Sideloadly / SideInstaller 等で再署名されて
/// App Group ID や Bundle ID が書き換わっても自動追従する設定解決ヘルパー
enum AppGroupConfig {
    static let fallbackGroupID = "group.com.local.scopedetector"

    static let resolvedGroupID: String = {
        if let provisioned = extractAppGroupFromMobileProvision() {
            return provisioned
        }
        return fallbackGroupID
    }()

    /// 実際に OS から共有コンテナを取得できるか（false の場合はメインアプリと拡張でデータ共有不可）
    static var isSharedContainerAvailable: Bool {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: resolvedGroupID) != nil
    }

    static var sharedDefaults: UserDefaults {
        UserDefaults(suiteName: resolvedGroupID) ?? .standard
    }

    /// 実際にアプリ内 PlugIns にバンドルされた拡張の CFBundleIdentifier を読む
    /// （サイドロード時の Bundle ID 書き換えにも確実に追従する）
    static var broadcastExtensionBundleID: String {
        if let plugInsURL = Bundle.main.builtInPlugInsURL {
            let extURL = plugInsURL.appendingPathComponent("BroadcastUploadExtension.appex")
            if let extBundle = Bundle(url: extURL),
               let id = extBundle.bundleIdentifier,
               !id.isEmpty {
                return id
            }
        }
        let base = Bundle.main.bundleIdentifier ?? "com.local.scopedetector"
        if base.hasSuffix(".BroadcastUploadExtension") {
            return base
        }
        return "\(base).BroadcastUploadExtension"
    }

    private static func extractAppGroupFromMobileProvision() -> String? {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url) else {
            return nil
        }

        let raw = String(decoding: data, as: UTF8.self)
        guard let startRange = raw.range(of: "<plist"),
              let endRange = raw.range(of: "</plist>") else {
            return nil
        }

        let plistString = String(raw[startRange.lowerBound..<endRange.upperBound])
        guard let plistData = plistString.data(using: .utf8),
              let plist = try? PropertyListSerialization.propertyList(
                  from: plistData,
                  options: [],
                  format: nil
              ) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any],
              let groups = entitlements["com.apple.security.application-groups"] as? [String],
              let firstGroup = groups.first,
              !firstGroup.isEmpty else {
            return nil
        }
        return firstGroup
    }
}
