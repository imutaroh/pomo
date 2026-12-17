import AppKit
import Combine
import SwiftUI

/// はじめのガイド（#86）。説明文を読ませず、実際に押して覚えてもらう。
/// 1枚に1つ、パネルと同じ形の大きなボタンと一語だけ。ボタンを押しても、キーを押しても進む。
/// ショートカットは必要な人だけが使えばよいので主役にせず、ボタンの下に「キーでも」と小さく添えるだけにする
/// （押してみた人が、ついでにキーもあると気づける程度）。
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
    @State private var spaceMonitor: Any?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Step {
        case action(ShortcutAction, symbol: String, String)
        case space(symbol: String, String)
        case done

        func accepts(_ action: ShortcutAction) -> Bool {
            if case let .action(expected, _, _) = self { return expected == action }
            return false
        }

        var isSpace: Bool {
            if case .space = self { return true }
            return false
        }
    }

    private var steps: [Step] {
        [
            .action(.toggle, symbol: "play.fill", "始める"),
            .action(.takeBreak, symbol: "cup.and.saucer.fill", "休む"),
            .space(symbol: "macwindow", "大きくする"),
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
        case let .action(action, symbol, label):
            actionCard(symbol: symbol, label: label, keys: settings.combo(for: action).display)
        case let .space(symbol, label):
            actionCard(symbol: symbol, label: label, keys: "Space")
        case .done:
            VStack(spacing: 22) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 54, weight: .bold))
                    .foregroundStyle(Tokens.kohaku)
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

    /// パネルの主ボタンと同じ黒い丸。押すと空色に灯る。キーは下に小さく、薄く
    private func actionCard(symbol: String, label: String, keys: String) -> some View {
        VStack(spacing: 18) {
            Button(action: advance) {
                Image(systemName: symbol)
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 96, height: 96)
                    .background(Circle().fill(lit ? Tokens.kohaku : Tokens.sumi))
                    .scaleEffect(lit && !reduceMotion ? 1.06 : 1)
                    .animation(.spring(response: 0.25, dampingFraction: 0.6), value: lit)
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityLabel(label)
            Text(label)
                .pomoFont(22, weight: .heavy)
                .foregroundStyle(Tokens.sumi)
            HStack(spacing: 6) {
                KeyCaps(keys: keys, lit: lit)
                Text("でも")
                    .pomoFont(12, weight: .bold)
                    .foregroundStyle(Tokens.sumiTertiary)
            }
            .opacity(0.8)
            .accessibilityLabel("\(keys) でも\(label)")
        }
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
