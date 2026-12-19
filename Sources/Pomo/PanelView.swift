import SwiftUI

struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .popover
        v.blendingMode = .behindWindow
        v.state = .active
        // 白ベース方針: OS のダークモードに引きずられず常にライトのガラス
        v.appearance = NSAppearance(named: .aqua)
        return v
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

struct PanelView: View {
    @ObservedObject var engine: TimerEngine
    @ObservedObject var settings = Settings.shared
    /// 「拡大」ボタン → 母艦ウィンドウを開く（排他切替）
    var expand: (() -> Void)?
    /// 右クリック「パネルを隠す」→ PanelController.hide()（パネル自身から隠せる導線）
    var hidePanel: (() -> Void)?
    @State private var hovering = false
    @State private var pillHovered = false
    @State private var expandHovered = false
    /// ボタンが押せる状態か。ホバーが `armDelay` だけ続いてから true になる（#69）。
    /// パネルは全ウィンドウの上に浮くので、下のウィンドウを触るつもりの通りすがりのクリックが
    /// 「リセット」「休憩へ」に当たると、作業が消えたり全画面の休憩が始まったりする。
    /// 見えてから押せる（opacity 0 でもヒットテストは生きているため、opacity だけでは防げない）
    @State private var armed = false
    @State private var armTask: Task<Void, Never>?
    private let armDelay: Duration = .milliseconds(350)

    // 存在感の3段階制御（§7-B）: 操作=1.0 / 待機=1.0(要素少) / 集中=focusOpacity
    private var panelOpacity: Double {
        if hovering { return 1.0 }
        if engine.justFinished { return 1.0 } // 終了の合図は必ず見せる
        if engine.phase != .idle && !engine.isPaused { return settings.focusOpacity }
        return 1.0
    }

    private var phaseLabel: String {
        switch engine.phase {
        case .idle:
            if settings.mode == .clock { return "現在時刻" }
            // 貯まった休憩は待機中も見せる（M2 の動機づけ。カップボタンを押せば受け取れる）
            if let pending = engine.pendingBreakLabel {
                return "☕️ \(pending)の休憩が待っています"
            }
            return "いつでもどうぞ"
        case .work:
            if engine.isPaused { return "一時停止" }
            return engine.activeMode == .timer ? "タイマー" : "集中"
        case .breakTime: return engine.isPaused ? "一時停止" : "休憩"
        }
    }

    private var detailLabel: String? {
        if engine.phase == .work, engine.activeMode == .pomodoro {
            return "今回の経過 \(engine.workElapsedString)"
        }
        if engine.phase == .breakTime, let worked = engine.lastWorkString {
            return "今回の集中 \(worked)"
        }
        return nil
    }

    var body: some View {
        glassCard
            // 終了の合図: 空色のグロー（M5）
            .overlay {
                if engine.justFinished {
                    RoundedRectangle(cornerRadius: Tokens.cornerRadius)
                        .stroke(Tokens.kohaku, lineWidth: 3)
                        .shadow(color: Tokens.kohaku.opacity(0.8), radius: 12)
                }
            }
            .overlay(alignment: .topTrailing) {
                if expand != nil {
                    Button { expand?() } label: {
                        Image(systemName: "macwindow")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Tokens.sumi.opacity(expandHovered ? 0.8 : 0.5))
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(Color.white.opacity(expandHovered ? 0.85 : 0.55)))
                            .overlay(Circle().strokeBorder(.white.opacity(0.5), lineWidth: 0.8))
                    }
                    .buttonStyle(.plain)
                    .onHover { expandHovered = $0 }
                    .help("ダッシュボードを開く（乗せたまま Space でも）")
                    .accessibilityLabel("ダッシュボードを開く")
                    .allowsHitTesting(armed)
                    .padding(10)
                }
            }
            .opacity(panelOpacity)
            .animation(.easeOut(duration: Tokens.fadeDuration), value: panelOpacity)
            .animation(.easeOut(duration: Tokens.fadeDuration), value: hovering)
            .animation(.easeOut(duration: 0.3), value: engine.justFinished)
            .onHover { h in
                hovering = h
                if h { engine.clearFinishedFlag() }
                // ホバーが落ち着いてからボタンを有効にする。離れたら即座に無効へ戻す
                armTask?.cancel()
                if h {
                    armTask = Task { [armDelay] in
                        try? await Task.sleep(for: armDelay)
                        guard !Task.isCancelled else { return }
                        armed = true
                    }
                } else {
                    armed = false
                }
            }
            #if DEBUG
            .onReceive(DemoState.shared.$hover.dropFirst()) { h in
                hovering = h
                armed = h
            }
            #endif
            // ボタンが押せる間だけ Space を拾う（Paco の「Space で拡大」#86。離れたら必ず外す）
            .onChange(of: armed) { _, isArmed in HotKeyManager.shared?.setPanelArmed(isArmed) }
            .onContinuousHover { phase in
                if case .active = phase { HotKeyManager.shared?.panelMouseMoved() }
            }
            // 右クリック: パネル自身から完結できる最小限の導線（テキスト入力なし原則は維持）
            .contextMenu {
                Button("ダッシュボードを開く") { expand?() }
                Button("パネルを隠す（\(settings.combo(for: .panel).display) で再表示）") { hidePanel?() }
            }
            .padding(12) // グローのハローが描ける余白（ウィンドウは 220、ガラスは 196）
    }

    /// 本物の Liquid Glass（macOS 26+）。.regular は背景輝度に応じて可読性を自動調整する仕様
    /// （HIG: テキストを載せるなら regular。clear は減光なしで黒文字が沈むため不採用）。
    /// 薄い和紙ティントで「白っぽいガラス」に寄せる。屈折・縁の光は OS が描くので自作の縁取りは持たない。
    /// 26 未満は従来の NSVisualEffectView 構成にフォールバック
    @ViewBuilder
    private var glassCard: some View {
        if #available(macOS 26.0, *) {
            content
                // 最透過の .clear。可読性の自動減光が無いバリアントなので、
                // HIG の作法どおり薄い下敷き（和紙15%）をガラスの下に敷いて墨文字の足場を作る
                .glassEffect(
                    .clear,
                    in: RoundedRectangle(cornerRadius: Tokens.cornerRadius)
                )
                .background(
                    Tokens.washi.opacity(0.15),
                    in: RoundedRectangle(cornerRadius: Tokens.cornerRadius)
                )
        } else {
            ZStack {
                VisualEffectBackground()
                Tokens.washi.opacity(0.28)
                RoundedRectangle(cornerRadius: Tokens.cornerRadius)
                    .strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(0.7), .white.opacity(0.08)],
                            startPoint: .top, endPoint: .bottom
                        ),
                        lineWidth: 1.2
                    )
                content
            }
            .clipShape(RoundedRectangle(cornerRadius: Tokens.cornerRadius))
        }
    }

    private var content: some View {
        VStack(spacing: 0) {
                // 上端中央の細い進捗インジケータ（P0-1）
                ProgressBar(
                    progress: engine.progress,
                    active: engine.phase != .idle,
                    // フロー実行中かつ基準25分超えで薄くする（満タン静止だと「完了」に誤読される）
                    saturated: engine.phase == .work && engine.activeMode == .flow && engine.progress >= 1,
                    warm: engine.isApproachingEnd
                )
                .frame(width: 132, height: 3)
                .padding(.top, 14)

                Spacer()

                Text(phaseLabel)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Tokens.sumiSecondary)
                    .opacity(hovering || engine.phase == .idle || engine.isPaused || engine.justFinished ? 1 : 0)

                // 巨大な丸ゴシック数字（P0-1: ウィンドウ幅の約6割）
                Text(engine.timeString)
                    // サイズ分岐だと 1:00:00 到達の瞬間に数字がガクッと縮む → 固定+自動縮小。
                    // ただし時計モードは常に8桁（HH:MM:SS）で 54pt×縮小0.7 でも 170pt に入らず
                    // 末尾が「…」に切られるため、母艦と同じ流儀でモード分岐だけ一段小さくする
                    // （時計⇄他モードの切替は待機中しか起きないので、実行中のガクッは発生しない）
                    .font(.pomoDigits(engine.phase == .idle && settings.mode == .clock ? 40 : 54, weight: .bold))
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                    .frame(maxWidth: 170)
                    .foregroundStyle(Tokens.sumi) // 白ベース化に伴い数字は墨色（2026-06-11 の方針転換）
                    .contentTransition(.numericText())

                if let detailLabel {
                    Text(detailLabel)
                        .font(.pomoDigits(11, weight: .bold))
                        .foregroundStyle(Tokens.kohakuDeep)
                        .contentTransition(.numericText())
                }

                // フロー実行中: 貯まった休憩をライブ表示（動機づけ＝追加要件の核）
                // 報酬（貯めた休憩）自体をボタンにする: 押せば受け取れる構造で核メカニクスを説明なしで伝える
                if engine.phase == .work && engine.activeMode == .flow {
                    Button { engine.finishWork() } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "cup.and.saucer.fill")
                                .font(.system(size: 10))
                            Text("休憩 +\(engine.bankedBreakString)")
                                .font(.pomoDigits(12, weight: .bold))
                        }
                        .foregroundStyle(Tokens.kohakuDeep)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Tokens.kohaku.opacity(pillHovered ? 0.4 : 0.22)))
                    }
                    .buttonStyle(.plain)
                    .onHover { pillHovered = $0 }
                    .help("作業を終えて、この長さの休憩を始める（\(settings.combo(for: .takeBreak).display)）")
                    .allowsHitTesting(armed)
                    // スリープを跨いだ印。カプセルを中央から動かさないよう、右に重ねて置く
                    .overlay(alignment: .trailing) { SleepMoon(engine: engine, tipShift: 16).offset(x: 20) }
                } else if engine.phase == .work && engine.activeMode == .pomodoro && engine.isApproachingEnd {
                    // 終わる1分前の予告。パネルに乗せなくても見え、乗せれば押せる
                    PostponePill(engine: engine, compact: true)
                        .allowsHitTesting(armed)
                } else {
                    Color.clear.frame(height: 23)
                }

                Spacer()

                // ホバー時のみ出現する操作列（P1-4）
                // 待機中は常時表示（初見で操作がわかるように）。作業/休憩中はホバー時のみ
                controls
                    .opacity((hovering || engine.phase == .idle) && !(engine.phase == .idle && settings.mode == .clock) ? 1 : 0)
                    .allowsHitTesting(armed)
                    .padding(.bottom, 14)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var controls: some View {
        TimerControlsView(engine: engine, settings: settings)
    }
}

/// フェーズ別の操作ボタン列。パネルと母艦ウィンドウのタイマーカードで共用
/// （状態とロジックは 100% engine 側、ここは表示のみ。large は母艦用の大型ボタン）
struct TimerControlsView: View {
    @ObservedObject var engine: TimerEngine
    @ObservedObject var settings: Settings
    var large = false
    /// 母艦のタイマーカードは独自の「モード＋時間」設定UIを持つので、タイマーの ±5分を重複表示しない
    var hideTimerAdjust = false

    // 母艦（large）は HoverTip の吹き出しを出すので、システムのツールチップ（help）とは二重にしない
    var body: some View {
        // 休憩中だけ4つ並ぶので、パネル（幅196）では間を詰める
        HStack(spacing: large ? 18 : (engine.phase == .breakTime ? 8 : 14)) {
            switch engine.phase {
            case .idle:
                if settings.mode == .clock {
                    EmptyView()
                } else {
                // タイマー選択時は時間の ±5分ボタンを出す（テキスト入力なし原則を維持）
                if settings.mode == .timer && !hideTimerAdjust {
                    CircleButton(symbol: "minus", large: large, accessibilityLabel: "5分減らす") {
                        settings.timerMinutes = max(5, settings.timerMinutes - 5)
                        engine.settingsChanged()
                    }
                    .help(large ? "" : "5分減らす")
                }
                CircleButton(symbol: "play.fill", prominent: true, large: large, accessibilityLabel: settings.mode == .timer ? "タイマーを開始" : "作業を開始", keys: settings.combo(for: .toggle).display) { engine.startWork() }
                    .help(large ? "" : (settings.mode == .timer ? "タイマーを開始" : "作業を開始") + "（\(settings.combo(for: .toggle).display)）")
                if settings.mode == .timer && !hideTimerAdjust {
                    CircleButton(symbol: "plus", large: large, accessibilityLabel: "5分増やす") {
                        settings.timerMinutes = min(120, settings.timerMinutes + 5)
                        engine.settingsChanged()
                    }
                    .help(large ? "" : "5分増やす")
                } else if engine.pendingBreakDuration != nil {
                    CircleButton(symbol: "cup.and.saucer.fill", large: large, accessibilityLabel: "貯めた休憩を開始", keys: settings.combo(for: .takeBreak).display, tipEdge: .leading) { engine.startBreak() }
                        .help(large ? "" : "貯めた休憩を開始（\(settings.combo(for: .takeBreak).display)）")
                }
                }
            case .work:
                CircleButton(symbol: "arrow.counterclockwise", large: large, accessibilityLabel: engine.activeMode == .timer ? "タイマーを止める" : "リセット") { engine.reset() }
                    .help(large ? "" : engine.activeMode == .timer ? "タイマーを止める" : "リセット")
                CircleButton(symbol: engine.isPaused ? "play.fill" : "pause.fill", prominent: true, large: large, accessibilityLabel: engine.isPaused ? "再開" : "一時停止", keys: settings.combo(for: .toggle).display) { engine.togglePause() }
                    .help(large ? "" : (engine.isPaused ? "再開" : "一時停止") + "（\(settings.combo(for: .toggle).display)）")
                // フロー/ポモドーロだけ、作業を終えて休憩へ進める
                if engine.activeMode == .flow || engine.activeMode == .pomodoro {
                    CircleButton(symbol: "cup.and.saucer.fill", large: large, accessibilityLabel: "作業を終えて休憩へ", keys: settings.combo(for: .takeBreak).display, tipEdge: .leading) { engine.finishWork() }
                        .help(large ? "" : "作業を終えて休憩へ（貯めた分だけ休める・\(settings.combo(for: .takeBreak).display)）")
                }
            case .breakTime:
                CircleButton(symbol: "gobackward.minus", large: large, accessibilityLabel: "休憩を5分縮める") { engine.shortenFiveMinutes() }
                    .help(large ? "" : "休憩を5分縮める")
                    .disabled(!engine.canShortenBreak)
                    .opacity(engine.canShortenBreak ? 1 : 0.35)
                CircleButton(symbol: "goforward.plus", large: large, accessibilityLabel: "休憩を5分延長") { engine.extendFiveMinutes() } // +5分（M4）
                    .help(large ? "" : "休憩を5分延長")
                CircleButton(symbol: engine.isPaused ? "play.fill" : "pause.fill", prominent: true, large: large, accessibilityLabel: engine.isPaused ? "再開" : "一時停止", keys: settings.combo(for: .toggle).display) { engine.togglePause() }
                    .help(large ? "" : engine.isPaused ? "再開" : "一時停止")
                CircleButton(symbol: "forward.end.fill", large: large, accessibilityLabel: "休憩をスキップ", tipEdge: .leading) { engine.skipBreak() }       // スキップ（M4）
                    .help(large ? "" : "休憩をスキップ")
            }
        }
    }
}

/// 母艦のボタンに乗せたときの吹き出し。何をするか＋（あれば）同じことができるキー
/// フロー中にスリープを跨いだ印。休憩のカプセルの横に月だけを置き、乗せたときに除いた時間を吹き出しで見せる
/// （黙って数字を操作しない #69。文を出し続けるのはやめた #86）
struct SleepMoon: View {
    @ObservedObject var engine: TimerEngine
    /// 吹き出しの右端を月からどれだけ右へ出すか（パネルは幅が狭いので、右端ぎりぎりまで寄せる）
    var tipShift: CGFloat = 8
    @State private var hovered = false
    #if DEBUG
    /// 確認用の描き出しで、乗せた状態を描く
    nonisolated(unsafe) static var previewTip = false
    #endif

    private var showsTip: Bool {
        #if DEBUG
        if Self.previewTip { return true }
        #endif
        return hovered
    }

    var body: some View {
        if let label = engine.sleepExcludedLabel {
            Image(systemName: "moon.fill")
                .font(.system(size: 11))
                .foregroundStyle(Tokens.sumiSecondary)
                .frame(width: 18, height: 18)
                .contentShape(Rectangle())
                .onHover { hovered = $0 }
                .overlay(alignment: .bottomTrailing) {
                    if showsTip {
                        HoverTip(label: label, keys: nil).fixedSize().offset(x: tipShift, y: -24)
                    }
                }
                .animation(.easeOut(duration: 0.15), value: hovered)
                .accessibilityLabel(label)
        }
    }
}

struct HoverTip: View {
    let label: String
    let keys: String?

    var body: some View {
        HStack(spacing: 8) {
            Text(label)
                .pomoFont(12, weight: .bold)
                .foregroundStyle(Tokens.sumi)
            if let keys {
                KeyCaps(keys: keys)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.white)
                .shadow(color: .black.opacity(0.14), radius: 10, y: 4)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Tokens.line, lineWidth: 1)
        )
    }
}

struct ProgressBar: View {
    let progress: Double
    let active: Bool
    var saturated = false
    var warm: Bool = false

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Tokens.sumi.opacity(0.10))
                Capsule()
                    .fill(warm ? Tokens.kohakuDeep : Tokens.kohaku)
                    .frame(width: max(0, geo.size.width * min(1, progress)))
                    .animation(.easeOut(duration: 0.6), value: warm)
            }
        }
        .opacity(saturated ? 0.35 : (active ? 1 : 0.4))
        .animation(.linear(duration: 0.5), value: progress)
        .animation(.easeOut(duration: Tokens.fadeDuration), value: saturated)
    }
}

struct CircleButton: View {
    let symbol: String
    var prominent = false
    /// 母艦のタイマーカード用の大型スタイル。パネルはデフォルト（false）のまま挙動・見た目とも不変
    var large = false
    var accessibilityLabel: String = ""
    /// 母艦（large）で乗せたときに上へ出す吹き出しのキー。必要な人だけが気づけばよいので、常には出さない #86
    var keys: String? = nil
    /// 吹き出しを出す側。縦の並び（リング・ピル）を隠さないよう横に出す。右端のボタンは窓からはみ出さないよう左に
    var tipEdge: HorizontalEdge = .trailing
    /// 確認用の描き出し（DemoRender）で吹き出しを出したままにする
    var previewTip = false
    let action: () -> Void
    @State private var hovered = false
    @State private var showTip = false
    @State private var tipTask: Task<Void, Never>?

    private var diameter: CGFloat { large ? (prominent ? 56 : 44) : (prominent ? 40 : 32) }
    private var iconSize: CGFloat { large ? (prominent ? 20 : 15) : (prominent ? 15 : 12) }

    var body: some View {
        if large {
            // 母艦: 黒丸の主ボタン＋淡いグレーの副ボタン（Paco の「ダウンロード」と「すべての機能を見る」の組）。
            // 影は主ボタンだけ。ホバーで浮き、押下で沈む
            Button(action: action) {
                label
                    .background(
                        Circle().fill(prominent ? AnyShapeStyle(Tokens.sumi)
                                      : AnyShapeStyle(hovered ? Tokens.line : Tokens.usugumo))
                    )
                    .shadow(
                        color: .black.opacity(prominent ? (hovered ? 0.22 : 0.14) : 0),
                        radius: hovered ? 10 : 6, y: 3
                    )
                    .scaleEffect(hovered ? 1.04 : 1)
                    .animation(.easeOut(duration: 0.15), value: hovered)
            }
            .buttonStyle(PressableButtonStyle())
            .onHover { h in
                hovered = h
                tipTask?.cancel()
                if h {
                    tipTask = Task {
                        try? await Task.sleep(for: .milliseconds(450))
                        guard !Task.isCancelled else { return }
                        showTip = true
                    }
                } else {
                    showTip = false
                }
            }
            // 横に出しつつ、少し上へ持ち上げて隣のボタンに被せない。
            // 吹き出しの幅は分からないので、ボタンの幅ぶんの空きと並べて押し出す
            .overlay(alignment: tipEdge == .trailing ? .topLeading : .topTrailing) {
                if showTip || previewTip, !accessibilityLabel.isEmpty {
                    HStack(spacing: 0) {
                        if tipEdge == .trailing { Color.clear.frame(width: diameter + 4) }
                        HoverTip(label: accessibilityLabel, keys: keys)
                        if tipEdge == .leading { Color.clear.frame(width: diameter + 4) }
                    }
                    .fixedSize()
                    // 吹き出しの下端が隣の（大きい）主ボタンの上端より上に来る高さ
                    .offset(y: prominent ? -30 : -42)
                    .transition(.opacity)
                    .allowsHitTesting(false)
                }
            }
            .animation(.easeOut(duration: 0.15), value: showTip)
            .zIndex(showTip || previewTip ? 1 : 0)
            .accessibilityLabel(accessibilityLabel)
        } else {
            Button(action: action) {
                label
                    .background(
                        // 副ボタンは半透明の白ガラス玉、主ボタンだけ墨で焦点を作る
                        Circle().fill(prominent ? AnyShapeStyle(Tokens.sumi) : AnyShapeStyle(Color.white.opacity(hovered ? 0.8 : 0.55)))
                    )
                    .overlay(Circle().strokeBorder(.white.opacity(prominent ? 0 : 0.5), lineWidth: 0.8))
            }
            .buttonStyle(.plain)
            .onHover { hovered = $0 }
            .accessibilityLabel(accessibilityLabel)
        }
    }

    private var label: some View {
        Image(systemName: symbol)
            .font(.system(size: iconSize, weight: .semibold))
            .foregroundStyle(prominent ? Color.white : Tokens.sumiButton)
            .frame(width: diameter, height: diameter)
            // アイコン差し替え（再生⇄一時停止）のクロスフェードは母艦のみ。パネルは従来どおり
            .contentTransition(large ? .symbolEffect(.replace) : .identity)
    }
}

/// 押下で静かに沈むボタンスタイル（跳ねない）
struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// ポモドーロの終わる1分前に出る「あと5分」（#86）。押すと作業が5分延びる
struct PostponePill: View {
    @ObservedObject var engine: TimerEngine
    var compact = false
    @State private var hovered = false

    var body: some View {
        Button { engine.postponeFiveMinutes() } label: {
            HStack(spacing: 5) {
                Text("まもなく休憩")
                    .foregroundStyle(Tokens.sumiSecondary)
                Text("あと5分")
                    .foregroundStyle(Tokens.kohakuDeep)
            }
            .pomoFont(compact ? 11.5 : 12, weight: .bold)
            .padding(.horizontal, compact ? 10 : 12)
            .padding(.vertical, compact ? 4 : 6)
            .background(Capsule().fill(Tokens.kohaku.opacity(hovered ? 0.3 : 0.16)))
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .help("作業を5分延ばす")
        .transition(.opacity)
    }
}
