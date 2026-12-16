import AppKit
import Carbon.HIToolbox

/// グローバルショートカット（M7）。Carbon RegisterEventHotKey はアクセシビリティ権限不要。
/// ⌃⌥P = 開始/一時停止、⌃⌥T = パネル表示/非表示、⌃⌥B = 作業を終えて休憩へ（#86）。
/// ⌃⌥B は Paco の「マウスも矢印キーも不要」に倣い、集中→休憩の一巡をキーボードだけで回すためのもの。
/// 休憩のスキップには割り当てない（休憩画面のスキップは反射クリック対策で3秒待たせているため）
@MainActor
final class HotKeyManager {
    static var shared: HotKeyManager?

    private var refs: [EventHotKeyRef?] = []
    private let engine: TimerEngine
    private let panelController: PanelController

    init(engine: TimerEngine, panelController: PanelController) {
        self.engine = engine
        self.panelController = panelController
        HotKeyManager.shared = self
        register()
    }

    private func register() {
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ -> OSStatus in
            var hotKeyID = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
            let id = hotKeyID.id
            Task { @MainActor in
                guard let mgr = HotKeyManager.shared else { return }
                switch id {
                case 1: mgr.engine.togglePause()
                case 2: mgr.panelController.toggleVisibility()
                case 3: mgr.takeBreak()
                default: break
                }
            }
            return noErr
        }, 1, &eventType, nil, nil)

        let mods = UInt32(controlKey | optionKey)
        registerKey(keyCode: UInt32(kVK_ANSI_P), modifiers: mods, id: 1)
        registerKey(keyCode: UInt32(kVK_ANSI_T), modifiers: mods, id: 2)
        registerKey(keyCode: UInt32(kVK_ANSI_B), modifiers: mods, id: 3)
    }

    /// 作業中（フロー/ポモドーロ）なら作業を終えて休憩へ。待機中に貯めた休憩があれば受け取る。
    /// それ以外（タイマー・時計・休憩中）では何もしない
    private func takeBreak() {
        switch engine.phase {
        case .work where engine.activeMode == .flow || engine.activeMode == .pomodoro:
            engine.finishWork()
        case .idle where engine.pendingBreakDuration != nil:
            engine.startBreak()
        default:
            break
        }
    }

    private func registerKey(keyCode: UInt32, modifiers: UInt32, id: UInt32) {
        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: OSType(0x504F_4D4F /* 'POMO' */), id: id)
        RegisterEventHotKey(keyCode, modifiers, hotKeyID, GetApplicationEventTarget(), 0, &ref)
        refs.append(ref)
    }
}
