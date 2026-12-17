import Foundation

/// AltStore / SideStore / Sideloadly 等で再署名されて App Group ID が書き換わっても、
/// 実行時に embedded.mobileprovision から実際のグループ ID を自動取得する。
enum AppGroupConfig {
    static let fallbackGroupID = "group.com.local.scopedetector"

    static let resolvedGroupID: String = {
        if let provisioned = extractAppGroupFromMobileProvision() {
            return provisioned
        }
        return fallbackGroupID
    }()

    static var sharedDefaults: UserDefaults {
        UserDefaults(suiteName: resolvedGroupID) ?? .standard
    }

    static var broadcastExtensionBundleID: String {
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
