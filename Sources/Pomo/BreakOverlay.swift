import AppKit
import Combine
import SwiftUI

/// 休憩モード: 休憩開始と同時に全ディスプレイを覆うオーバーレイを出す。
/// クリックは遮るが、キーボードとメニューバー・Dock は奪わない（看守ではなく秘書 §1）。
/// 「小さく」でこの休憩中だけ折りたためる＝ユーザーが OFF にしたくならない逃げ道を必ず残す。
@MainActor
final class BreakOverlayController {
    private var panels: [NSPanel] = []
    private let engine: TimerEngine
    private let settings = Settings.shared
    private var cancellables = Set<AnyCancellable>()
    private var collapsedThisBreak = false
    /// 通話中に休憩が始まった場合、通話終了を待つ再チェックタイマー
    private var recheckTimer: Timer?

    init(engine: TimerEngine) {
        self.engine = engine
        engine.$phase
            .receive(on: RunLoop.main)
            .sink { [weak self] phase in self?.phaseChanged(phase) }
            .store(in: &cancellables)
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, !self.panels.isEmpty else { return }
                self.hide()
                self.show()
            }
        }
    }

    func collapse() {
        collapsedThisBreak = true
        hide()
    }

    /// 「小さく」した後などに、休憩中の全画面オーバーレイを出し直す
    /// （手動操作なので会議ガードは無視＝本人の意思を優先する）
    func expand() {
        guard engine.phase == .breakTime else { return }
        collapsedThisBreak = false
        invalidateRecheckTimer()
        show()
    }

    /// 全画面オーバーレイが今出ているか（メニューの出し分け用）
    var isShowing: Bool { !panels.isEmpty }

    private func phaseChanged(_ phase: Phase) {
        if phase == .breakTime {
            guard settings.breakFullscreen, !collapsedThisBreak else { return }
            // 通話・会議中は全画面で割り込まない（小パネルの休憩カウントダウンだけが残る）
            if settings.deferOverlayInCall && MeetingGuard.isMicrophoneInUse() {
                // 通話が終わったら自動で出る: 10秒ごとに再チェック
                startRecheckTimer()
                return
            }
            show()
        } else {
            collapsedThisBreak = false
            invalidateRecheckTimer()
            hide()
        }
    }

    /// 通話終了を10秒ごとに監視し、終わったらオーバーレイを表示する
    private func startRecheckTimer() {
        invalidateRecheckTimer()
        recheckTimer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.recheckAndShowIfReady()
            }
        }
    }

    private func recheckAndShowIfReady() {
        guard
            engine.phase == .breakTime,
            settings.breakFullscreen,
            !collapsedThisBreak,
            panels.isEmpty,
            settings.deferOverlayInCall,
            !MeetingGuard.isMicrophoneInUse()
        else { return }
        // 通話が終わった → オーバーレイを出す
        invalidateRecheckTimer()
        show()
    }

    private func invalidateRecheckTimer() {
        recheckTimer?.invalidate()
        recheckTimer = nil
    }

    private func show() {
        guard panels.isEmpty else { return }
        for screen in NSScreen.screens {
            let panel = BreakPanel(
                contentRect: screen.frame,
                styleMask: [.nonactivatingPanel, .borderless],
                backing: .buffered,
                defer: false
            )
            panel.level = .floating
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel.becomesKeyOnlyIfNeeded = true
            panel.hidesOnDeactivate = false
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false

            let view = BreakOverlayView(engine: engine, onCollapse: { [weak self] in self?.collapse() })
            let host = NSHostingView(rootView: view)
            host.frame = NSRect(origin: .zero, size: screen.frame.size)
            panel.contentView = host
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            // ゆっくり現れる（300-600ms ease-out の流儀 §6-P2）
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.6
                panel.animator().alphaValue = 1
            }
            panels.append(panel)
        }
    }

    private func hide() {
        invalidateRecheckTimer()
        let closing = panels
        panels = []
        for panel in closing {
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.4
                panel.animator().alphaValue = 0
            }, completionHandler: {
                panel.orderOut(nil)
            })
        }
    }
}

/// 休憩オーバーレイ専用パネル。休憩操作のボタンを扱える。
final class BreakPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

struct BreakOverlayView: View {
    @ObservedObject var engine: TimerEngine
    let onCollapse: () -> Void
    @State private var breathe = false
    // スキップだけ3秒の間を置く（反射クリックの習慣化を防ぐ・one sec の研究知見）。
    // 「+5分」「小さく」は即時 = 延期と放棄を区別する
    @State private var skipEnabled = false

    init(engine: TimerEngine, onCollapse: @escaping () -> Void, skipReady: Bool = false) {
        self.engine = engine
        self.onCollapse = onCollapse
        _skipEnabled = State(initialValue: skipReady)
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let dim = min(geo.size.width, geo.size.height)
            ZStack {
                Tokens.sumi.opacity(0.92)

                // 呼吸のリズムの空色のグロー（4秒周期・休憩のペースメーカー）
                Circle()
                    .fill(RadialGradient(
                        colors: [Tokens.kohaku.opacity(0.18), .clear],
                        center: .center, startRadius: 60, endRadius: dim * 0.35
                    ))
                    .frame(width: dim * 0.7, height: dim * 0.7)
                    .scaleEffect(reduceMotion ? 1.0 : (breathe ? 1.1 : 0.9))
                    .animation(
                        reduceMotion ? nil : .easeInOut(duration: 4).repeatForever(autoreverses: true),
                        value: breathe
                    )

                // 数字を主役に、今回の集中を添え、調整は1つの塊に、離れる操作（小さく・スキップ）は控えめに #86
                VStack(spacing: 0) {
                    Text("ひと休み")
                        .pomoFont(20, weight: .bold)
                        .foregroundStyle(Tokens.washi.opacity(0.55))

                    Text(engine.timeString)
                        .font(.pomoDigits(128, weight: .bold))
                        .tracking(-2)
                        .foregroundStyle(Tokens.washi)
                        .contentTransition(.numericText())
                        .padding(.top, 6)

                    if let worked = engine.lastWorkString {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 13, weight: .bold))
                            Text("今回の集中 \(worked)")
                                .font(.pomoDigits(15, weight: .bold))
                                .contentTransition(.numericText())
                        }
                        .foregroundStyle(Tokens.kohaku)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(Tokens.kohaku.opacity(0.14)))
                        .padding(.top, 14)
                    }

                    ProgressBar(progress: engine.progress, active: true)
                        .frame(width: min(300, geo.size.width * 0.22), height: 4)
                        .padding(.top, 34)

                    // 長さの調整（−5分 | +5分）はひとつのカプセルにまとめる
                    HStack(spacing: 0) {
                        SegmentButton(label: "−5分") { engine.shortenFiveMinutes() }
                            .disabled(!engine.canShortenBreak)
                            .opacity(engine.canShortenBreak ? 1 : 0.35)
                        Rectangle().fill(Tokens.washi.opacity(0.18)).frame(width: 1, height: 18)
                        SegmentButton(label: "+5分") { engine.extendFiveMinutes() }
                    }
                    .background(Capsule().fill(Tokens.washi.opacity(0.1)))
                    .padding(.top, 36)

                    HStack(spacing: 26) {
                        QuietTextButton(label: "小さく", action: onCollapse)
                        QuietTextButton(label: "スキップ") { engine.skipBreak() }
                            .disabled(!skipEnabled)
                            .opacity(skipEnabled ? 1 : 0.35)
                            .animation(.easeOut(duration: 0.4), value: skipEnabled)
                    }
                    .padding(.top, 20)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
        .onAppear {
            breathe = true
            Task {
                try? await Task.sleep(for: .seconds(3))
                skipEnabled = true
            }
        }
    }

}

/// 休憩画面の −5分 / +5分。カプセルの中の片側
struct SegmentButton: View {
    let label: String
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.pomoDigits(15, weight: .bold))
                .foregroundStyle(Tokens.washi.opacity(0.92))
                .padding(.horizontal, 24)
                .padding(.vertical, 11)
                .background(Capsule().fill(Tokens.washi.opacity(hovered ? 0.14 : 0)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }
}

/// 休憩画面の「小さく」「スキップ」。休憩から離れる操作なので、文字だけで控えめに
struct QuietTextButton: View {
    let label: String
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Text(label)
                .pomoFont(13, weight: .bold)
                .foregroundStyle(Tokens.washi.opacity(hovered ? 0.9 : 0.5))
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }
}

struct PillButton: View {
    let label: String
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Text(label)
                .pomoFont(14, weight: .bold)
                .foregroundStyle(Tokens.washi.opacity(0.9))
                .padding(.horizontal, 22)
                .padding(.vertical, 10)
                .background(Capsule().fill(Tokens.washi.opacity(hovered ? 0.24 : 0.12)))
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }
}
