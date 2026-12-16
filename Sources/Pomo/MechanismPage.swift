import SwiftUI

/// 「仕組み」ページ。フロータイマーという手法そのものと、Quiet がそれをどう実装しているかを説明する。
/// 2026-12-16（#86）に明朝をやめ、全編 SF にした。結び（名前の由来）は太さを一段上げて声色を分ける。
struct MechanismPage: View {
    /// ダッシュボードへ戻る（母艦はサイドバーを持たないので、戻り道はページ側が抱える）
    let back: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    sectionEyebrow("Quiet のしくみ", symbol: "gearshape.fill")
                    Spacer()
                    BackToTimerLink(action: back)
                }
                Text("フロータイマーとは")
                    .pomoFont(20, weight: .heavy)
                    .foregroundStyle(Tokens.sumi)
            }
            .staggeredAppear(0)

            Text("Quiet の中心にあるのは、フロータイマー——決められた時間で区切るのではなく、集中が続くかぎり測りつづけるタイマーです。")
                .pomoFont(14)
                .foregroundStyle(Tokens.sumi.opacity(0.85))
                .lineSpacing(6)
                .fixedSize(horizontal: false, vertical: true)
                .staggeredAppear(1)

            bodyText("これは新しい発明ではありません。海外では Flowtime Technique や Third Time と呼ばれ、ポモドーロの「25分で強制的に切る」ことへの答えとして確立されてきた手法です。作業はカウントアップで測り、止めたくなったときに止める。休憩の長さは、直前に働いた時間から決まります。")
                .staggeredAppear(2)

            VStack(alignment: .leading, spacing: 0) {
                NumberedRow(number: 1, title: "測る",
                            detail: "パネルが作業時間を静かに数えます。手を止めるまで、区切りは来ません。")
                NumberedRow(number: 2, title: "止める",
                            detail: "集中が切れたら、自分で止めます。そのとき、働いた時間に応じた休憩が貯まっています。割合は設定で変えられます。")
                NumberedRow(number: 3, title: "休む",
                            detail: "貯まった休憩が画面いっぱいに広がります。会議中は遠慮します。キーボードは奪いません。")
                NumberedRow(number: 4, title: "残らない",
                            detail: "何も記録されません。今回どれだけやったかを見て、次に進むだけです。", last: true)
            }
            .pomoCard()
            .staggeredAppear(3)

            VStack(alignment: .leading, spacing: 16) {
                bodyText("時間割で休憩を割り込ませるアプリとも、集中の統計を積み上げるフロータイマーとも、Quiet は少し違います。休憩はスケジュールではなく報酬として届き、記録は増えるのではなく消えていきます。")
            }
            .staggeredAppear(4)

            // 名前の由来だけは説明ではなく「声」なので、墨の濃さと太さを一段上げて声色を分ける
            Text("25分で鳴るタイマーも、積み上がっていく記録も、「今日は何分できた？」という問いかけも、集中にとってはノイズでした。ひとつずつ消していって、最後に残ったのが静けさです。名前は、その結果からとりました。")
                .pomoFont(14, weight: .medium)
                .foregroundStyle(Tokens.sumi.opacity(0.85))
                .lineSpacing(7)
                .fixedSize(horizontal: false, vertical: true)
                .staggeredAppear(5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func bodyText(_ text: String) -> some View {
        Text(text)
            .pomoFont(13)
            .foregroundStyle(Tokens.sumiSecondary)
            .lineSpacing(5)
            .fixedSize(horizontal: false, vertical: true)
    }
}
