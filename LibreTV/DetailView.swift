import SwiftUI
import AVFoundation
import Combine

struct DetailView: View {
    @EnvironmentObject private var store: AppStore

    let initial: SearchItem
    let alternatives: [SearchItem]

    @State private var selectedSourceKey: String
    @State private var detail: VideoDetail?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var selectedEpisode: Int
    @State private var expanded = false
    @StateObject private var engine = PlayerEngine()
    @State private var playingIndex: Int?
    @State private var isFullscreen = false

    private let progressTimer = Timer.publish(every: 15, on: .main, in: .common).autoconnect()

    init(initial: SearchItem, alternatives: [SearchItem], initialEpisode: Int? = nil) {
        self.initial = initial
        self.alternatives = alternatives.isEmpty ? [initial] : alternatives
        _selectedSourceKey = State(initialValue: initial.sourceKey)
        _selectedEpisode = State(initialValue: initialEpisode ?? 0)
    }

    private var currentItem: SearchItem {
        alternatives.first { $0.sourceKey == selectedSourceKey } ?? initial
    }

    private var episodes: [Episode] {
        detail?.episodeList ?? []
    }

    private var info: VideoInfo? {
        detail?.videoInfo
    }

    var body: some View {
        ZStack(alignment: .top) {
            AppBackground()
            VStack(spacing: 0) {
                if playingEpisode != nil {
                    playerArea
                }
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        if playingEpisode == nil {
                            heroBlock
                        }
                        infoBlock
                        if isLoading {
                            LoadingStateView(text: "正在获取播放地址")
                        } else if let error = errorMessage {
                            MessageStateView(
                                icon: "exclamationmark.triangle",
                                title: "详情加载失败",
                                message: error,
                                actionTitle: "重试",
                                action: { Task { await loadDetail() } }
                            )
                        } else {
                            sourcePicker
                            episodeSection
                            synopsisBlock
                            castBlock
                        }
                        Text("片源来自 \(currentItem.sourceName)，本应用仅聚合公开接口")
                            .font(.system(size: 10))
                            .foregroundColor(Theme.sub2)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 4)
                    }
                    .padding(.bottom, 24)
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarHidden(false)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(currentItem.name)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Theme.text)
                    .lineLimit(1)
            }
        }
        .safeAreaInset(edge: .bottom) {
            bottomBar
        }
        .task { await loadDetail() }
        .onDisappear {
            guard !isFullscreen else { return }
            saveProgress()
            engine.pause()
        }
        .onReceive(progressTimer) { _ in
            saveProgress()
        }
        .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime)) { note in
            guard let finished = note.object as? AVPlayerItem,
                  finished === engine.player.currentItem else { return }
            if hasNextEpisode {
                playNext()
            } else {
                saveProgress()
            }
        }
        .fullScreenCover(isPresented: $isFullscreen, onDismiss: {
            OrientationHelper.exitToPortrait()
        }) {
            FullscreenPlayerView(
                engine: engine,
                episodes: episodes,
                isShortDrama: LatestFeed.categoryOf(currentItem.typeName) == "short",
                onPrev: { playPrev() },
                onNext: { playNext() },
                onSelect: { index in startPlayback(index) },
                onClose: { isFullscreen = false }
            )
        }
    }

    // MARK: 顶部播放区

    private var playerArea: some View {
        PlayerPane(
            engine: engine,
            isFullscreen: false,
            onClose: nil,
            onToggleFullscreen: { isFullscreen = true },
            onPrev: { playPrev() },
            onNext: { playNext() }
        )
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Theme.line, lineWidth: 1)
        )
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .padding(.bottom, 4)
    }

    // MARK: 头图

    private var heroBlock: some View {
        ZStack(alignment: .bottomLeading) {
            RemoteImage(urlString: currentItem.pic)
                .frame(height: 250)
                .frame(maxWidth: .infinity)
            LinearGradient(
                colors: [
                    Color(hex: 0x04060A).opacity(0.05),
                    Color(hex: 0x04060A).opacity(0.30),
                    Theme.bg
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            HStack(alignment: .bottom, spacing: 14) {
                RemoteImage(urlString: currentItem.pic)
                    .frame(width: 96, height: 138)
                    .cornerRadius(12)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.white.opacity(0.2), lineWidth: 1)
                    )
                    .shadow(color: Color.black.opacity(0.7), radius: 16, x: 0, y: 10)

                VStack(alignment: .leading, spacing: 7) {
                    Text(currentItem.name)
                        .font(.system(size: 22, weight: .heavy))
                        .foregroundColor(.white)
                        .lineLimit(2)
                    Text(currentItem.metaLine.isEmpty ? "影视资源" : currentItem.metaLine)
                        .font(.system(size: 11))
                        .foregroundColor(Color(hex: 0xC9D3E2))
                    HStack(spacing: 6) {
                        if let remarks = currentItem.remarks, !remarks.isEmpty {
                            metaBadge(remarks, color: Theme.gold)
                        }
                        metaBadge("\(alternatives.count) 个源", color: Theme.cyan)
                        metaBadge("HLS", color: Color(hex: 0xB6A4FF))
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 2)
        }
    }

    private func metaBadge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 9, weight: .semibold))
            .foregroundColor(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(color.opacity(0.14))
            .overlay(
                RoundedRectangle(cornerRadius: 5)
                    .stroke(color.opacity(0.4), lineWidth: 1)
            )
            .cornerRadius(5)
    }

    // MARK: 信息与按钮

    private var infoBlock: some View {
        VStack(alignment: .leading, spacing: 14) {
            PrimaryActionButton(
                title: episodes.isEmpty ? "暂无可用剧集" : playTitle,
                icon: "play.fill"
            ) {
                guard !episodes.isEmpty else { return }
                startPlayback(selectedEpisode)
            }
            .opacity(episodes.isEmpty ? 0.45 : 1)

            HStack(spacing: 10) {
                Button(action: { store.toggleFavorite(currentItem) }) {
                    HStack(spacing: 6) {
                        Image(systemName: store.isFavorite(currentItem) ? "heart.fill" : "heart")
                            .font(.system(size: 13, weight: .semibold))
                        Text(store.isFavorite(currentItem) ? "已收藏" : "收藏")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundColor(store.isFavorite(currentItem) ? Theme.pink : Theme.text)
                    .frame(maxWidth: .infinity)
                    .frame(height: 42)
                    .background(Color.white.opacity(0.06))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Theme.line, lineWidth: 1)
                    )
                    .cornerRadius(12)
                }
                .buttonStyle(PlainButtonStyle())

                HStack(spacing: 6) {
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.system(size: 12, weight: .semibold))
                    Text(currentItem.sourceName)
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundColor(Theme.sub)
                .padding(.horizontal, 14)
                .frame(height: 42)
                .background(Color.white.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Theme.line, lineWidth: 1)
                )
                .cornerRadius(12)
            }
        }
        .padding(.horizontal, 18)
    }

    private var playTitle: String {
        if episodes.isEmpty { return "暂无可用剧集" }
        return "播放 · 第 \(min(selectedEpisode + 1, episodes.count)) 集"
    }

    // MARK: 数据源切换

    private var sourcePicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "播放线路")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(alternatives) { item in
                        Button(action: {
                            guard item.sourceKey != selectedSourceKey else { return }
                            saveProgress()
                            engine.stop()
                            playingIndex = nil
                            selectedSourceKey = item.sourceKey
                            Task { await loadDetail() }
                        }) {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(item.sourceKey == selectedSourceKey ? Color(hex: 0x06121A) : Theme.sub2)
                                    .frame(width: 5, height: 5)
                                Text(item.sourceName)
                                    .font(.system(size: 11, weight: item.sourceKey == selectedSourceKey ? .bold : .medium))
                            }
                            .foregroundColor(item.sourceKey == selectedSourceKey ? Color(hex: 0x06121A) : Color(hex: 0xAEB8C8))
                            .padding(.horizontal, 13)
                            .frame(height: 32)
                            .background(
                                Group {
                                    if item.sourceKey == selectedSourceKey {
                                        Theme.gradient
                                    } else {
                                        Color.white.opacity(0.055)
                                    }
                                }
                            )
                            .overlay(
                                Capsule().stroke(item.sourceKey == selectedSourceKey ? Color.clear : Theme.line, lineWidth: 1)
                            )
                            .clipShape(Capsule())
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
            }
        }
        .padding(.horizontal, 18)
    }

    // MARK: 选集

    @ViewBuilder
    private var episodeSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("选集")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(Theme.text)
                Text("共 \(episodes.count) 集")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.sub)
                Spacer()
                if let remarks = currentItem.remarks, !remarks.isEmpty {
                    Text(remarks)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(Theme.cyan)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Theme.cyan.opacity(0.12))
                        .cornerRadius(6)
                }
            }

            if episodes.isEmpty {
                MessageStateView(
                    icon: "film",
                    title: "该源暂无播放地址",
                    message: "可以尝试切换上方的其他播放线路"
                )
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                    ForEach(episodes) { episode in
                        Button(action: { startPlayback(episode.index) }) {
                            VStack(spacing: 2) {
                                Text(String(format: "%02d", episode.index + 1))
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(episode.index == activeEpisodeIndex ? Color(hex: 0x06121A) : Theme.text)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 38)
                            .background(
                                Group {
                                    if episode.index == activeEpisodeIndex {
                                        Theme.gradient
                                    } else {
                                        Theme.card
                                    }
                                }
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 9)
                                    .stroke(episode.index == activeEpisodeIndex ? Color.clear : Theme.line, lineWidth: 1)
                            )
                            .cornerRadius(9)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
            }
        }
        .padding(.horizontal, 18)
    }

    // MARK: 简介

    @ViewBuilder
    private var synopsisBlock: some View {
        if let desc = info?.cleanDesc, !desc.isEmpty {
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Text("简介")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(Theme.text)
                    Spacer()
                    Button(action: { withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() } }) {
                        HStack(spacing: 3) {
                            Text(expanded ? "收起" : "展开")
                            Image(systemName: expanded ? "chevron.up" : "chevron.down")
                                .font(.system(size: 9, weight: .semibold))
                        }
                        .font(.system(size: 11))
                        .foregroundColor(Theme.sub)
                    }
                }
                Text(desc)
                    .font(.system(size: 12))
                    .foregroundColor(Color(hex: 0xAEB8C8))
                    .lineSpacing(6)
                    .lineLimit(expanded ? nil : 4)
            }
            .padding(.horizontal, 18)
        }
    }

    // MARK: 演职人员

    @ViewBuilder
    private var castBlock: some View {
        VStack(alignment: .leading, spacing: 9) {
            if let director = info?.director, !director.isEmpty {
                castLine(title: "导演", value: director)
            }
            if let actor = info?.actor, !actor.isEmpty {
                castLine(title: "主演", value: actor)
            }
        }
        .padding(.horizontal, 18)
    }

    private func castLine(title: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(Theme.sub2)
                .frame(width: 32, alignment: .leading)
            Text(value)
                .font(.system(size: 11))
                .foregroundColor(Theme.sub)
                .lineLimit(3)
            Spacer(minLength: 0)
        }
    }

    // MARK: 底部操作条

    private var bottomBar: some View {
        HStack(spacing: 12) {
            Button(action: { store.toggleFavorite(currentItem) }) {
                Image(systemName: store.isFavorite(currentItem) ? "heart.fill" : "heart")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(store.isFavorite(currentItem) ? Theme.pink : Theme.text)
                    .frame(width: 48, height: 46)
                    .background(Color.white.opacity(0.06))
                    .overlay(
                        RoundedRectangle(cornerRadius: 13)
                            .stroke(Theme.line, lineWidth: 1)
                    )
                    .cornerRadius(13)
            }
            .buttonStyle(PlainButtonStyle())

            PrimaryActionButton(title: episodes.isEmpty ? "暂无可用剧集" : playTitle) {
                guard !episodes.isEmpty else { return }
                startPlayback(selectedEpisode)
            }
            .opacity(episodes.isEmpty ? 0.5 : 1)
        }
        .padding(.horizontal, 18)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(
            Theme.bg.opacity(0.94)
                .overlay(Rectangle().fill(Theme.line).frame(height: 0.5), alignment: .top)
        )
    }

    // MARK: 播放控制

    private var playingEpisode: Episode? {
        guard let index = playingIndex else { return nil }
        return episodes.first { $0.index == index }
    }

    private var activeEpisodeIndex: Int {
        playingIndex ?? selectedEpisode
    }

    private var hasNextEpisode: Bool {
        guard let index = playingIndex else { return false }
        return episodes.contains { $0.index > index }
    }

    private func startPlayback(_ index: Int) {
        if playingIndex == index {
            engine.toggle()
            return
        }
        guard let episode = episodes.first(where: { $0.index == index }),
              let url = URL(string: episode.url) else { return }

        saveProgress()
        selectedEpisode = index
        playingIndex = index

        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)

        engine.load(
            url: url,
            startAt: startPosition(for: index),
            index: index,
            title: currentItem.name,
            episodeLabel: "\(episode.title) · \(currentItem.sourceName)",
            hasPrev: episodes.contains { $0.index < index },
            hasNext: episodes.contains { $0.index > index }
        )
    }

    private func playPrev() {
        guard let index = playingIndex,
              let prev = episodes.last(where: { $0.index < index }) else { return }
        startPlayback(prev.index)
    }

    private func playNext() {
        guard let index = playingIndex,
              let next = episodes.first(where: { $0.index > index }) else { return }
        startPlayback(next.index)
    }

    private func saveProgress() {
        guard let index = playingIndex else { return }
        let snap = engine.snapshot()
        guard snap.duration > 0 else { return }
        store.recordProgress(
            item: currentItem,
            episodeIndex: index,
            progress: snap.progress,
            duration: snap.duration
        )
    }

    // MARK: 数据

    private func startPosition(for episodeIndex: Int) -> Double {
        guard let entry = store.historyEntry(for: currentItem),
              entry.episodeIndex == episodeIndex else { return 0 }
        return entry.progress
    }

    @MainActor
    private func loadDetail() async {
        guard let source = store.source(forKey: currentItem.sourceKey) else {
            isLoading = false
            errorMessage = "该数据源已被删除，请返回重新选择"
            return
        }
        isLoading = true
        errorMessage = nil
        do {
            let result = try await APIClient.shared.detail(item: currentItem, source: source)
            detail = result
            let count = result.episodeList.count
            if count > 0 && selectedEpisode >= count {
                selectedEpisode = count - 1
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
}
