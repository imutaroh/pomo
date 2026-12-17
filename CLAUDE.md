# Quiet — フローティング・フロータイマー（macOS native）

**表示名も成果物名もリポジトリも Quiet、bundle id だけ pomo のまま**（2026-08-21 に Pomo → Quiet。リポジトリは 2026-12-17 に imutaroh/pomo → imutaroh/quiet。GitHub が旧 URL を転送する。手元のディレクトリ名は pomo のまま。
同日 #57 / #59 で一度 Fika を名乗ったが、リリースを経ずに #63 で Quiet に確定した。世に出ている
v0.9.3 は Pomo なので、ユーザーから見た改名は1回だけ。「Fika」は履歴の中にしか存在しない）。
UI 文言・`CFBundleName` / `CFBundleDisplayName`・`PRODUCT_NAME`・成果物（`build/Quiet.app` /
`Quiet.dmg`）・実行ファイル名が Quiet。一方 **bundle identifier（`com.imutaakihiro.pomo`）・
Swift ターゲット名（`Sources/Pomo`）は Pomo のまま変えない**。`SUFeedURL` は imutaroh/quiet に替えた（v0.9.3 が見にいく旧 URL は GitHub が転送する。2026-12-17 に 200 を確認）。

成果物名を変えても Sparkle の自動アップデートが壊れないのは、Sparkle が更新アーカイブ内の
アプリを **①旧バンドルのファイル名 → ②`CFBundleName`.app → ③bundle identifier 一致** の順で
探すため（`SUInstaller.m`）。①②が外れても③の `com.imutaakihiro.pomo` で必ず見つかる。
ただし**インストール先は既存パスのまま**（`SPARKLE_NORMALIZE_INSTALLED_APPLICATION_NAME = 0`
なので `installationPath = host.bundlePath`）。つまり **v0.9.3 以前からの既存ユーザーは
`/Applications/Pomo.app` のまま中身だけ Quiet になる**。Finder は Pomo.app、Dock とメニューバーは
Quiet という混在は仕様。新規インストールだけが `Quiet.app` になる。名前またぎ更新は挙動ムラの
報告があるため、次のリリースでは **v0.9.3 からの実機アップデートテストを必須**とする。

要件定義は `REQUIREMENTS.md`（これが地図。変更時は修正履歴に追記）。

## ビルドと起動

```sh
swift build                 # デバッグビルド（コンパイル確認）
./scripts/build.sh          # release ビルド → build/Quiet.app（ad-hoc 署名）
open build/Quiet.app         # 起動（メニューバーにダイヤルアイコン常駐・Dock 常時表示）
pkill -f "build/Quiet.app"   # 停止
```

GUI 挙動（フルスクリーン追従・透明化・ウィンドウのレスポンシブ）は Claude Code から確認できない。変更したら必ずユーザーに手動確認を依頼すること（受け入れ基準は REQUIREMENTS.md §10）。

> ローカル HTTP API（旧 `APIServer.swift` / `scripts/pomo`）は **App Sandbox（Mac App Store 必須）と衝突するため削除済み**（2026-06-13）。Claude Code からのタイマー操作機能は持たない。復活させない。

## リリースと本番反映の境界

このプロジェクトには独立した「本番」が2つある。混同しないこと。

1. **LP 本番** — `docs/` を main にマージすると、2か所に自動反映される（同じ `docs/` の二重配信）
   - **quiet.imutaro.com**（正）：Cloudflare Workers Static Assets。設定は `wrangler.jsonc`、デプロイは
     Workers Builds（Cloudflare の GitHub 連携。watch paths は `docs/*` と `wrangler.jsonc`、Worker 名 `quiet-lp`）。
     `docs/.assetsignore` で md は上げない。`docs/_headers` で `install.sh` を text/plain・短いキャッシュにしている。
     Worker のスクリプトは置かない（置くと無料枠を消費し、超過時に install.sh まで 429 になる）。
     Workers Builds が止まったとき（2026-10-03 の初回は Cloudflare 側の障害で進まなかった）は、
     **main と同じ中身のきれいな作業ツリー**から `npx wrangler deploy` で手動デプロイできる
     （未コミットの変更がある作業ツリーから上げると、レビュー前の内容が本番に出る）
   - **imutaroh.github.io/quiet**：GitHub Pages。リポジトリの改名（2026-12-17）で、旧 URL の imutaroh.github.io/pomo は 404 になった（利用者がほぼいないので、いむたろの判断で許容）。
     GitHub Pages には 301 を設定できないので、200 のまま同じ中身を返し続ける。カスタムドメインは設定しない
2. **アプリ本番** — `scripts/release.sh` による GitHub Release + appcast 更新。
   **2026-12-17 から、配布はいったんソースだけ**（いむたろの判断。利用者がほぼいないため）。リリースは止めていて、
   導入は README の「AI に頼む／`./scripts/install.sh`」。ソース配布での「公開」は main へのマージを指す。
   これは **既存ユーザー全員へ Sparkle で自動配信される取り消し不能な操作**

「本番までやって」のような範囲が一意に決まらない指示を受けたときは、
**どちらの本番を指すかを実行前に確認する**。特に 2 は、バージョン採番を含めて
明示的に指示されたときだけ実行し、推測で範囲に足さない。

また `scripts/install.sh`（ソースからの開発用インストール）で入れたビルドは、バージョン採番前だと
Info.plist の表記が旧版のまま残る。動作確認用インストールとリリース用ビルドは別物として報告する。

**`docs/install.sh`（1行インストーラ）は LP 本番の一部。** `curl -fsSL https://quiet.imutaro.com/install.sh | bash`
で利用者が直接実行するコードなので、main にマージした瞬間に全新規ユーザーが実行する。マージ前に
`shellcheck -s bash` と `QUIET_TEST=1 QUIET_APPS_DIR=<試験用ディレクトリ>` でのローカル試験を通すこと
（テストモードは配置先と終了させるプロセスを試験用ディレクトリに閉じ込める）。
ここにも配布ファイル名を書かない。DMG は appcast の enclosure から解決する。

**LP には配布ファイル名（`Quiet.dmg` 等）を書かない。** 2 のリリースは 1 のマージと別操作なので、
LP に実物のファイル名を書くと「マージ済みだがまだリリースしていない」期間だけ LP が嘘になる
（#59 で実際に踏みかけた）。手順は「ダウンロードした .dmg を開き」のように名前非依存で書き、
LP のマージがリリース順序に縛られないようにする。

## アーキテクチャ（Sources/Pomo/）

- `TimerEngine.swift` — 心臓部。Date 差分ベース。フロー（今回の経過時間をカウントアップ→休憩自動算出）・ポモドーロ（残り時間＋今回の経過時間）・タイマー（任意分数カウントダウン）・時計（現在時刻のみ）の4モード。計測結果はメモリだけに保持し、永続化しない
- `FloatingPanel.swift` — NSPanel の検証済みレシピ（nonactivating + canJoinAllSpaces + fullScreenAuxiliary）。**このフラグ構成を崩さないこと**
- `PanelView.swift` — パネルの SwiftUI。白基調の Liquid Glass ＋墨色文字＋空色（catnose 作品 Paco・Nani!? の作法、2026-12-16 #86 にフィールドノートから刷新。値は `DesignTokens.swift`）。**テキスト入力を置かない**（フォーカス奪取の罠 §8）。ボタンはホバーが 0.35 秒続いてから押せる（`armed`。通りすがりのクリックで「リセット」「休憩へ」が発火した対策 #69。`opacity(0)` はヒットテストを止めないので `allowsHitTesting` が必要）
- `MainWindow.swift` — 母艦ウィンドウ（通常 NSWindow）。**固定 420×540 の縦長カード、サイドバーなし**。2ページ（タイマー・設定）の行き来はフッターリンクと ⌘1〜2。フッターの「Quiet のこと ↗」はホームページ（quiet.imutaro.com）をブラウザで開く、戻りは各ページ右肩の「タイマーへ」。母艦が見える間はパネルをしまう。**位置はパネルと右上角を共有**（開くときはパネルの角へ、閉じる/しまうときは母艦の角をパネルへ引き継ぐ。記憶は `panelFrame` 一本で、母艦は frameAutosave を持たない）。閉じ方で意図分離: 「パネルで始める」/フォーカスモード→パネル復帰、赤バツ/⌘W→すべてしまう（復帰は ⌃⌥T・メニューバー・Dock）
- `DashboardPage / SettingsPage.swift` — 母艦の2ページ（⌘1〜2）。「願い」「仕組み」ページは #86 で廃止した（アプリは道具に徹し、思想と手法の説明はホームページに置く）。ダッシュボードはタイマーだけを主役にし、履歴・統計・メモ・検索を持たない。カードで囲わず 190px のリングを地に直置きする（420 幅では枠が窓枠と二重に見えるため）。`CardStyle.swift` が淡い空色のカード・eyebrow・SelectChip・カプセル型の InlineLink・KeyCaps を提供
- `BreakOverlay.swift` — 全画面休憩モード（全ディスプレイ、クリック遮断、キーボードは奪わない）。`MeetingGuard.swift` でマイク使用中は全画面化を見送る
- `HotKeys.swift` / `Shortcuts.swift` — グローバルショートカット（既定 ⌃⌥P 開始/一時停止・⌃⌥B 休憩へ・⌃⌥T パネル）。組み合わせは設定で変えられる（ShortcutRecorder）。パネルに乗せている間だけ Space を一時登録して母艦を開く（カーソルが最後に動いてから 2 秒で外す。パネル自体はキーを取らないまま）。母艦のタイマー画面の Space はパネルへ戻る
- `Onboarding.swift` — はじめのガイド。初回起動（`onboarding.keys.v1`）と設定の「もう一度」で母艦に出す。パネルと同じ黒い丸ボタンと一語だけで、ボタンでもキーでも進む。**ショートカットは必要な人向けなので主役にせず**、ボタンの下に「⌃⌥P でも」と小さく添えるだけ。練習中のホットキーは `HotKeyStatus.onboarding` で横取りしてタイマーを動かさない
- `DemoMode.swift` — ホームページ用の画面収録を撮る自動実演（`#if DEBUG`、`POMO_DEMO=1`）。通知を使うのでアプリの形（別 bundle id）に包んで起動する
- `MenuBarController.swift` — 常駐メニュー（操作の場）。詳細設定は母艦の設定ページに一本化（モード切替だけ作業フローの一部として例外的にメニューにも残す）
- 設計原則: ローカル完結・アカウントなし・テレメトリなし・履歴なし。設定以外を保存せず、「今回どれだけやったか」だけを表示する。旧 `sessions.jsonl` / `sessions.db` は削除しないが、読み書きしない
