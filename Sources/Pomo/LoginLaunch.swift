import Foundation
import ServiceManagement

/// ログイン時に起動の LaunchAgent フォールバック（Issue #37）。
/// ad-hoc 署名のローカルビルドでは SMAppService の登録が失敗する（既知の制約）ため、
/// 非サンドボックス環境に限り ~/Library/LaunchAgents への plist 書き込みで代替する。
/// 「Macを開いたらパネルがそこにいる」= 習慣科学で最強の行動アンカーへの接続なので、
/// ローカルビルドでも必ず動く経路を用意する価値がある。
enum LoginLaunch {
    private static var agentURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/com.imutaakihiro.pomo.plist")
    }

    /// App Sandbox 下ではコンテナ外への書き込みができない（MAS ビルドは署名済みなので SMAppService が動く）
    static var isSandboxed: Bool {
        ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil
    }

    static var agentInstalled: Bool {
        FileManager.default.fileExists(atPath: agentURL.path)
    }

    static func installAgent() throws {
        let plist: [String: Any] = [
            "Label": "com.imutaakihiro.pomo",
            // open 経由なら翻訳環境（Rosetta等）や再ビルド後のパス解決も OS に任せられる
            "ProgramArguments": ["/usr/bin/open", Bundle.main.bundlePath],
            "RunAtLoad": true,
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try FileManager.default.createDirectory(
            at: agentURL.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try data.write(to: agentURL)
    }

    static func removeAgent() {
        try? FileManager.default.removeItem(at: agentURL)
    }

    /// 登録はしたが、システム設定の「ログイン項目」で利用者の許可を待っている状態か
    static var needsApproval: Bool {
        SMAppService.mainApp.status == .requiresApproval
    }

    static func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    /// いまログイン時に起動する設定になっているか（正規ルートかフォールバックのどちらか）
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled || agentInstalled
    }

    /// ログイン時の起動を切り替える。設定ページとはじめのガイドで共用（#86）。
    /// まず正規ルート（SMAppService）。ad-hoc 署名では失敗する既知の制約があるため、
    /// 非サンドボックス環境に限り LaunchAgent フォールバックで「Macを開いたらそこにいる」を保証する。
    /// 戻り値: 実際に有効になったか と、利用者に知らせる短い文（無ければ nil）
    static func setEnabled(_ on: Bool) -> (enabled: Bool, note: String?) {
        guard on else {
            try? SMAppService.mainApp.unregister()
            removeAgent()
            return (false, nil)
        }
        try? SMAppService.mainApp.register()
        if SMAppService.mainApp.status == .enabled {
            removeAgent() // 二重起動経路を残さない
            return (true, nil)
        }
        if !isSandboxed, (try? installAgent()) != nil {
            return (true, "LaunchAgent 方式で設定しました（ad-hoc ビルド用の代替。次回ログインから有効）")
        }
        return (false, "ログイン項目を登録できませんでした（署名済みのビルドで有効になります）")
    }
}
