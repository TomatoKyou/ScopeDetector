import Foundation

struct BiomeDefinition: Codable, Equatable, Identifiable, Sendable {
    var name: String
    var colorHex: String
    var imageURL: String
    var pingEveryone: Bool
    var notifyEnabled: Bool

    var id: String { name }

    /// Discord Embed 用の 24-bit RGB 整数値
    var colorInt: Int {
        let cleaned = colorHex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        return Int(cleaned, radix: 16) ?? 0xFFFFFF
    }

    /// 空白・記号を除去した大文字キー（OCR のスペース欠落対策）
    var normalizedMatchKey: String {
        BiomeCatalog.normalizeForMatching(name)
    }

    /// 照合に使う別名リスト
    var matchAliases: [String] {
        switch name {
        case "THE RADIANT FOREST":
            return ["THERADIANTFOREST", "RADIANTFOREST"]
        default:
            return [normalizedMatchKey]
        }
    }
}

struct BiomeDetectionMatch: Equatable, Sendable {
    let biome: BiomeDefinition
    /// 0.0 ... 1.0（一致率）
    let confidence: Double
    /// 一致方式のラベル（テスト表示・デバッグ用）
    let reason: String
}

enum BiomeCatalog {
    static let footerText = "Scope 🍎 Detector | v1.0.0 beta"

    /// GLITCHED 発生時に左下表示へ出る固有文字列
    static let glitchedFullSignature = "ERRORWHILERETRIEVINGTIMEDATA"
    /// 他15バイオームと似ても似つかないため、1つ読み取れるだけで確定扱いする特徴断片
    static let glitchedStrongTokens: [String] = [
        "ERRORWHILE",
        "WHILERETRIEV",
        "RETRIEVING",
        "RETRIEV",
        "TIMEDATA",
        "GLITCHED"
    ]
    /// 誤読を許容して2つ以上含まれていれば GLITCHED 扱いする補助断片
    static let glitchedWeakTokens: [String] = [
        "ERROR",
        "WHILE",
        "RETR",
        "IEVING",
        "TIME",
        "DATA"
    ]

    static let defaults: [BiomeDefinition] = [
        BiomeDefinition(name: "WINDY", colorHex: "#91f7ff", imageURL: "https://cresqnt.com/api/images/WINDY.png", pingEveryone: false, notifyEnabled: true),
        BiomeDefinition(name: "SNOWY", colorHex: "#c4f5f6", imageURL: "https://cresqnt.com/api/images/SNOWY.png", pingEveryone: false, notifyEnabled: true),
        BiomeDefinition(name: "RAINY", colorHex: "#4385ff", imageURL: "https://cresqnt.com/api/images/RAINY.png", pingEveryone: false, notifyEnabled: true),
        BiomeDefinition(name: "HELL", colorHex: "#4a1722", imageURL: "https://cresqnt.com/api/images/HELL.png", pingEveryone: false, notifyEnabled: true),
        BiomeDefinition(name: "SAND STORM", colorHex: "#f4c27c", imageURL: "https://cresqnt.com/api/images/SAND_STORM.png", pingEveryone: false, notifyEnabled: true),
        BiomeDefinition(name: "STARFALL", colorHex: "#6784e0", imageURL: "https://cresqnt.com/api/images/STARFALL.png", pingEveryone: false, notifyEnabled: true),
        BiomeDefinition(name: "CORRUPTION", colorHex: "#9042ff", imageURL: "https://cresqnt.com/api/images/CORRUPTION.png", pingEveryone: false, notifyEnabled: true),
        BiomeDefinition(name: "NULL", colorHex: "#070910", imageURL: "https://cresqnt.com/api/images/NULL.png", pingEveryone: false, notifyEnabled: true),
        BiomeDefinition(name: "DREAMSPACE", colorHex: "#ea6cbc", imageURL: "https://cresqnt.com/api/images/DREAMSPACE.png", pingEveryone: true, notifyEnabled: true),
        BiomeDefinition(name: "CYBERSPACE", colorHex: "#00ffff", imageURL: "https://cresqnt.com/api/images/CYBERSPACE.png", pingEveryone: true, notifyEnabled: true),
        BiomeDefinition(name: "GLITCHED", colorHex: "#64fc64", imageURL: "https://cresqnt.com/api/images/GLITCHED.png", pingEveryone: true, notifyEnabled: true),
        BiomeDefinition(name: "NORMAL", colorHex: "#ffffff", imageURL: "https://cresqnt.com/api/images/NORMAL.png", pingEveryone: false, notifyEnabled: false),
        BiomeDefinition(name: "SINGULARITY", colorHex: "#2a52d0", imageURL: "https://cresqnt.com/api/images/SINGULARITY.png", pingEveryone: false, notifyEnabled: true),
        BiomeDefinition(name: "LOST FOREST", colorHex: "#267346", imageURL: "https://cresqnt.com/api/images/LOST_FOREST.png", pingEveryone: false, notifyEnabled: true),
        BiomeDefinition(name: "THE RADIANT FOREST", colorHex: "#7b3fe4", imageURL: "https://cresqnt.com/api/images/RADIANT_FOREST.png", pingEveryone: false, notifyEnabled: true),
        BiomeDefinition(name: "HEAVEN", colorHex: "#fff4c2", imageURL: "https://cresqnt.com/api/images/HEAVEN.png", pingEveryone: false, notifyEnabled: true)
    ]

    /// OCR 出力テキストから一致するバイオームを判定する
    /// - GLITCHED は `ERRORWHILERETRIEVINGTIMEDATA` の一部読み取りでも即検知
    /// - 通常バイオームは行単位・ウィンドウ単位の Levenshtein 類似度 >= `minSimilarity` (既定 0.80) で検知
    static func detectBiomeMatch(
        in ocrText: String,
        catalog: [BiomeDefinition],
        minSimilarity: Double = 0.80
    ) -> BiomeDetectionMatch? {
        let normalizedFull = normalizeForMatching(ocrText)
        guard normalizedFull.count >= 3 else { return nil }

        let lineCandidates = ocrText
            .components(separatedBy: .newlines)
            .map(normalizeForMatching)
            .filter { $0.count >= 3 }
        let candidates = lineCandidates.isEmpty ? [normalizedFull] : (lineCandidates + [normalizedFull])

        // 1. GLITCHED の専用部分一致判定（ERRORWHILERETRIEVINGTIMEDATA 等）
        if let glitched = catalog.first(where: { $0.name == "GLITCHED" }),
           let glitchedMatch = detectGlitched(in: normalizedFull, biome: glitched) {
            return glitchedMatch
        }

        // 2. 完全包含（100%）を長い名称から優先照合
        let sorted = catalog.sorted { $0.normalizedMatchKey.count > $1.normalizedMatchKey.count }
        for biome in sorted {
            for alias in biome.matchAliases where !alias.isEmpty {
                if normalizedFull.contains(alias) {
                    return BiomeDetectionMatch(
                        biome: biome,
                        confidence: 1.0,
                        reason: "完全一致"
                    )
                }
            }
        }

        // 3. 類似度マッチング（デフォルト 80% 以上）
        let threshold = min(max(minSimilarity, 0.5), 1.0)
        var bestMatch: BiomeDetectionMatch?

        for biome in sorted {
            var bestScoreForBiome = 0.0
            for alias in biome.matchAliases where !alias.isEmpty {
                for candidate in candidates {
                    let score = bestSubstringSimilarity(target: alias, in: candidate)
                    if score > bestScoreForBiome {
                        bestScoreForBiome = score
                    }
                }
            }

            if bestScoreForBiome >= threshold {
                if let currentBest = bestMatch {
                    if bestScoreForBiome > currentBest.confidence ||
                        (bestScoreForBiome == currentBest.confidence &&
                         biome.normalizedMatchKey.count > currentBest.biome.normalizedMatchKey.count) {
                        bestMatch = BiomeDetectionMatch(
                            biome: biome,
                            confidence: bestScoreForBiome,
                            reason: "類似度 \(Int((bestScoreForBiome * 100).rounded()))%"
                        )
                    }
                } else {
                    bestMatch = BiomeDetectionMatch(
                        biome: biome,
                        confidence: bestScoreForBiome,
                        reason: "類似度 \(Int((bestScoreForBiome * 100).rounded()))%"
                    )
                }
            }
        }

        return bestMatch
    }

    static func detectBiome(
        in ocrText: String,
        catalog: [BiomeDefinition],
        minSimilarity: Double = 0.80
    ) -> BiomeDefinition? {
        detectBiomeMatch(in: ocrText, catalog: catalog, minSimilarity: minSimilarity)?.biome
    }

    private static func detectGlitched(
        in normalizedFull: String,
        biome: BiomeDefinition
    ) -> BiomeDetectionMatch? {
        // フル一致
        if normalizedFull.contains(glitchedFullSignature) {
            return BiomeDetectionMatch(biome: biome, confidence: 1.0, reason: "GLITCHED固有文字列")
        }

        // 強い固有トークンが1つでも含まれていれば即検知
        for token in glitchedStrongTokens where normalizedFull.contains(token) {
            return BiomeDetectionMatch(biome: biome, confidence: 0.95, reason: "GLITCHED部分一致(\(token))")
        }

        // 補助トークンが2つ以上含まれていれば検知
        let weakHits = glitchedWeakTokens.filter { normalizedFull.contains($0) }
        if weakHits.count >= 2 {
            return BiomeDetectionMatch(
                biome: biome,
                confidence: 0.90,
                reason: "GLITCHED断片(\(weakHits.prefix(2).joined(separator: "+")))"
            )
        }

        // 固有トークンに文字誤読（70%以上一致）がある場合も拾う
        let fuzzyTargets = ["ERRORWHILE", "RETRIEVING", "TIMEDATA"]
        for target in fuzzyTargets {
            let score = bestSubstringSimilarity(target: target, in: normalizedFull)
            if score >= 0.70 {
                return BiomeDetectionMatch(
                    biome: biome,
                    confidence: score,
                    reason: "GLITCHED近似(\(target) \(Int((score * 100).rounded()))%)"
                )
            }
        }

        return nil
    }

    /// `candidate` 内の全スライディングウィンドウから `target` に対する最大 Levenshtein 類似度を返す
    static func bestSubstringSimilarity(target: String, in candidate: String) -> Double {
        let tChars = Array(target)
        let cChars = Array(candidate)
        guard !tChars.isEmpty, !cChars.isEmpty else { return 0.0 }

        if candidate.contains(target) {
            return 1.0
        }

        let tLen = tChars.count
        let cLen = cChars.count

        // 候補がターゲットより短い場合は全体比較のみ
        if cLen <= tLen {
            let dist = levenshteinDistance(tChars, cChars)
            return 1.0 - Double(dist) / Double(max(tLen, cLen))
        }

        var best = 0.0
        // 余分な前後の文字・1文字抜けを吸収できるよう、ターゲット長±1の範囲でスライド
        let minWindow = max(1, tLen - 1)
        let maxWindow = min(cLen, tLen + 1)
        for windowLen in minWindow...maxWindow {
            for start in 0...(cLen - windowLen) {
                let slice = Array(cChars[start..<(start + windowLen)])
                let dist = levenshteinDistance(tChars, slice)
                let score = 1.0 - Double(dist) / Double(max(tLen, windowLen))
                if score > best {
                    best = score
                    if best >= 1.0 { return 1.0 }
                }
            }
        }
        return best
    }

    static func levenshteinDistance(_ a: [Character], _ b: [Character]) -> Int {
        let m = a.count
        let n = b.count
        if m == 0 { return n }
        if n == 0 { return m }

        var prev = Array(0...n)
        var curr = Array(repeating: 0, count: n + 1)

        for i in 1...m {
            curr[0] = i
            for j in 1...n {
                let cost = (a[i - 1] == b[j - 1]) ? 0 : 1
                curr[j] = min(
                    prev[j] + 1,        // 削除
                    curr[j - 1] + 1,    // 挿入
                    prev[j - 1] + cost  // 置換
                )
            }
            swap(&prev, &curr)
        }
        return prev[n]
    }

    static func normalizeForMatching(_ text: String) -> String {
        text.uppercased()
            .unicodeScalars
            .filter { CharacterSet.alphanumerics.contains($0) }
            .map(String.init)
            .joined()
    }
}
