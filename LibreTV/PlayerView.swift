import SwiftUI
import AVKit
import AVFoundation
import Combine

final class PlayerEngine: ObservableObject {
    let player: AVPlayer
    private let startAt: Double

    init(url: URL?, startAt: Double) {
        self.startAt = startAt
        if let url = url {
            player = AVPlayer(url: url)
        } else {
            player = AVPlayer()
        }
        player.allowsExternalPlayback = true
        player.usesExternalPlaybackWhileExternalScreenIsActive = true
    }

    func play() {
        player.play()
        if startAt > 5 {
            let target = CMTime(seconds: startAt, preferredTimescale: 600)
            player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
        }
    }

    func pause() {
        player.pause()
    }

    func snapshot() -> (progress: Double, duration: Double) {
        let current = player.currentTime().seconds
        let total = player.currentItem?.duration.seconds ?? 0
        let safeCurrent = current.isFinite ? current : 0
        let safeTotal = total.isFinite ? total : 0
        return (max(0, safeCurrent), max(0, safeTotal))
    }
}

struct PlayerScreen: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.presentationMode) private var presentationMode

    let item: SearchItem
    let episode: Episode
    @StateObject private var engine: PlayerEngine
    @State private var showChrome = true

    private let timer = Timer.publish(every: 15, on: .main, in: .common).autoconnect()

    init(item: SearchItem, episode: Episode, startAt: Double) {
        self.item = item
        self.episode = episode
        _engine = StateObject(wrappedValue: PlayerEngine(
            url: URL(string: episode.url),
            startAt: startAt
        ))
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VideoPlayer(player: engine.player)
                .ignoresSafeArea()
                .onTapGesture { withAnimation(.easeInOut(duration: 0.2)) { showChrome.toggle() } }

            if showChrome {
                VStack {
                    HStack(spacing: 12) {
                        Button(action: close) {
                            Image(systemName: "xmark")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 36, height: 36)
                                .background(Color.black.opacity(0.55))
                                .clipShape(Circle())
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            Text("\(episode.title) · \(item.sourceName)")
                                .font(.system(size: 10))
                                .foregroundColor(Color.white.opacity(0.65))
                                .lineLimit(1)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                    Spacer()

                    HStack {
                        Text("HLS 直连播放")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(Color.white.opacity(0.55))
                        Spacer()
                        Text("每 15 秒自动记录进度")
                            .font(.system(size: 10))
                            .foregroundColor(Color.white.opacity(0.45))
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 26)
                }
                .background(
                    VStack {
                        LinearGradient(colors: [Color.black.opacity(0.65), .clear], startPoint: .top, endPoint: .bottom)
                            .frame(height: 130)
                        Spacer()
                        LinearGradient(colors: [.clear, Color.black.opacity(0.55)], startPoint: .top, endPoint: .bottom)
                            .frame(height: 100)
                    }
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                )
            }
        }
        .statusBar(hidden: true)
        .onAppear {
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
            try? AVAudioSession.sharedInstance().setActive(true)
            engine.play()
        }
        .onDisappear { saveProgress() }
        .onReceive(timer) { _ in saveProgress() }
    }

    private func saveProgress() {
        let snap = engine.snapshot()
        guard snap.duration > 0 else { return }
        store.recordProgress(
            item: item,
            episodeIndex: episode.index,
            progress: snap.progress,
            duration: snap.duration
        )
    }

    private func close() {
        engine.pause()
        saveProgress()
        presentationMode.wrappedValue.dismiss()
    }
}
