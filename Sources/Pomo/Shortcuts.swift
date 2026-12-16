import AppKit
import Carbon.HIToolbox
import Combine
import SwiftUI

/// 自分で変えられるグローバルショートカット（#86）。
/// Paco のように「キーボードだけで一巡できる」ことを核にしつつ、他のアプリとぶつかったら自分で直せるようにする。
/// 保存するのは Carbon の keyCode と修飾キー、表示用の文字だけ（設定以外は保存しない原則のうち「設定」に当たる）。
struct KeyCombo: Codable, Equatable {
    var keyCode: UInt32
    /// Carbon の修飾キー（cmdKey / optionKey / controlKey / shiftKey の和）
    var modifiers: UInt32
    /// 表示用のキー名（"P"、"Space"、"F5" など）
    var key: String

    /// "⌃⌥P" の形。並びは macOS のメニューと同じ ⌃⌥⇧⌘ の順
    var display: String {
        var s = ""
        if modifiers & UInt32(controlKey) != 0 { s += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { s += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { s += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { s += "⌘" }
        return s + key
    }

    /// キー入力から組み立てる。⌘⌃⌥ のどれかを含まない組み合わせは、ファンクションキー以外は受け付けない
    /// （素の文字キーや ⇧ だけだと、他のアプリで文字を打つたびに奪ってしまうため）
    static func from(event: NSEvent) -> KeyCombo? {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var mods: UInt32 = 0
        if flags.contains(.control) { mods |= UInt32(controlKey) }
        if flags.contains(.option) { mods |= UInt32(optionKey) }
        if flags.contains(.shift) { mods |= UInt32(shiftKey) }
        if flags.contains(.command) { mods |= UInt32(cmdKey) }
        let code = UInt32(event.keyCode)
        let fKey = functionKeyNames[code]
        let strong = mods & UInt32(controlKey | optionKey | cmdKey) != 0
        guard strong || fKey != nil else { return nil }
        guard let name = fKey ?? specialKeyNames[code] ?? event.charactersIgnoringModifiers?.uppercased(),
              !name.isEmpty, !modifierOnlyKeyCodes.contains(code) else { return nil }
        return KeyCombo(keyCode: code, modifiers: mods, key: name)
    }

    private static let functionKeyNames: [UInt32: String] = [
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6",
        98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
    ]
    private static let specialKeyNames: [UInt32: String] = [
        49: "Space", 36: "↩", 48: "⇥", 51: "⌫", 123: "←", 124: "→", 125: "↓", 126: "↑",
    ]
    private static let modifierOnlyKeyCodes: Set<UInt32> = [54, 55, 56, 57, 58, 59, 60, 61, 62, 63]

    /// 奪うと macOS やこのアプリの基本操作が効かなくなる組み合わせ（⌘C・⌘V・⌘Q・⌘W・⌘1〜2 など）。
    /// グローバル登録は前面のアプリより先に効くので、これらを許すとコピーや終了ができなくなる
    var isReserved: Bool {
        let cmd = UInt32(cmdKey), shift = UInt32(shiftKey)
        guard modifiers == cmd || modifiers == cmd | shift else { return false }
        let reserved: Set<String> = ["C", "V", "X", "Z", "A", "Q", "W", "H", "M", "N", "O", "S", "P", "F", "1", "2", ",", "⇥", "Space"]
        return reserved.contains(key)
    }
}

/// 変えられるショートカットの一覧。id は Carbon のホットキー ID（1〜9 を使う。Space の一時登録は 10）
enum ShortcutAction: String, CaseIterable, Identifiable {
    case toggle, takeBreak, panel
    var id: String { rawValue }

    var hotKeyID: UInt32 {
        switch self {
        case .toggle: return 1
        case .panel: return 2
        case .takeBreak: return 3
        }
    }

    var title: String {
        switch self {
        case .toggle: return "開始 / 一時停止"
        case .takeBreak: return "作業を終えて休憩へ"
        case .panel: return "パネルを表示 / 隠す"
        }
    }

    /// 既定のキーの覚え方（#86）。頭文字を空色にして見せる。組み合わせを変えた人には出さない
    var mnemonic: [String] {
        switch self {
        case .toggle: return ["Play", "Pause"]
        case .takeBreak: return ["Break"]
        case .panel: return ["Timer"]
        }
    }

    var defaultCombo: KeyCombo {
        let mods = UInt32(controlKey | optionKey)
        switch self {
        case .toggle: return KeyCombo(keyCode: UInt32(kVK_ANSI_P), modifiers: mods, key: "P")
        case .panel: return KeyCombo(keyCode: UInt32(kVK_ANSI_T), modifiers: mods, key: "T")
        case .takeBreak: return KeyCombo(keyCode: UInt32(kVK_ANSI_B), modifiers: mods, key: "B")
        }
    }
}

/// 設定ページのキー入力欄。押すと「キーを押してください」になり、次に押した組み合わせを登録する。
/// esc で取り消し。記録中はアプリのホットキーを一時的に外す（外さないと、今の組み合わせを押したときに
/// 記録より先にタイマーが動いてしまう）
struct ShortcutRecorder: View {
    let action: ShortcutAction
    @ObservedObject private var settings = Settings.shared
    @ObservedObject private var hotKeys = HotKeyStatus.shared
    @State private var recording = false
    @State private var monitor: Any?
    @State private var message: String?
    @State private var hovered = false

    private var combo: KeyCombo { settings.combo(for: action) }

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            HStack(spacing: 6) {
                if combo != action.defaultCombo && !recording {
                    Button("元に戻す") { save(action.defaultCombo) }
                        .buttonStyle(.plain)
                        .pomoFont(11, weight: .bold)
                        .foregroundStyle(Tokens.kohakuText)
                }
                Button(action: toggleRecording) {
                    Group {
                        if recording {
                            Text("キーを押す…")
                                .pomoFont(11, weight: .bold)
                                .foregroundStyle(Tokens.kohakuText)
                                .padding(.horizontal, 8)
                                .frame(minHeight: 24)
                        } else {
                            KeyCaps(keys: combo.display)
                                .padding(2)
                        }
                    }
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(recording ? Color.white : (hovered ? Color.white.opacity(0.7) : .clear))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(recording ? Tokens.kohaku : .clear, lineWidth: 1.5)
                    )
                }
                .buttonStyle(.plain)
                .onHover { hovered = $0 }
                .help(recording ? "esc で取り消し" : "押して、新しい組み合わせを登録する")
                .accessibilityLabel("\(action.title) のショートカット \(combo.display)。押すと変更できます")
            }
            if let note = message ?? (hotKeys.failed.contains(action) ? "他のアプリが使っているため効いていません" : nil) {
                Text(note)
                    .pomoFont(11, weight: .medium)
                    .foregroundStyle(Color(red: 0xC2 / 255, green: 0x41 / 255, blue: 0x0C / 255))
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: recording)
        .onDisappear { stopRecording() }
        // 記録中にウィンドウを閉じたり他へ移ったりしても、ホットキーを止めたままにしない
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
            if recording { stopRecording() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { _ in
            if recording { stopRecording() }
        }
    }

    private func toggleRecording() {
        recording ? stopRecording() : startRecording()
    }

    private func startRecording() {
        message = nil
        recording = true
        HotKeyStatus.shared.suspended = true
        // 10 秒何も押されなければ取り消す（止めたままの放置を防ぐ最後の保険）
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(10))
            if recording { stopRecording() }
        }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == UInt16(kVK_Escape) {
                stopRecording()
                return nil
            }
            guard let new = KeyCombo.from(event: event) else {
                message = "⌃ ⌥ ⌘ のどれかと一緒に押してください"
                NSSound.beep()
                return nil
            }
            if new.isReserved {
                message = "コピーや終了など、Mac の基本操作と重なるので使えません"
                NSSound.beep()
                return nil
            }
            if let other = ShortcutAction.allCases.first(where: { $0 != action && settings.combo(for: $0) == new }) {
                message = "「\(other.title)」と同じ組み合わせです"
                NSSound.beep()
                return nil
            }
            save(new)
            stopRecording()
            return nil
        }
    }

    private func stopRecording() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
        HotKeyStatus.shared.suspended = false
    }

    private func save(_ new: KeyCombo) {
        message = nil
        settings.setCombo(new, for: action)
    }
}

/// ホットキーの登録状況を UI に伝える小さな橋（HotKeyManager は AppDelegate が持つので、
/// 設定ページからは shared のこちらを見る）
@MainActor
final class HotKeyStatus: ObservableObject {
    static let shared = HotKeyStatus()
    /// 登録に失敗した（他のアプリが先に使っている）ショートカット
    @Published var failed: Set<ShortcutAction> = []
    /// 設定ページでキーを記録している間だけ true。HotKeyManager はこの間すべての登録を外す
    @Published var suspended = false
    /// オンボーディング中だけ true。この間ホットキーはタイマーやパネルを動かさず、pressed に流すだけ
    /// （練習で押したキーで本当に休憩が始まったりパネルが消えたりしないように）
    @Published var onboarding = false
    let pressed = PassthroughSubject<ShortcutAction, Never>()
}
