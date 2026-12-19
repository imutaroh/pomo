import SwiftUI

// 母艦ウィンドウで共用するカード・見出し・チップ・リンク・キーキャップ（catnose 作品の作法 #86）。

extension View {
    /// 淡い空色の面で浮かせるカード。罫線は引かない（Paco の機能カードの作法）
    func pomoCard() -> some View {
        padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Tokens.radiusCard, style: .continuous)
                    .fill(Tokens.sky)
            )
    }

    func staggeredAppear(_ index: Int) -> some View {
        modifier(StaggeredAppear(index: index))
    }
}

struct StaggeredAppear: ViewModifier {
    let index: Int
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 6)
            .onAppear {
                withAnimation(.easeOut(duration: 0.45).delay(Double(index) * 0.04)) {
                    shown = true
                }
            }
    }
}

/// カードの上に置く小見出し。墨の太字（Paco の機能カードの見出しと同じ重さ）
func sectionLabel(_ text: String) -> some View {
    Text(text)
        .pomoFont(13, weight: .bold)
        .foregroundStyle(Tokens.sumi)
}

/// ページ見出しの上に置く空色のラベル（Paco の「パコのモットー」の形）
func sectionEyebrow(_ text: String, symbol: String = "sparkle") -> some View {
    HStack(spacing: 5) {
        Image(systemName: symbol)
            .font(.system(size: 11, weight: .bold))
        Text(text)
            .pomoFont(12, weight: .bold)
    }
    .foregroundStyle(Tokens.kohakuText)
    .accessibilityElement(children: .combine)
}

/// 母艦の小さなカプセルボタン（フッター・各ページのヘッダーで共用）。
/// 淡いグレーの地に濃いグレーの文字（Paco の「すべての機能を見る →」の形）
struct InlineLink: View {
    let title: String
    var symbol: String?
    var weight: Font.Weight = .bold
    /// 現在地を指すリンク: 墨で塗って押せなくする
    var current = false
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 10, weight: .bold))
                }
                Text(title).pomoFont(12, weight: weight)
            }
            .foregroundStyle(current ? Color.white : Tokens.sumiButton)
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background(
                Capsule().fill(current ? AnyShapeStyle(Tokens.sumi)
                               : AnyShapeStyle(hovered ? Tokens.line : Tokens.usugumo))
            )
            .contentShape(Capsule())
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(current)
        .onHover { hovered = $0 }
        .animation(.easeOut(duration: 0.15), value: hovered)
    }
}

/// ダッシュボード以外のページのヘッダーに置く戻り道
struct BackToTimerLink: View {
    let action: () -> Void

    var body: some View {
        InlineLink(title: "タイマーへ", symbol: "chevron.left", action: action)
            .help("ダッシュボードに戻る（⌘1）")
    }
}

/// 選択チップ。未選択は淡いグレー、選択中は空色で塗って白抜き（Paco のフィルタチップの形）
struct SelectChip: View {
    let label: String
    let selected: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Text(label)
                .pomoFont(12, weight: .bold)
                .foregroundStyle(selected ? Color.white : Tokens.sumiButton)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    Capsule().fill(selected ? AnyShapeStyle(Tokens.kohakuDeep)
                                   : AnyShapeStyle(hovered ? Tokens.line : Tokens.usugumo))
                )
        }
        .buttonStyle(PressableButtonStyle())
        .onHover { hovered = $0 }
        .animation(.easeOut(duration: 0.15), value: hovered)
        .animation(.easeOut(duration: 0.15), value: selected)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// キーキャップ風の表示（Paco の「編集 ⌘ E」の形）。"⌃⌥P" は ⌃・⌥・P の3つに分けて並べる
struct KeyCaps: View {
    let keys: String
    /// オンボーディングで大きく見せるときの倍率
    var scale: CGFloat = 1
    /// 押されたときに空色で塗る（オンボーディングの手応え）
    var lit = false

    /// 修飾キーは1文字ずつ、それ以外はひとまとまりにする（"⌘1〜2" → ["⌘", "1〜2"]）
    private var parts: [String] {
        var result: [String] = []
        var rest = ""
        for ch in keys {
            if "⌘⌃⌥⇧".contains(ch) {
                result.append(String(ch))
            } else {
                rest.append(ch)
            }
        }
        if !rest.isEmpty { result.append(rest) }
        return result
    }

    var body: some View {
        HStack(spacing: 3 * scale) {
            ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                Text(part)
                    .font(.system(size: 11 * scale, weight: .semibold, design: .rounded))
                    .foregroundStyle(lit ? Color.white : Tokens.sumiSecondary)
                    .frame(minWidth: 20 * scale, minHeight: 20 * scale)
                    .padding(.horizontal, part.count > 1 ? 5 * scale : 0)
                    .background(
                        RoundedRectangle(cornerRadius: Tokens.radiusChip * scale, style: .continuous)
                            .fill(lit ? AnyShapeStyle(Tokens.kohakuDeep) : AnyShapeStyle(Color.white))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: Tokens.radiusChip * scale, style: .continuous)
                            .strokeBorder(lit ? Color.clear : Tokens.line, lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(scale > 1 && !lit ? 0.06 : 0), radius: 0, y: 2 * scale / 2)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(keys)
    }
}
