#if DEBUG
import AppKit
import SwiftUI

/// ホームページ用の画面収録を撮るための自動実演（#86）。デバッグビルドで `POMO_DEMO=1` のときだけ動く。
/// 本物のパネル・母艦・休憩画面を決まった順番で動かし、`screencapture -v` で収録する。リリースには入らない
@MainActor
final class DemoState: ObservableObject {
    static let shared = DemoState()
    /// パネルにカーソルが乗っている状態を外から作る（合成のマウスイベントは当てにならないため）
    @Published var hover = false
}

@MainActor
enum DemoRender {
    /// 画面を使わずに、休憩画面などを PNG に描き出す（`POMO_RENDER=<dir>`）。見た目の確認用
    static func runIfRequested() {
        guard let dir = ProcessInfo.processInfo.environment["POMO_RENDER"] else { return }
        let engine = TimerEngine()
        Settings.shared.mode = .flow
        engine.startWork()
        engine.demoBackdate(38 * 60 + 23)
        engine.finishWork()
        if engine.phase != .breakTime { engine.startBreak(duration: 460) }
        save(BreakOverlayView(engine: engine, onCollapse: {}).frame(width: 1040, height: 585), to: dir + "/break.png")
        // ホームページの動画の休憩場面を差し替えるための連番（画面を使わずに描く）
        func frame(_ name: String, skip: Bool) {
            // 収録と同じく、2560×1080 の画面いっぱいに描いてから収録範囲を切り出す（ffmpeg 側）
            save(BreakOverlayView(engine: engine, onCollapse: {}, skipReady: skip).frame(width: 2560, height: 1080), to: dir + "/seq_\(name).png", scale: 1)
        }
        frame("a0", skip: false)
        for i in 1...3 { engine.demoAdvanceCountdown(1); frame("a\(i)", skip: false) }
        engine.shortenFiveMinutes()
        frame("b0", skip: true)
        for i in 1...2 { engine.demoAdvanceCountdown(1); frame("b\(i)", skip: true) }
        engine.reset()
        // ホームページの動画の母艦の場面を差し替える連番。ScrollView は ImageRenderer で描けないので、
        // 画面に出さないウィンドウに載せて描く
        Settings.shared.mode = .flow
        engine.settingsChanged()
        engine.startWork()
        engine.demoBackdate(38 * 60 + 17)
        let state = MainWindowState()
        let host = NSHostingView(rootView: MainWindowView(engine: engine, state: state, shrinkToPanel: {}, finishOnboarding: {}, replayOnboarding: {})
            .environment(\.controlActiveState, .key))
        host.frame = NSRect(x: 0, y: 0, width: 420, height: 540)
        let off = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        off.appearance = NSAppearance(named: .aqua)
        off.contentView = host
        for i in 0...5 {
            // 描くまでに実時間が 0.25 秒進むので、その分を引いて 1 秒刻みにする
            if i > 0 { engine.demoBackdate(0.75) }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
            host.layoutSubtreeIfNeeded()
            if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                host.cacheDisplay(in: host.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir + "/win_\(i).png"))
            }
        }
        // スリープを跨いだ印（月）を、母艦とパネルで、ふだんと乗せたときの 2 通り描く
        engine.demoSleep(12 * 60)
        func shot<V: View>(_ view: V, _ size: NSSize, _ name: String) {
            let h = NSHostingView(rootView: view.environment(\.controlActiveState, .key))
            h.frame = NSRect(origin: .zero, size: size)
            let w = NSWindow(contentRect: h.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            w.appearance = NSAppearance(named: .aqua)
            w.contentView = h
            RunLoop.current.run(until: Date().addingTimeInterval(0.6))
            h.layoutSubtreeIfNeeded()
            if let rep = h.bitmapImageRepForCachingDisplay(in: h.bounds) {
                h.cacheDisplay(in: h.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir + "/" + name))
            }
        }
        for (tip, n) in [(false, "moon"), (true, "moontip")] {
            SleepMoon.previewTip = tip
            engine.demoBackdate(0)
            shot(MainWindowView(engine: engine, state: MainWindowState(), shrinkToPanel: {}, finishOnboarding: {}, replayOnboarding: {}), NSSize(width: 420, height: 540), "sleep_win_\(n).png")
            if tip {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { DemoState.shared.hover = true }
            }
            shot(ZStack {
                LinearGradient(colors: [demoColor(0xBFE6FF), demoColor(0xEAF6FF), demoColor(0xF4EEFF)], startPoint: .topLeading, endPoint: .bottomTrailing)
                PanelView(engine: engine).frame(width: 196, height: 197)
            }, NSSize(width: 280, height: 280), "sleep_panel_\(n).png")
        }
        SleepMoon.previewTip = false
        engine.reset()
        Settings.shared.mode = .pomodoro
        engine.settingsChanged()
        engine.startWork()
        save(PostponePill(engine: engine).padding(20).background(Color.white), to: dir + "/postpone.png")
        // 母艦の幅（420）で、真ん中と右端のボタンに乗せたときの吹き出しを描く
        func row(_ tipAt: Int) -> some View {
            HStack(spacing: 18) {
                CircleButton(symbol: "arrow.counterclockwise", large: true, accessibilityLabel: "リセット", previewTip: tipAt == 0) {}
                CircleButton(symbol: "pause.fill", prominent: true, large: true, accessibilityLabel: "一時停止", keys: "⌃⌥P", previewTip: tipAt == 1) {}
                CircleButton(symbol: "cup.and.saucer.fill", large: true, accessibilityLabel: "作業を終えて休憩へ", keys: "⌃⌥B", tipEdge: .leading, previewTip: tipAt == 2) {}
            }
        }
        save(VStack(spacing: 70) { row(1); row(2); row(0) }
            .padding(.top, 50)
            .frame(width: 420, height: 400).background(Tokens.canvas), to: dir + "/tip.png")
        engine.reset()
        Settings.shared.mode = .flow
        exit(0)
    }

    private static func save<V: View>(_ view: V, to path: String, scale: CGFloat = 2) {
        let r = ImageRenderer(content: view)
        r.scale = scale
        if let img = r.nsImage, let tiff = img.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: path))
        }
    }
}

@MainActor
enum DemoMode {
    static var isOn: Bool { ProcessInfo.processInfo.environment["POMO_DEMO"] == "1" }

    /// 収録する範囲（左上原点のスクリーン座標）。screencapture -R と同じ値を使う
    static let regionSize = NSSize(width: 1040, height: 585)
    static let regionTop: CGFloat = 150

    private static var backdrop: NSWindow?

    static func regionRect(on screen: NSScreen) -> NSRect {
        // AppKit 座標（左下原点）
        let f = screen.frame
        let x = f.minX + (f.width - regionSize.width) / 2
        let y = f.maxY - regionTop - regionSize.height
        return NSRect(x: x, y: y, width: regionSize.width, height: regionSize.height)
    }

    static func run(engine: TimerEngine, panel: PanelController, main: MainWindowController, overlay: BreakOverlayController) {
        guard let screen = NSScreen.main else { return }
        let s = Settings.shared
        s.mode = .flow
        s.autoStartBreak = true
        s.breakFullscreen = true
        s.deferOverlayInCall = false
        let region = regionRect(on: screen)

        let win = NSWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        win.level = .normal
        win.isOpaque = true
        win.hasShadow = false
        win.ignoresMouseEvents = true
        win.collectionBehavior = [.canJoinAllSpaces]
        let local = NSRect(x: region.minX - screen.frame.minX,
                           y: screen.frame.maxY - region.maxY,
                           width: region.width, height: region.height)
        win.contentView = NSHostingView(rootView: DemoBackdrop(region: local))
        win.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
        backdrop = win
        if let ready = ProcessInfo.processInfo.environment["POMO_DEMO_READY"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                FileManager.default.createFile(atPath: ready, contents: Data())
            }
        }

        let anchor = NSPoint(x: region.maxX - 48, y: region.maxY - 48)
        panel.alignTopRight(to: anchor)
        panel.show()
        // CG のカーソル座標は左上原点
        let flip = { (p: NSPoint) in CGPoint(x: p.x, y: screen.frame.maxY - p.y) }
        let restPoint = flip(NSPoint(x: region.minX + 420, y: region.minY + 200))
        let panelPoint = flip(NSPoint(x: anchor.x - 60, y: anchor.y - 52))
        CGWarpMouseCursorPosition(restPoint)

        func at(_ t: Double, _ f: @escaping @MainActor () -> Void) {
            DispatchQueue.main.asyncAfter(deadline: .now() + t) { MainActor.assumeIsolated { f() } }
        }
        let t0 = Double(ProcessInfo.processInfo.environment["POMO_DEMO_DELAY"] ?? "2") ?? 2
        at(t0) {
            engine.startWork()
            engine.demoBackdate(38 * 60 + 12)
        }
        at(t0 + 3) {
            CGWarpMouseCursorPosition(panelPoint)
            DemoState.shared.hover = true
        }
        at(t0 + 5.5) {
            DemoState.shared.hover = false
            CGWarpMouseCursorPosition(restPoint)
            main.show()
        }
        at(t0 + 9.5) {
            main.shrinkToPanel()
            CGWarpMouseCursorPosition(panelPoint)
            DemoState.shared.hover = true
        }
        at(t0 + 11.5) {
            DemoState.shared.hover = false
            CGWarpMouseCursorPosition(restPoint)
            engine.finishWork()
        }
        at(t0 + 14.5) { engine.shortenFiveMinutes() }
        at(t0 + 16.5) {
            overlay.collapse()
            CGWarpMouseCursorPosition(panelPoint)
            DemoState.shared.hover = true
        }
        at(t0 + 20) { NSApp.terminate(nil) }
    }
}

private func demoColor(_ hex: UInt32) -> Color {
    Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
}

/// 収録の背景。壁紙と、書きかけの文書の窓
private struct DemoBackdrop: View {
    let region: NSRect

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [demoColor(0xBFE6FF), demoColor(0xEAF6FF), demoColor(0xF4EEFF)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(demoColor(0x8FD3FF).opacity(0.55)).frame(width: 900).blur(radius: 160)
                .position(x: region.minX + 200, y: region.maxY - 100)
            Circle().fill(demoColor(0xD9C8FF).opacity(0.5)).frame(width: 800).blur(radius: 170)
                .position(x: region.maxX - 150, y: region.minY + 120)
            editor
                .frame(width: 660, height: region.height - 56)
                .position(x: region.minX + 44 + 330, y: region.minY + 56 + (region.height - 56) / 2 + 16)
        }
        .ignoresSafeArea()
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Circle().fill(demoColor(0xFF5F57)).frame(width: 12)
                Circle().fill(demoColor(0xFEBC2E)).frame(width: 12)
                Circle().fill(demoColor(0x28C840)).frame(width: 12)
                Spacer()
                Text("企画書.md").font(.system(size: 13, weight: .semibold)).foregroundStyle(demoColor(0x5F6973))
                Spacer()
                Color.clear.frame(width: 52, height: 1)
            }
            .padding(.horizontal, 18).frame(height: 44)
            Divider().opacity(0.4)
            VStack(alignment: .leading, spacing: 16) {
                Text("新しい読書記録アプリの企画").font(.system(size: 26, weight: .bold))
                Text("読んだ本を「何冊」ではなく「何が残ったか」で振り返れるようにしたい。冊数やストリークを数えると、読むこと自体が作業になってしまう。")
                Text("1. 背景").font(.system(size: 18, weight: .bold)).padding(.top, 6)
                Text("既存のアプリは記録の量を競わせる設計が多い。続けるほど通知が増え、読み終えた満足より「今日も記録した」安心が目的になる。")
                Text("2. やること").font(.system(size: 18, weight: .bold)).padding(.top, 6)
                Text("・読み終えた本に一文だけ残す\n・数字は出さない\n・思い出したときに、その一文が戻ってくる")
                HStack(spacing: 0) {
                    Text("3. やらないこと")
                    Rectangle().fill(demoColor(0x00A2FF)).frame(width: 2, height: 22).padding(.leading, 2)
                }
                .font(.system(size: 18, weight: .bold)).padding(.top, 6)
            }
            .font(.system(size: 15))
            .lineSpacing(7)
            .foregroundStyle(demoColor(0x1D252D))
            .padding(.horizontal, 56).padding(.top, 34)
            Spacer()
        }
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 30, y: 18)
    }
}
#endif
