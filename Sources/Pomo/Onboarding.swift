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
    @State private var spaceMonitor: Any?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Step {
        case action(ShortcutAction, String)
        case space(String)
        case done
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
            if case let .action(expected, _) = steps[step], expected == action { advance() }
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
            keyCard(settings.combo(for: action).display, label)
        case let .space(label):
            keyCard("Space", label)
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

    private func keyCard(_ keys: String, _ label: String) -> some View {
        VStack(spacing: 24) {
            KeyCaps(keys: keys, scale: 2.6, lit: lit)
                .scaleEffect(lit && !reduceMotion ? 1.06 : 1)
                .animation(.spring(response: 0.25, dampingFraction: 0.6), value: lit)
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

    private func advance() {
        guard !lit else { return }
        lit = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(650))
            lit = false
            if step < steps.count - 1 { step += 1 }
        }
    }

    private func installSpaceMonitor() {
        spaceMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.keyCode == 49,
                  event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty
            else { return event }
            if case .space = steps[step] {
                advance()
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
