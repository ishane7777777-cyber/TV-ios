import SwiftUI
import AVFoundation
import Combine
import UIKit

// MARK: - 横竖屏控制

enum OrientationLock {
    static var allowsLandscape = false
}

enum OrientationHelper {
    /// 进入横屏全屏
    static func enterLandscape() {
        OrientationLock.allowsLandscape = true
        apply(.landscapeRight)
    }

    /// 进入竖屏全屏（短剧多为 9:16 竖屏内容）
    static func enterPortrait() {
        OrientationLock.allowsLandscape = false
        apply(.portrait)
    }

    /// 退出全屏，恢复竖屏
    static func exitToPortrait() {
        OrientationLock.allowsLandscape = false
        apply(.portrait)
    }

    /// 切换横竖屏，返回切换后的状态（true = 横屏）。
    @discardableResult
    static func toggle(landscape: Bool) -> Bool {
        if landscape {
            OrientationLock.allowsLandscape = true
            apply(.landscapeRight)
        } else {
            OrientationLock.allowsLandscape = false
            apply(.portrait)
        }
        return landscape
    }

    private static func apply(_ orientation: UIInterfaceOrientation) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            UIDevice.current.setValue(orientation.rawValue, forKey: "orientation")
            UIViewController.attemptRotationToDeviceOrientation()
        }
    }
}

// MARK: - 播放引擎

final class PlayerEngine: ObservableObject {
    let player = AVPlayer()

    @Published private(set) var currentTime: Double = 0
    @Published private(set) var duration: Double = 0
    @Published private(set) var isPlaying = false
    @Published private(set) var rate: Double = 1.0
    @Published var volume: Double = 1 {
        didSet { player.volume = Float(volume) }
    }

    @Published private(set) var title: String = ""
    @Published private(set) var episodeLabel: String = ""
    @Published private(set) var episodeIndex: Int = 0
    @Published private(set) var hasPrev = false
    @Published private(set) var hasNext = false

    private var timeObserver: Any?

    init() {
        player.actionAtItemEnd = .pause
        player.volume = 1
        let interval = CMTime(seconds: 0.4, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            guard let self = self else { return }
            let seconds = time.seconds
            self.currentTime = (seconds.isFinite && seconds > 0) ? seconds : 0
            let total = self.player.currentItem?.duration.seconds ?? 0
            self.duration = (total.isFinite && total > 0) ? total : 0
            let playing = self.player.rate > 0
            if playing != self.isPlaying { self.isPlaying = playing }
        }
    }

    deinit {
        if let timeObserver = timeObserver {
            player.removeTimeObserver(timeObserver)
        }
    }

    func load(url: URL, startAt: Double, index: Int, title: String, episodeLabel: String, hasPrev: Bool, hasNext: Bool) {
        self.title = title
        self.episodeLabel = episodeLabel
        self.episodeIndex = index
        self.hasPrev = hasPrev
        self.hasNext = hasNext

        let item = AVPlayerItem(url: url)
        player.replaceCurrentItem(with: item)
        if startAt > 5 {
            let target = CMTime(seconds: startAt, preferredTimescale: 600)
            player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
        }
        player.play()
        if rate != 1.0 {
            player.rate = Float(rate)
        }
        isPlaying = true
        currentTime = max(0, startAt)
        duration = 0
    }

    func play() {
        if rate == 1.0 {
            player.play()
        } else {
            player.rate = Float(rate)
        }
        isPlaying = true
    }

    func pause() {
        player.pause()
        isPlaying = false
    }

    func toggle() {
        if isPlaying { pause() } else { play() }
    }

    func setRate(_ value: Double) {
        rate = value
        if isPlaying {
            player.rate = Float(value)
        }
    }

    func seek(to seconds: Double) {
        guard seconds.isFinite else { return }
        let target = CMTime(seconds: max(0, seconds), preferredTimescale: 600)
        player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
        currentTime = max(0, seconds)
    }

    func stop() {
        player.pause()
        player.replaceCurrentItem(with: nil)
        isPlaying = false
        currentTime = 0
        duration = 0
    }

    func snapshot() -> (progress: Double, duration: Double) {
        let current = player.currentTime().seconds
        let total = player.currentItem?.duration.seconds ?? 0
        let safeCurrent = current.isFinite ? current : 0
        let safeTotal = total.isFinite ? total : 0
        return (max(0, safeCurrent), max(0, safeTotal))
    }
}

// MARK: - 视频画面

final class PlayerLayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

struct VideoSurface: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerLayerView {
        let view = PlayerLayerView()
        view.backgroundColor = .black
        view.playerLayer.videoGravity = .resizeAspect
        view.playerLayer.player = player
        return view
    }

    func updateUIView(_ uiView: PlayerLayerView, context: Context) {
        if uiView.playerLayer.player !== player {
            uiView.playerLayer.player = player
        }
    }
}

// MARK: - 播放窗口（内嵌 / 全屏共用）

struct PlayerPane: View {
    @ObservedObject var engine: PlayerEngine
    var isFullscreen = false
    var onClose: (() -> Void)? = nil
    var onShowEpisodes: (() -> Void)? = nil
    var onToggleFullscreen: () -> Void = {}
    var onToggleOrientation: (() -> Void)? = nil
    var onPrev: (() -> Void)? = nil
    var onNext: (() -> Void)? = nil

    @State private var dragValue: Double? = nil
    @State private var controlsVisible = true
    @State private var hideTask: DispatchWorkItem?

    var body: some View {
        ZStack {
            Color.black
            VideoSurface(player: engine.player)

            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { toggleControls() }

            VStack(spacing: 0) {
                if isFullscreen {
                    topBar
                }
                Spacer(minLength: 0)
                controlBar
            }
            .opacity(controlsVisible ? 1 : 0)
            .allowsHitTesting(controlsVisible)
        }
        .onAppear { scheduleAutoHide() }
        .onDisappear { cancelAutoHide() }
    }

    // MARK: 控制条自动隐藏

    private func scheduleAutoHide() {
        cancelAutoHide()
        let task = DispatchWorkItem {
            withAnimation(.easeInOut(duration: 0.25)) {
                controlsVisible = false
            }
        }
        hideTask = task
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5, execute: task)
    }

    private func cancelAutoHide() {
        hideTask?.cancel()
        hideTask = nil
    }

    private func toggleControls() {
        if controlsVisible {
            cancelAutoHide()
            withAnimation(.easeInOut(duration: 0.25)) { controlsVisible = false }
        } else {
            withAnimation(.easeInOut(duration: 0.2)) { controlsVisible = true }
            scheduleAutoHide()
        }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            if let onClose = onClose {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 32, height: 32)
                        .background(Color.black.opacity(0.45))
                        .clipShape(Circle())
                }
                .buttonStyle(PlainButtonStyle())
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(engine.title.isEmpty ? "正在播放" : engine.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text(engine.episodeLabel)
                    .font(.system(size: 9))
                    .foregroundColor(.white.opacity(0.6))
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            if isFullscreen, let onToggleOrientation = onToggleOrientation {
                Button(action: onToggleOrientation) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 32, height: 28)
                        .background(Color.white.opacity(0.14))
                        .clipShape(Capsule())
                }
                .buttonStyle(PlainButtonStyle())
            }

            if isFullscreen, let onShowEpisodes = onShowEpisodes {
                Button(action: onShowEpisodes) {
                    HStack(spacing: 4) {
                        Image(systemName: "list.bullet")
                            .font(.system(size: 10, weight: .bold))
                        Text("选集")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(Color.white.opacity(0.14))
                    .clipShape(Capsule())
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            LinearGradient(colors: [Color.black.opacity(0.7), .clear], startPoint: .top, endPoint: .bottom)
        )
    }

    private var controlBar: some View {
        VStack(spacing: 4) {
            Slider(
                value: Binding(
                    get: { dragValue ?? engine.currentTime },
                    set: { dragValue = $0 }
                ),
                in: 0...max(engine.duration, 1),
                onEditingChanged: { editing in
                    if editing {
                        cancelAutoHide()
                    } else {
                        if let value = dragValue {
                            engine.seek(to: value)
                            dragValue = nil
                        }
                        scheduleAutoHide()
                    }
                }
            )
            .accentColor(Theme.cyan)

            HStack(spacing: 7) {
                iconButton(engine.isPlaying ? "pause.fill" : "play.fill") {
                    engine.toggle()
                }

                iconButton("backward.end.fill", enabled: engine.hasPrev) {
                    onPrev?()
                }

                iconButton("forward.end.fill", enabled: engine.hasNext) {
                    onNext?()
                }

                Text("\(format(engine.currentTime)) / \(format(engine.duration))")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundColor(.white.opacity(0.75))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                speedMenu

                Spacer(minLength: 2)

                Image(systemName: volumeIcon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white.opacity(0.75))

                Slider(value: $engine.volume, in: 0...1, onEditingChanged: { editing in
                    if editing { cancelAutoHide() } else { scheduleAutoHide() }
                })
                    .frame(width: 44)
                    .accentColor(Theme.cyan)

                iconButton(isFullscreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right") {
                    onToggleFullscreen()
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .padding(.bottom, 10)
        .background(
            LinearGradient(colors: [.clear, Color.black.opacity(0.82)], startPoint: .top, endPoint: .bottom)
        )
    }

    private func iconButton(_ name: String, enabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(enabled ? .white : .white.opacity(0.28))
                .frame(width: 30, height: 30)
        }
        .buttonStyle(PlainButtonStyle())
        .disabled(!enabled)
    }

    private var speedMenu: some View {
        Menu {
            ForEach(PlayerPane.speeds, id: \.self) { value in
                Button(action: { engine.setRate(value) }) {
                    if engine.rate == value {
                        Label(speedLabel(value), systemImage: "checkmark")
                    } else {
                        Text(speedLabel(value))
                    }
                }
            }
        } label: {
            Text(speedLabel(engine.rate))
                .font(.system(size: 9, weight: .bold))
                .foregroundColor(.white.opacity(0.9))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: 34, height: 26)
                .background(Color.white.opacity(0.14))
                .cornerRadius(7)
        }
    }

    static let speeds: [Double] = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0]

    private func speedLabel(_ value: Double) -> String {
        if value == 1.0 { return "1.0x" }
        if value == 2.0 { return "2.0x" }
        if value == 1.5 { return "1.5x" }
        if value == 0.75 { return "0.75x" }
        return String(format: "%.1fx", value)
    }

    private var volumeIcon: String {
        if engine.volume <= 0.01 { return "speaker.slash.fill" }
        if engine.volume < 0.4 { return "speaker.wave.1.fill" }
        if engine.volume < 0.8 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }

    private func format(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "00:00" }
        let total = Int(seconds)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%02d:%02d", minutes, secs)
    }
}

// MARK: - 横屏全屏播放

struct FullscreenPlayerView: View {
    @ObservedObject var engine: PlayerEngine
    var episodes: [Episode]
    var isShortDrama: Bool = false
    var onPrev: () -> Void
    var onNext: () -> Void
    var onSelect: (Int) -> Void
    var onClose: () -> Void

    @State private var showEpisodes = false
    @State private var landscape: Bool = true

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            PlayerPane(
                engine: engine,
                isFullscreen: true,
                onClose: onClose,
                onShowEpisodes: { withAnimation(.easeInOut(duration: 0.2)) { showEpisodes = true } },
                onToggleFullscreen: onClose,
                onToggleOrientation: {
                    landscape = OrientationHelper.toggle(landscape: !landscape)
                },
                onPrev: onPrev,
                onNext: onNext
            )

            if showEpisodes {
                FullscreenEpisodePicker(
                    episodes: episodes,
                    currentIndex: engine.episodeIndex,
                    onSelect: { index in
                        withAnimation(.easeInOut(duration: 0.2)) { showEpisodes = false }
                        if index != engine.episodeIndex {
                            onSelect(index)
                        }
                    },
                    onDismiss: { withAnimation(.easeInOut(duration: 0.2)) { showEpisodes = false } }
                )
            }
        }
        .statusBar(hidden: true)
        .preferredColorScheme(.dark)
        .onAppear {
            // 短剧默认竖屏，其余默认横屏
            landscape = !isShortDrama
            if isShortDrama {
                OrientationHelper.enterPortrait()
            } else {
                OrientationHelper.enterLandscape()
            }
        }
    }
}

// MARK: - 全屏选集浮窗

struct FullscreenEpisodePicker: View {
    let episodes: [Episode]
    let currentIndex: Int
    var onSelect: (Int) -> Void
    var onDismiss: () -> Void

    var body: some View {
        ZStack(alignment: .trailing) {
            Color.black.opacity(0.55)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Text("选集")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                    Text("共 \(episodes.count) 集")
                        .font(.system(size: 10))
                        .foregroundColor(.white.opacity(0.55))
                    Spacer()
                    Button(action: onDismiss) {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white.opacity(0.8))
                            .frame(width: 30, height: 30)
                            .background(Color.white.opacity(0.1))
                            .clipShape(Circle())
                    }
                    .buttonStyle(PlainButtonStyle())
                }

                ScrollView(showsIndicators: false) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                        ForEach(episodes) { episode in
                            Button(action: {
                                if episode.index == currentIndex {
                                    onDismiss()
                                } else {
                                    onSelect(episode.index)
                                }
                            }) {
                                Text(String(format: "%02d", episode.index + 1))
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(episode.index == currentIndex ? Color(hex: 0x06121A) : .white)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 38)
                                    .background(
                                        Group {
                                            if episode.index == currentIndex {
                                                Theme.gradient
                                            } else {
                                                Color.white.opacity(0.08)
                                            }
                                        }
                                    )
                                    .cornerRadius(9)
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                    }
                }
            }
            .padding(16)
            .frame(width: 360)
            .frame(maxHeight: .infinity)
            .background(Theme.panel.opacity(0.97))
            .overlay(
                Rectangle()
                    .fill(Theme.line)
                    .frame(width: 0.5),
                alignment: .leading
            )
            .transition(.move(edge: .trailing))
        }
    }
}
