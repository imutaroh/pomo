import SwiftUI

/// 「願い」ページ。作り手の声で語る物語（フック→問題→転回）→ 約束 → 着地、の構成（Issue #34 改）。
/// 2026-12-16（#86）に catnose 作品の作法へ寄せ、明朝をやめて全編 SF にした
/// （しずかなインターネットのように、ゴシックでも行間を広く取れば「語り」の声色になる）。
/// 約束は淡い空色のカードに、空色の番号バッジで並べる。
/// 命令形は使わない — 感動させたくても、ユーザーに指図した瞬間このページの願いと矛盾する。
struct PhilosophyPage: View {
    /// ダッシュボードへ戻る（母艦はサイドバーを持たないので、戻り道はページ側が抱える）
    let back: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    sectionEyebrow("作り手から", symbol: "heart.fill")
                    Spacer()
                    BackToTimerLink(action: back)
                }
                Text("願い")
                    .pomoFont(22, weight: .heavy)
                    .foregroundStyle(Tokens.sumi)
            }
            .staggeredAppear(0)

            // ---- 物語（ゆったりした行間で「読ませる」） ----

            storyText("このアプリは、がんばりすぎるひとのために作られました。", size: 17, weight: .semibold)
                .padding(.top, 2)
                .staggeredAppear(1)

            VStack(alignment: .leading, spacing: 22) {
                storyText("「25分たったので、集中を切ってください」——\nタイマーにそう言われて、戸惑ったことはありませんか。せっかく乗ってきたところなのに。ポモドーロは素晴らしい発明ですが、いちばん大切なものを守ってくれないことがあります。あなたの、流れです。")
                storyText("それでも、タイマーなしで働くと、もっと悪いことが起きます。気づけば3時間。目は乾き、肩は固まり、それでも「キリのいいところまで」と続けてしまう。がんばるひとほど、休むのが下手なのです。")
                storyText("だから Quiet は、順番を逆にしました。作業は、好きなだけ。止めたそのとき、働いた時間に応じた休憩が「貯まって」います。休憩は義務ではなく、報酬。ストリークも、点数も、説教もありません。道具が人を責めるのは、間違っていると思うからです。")
            }
            .staggeredAppear(2)

            // ---- 約束（物語の帰結。番号付きの静かな索引） ----

            VStack(alignment: .leading, spacing: 12) {
                sectionEyebrow("5つの約束", symbol: "checkmark.seal.fill")
                VStack(alignment: .leading, spacing: 14) {
                    promiseRow(1, "罪悪感を生まない", "中断も延長も評価せず、履歴にも残しません。")
                    promiseRow(2, "看守ではなく、秘書", "何も強制しません。逃げ道はいつも開いています。")
                    promiseRow(3, "記録を求めない", "アカウントも送信もなし。設定以外は保存しません。")
                    promiseRow(4, "集中を奪わない", "パネルはフォーカスを取らず、静かにそこにいるだけ。")
                    promiseRow(5, "休憩は報酬", "受け取るタイミングを決めるのは、いつもあなたです。")
                }
                .pomoCard()
            }
            .padding(.top, 4)
            .staggeredAppear(3)

            // ---- 着地 ----

            VStack(alignment: .leading, spacing: 16) {
                storyText("集中を止めるものを、ひとつずつ消していきました。\n最後に残った静けさが、この道具の名前です。", size: 15, weight: .medium)
                HStack(spacing: 12) {
                    let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
                    Text("Quiet v\(version)")
                    Text("local-first flow timer")
                }
                .pomoFont(11, weight: .medium)
                .foregroundStyle(Tokens.sumiTertiary)
            }
            .padding(.top, 4)
            .staggeredAppear(4)
        }
        // 母艦が 420 幅なので、この時点で物語は読める行長（1行 ~25字）に収まっている
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 部品

    private func storyText(_ text: String, size: CGFloat = 14.5, weight: Font.Weight = .regular) -> some View {
        Text(text)
            .pomoFont(size, weight: weight)
            .foregroundStyle(Tokens.sumi.opacity(0.85))
            .lineSpacing(8)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func promiseRow(_ index: Int, _ title: String, _ body: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            NumberBadge(number: index)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .pomoFont(13, weight: .bold)
                    .foregroundStyle(Tokens.sumi)
                Text(body)
                    .pomoFont(12)
                    .foregroundStyle(Tokens.sumiSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
