import AppKit
import Combine
import SwiftUI

/// はじめのガイド（#86）。説明文を読ませず、本物のキーを押して覚えてもらう。
/// 1枚に1つ、大きなキーキャップと一語だけ。正しく押すとキーが空色に灯り、次へ進む。
/// 練習中のホットキーはタイマーもパネルも動かさない（HotKeyStatus.onboarding）。
/// Space はホットキーではなくこの窓のキー入力で拾う
struct OnboardingView: View {
    let finish: () -> Void
    @ObservedObject private var settings = Settings.shared
    @State private var step = 0
    @State private var lit = false
    /// 灯っている間（次へ移る前）に次のキーが押されたら覚えておき、移った直後に進める。
    /// 慣れた人が続けて押しても取りこぼさないため
    @State private var queued = false
    @State private var loginEnabled = LoginLaunch.isEnabled
    @State private var spaceMonitor: Any?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Step {
        case action(ShortcutAction, String)
        case space(String)
        case done

        func accepts(_ action: ShortcutAction) -> Bool {
            if case let .action(expected, _) = self { return expected == action }
            return false
        }

        var isSpace: Bool {
            if case .space = self { return true }
            return false
        }
    }

    private var steps: [Step] {
        [
            .action(.toggle, "始める"),
            .action(.takeBreak, "休む"),
            .action(.panel, "隠す・出す"),
            .space("大きく・小さく"),
            .done,
        ]
    }

    var body: some View {
        VStack(spacing: 0) {
            dots
                .padding(.top, 8)
            Spacer()
            card
                .id(step)
                .transition(.asymmetric(
                    insertion: .opacity.combined(with: .offset(x: reduceMotion ? 0 : 24)),
                    removal: .opacity.combined(with: .offset(x: reduceMotion ? 0 : -24))
                ))
            Spacer()
            if !isLast {
                InlineLink(title: "スキップ", action: finish)
                    .padding(.bottom, 20)
            } else {
                Color.clear.frame(height: 46)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeOut(duration: 0.3), value: step)
        .onReceive(HotKeyStatus.shared.pressed) { action in
            if steps[step].accepts(action) {
                advance()
            } else if lit, step + 1 < steps.count, steps[step + 1].accepts(action) {
                queued = true
            }
        }
        .onAppear(perform: installSpaceMonitor)
        .onDisappear(perform: removeSpaceMonitor)
    }

    private var isLast: Bool { step == steps.count - 1 }

    private var dots: some View {
        HStack(spacing: 6) {
            ForEach(0..<steps.count, id: \.self) { i in
                Capsule()
                    .fill(i <= step ? Tokens.kohaku : Tokens.line)
                    .frame(width: i == step ? 18 : 6, height: 6)
            }
        }
        .animation(.easeOut(duration: 0.25), value: step)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var card: some View {
        switch steps[step] {
        case let .action(action, label):
            let combo = settings.combo(for: action)
            keyCard(combo.display, label,
                    hint: combo == action.defaultCombo ? .words(action.mnemonic) : nil)
        case let .space(label):
            keyCard("Space", label, hint: .text("Finder のクイックルックと同じ"))
        case .done:
            VStack(spacing: 22) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 54, weight: .bold))
                    .foregroundStyle(Tokens.kohaku)
                // 初回に決めておくとよい設定はこれ1つだけ（他は既定のままで使える）
                Toggle("ログイン時に起動", isOn: $loginEnabled)
                    .toggleStyle(.switch)
                    .tint(Tokens.kohaku)
                    .pomoFont(13, weight: .bold)
                    .foregroundStyle(Tokens.sumi)
                    .fixedSize()
                    .onChange(of: loginEnabled) { _, on in
                        let result = LoginLaunch.setEnabled(on)
                        if result.enabled != on { loginEnabled = result.enabled }
                    }
                Button(action: finish) {
                    Text("はじめる")
                        .pomoFont(15, weight: .bold)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 28)
                        .padding(.vertical, 12)
                        .background(Capsule().fill(Tokens.sumi))
                }
                .buttonStyle(PressableButtonStyle())
                .keyboardShortcut(.defaultAction)
            }
        }
    }

    private enum Hint {
        /// 頭文字を空色にした英単語（P → Play / Pause）
        case words([String])
        case text(String)
    }

    private func keyCard(_ keys: String, _ label: String, hint: Hint?) -> some View {
        VStack(spacing: 24) {
            KeyCaps(keys: keys, scale: 2.6, lit: lit)
                .scaleEffect(lit && !reduceMotion ? 1.06 : 1)
                .animation(.spring(response: 0.25, dampingFraction: 0.6), value: lit)
            switch hint {
            case let .words(words):
                mnemonicText(words)
            case let .text(text):
                Text(text)
                    .pomoFont(13, weight: .bold)
                    .foregroundStyle(Tokens.sumiSecondary)
            case nil:
                EmptyView()
            }
            Text(label)
                .pomoFont(22, weight: .heavy)
                .foregroundStyle(Tokens.sumi)
            Image(systemName: "checkmark")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Tokens.kohakuDeep)
                .opacity(lit ? 1 : 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(keys) で\(label)")
    }

    /// "Play / Pause" の頭文字だけ空色・太字にする
    private func mnemonicText(_ words: [String]) -> some View {
        var result = AttributedString()
        for (i, word) in words.enumerated() {
            if i > 0 {
                var sep = AttributedString(" / ")
                sep.foregroundColor = Tokens.sumiTertiary
                result += sep
            }
            var head = AttributedString(String(word.prefix(1)))
            head.foregroundColor = Tokens.kohakuDeep
            head.font = .system(size: 17, weight: .heavy, design: .rounded)
            var rest = AttributedString(String(word.dropFirst()))
            rest.foregroundColor = Tokens.sumiSecondary
            rest.font = .system(size: 17, weight: .semibold, design: .rounded)
            result += head + rest
        }
        return Text(result)
    }

    private func advance() {
        guard !lit else { return }
        lit = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(320))
            lit = false
            if step < steps.count - 1 { step += 1 }
            if queued {
                queued = false
                advance()
            }
        }
    }

    private func installSpaceMonitor() {
        spaceMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.keyCode == 49,
                  event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty
            else { return event }
            if steps[step].isSpace {
                advance()
                return nil
            }
            if lit, step + 1 < steps.count, steps[step + 1].isSpace {
                queued = true
                return nil
            }
            return event
        }
    }

    private func removeSpaceMonitor() {
        if let spaceMonitor { NSEvent.removeMonitor(spaceMonitor) }
        spaceMonitor = nil
    }
}
