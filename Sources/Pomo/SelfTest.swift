import Foundation

/// GUI 不要の自己テスト。`POMO_SELFTEST=1 .build/debug/Pomo` で実行する。
enum SelfTest {
    @MainActor
    static func runIfRequested() {
        guard ProcessInfo.processInfo.environment["POMO_SELFTEST"] == "1" else { return }

        var failures = 0
        func check(_ ok: Bool, _ message: String) {
            print((ok ? "✅ PASS" : "❌ FAIL") + " — " + message)
            if !ok { failures += 1 }
        }

        let settings = Settings.shared
        let savedMode = settings.mode
        let savedPomodoroMinutes = settings.pomodoroWorkMinutes
        let savedTimerMinutes = settings.timerMinutes
        let savedAutoStartBreak = settings.autoStartBreak
        defer {
            settings.mode = savedMode
            settings.pomodoroWorkMinutes = savedPomodoroMinutes
            settings.timerMinutes = savedTimerMinutes
            settings.autoStartBreak = savedAutoStartBreak
        }

        let engine = TimerEngine()

        settings.mode = .pomodoro
        settings.pomodoroWorkMinutes = 40
        engine.settingsChanged()
        check(engine.timeString == "40:00", "ポモドーロ40分の待機表示")

        settings.mode = .timer
        settings.timerMinutes = 15
        engine.settingsChanged()
        check(engine.timeString == "15:00", "タイマー15分の待機表示")
        engine.startWork()
        check(engine.phase == .work && engine.activeMode == .timer, "タイマーを開始できる")
        engine.reset()

        settings.mode = .flow
        engine.settingsChanged()
        check(engine.timeString == "00:00", "フローは0から始まる")
        engine.startWork()
        check(engine.phase == .work && engine.activeMode == .flow, "フローを開始できる")
        engine.tick(now: Date().addingTimeInterval(30))
        check(engine.phase == .work && !engine.isPaused && engine.sleepExcludedSeconds == 0, "1分未満の空白はスリープ扱いにしない")
        engine.tick(now: Date().addingTimeInterval(10 * 60 + 30))
        check(engine.phase == .work && !engine.isPaused, "スリープを跨いでも止めずに続ける")
        check(engine.sleepExcludedSeconds >= 10 * 60 && engine.sleepExcludedLabel != nil, "スリープしていた時間を集中から除いて見せる")
        engine.togglePause()
        engine.tick(now: Date().addingTimeInterval(20 * 60))
        engine.togglePause()
        let excludedBefore = engine.sleepExcludedSeconds
        engine.tick()
        check(engine.sleepExcludedSeconds == excludedBefore, "手動の一時停止中の空白はスリープに数えない")
        engine.reset()
        check(engine.sleepExcludedSeconds == 0 && engine.sleepExcludedLabel == nil, "リセットで除外時間を消す")

        settings.mode = .pomodoro
        settings.pomodoroWorkMinutes = 40
        engine.settingsChanged()
        engine.startWork()
        engine.tick(now: Date().addingTimeInterval(10 * 60))
        check(engine.phase == .work && !engine.isPaused && engine.sleepExcludedSeconds >= 10 * 60, "ポモドーロもスリープ分だけ終了予定を後ろへずらして続ける")
        engine.reset()

        settings.mode = .clock
        engine.settingsChanged()
        let clockParts = engine.timeString.split(separator: ":")
        check(clockParts.count == 3, "時計はHH:MM:SSで表示する")
        engine.startWork()
        check(engine.phase == .idle, "時計モードには開始操作がない")

        settings.mode = .pomodoro
        settings.autoStartBreak = true
        engine.settingsChanged()
        engine.startWork()
        engine.finishWork()
        check(engine.phase == .breakTime, "ポモドーロ終了後に休憩へ進む")
        check(engine.lastWorkString != nil, "休憩中に今回の集中時間を保持する")
        engine.skipBreak()
        engine.startWork()
        check(engine.lastWorkString == nil, "次の作業開始で直前の集中時間を消す")
        engine.reset()
        check(engine.lastWorkString == nil, "リセットで今回の集中時間を消す")

        engine.startBreak(duration: 300)
        engine.togglePause()
        engine.extendFiveMinutes()
        check(engine.timeString == "10:00", "一時停止中も休憩を5分延長できる")
        engine.reset()

        engine.startBreak(duration: 600)
        engine.shortenFiveMinutes()
        check(engine.timeString == "05:00", "休憩を5分縮められる")
        engine.shortenFiveMinutes()
        check(engine.timeString == "01:00", "縮めても残り1分は残す")
        check(!engine.canShortenBreak, "残り1分では縮められない")
        engine.reset()

        // ポモドーロの「あと5分」（#86）
        let savedWork = settings.pomodoroWorkMinutes
        settings.mode = .pomodoro
        settings.pomodoroWorkMinutes = 25
        engine.settingsChanged()
        engine.startWork()
        engine.postponeFiveMinutes()
        check(engine.timeString == "30:00", "ポモドーロの作業を5分延ばせる")
        engine.reset()
        settings.pomodoroWorkMinutes = savedWork
        settings.mode = .flow
        engine.settingsChanged()
        engine.startWork()
        engine.postponeFiveMinutes()
        check(engine.phase == .work && engine.activeMode == .flow, "フローでは「あと5分」は何もしない")
        engine.reset()

        // ショートカット（#86）: 既定の表示、変更の保存、既定へ戻すと保存から消えること
        let savedBreakCombo = settings.combo(for: .takeBreak)
        check(ShortcutAction.toggle.defaultCombo.display == "⌃⌥P", "既定の開始ショートカットは ⌃⌥P と表示する")
        let custom = KeyCombo(keyCode: 11, modifiers: UInt32(256 | 512), key: "B") // ⇧⌘B
        settings.setCombo(custom, for: .takeBreak)
        check(settings.combo(for: .takeBreak).display == "⇧⌘B", "変えたショートカットを ⌃⌥⇧⌘ の順で表示する")
        settings.setCombo(ShortcutAction.takeBreak.defaultCombo, for: .takeBreak)
        check(settings.customShortcuts[ShortcutAction.takeBreak.rawValue] == nil, "既定に戻すと保存から消える")
        settings.setCombo(savedBreakCombo, for: .takeBreak)

        print(failures == 0 ? "ALL PASS ✅" : "\(failures) FAILED ❌")
        exit(failures == 0 ? 0 : 1)
    }
}
