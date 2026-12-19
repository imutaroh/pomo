# Quiet

**A macOS flow timer with the noise removed. What's left is the time you're putting in.**

ポモドーロの25分は、乗ってきた集中を止めるノイズでした。積み上がっていく記録も、「今日は何分できた？」という問いかけも。ひとつずつ消していって、残ったのは、いま何分やっているかだけ。作業画面に溶け込むフローティングタイマーです。

- **4つのモード** — フロー（経過時間）、ポモドーロ（残り時間＋今回の経過）、タイマー（任意カウントダウン）、時計（現在時刻）
- **どの画面にも追従** — NSPanel が全Spaceと他アプリのフルスクリーン上に表示され、キーボードフォーカスを奪いません
- **集中時は静かに** — ホバー中は操作UI、待機中は数字だけ、計測中は透明化。ホバーですぐ戻ります
- **全画面休憩モード** — 休憩中は全ディスプレイにカウントダウンと「今回の集中時間」を表示します
- **履歴を持たない** — 日別/週間集計、セッション数、メモ、検索、ストリークはありません。設定以外は保存しません
- **ローカル完結** — アカウント、サブスクリプション、テレメトリはありません。通信はアップデートの確認とダウンロード（GitHub 上の appcast）だけで、作業時間や利用データは送りません

## Install

macOS 14 以降・Apple Silicon（M1 以降）。いまはソースから入れる形だけで配っています（2026-12-17〜）。

**AI に頼む** — Claude Code などのコーディング AI に、こう伝えます。

```
https://github.com/imutaroh/quiet の Quiet を、この Mac に入れて起動して
```

**自分で入れる** — Xcode Command Line Tools（無料。`xcode-select --install`）が必要です。

```sh
git clone https://github.com/imutaroh/quiet.git
cd pomo
./scripts/install.sh
```

ビルドして `/Applications/Quiet.app` に置き、起動します（ad-hoc 署名。手元でビルドするので、Gatekeeper の確認は出ません）。新しい版にするときは、`git pull` してから同じ `./scripts/install.sh` をもう一度実行します。

Quiet は Dock とメニューバーに常駐します。bundle identifier だけは `com.imutaakihiro.pomo` のままです（旧名 Pomo からの設定を引き継ぐため）。

> [Releases](https://github.com/imutaroh/quiet/releases) にある .dmg と、1行インストーラ（`docs/install.sh`）が入れるのは、古い版（v0.9.3、旧名 Pomo）です。いまの Quiet は上の手順で入れてください。

## Use

| 操作 | 方法 |
|---|---|
| 計測を開始 / 一時停止 | パネルの再生ボタン、メニューバー、または `⌃⌥P` |
| 作業を終えて休憩へ | フロー/ポモドーロ中にパネルのカップを押す |
| パネルを表示 / 隠す | `⌃⌥T` |
| モードや時間を変更 | 母艦ウィンドウまたはメニューバー |

時計モードでは現在時刻を表示するだけで、開始操作はありません。計測結果はアプリ終了時に消え、既存バージョンが作成した記録ファイルも読み書きしません。

## License

[MIT](LICENSE)
