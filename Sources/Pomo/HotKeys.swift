import AppKit
import Carbon.HIToolbox
import Combine

/// グローバルショートカット（M7）。Carbon RegisterEventHotKey はアクセシビリティ権限不要。
/// 既定は ⌃⌥P = 開始/一時停止、⌃⌥T = パネル表示/非表示、⌃⌥B = 作業を終えて休憩へ。
/// 組み合わせは設定ページで変えられる（#86。Settings.customShortcuts → ここで登録し直す）。
/// ⌃⌥B は Paco の「マウスも矢印キーも不要」に倣い、集中→休憩の一巡をキーボードだけで回すためのもの。
/// 休憩のスキップには割り当てない（休憩画面のスキップは反射クリック対策で3秒待たせているため）。
///
/// もう1つ、パネルにカーソルを乗せているあいだだけ Space を一時登録する（Paco の「Space で拡大」）。
/// パネルはキーを受け取らない（フォーカスを奪わない §8）ので、ホバー中に限ってホットキーで拾う。
/// 乗せていないときに Space を奪うと、他のアプリで文字が打てなくなるため、次の3つで必ず外す:
/// ①ホバーが外れた ②カーソルが最後に動いてから 2 秒たった（マウスをパネルに置いたまま別のアプリで
/// 文字を打つ人の Space を奪わない）③見張り（0.2 秒ごと）でカーソルがパネルの外・パネルが非表示と分かった
@MainActor
final class HotKeyManager {
    static var shared: HotKeyManager?
    private static let spaceID: UInt32 = 10

    private var refs: [UInt32: EventHotKeyRef] = [:]
    private var spaceRef: EventHotKeyRef?
    private let engine: TimerEngine
    private let panelController: PanelController
    private let settings = Settings.shared
    private var cancellables = Set<AnyCancellable>()
    /// パネルに乗せていて、ボタンが押せる状態（armed）か
    private var panelArmed = false
    /// パネルの上でカーソルが最後に動いた時刻。ここから 2 秒で Space を外す
    private var lastPanelMove = Date.distantPast
    private var spaceWatchdog: Timer?
    private static let spaceWindow: TimeInterval = 2
    /// ⌃⌥T で出した直後・母艦から戻った直後に、乗せなくても Space を拾う長さ
    private static let spaceGrace: TimeInterval = 3
    /// 母艦から Space でパネルへ戻った直後は、カーソルがパネルの上に無くても Space で母艦へ戻れるようにする
    /// （Space の往復を続けて押せるように。#86）。この時刻までは乗せていなくても Space を拾う
    private var spaceGraceUntil = Date.distantPast

    init(engine: TimerEngine, panelController: PanelController) {
        self.engine = engine
        self.panelController = panelController
        HotKeyManager.shared = self
        installHandler()
        registerAll()
        // 設定で組み合わせが変わったら、または記録中の一時停止が明けたら登録し直す
        settings.$customShortcuts
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in Task { @MainActor in self?.registerAll() } }
            .store(in: &cancellables)
        HotKeyStatus.shared.$suspended
            .dropFirst()
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] suspended in
                Task { @MainActor in
                    guard let self else { return }
                    if suspended { self.unregisterAll() } else { self.registerAll() }
                }
            }
            .store(in: &cancellables)
    }

    private func installHandler() {
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ -> OSStatus in
            var hotKeyID = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
            let id = hotKeyID.id
            Task { @MainActor in HotKeyManager.shared?.handle(id) }
            return noErr
        }, 1, &eventType, nil, nil)
    }

    private func handle(_ id: UInt32) {
        if HotKeyStatus.shared.onboarding {
            if let action = ShortcutAction.allCases.first(where: { $0.hotKeyID == id }) {
                HotKeyStatus.shared.pressed.send(action)
            }
            return
        }
        switch id {
        case ShortcutAction.toggle.hotKeyID: engine.togglePause()
        case ShortcutAction.panel.hotKeyID:
            panelController.toggleVisibility()
            // ⌃⌥T でパネルを出した直後も、乗せずに Space で母艦との往復を始められるように（#86）
            if panelController.isShown { allowSpaceBriefly() }
        case ShortcutAction.takeBreak.hotKeyID: takeBreak()
        case Self.spaceID:
            spaceGraceUntil = .distantPast
            setPanelArmed(false)
            panelController.openMainWindow?()
        default: break
        }
    }

    // MARK: - 登録

    private func registerAll() {
        unregisterAll()
        guard !HotKeyStatus.shared.suspended else { return }
        var failed: Set<ShortcutAction> = []
        for action in ShortcutAction.allCases {
            let combo = settings.combo(for: action)
            if let ref = register(combo, id: action.hotKeyID) {
                refs[action.hotKeyID] = ref
            } else {
                failed.insert(action)
            }
        }
        HotKeyStatus.shared.failed = failed
    }

    private func unregisterAll() {
        for ref in refs.values { UnregisterEventHotKey(ref) }
        refs = [:]
        unregisterSpace()
    }

    private func register(_ combo: KeyCombo, id: UInt32) -> EventHotKeyRef? {
        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: OSType(0x504F_4D4F /* 'POMO' */), id: id)
        let status = RegisterEventHotKey(combo.keyCode, combo.modifiers, hotKeyID, GetApplicationEventTarget(), 0, &ref)
        return status == noErr ? ref : nil
    }

    // MARK: - パネルに乗せている間の Space

    /// PanelView の armed（ホバーが 0.35 秒続いた）に合わせて呼ばれる。登録そのものはカーソルが動いたときに行う
    func setPanelArmed(_ armed: Bool) {
        panelArmed = armed
        if armed {
            panelMouseMoved()
        } else {
            unregisterSpace()
        }
    }

    /// パネルの上でカーソルが動くたびに呼ばれる（PanelView の onContinuousHover）
    func panelMouseMoved() {
        guard panelArmed, !HotKeyStatus.shared.suspended else { return }
        lastPanelMove = Date()
        registerSpace()
    }

    private func registerSpace() {
        if spaceRef == nil {
            spaceRef = register(KeyCombo(keyCode: UInt32(kVK_Space), modifiers: 0, key: "Space"), id: Self.spaceID)
        }
        guard spaceWatchdog == nil else { return }
        spaceWatchdog = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { _ in
            Task { @MainActor in HotKeyManager.shared?.checkSpaceStillWanted() }
        }
    }

    /// 母艦の Space でパネルへ戻ったときに呼ばれる。2 秒間だけ、乗せていなくても Space で母艦へ戻れる
    func allowSpaceBriefly() {
        guard !HotKeyStatus.shared.suspended else { return }
        spaceGraceUntil = Date().addingTimeInterval(Self.spaceGrace)
        registerSpace()
    }

    private func checkSpaceStillWanted() {
        let shown = panelController.isShown
        if Date() < spaceGraceUntil && shown { return }
        let inside = panelController.panel.frame.contains(NSEvent.mouseLocation)
        let fresh = Date().timeIntervalSince(lastPanelMove) < Self.spaceWindow
        if !(inside && fresh && panelArmed && shown && panelController.panel.isVisible) {
            unregisterSpace()
        }
    }

    private func unregisterSpace() {
        if let spaceRef { UnregisterEventHotKey(spaceRef) }
        spaceRef = nil
        spaceWatchdog?.invalidate()
        spaceWatchdog = nil
    }

    // MARK: - 操作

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
}
