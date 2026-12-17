# Scope 🍎 Detector (v1.0.0 beta)

ReplayKit の **Broadcast Upload Extension** で画面左下（キャリブレーションで指定した矩形）を毎秒 OCR し、Sol's RNG のバイオーム開始を検知して Discord Webhook Embed を送信する iOS アプリです（iOS 17+ / SwiftUI）。

## 検知ロジック

- **通常バイオーム**: OCR 結果を行単位・スライディングウィンドウ単位で照合し、Levenshtein 類似度 **80% 以上**（設定画面から 60%〜100% で変更可）で検知します。
- **GLITCHED 専用検知**: `ERRORWHILERETRIEVINGTIMEDATA` が一部しか読めない場合でも、特徴的な断片（`ERRORWHILE` / `WHILERETRIEV` / `RETRIEVING` / `RETRIEV` / `TIMEDATA` のいずれか、または `ERROR`・`WHILE`・`RETR`・`IEVING`・`TIME`・`DATA` のうち 2 つ以上、さらに近似 70% 以上）で `GLITCHED` として即検知します。

## Webhook 出力仕様

- **タイトル**: `Biome Started - {バイオーム名}`
- **テキスト**: `<t:{UNIX}:T> (<t:{UNIX}:R>)`（`00:00:00 PM` 形式＋相対時間）
- **カラー / サムネイル**: 16 バイオームそれぞれの設定色と画像 URL
- **メンション**: `DREAMSPACE` / `CYBERSPACE` / `GLITCHED` はデフォルトで `@everyone`（UI からバイオームごとに変更可能）
- **フィールド**: `Private Server` → `[Click here to join server](設定したURL)`
- **フッター**: `Scope 🍎 Detector | v1.0.0 beta`
