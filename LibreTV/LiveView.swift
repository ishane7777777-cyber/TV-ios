import SwiftUI
import AVKit

// MARK: - 直播页状态（iOS 15 兼容，不使用 iOS 16+ API）

@MainActor
final class LiveViewModel: ObservableObject {
    @Published var channels: [LiveChannel] = []
    @Published var groups: [LiveGroup] = []
    @Published var group: String = "cctv"
    @Published var query: String = ""
    @Published var channelId: String = UserDefaults.standard.string(forKey: "mytv.live.last.v1") ?? "cctv1"
    @Published var lineIndex: Int = 0
    @Published var epg: LiveEpgResponse?
    @Published var loading: Bool = true
    @Published var probing: Bool = false
    @Published var errorMessage: String = ""
    @Published var player: AVPlayer?

    private var epgCache: [String: LiveEpgResponse] = [:]
    private var statusObserver: NSKeyValueObservation?

    var currentChannel: LiveChannel? {
        channels.first { $0.id == channelId }
    }

    var usableLines: [LiveLine] {
        let lines = currentChannel?.lineList ?? []
        let ok = lines.filter { ($0.state ?? "unknown") != "fail" }
        return ok.isEmpty ? lines : ok
    }

    var currentLine: LiveLine? {
        let lines = usableLines
        guard lineIndex < lines.count else { return nil }
        return lines[lineIndex]
    }

    var lineLabel: String {
        let lines = usableLines
        if lines.isEmpty { return "暂无线路" }
        var text = "线路 \(lineIndex + 1)/\(lines.count)"
        if let kbps = currentLine?.kbps, kbps > 0 {
            text += String(format: " · %.1f Mbps", Double(kbps) / 1000.0)
        }
        return text
    }

    var groupOptions: [(id: String, name: String)] {
        if groups.isEmpty {
            return [("cctv", "央视"), ("sat", "卫视"), ("province", "省级"), ("city", "地市"), ("sports", "体育")]
        }
        return groups.map { (id: $0.id, name: $0.name) }
    }

    var visibleChannels: [LiveChannel] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: " ", with: "")
        return channels.filter { ch in
            let inGroup = group == "all" || ch.groupList.contains(group)
            let hay = "\(ch.name) \(ch.shortName ?? "") \(ch.id)".lowercased()
                .replacingOccurrences(of: "-", with: "")
                .replacingOccurrences(of: " ", with: "")
            return inGroup && (q.isEmpty || hay.contains(q))
        }
    }

    func load() async {
        loading = true
        errorMessage = ""
        do {
            let data = try await APIClient.shared.fetchLiveChannels()
            let list = data.channels ?? []
            if !list.isEmpty {
                channels = list
                groups = data.groups ?? []
                probing = data.probing ?? false
                if !list.contains(where: { $0.id == channelId }) {
                    let saved = UserDefaults.standard.string(forKey: "mytv.live.last.v1") ?? "cctv1"
                    channelId = list.first(where: { $0.id == saved })?.id ?? list[0].id
                    lineIndex = 0
                }
                if lineIndex >= usableLines.count { lineIndex = 0 }
                await loadEpg(channelId)
                play()
            }
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "频道加载失败"
        }
        loading = false
    }

    func loadEpg(_ id: String) async {
        if let cached = epgCache[id] {
            epg = cached
            return
        }
        do {
            let data = try await APIClient.shared.fetchLiveEpg(id)
            epgCache[id] = data
            if channelId == id { epg = data }
        } catch {
            if channelId == id && epg?.channelId != id {
                epg = LiveEpgResponse(channelId: id, programs: [], current: nil, next: nil)
            }
        }
    }

    func selectChannel(_ id: String) {
        if id == channelId { return }
        channelId = id
        lineIndex = 0
        epg = epgCache[id]
        UserDefaults.standard.set(id, forKey: "mytv.live.last.v1")
        play()
        Task { await loadEpg(id) }
    }

    func selectLine(_ index: Int) {
        guard index >= 0, index < usableLines.count else { return }
        lineIndex = index
        play()
    }

    func nextLine() -> Bool {
        let count = usableLines.count
        if count <= 1 { return false }
        lineIndex = (lineIndex + 1) % count
        play()
        return true
    }

    func switchChannel(_ delta: Int) {
        let list = visibleChannels
        if list.isEmpty { return }
        let idx = list.firstIndex(where: { $0.id == channelId }) ?? 0
        let next = list[(idx + delta + list.count) % list.count]
        selectChannel(next.id)
    }

    func play() {
        guard let urlString = currentLine?.url,
              let url = APIClient.shared.liveStreamURL(urlString) else { return }
        statusObserver?.invalidate()
        let item = AVPlayerItem(url: url)
        // 播放失败自动尝试下一条线路（iOS 15 KVO 可用）
        statusObserver = item.observe(\.status, options: [.initial, .new]) { [weak self] observed, _ in
            guard observed.status == .failed else { return }
            Task { @MainActor in _ = self?.nextLine() }
        }
        let p = AVPlayer(playerItem: item)
        p.play()
        player = p
    }
}

// MARK: - 直播页 UI

struct LiveView: View {
    @StateObject private var vm = LiveViewModel()

    private let columns = [GridItem(.adaptive(minimum: 92), spacing: 8)]

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    playerBox
                    infoBox
                    epgBox
                    controls
                    channelGrid
                    if !vm.errorMessage.isEmpty {
                        Text(vm.errorMessage)
                            .font(.system(size: 11))
                            .foregroundColor(.red)
                    }
                }
                .padding(16)
            }
            .navigationTitle("直播")
            .navigationBarTitleDisplayMode(.inline)
            .background(Theme.bg.ignoresSafeArea())
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .task {
            await vm.load()
        }
    }

    private var playerBox: some View {
        Group {
            if let player = vm.player {
                VideoPlayer(player: player)
            } else {
                ZStack {
                    Color.black
                    ProgressView().progressViewStyle(.circular)
                }
            }
        }
        .frame(height: 220)
        .cornerRadius(12)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line, lineWidth: 1))
    }

    private var infoBox: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(vm.currentChannel?.displayName ?? "请选择频道")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(Theme.text)
                        Text("LIVE")
                            .font(.system(size: 9, weight: .heavy))
                            .foregroundColor(.red)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Color.red.opacity(0.16))
                            .cornerRadius(99)
                    }
                    Text("\(vm.currentChannel?.name ?? "") · \(vm.lineLabel)")
                        .font(.system(size: 10.5))
                        .foregroundColor(Theme.sub)
                }
                Spacer()
                Button(action: { vm.switchChannel(-1) }) {
                    Image(systemName: "chevron.left").font(.system(size: 14, weight: .bold))
                }
                .buttonStyle(.plain)
                .foregroundColor(Theme.cyan)
                Button(action: { vm.switchChannel(1) }) {
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold))
                }
                .buttonStyle(.plain)
                .foregroundColor(Theme.cyan)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(vm.usableLines.indices), id: \.self) { i in
                        Button(action: { vm.selectLine(i) }) {
                            let line = vm.usableLines[i]
                            let speed = (line.kbps ?? 0) > 0 ? "\(String(format: "%.1f", Double(line.kbps ?? 0) / 1000.0))M" : "备用"
                            Text("线路 \(i + 1) · \(speed)")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundColor(i == vm.lineIndex ? Theme.cyan : Theme.sub)
                                .padding(.horizontal, 10).padding(.vertical, 5)
                                .background(i == vm.lineIndex ? Theme.cyan.opacity(0.16) : Color.white.opacity(0.05))
                                .cornerRadius(99)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(12)
        .background(Theme.card)
        .cornerRadius(12)
    }

    private var epgBox: some View {
        VStack(alignment: .leading, spacing: 7) {
            if let current = vm.epg?.current {
                HStack(spacing: 8) {
                    Text("正在播出")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(Theme.cyan)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Theme.cyan.opacity(0.14))
                        .cornerRadius(99)
                    Text(current.title)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(Theme.text)
                        .lineLimit(1)
                    Spacer()
                    Text("\(clock(current.start))–\(clock(current.stop))")
                        .font(.system(size: 10))
                        .foregroundColor(Theme.sub)
                }
                GeometryReader { geo in
                    let now = Date().timeIntervalSince1970 * 1000
                    let span = max(1, current.stop - current.start)
                    let pct = min(1, max(0, Double(now - Double(current.start)) / Double(span)))
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.08))
                        Capsule().fill(Theme.cyan).frame(width: geo.size.width * CGFloat(pct))
                    }
                }
                .frame(height: 3)
                let upcoming = (vm.epg?.programs ?? []).filter { $0.start > Int64(Date().timeIntervalSince1970 * 1000) }.prefix(4)
                ForEach(Array(upcoming), id: \.id) { p in
                    HStack(spacing: 8) {
                        Text(clock(p.start)).font(.system(size: 10, weight: .semibold)).foregroundColor(Theme.cyan)
                        Text(p.title).font(.system(size: 10.5)).foregroundColor(Theme.sub).lineLimit(1)
                        Spacer()
                    }
                }
            } else {
                Text(vm.epg == nil ? "节目单加载中…" : "该频道暂无节目单")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.sub2)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card)
        .cornerRadius(12)
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 9) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(vm.groupOptions, id: \.id) { opt in
                        Button(action: { vm.group = opt.id }) {
                            Text(opt.name)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundColor(vm.group == opt.id ? Theme.cyan : Theme.sub)
                                .padding(.horizontal, 12).padding(.vertical, 6)
                                .background(vm.group == opt.id ? Theme.cyan.opacity(0.16) : Color.white.opacity(0.05))
                                .cornerRadius(99)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            TextField("搜索频道，如 CCTV-5、湖南卫视", text: $vm.query)
                .font(.system(size: 12))
                .padding(10)
                .background(Color.white.opacity(0.05))
                .cornerRadius(9)
            Text("\(vm.visibleChannels.count) 个频道\(vm.probing ? " · 线路测活中" : "")")
                .font(.system(size: 10.5))
                .foregroundColor(Theme.sub)
        }
    }

    private var channelGrid: some View {
        LazyVGrid(columns: columns, spacing: 8) {
            ForEach(vm.visibleChannels) { ch in
                Button(action: { vm.selectChannel(ch.id) }) {
                    VStack(spacing: 3) {
                        Text(ch.displayName)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(ch.id == vm.channelId ? Theme.cyan : Theme.text)
                            .lineLimit(1)
                        Text(ch.lineList.contains(where: { ($0.state ?? "") == "ok" }) ? "● 可播" : "待检测")
                            .font(.system(size: 9))
                            .foregroundColor(ch.lineList.contains(where: { ($0.state ?? "") == "ok" }) ? .green : Theme.sub2)
                    }
                    .frame(maxWidth: .infinity, minHeight: 58)
                    .background(ch.id == vm.channelId ? Theme.cyan.opacity(0.14) : Theme.card)
                    .cornerRadius(10)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func clock(_ ms: Int64) -> String {
        let date = Date(timeIntervalSince1970: TimeInterval(ms) / 1000.0)
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }
}
