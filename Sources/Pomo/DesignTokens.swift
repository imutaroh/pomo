import SwiftUI

// catnose 作品（Paco・Nani!?）の作法に寄せたトーン（Issue #86、2026-12-16）。
// 旧: monora 琥珀の和テイスト → 2026-07-30 フィールドノート（ティール・ヘアライン・mono）→ 本刷新。
// 色は paco.tools / nani.now のスクリーンショットから画素を拾った値（CSS の実値ではない）。
// 原則:
// - 文字は墨に近い黒、アクセントは空色。空色は「塗り」と大きな要素に使い、小さな文字には濃い版（kohakuText）を使う
//   （#00A2FF は白地で約 2.8:1 しかなく、11〜12pt の文字では読みにくいため）
// - カードは罫線で区切らず、淡い空色の面で浮かせる。角は大きめに丸める
// - 主ボタンは黒、副ボタンは淡いグレーのカプセル。等幅フォントと明朝は使わない
// 既存コードの参照名（sumi/kohaku/washi 等）は互換のため残し、値だけ差し替える
enum Tokens {
    /// ink #080D12 — 見出し・本文の主文字色、主ボタンの塗り（旧 sumi）
    static let sumi = Color(red: 0x08 / 255, green: 0x0D / 255, blue: 0x12 / 255)
    /// accent #00A2FF — 空色。リング・進捗・選択中の塗りなど面と太い線に使う（旧 kohaku）
    static let kohaku = Color(red: 0x00 / 255, green: 0xA2 / 255, blue: 0xFF / 255)
    /// 白文字を載せる塗り・アイコン用の一段濃い空色（白文字で約 3.9:1）
    static let kohakuDeep = Color(red: 0x00 / 255, green: 0x83 / 255, blue: 0xD6 / 255)
    /// 小さな操作テキスト用。白地で WCAG AA（約 5.6:1）を満たす濃さ
    static let kohakuText = Color(red: 0x00 / 255, green: 0x6B / 255, blue: 0xB3 / 255)
    /// 淡い空色の面 #E7F7FF — カード・ピルの地（Paco の機能カードと同じ）
    static let sky = Color(red: 0xE7 / 255, green: 0xF7 / 255, blue: 0xFF / 255)
    /// page #FCFEFF — パネルの下敷き（旧 washi）
    static let washi = Color(red: 0xFC / 255, green: 0xFE / 255, blue: 0xFF / 255)
    /// 淡いグレーの面 #EDF1F3 — 副ボタン・未選択チップ・キーキャップの地（旧 usugumo）
    static let usugumo = Color(red: 0xED / 255, green: 0xF1 / 255, blue: 0xF3 / 255)
    /// 母艦の地。MainWindow の NSColor と値を揃えること
    static let canvas = Color(red: 0xFC / 255, green: 0xFE / 255, blue: 0xFF / 255)
    /// 罫線 #E2EAEE — リングの溝・入力枠など最小限に
    static let line = Color(red: 0xE2 / 255, green: 0xEA / 255, blue: 0xEE / 255)

    /// サブテキスト #5F6973（白地で約 5.6:1）
    static let sumiSecondary = Color(red: 0x5F / 255, green: 0x69 / 255, blue: 0x73 / 255)
    /// 補足テキスト #737C84（白地で約 4.3:1。11pt 以上の補足だけに使う）
    static let sumiTertiary = Color(red: 0x73 / 255, green: 0x7C / 255, blue: 0x84 / 255)
    /// 副ボタンの文字 #3B4043
    static let sumiButton = Color(red: 0x3B / 255, green: 0x40 / 255, blue: 0x43 / 255)

    /// 角丸スケール。panel=20 / カード=18 / ピル=カプセル / キーキャップ=6
    static let cornerRadius: CGFloat = 20
    static let radiusCard: CGFloat = 18
    static let radiusPill: CGFloat = 12
    static let radiusChip: CGFloat = 6

    static let fadeDuration: Double = 0.45 // 300-600ms ease-out の中庸
}

/// Dynamic Type 対応フォント。既定のテキストサイズでは固定 .system(size:) と同一表示になり
/// （@ScaledMetric は既定時に wrappedValue をそのまま返す）、文字を拡大したときだけ追従する。
/// 巨大表示数字（パネル/オーバーレイのタイマー）は minimumScaleFactor 前提なので対象外のまま固定でよい。
private struct ScaledRoundedFont: ViewModifier {
    @ScaledMetric private var size: CGFloat
    private let weight: Font.Weight

    init(_ size: CGFloat, weight: Font.Weight, relativeTo: Font.TextStyle) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: relativeTo)
        self.weight = weight
    }

    func body(content: Content) -> some View {
        content.font(.system(size: size, weight: weight, design: .default))
    }
}

extension Font {
    /// タイマーの数字用。SF Rounded の太字で親しみを出し、桁幅は数字だけ等幅にして揺れを防ぐ
    /// （monospacedDigit はフォント自体に付ける。View 側の .monospacedDigit() は明示フォントに打ち消される）
    static func pomoDigits(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .rounded).monospacedDigit()
    }
}

extension View {
    /// `.font(.system(size:weight:))` の Dynamic Type 対応版。数字の表示には Font.pomoDigits を使う
    func pomoFont(_ size: CGFloat, weight: Font.Weight = .regular, relativeTo: Font.TextStyle = .body) -> some View {
        modifier(ScaledRoundedFont(size, weight: weight, relativeTo: relativeTo))
    }
}
