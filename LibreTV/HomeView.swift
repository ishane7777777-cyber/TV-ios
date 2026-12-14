import SwiftUI

private enum HomeRoute: Hashable {
    case title(String)
    case detail(SearchItem, Int)
}

struct HomeView: View {
    @EnvironmentObject private var store: AppStore
    @Binding var selection: Int

    @State private var rankTop = "movie"
    @State private var allLatest: [SearchItem] = []
    @State private var highlights: [DoubanItem] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var loadToken = UUID()
    @State private var route: HomeRoute?
    @State private var showSearch = false
    @State private var heroIndex = 0
    @State private var heroTimer: Timer?

    private var visible: [SearchItem] {
        LatestFeed.filterByCategory(allLatest, top: "all", sub: "all")
    }
    private var rankItems: [SearchItem] {
        Array(LatestFeed.filterByCategory(visible, top: rankTop, sub: "all").prefix(16))
    }
    private var heroItems: [SearchItem] {
        Array(visible.prefix(6))
    }
    private var safeHeroIndex: Int {
        heroItems.isEmpty ? 0 : min(heroIndex, heroItems.count - 1)
    }

    private var greeting: String {
        let h = Calendar.current.component(.hour, from: Date())
        switch h {
        case 0..<6: return "夜深了，"
        case 6..<11: return "早上好，"
        case 11..<14: return "中午好，"
        case 14..<18: return "下午好，"
        default: return "晚上好，"
        }
    }

    private var dateText: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 EEEE"
        return f.string(from: Date()).uppercased()
    }

    var body: some View {
        NavigationView {
            ZStack {
                AppBackground()
                VStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        header
                        greetingBlock
                        searchEntry
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 10)

                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 0) {
                            if isLoading && allLatest.isEmpty && highlights.isEmpty {
                                LoadingStateView(text: "正在聚合全网热播与最新上架")
                                    .padding(.top, 46)
                            } else {
                                sectionTitle("全网热播", action: "换一批") {
                                    heroIndex = 0
                                    Task { await load(force: true) }
                                }
                                .padding(.bottom, 13)

                                if !heroItems.isEmpty {
                                    hotHeroCard(heroItems[safeHeroIndex], rank: safeHeroIndex + 1)
                                    heroDots(count: heroItems.count, current: safeHeroIndex)
                                        .padding(.top, 10)
                                } else if let douban = highlights.first {
                                    hotHeroCard(nil, douban: douban, rank: 1)
                                } else {
                                    MessageStateView(
                                        icon: "wifi.exclamationmark",
                                        title: "暂无热播内容",
                                        message: errorMessage ?? "请稍后重试，或到「我的 · 数据源管理」检查可用的源",
                                        actionTitle: "重新加载",
                                        action: { Task { await load(force: true) } }
                                    )
                                }

                                sectionTitle("热门榜单", action: "更多") { selection = 1 }
                                    .padding(.top, 26)
                                    .padding(.bottom, 12)
                                rankTabs
                                    .padding(.bottom, 14)
                                if !rankItems.isEmpty {
                                    rankingRow
                                } else {
                                    MessageStateView(
                                        icon: "wifi.exclamationmark",
                                        title: "暂无榜单内容",
                                        message: "换个分类或稍后重试",
                                        actionTitle: "重新加载",
                                        action: { Task { await load(force: true) } }
                                    )
                                }

                                sectionTitle("继续观看", action: "观看记录") { selection = 3 }
                                    .padding(.top, 26)
                                    .padding(.bottom, 12)
                                continueRow

                                if !highlights.isEmpty {
                                    sectionTitle("豆瓣高分", action: "更多") { selection = 1 }
                                        .padding(.top, 26)
                                        .padding(.bottom, 12)
                                    doubanRow
                                }

                                footNote
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 28)
                    }
                    .refreshable { await load(force: true) }
                }

                NavigationLink(destination: routeDestination, isActive: routeBinding) {
                    EmptyView()
                }
                .frame(width: 0, height: 0)
                .hidden()
            }
            .navigationBarHidden(true)
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .fullScreenCover(isPresented: $showSearch) {
            NavigationView {
                SearchContentView(autoFocus: true)
            }
            .navigationViewStyle(StackNavigationViewStyle())
            .preferredColorScheme(.dark)
        }
        .task {
            await load()
            startHeroTimer()
        }
        .onDisappear { heroTimer?.invalidate() }
    }

    // MARK: 路由

    private var routeBinding: Binding<Bool> {
        Binding(
            get: { route != nil },
            set: { isActive in if !isActive { route = nil } }
        )
    }

    @ViewBuilder
    private var routeDestination: some View {
        switch route {
        case .title(let title):
            TitleSearchView(title: title)
        case .detail(let item, let episode):
            DetailView(initial: item, alternatives: [item], initialEpisode: episode)
        case .none:
            EmptyView()
        }
    }

    private func startHeroTimer() {
        heroTimer?.invalidate()
        heroTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { _ in
            DispatchQueue.main.async {
                if !heroItems.isEmpty { heroIndex = (heroIndex + 1) % heroItems.count }
            }
        }
    }

    // MARK: 顶部

    private var header: some View {
        HStack(spacing: 10) {
            BrandMark(size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text("MyTV")
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundColor(Theme.text)
                Text("PREMIUM CINEMA")
                    .font(.system(size: 8, weight: .bold))
                    .tracking(2)
                    .foregroundColor(Theme.sub2)
            }
            Spacer()
            Button(action: { selection = 3 }) {
                ZStack {
                    Circle()
                        .fill(LinearGradient(colors: [Theme.card2, Theme.panel], startPoint: .topLeading, endPoint: .bottomTrailing))
                    Text("我")
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundColor(Theme.cyan)
                }
                .frame(width: 36, height: 36)
                .overlay(Circle().stroke(Theme.lineStrong, lineWidth: 1))
            }
            .buttonStyle(PlainButtonStyle())
        }
    }

    private var greetingBlock: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(dateText)
                .font(.system(size: 10, weight: .semibold))
                .tracking(1.5)
                .foregroundColor(Theme.sub2)
            HStack(spacing: 0) {
                Text(greeting)
                    .font(.system(size: 23, weight: .heavy))
                    .foregroundColor(Theme.text)
                Text("想看点什么？")
                    .font(.system(size: 23, weight: .heavy))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Theme.cyan, Theme.violet, Theme.pink],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
            }
        }
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private var searchEntry: some View {
        Button(action: { showSearch = true }) {
            HStack(spacing: 11) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(Theme.cyan)
                Text("搜索电影、剧集、演员…")
                    .font(.system(size: 12.5))
                    .foregroundColor(Theme.sub2)
                Spacer()
                RoundedRectangle(cornerRadius: 8)
                    .fill(Theme.gradientSoft)
                    .frame(width: 24, height: 24)
            }
            .padding(.horizontal, 14)
            .frame(height: 46)
            .background(Color.white.opacity(0.055))
            .overlay(
                RoundedRectangle(cornerRadius: 15)
                    .stroke(Theme.lineStrong, lineWidth: 1)
            )
            .cornerRadius(15)
        }
        .buttonStyle(PlainButtonStyle())
    }

    private func sectionTitle(_ title: String, action: String? = nil, onAction: (() -> Void)? = nil) -> some View {
        HStack(spacing: 9) {
            RoundedRectangle(cornerRadius: 3)
                .fill(Theme.gradient)
                .frame(width: 3, height: 16)
            Text(title)
                .font(.system(size: 16, weight: .heavy))
                .foregroundColor(Theme.text)
            Spacer()
            if let action = action {
                Button(action: { onAction?() }) {
                    HStack(spacing: 2) {
                        Text(action)
                            .font(.system(size: 11))
                            .foregroundColor(Theme.sub2)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(Theme.cyan)
                    }
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
    }

    // MARK: Hero

    private func hotHeroCard(_ item: SearchItem?, douban: DoubanItem? = nil, rank: Int) -> some View {
        let cover = item?.pic ?? douban?.cover
        let title = item?.name ?? douban?.title ?? ""
        let meta: String = {
            if let item = item {
                return [LatestFeed.formatAddTime(item.addtime), item.typeName, item.remarks, item.year]
                    .compactMap { $0 }.filter { !$0.isEmpty }
                    .reduce(into: [String]()) { result, s in if !result.contains(s) { result.append(s) } }
                    .joined(separator: " · ")
            }
            return "电影 · 豆瓣 \(douban?.rating ?? "")"
        }()
        let source = item?.sourceName ?? "豆瓣高分"

        return ZStack(alignment: .bottomLeading) {
            RemoteImage(urlString: cover)
                .frame(height: 216)
                .frame(maxWidth: .infinity)
            LinearGradient(
                colors: [
                    Color(hex: 0x04060A).opacity(0.03),
                    Color(hex: 0x04060A).opacity(0.42),
                    Color(hex: 0x04060A).opacity(0.97)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack {
                HStack(spacing: 6) {
                    HStack(spacing: 4) {
                        Image(systemName: "star.fill")
                            .font(.system(size: 9))
                        Text("热播 TOP \(rank)")
                            .font(.system(size: 9.5, weight: .heavy))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(LinearGradient(colors: [Theme.red, Theme.pink], startPoint: .leading, endPoint: .trailing))
                    .cornerRadius(8)
                    Text(source)
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundColor(Color(hex: 0xDCE4EF))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Color.black.opacity(0.5))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.lineStrong, lineWidth: 1))
                        .cornerRadius(8)
                    Spacer()
                }
                Spacer()
            }
            .padding(14)

            VStack(alignment: .leading, spacing: 5) {
                Text("最新上映 · 全网实时收录")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1)
                    .foregroundColor(Theme.cyan)
                Text(title)
                    .font(.system(size: 25, weight: .heavy))
                    .foregroundColor(.white)
                    .lineLimit(2)
                if !meta.isEmpty {
                    Text(meta)
                        .font(.system(size: 10.5))
                        .foregroundColor(Color(hex: 0xEBF2FA).opacity(0.74))
                        .lineLimit(1)
                        .padding(.trailing, 50)
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 17)

            if let item = item {
                Button(action: { route = .detail(item, 0) }) {
                    ZStack {
                        Circle().fill(Theme.gradient)
                        Image(systemName: "play.fill")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(Color(hex: 0x06121A))
                    }
                    .frame(width: 44, height: 44)
                    .shadow(color: Theme.violet.opacity(0.5), radius: 12, x: 0, y: 6)
                }
                .buttonStyle(PlainButtonStyle())
                .padding(18)
            } else if let douban = douban {
                Button(action: { route = .title(douban.title) }) {
                    ZStack {
                        Circle().fill(Theme.gradient)
                        Image(systemName: "play.fill")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(Color(hex: 0x06121A))
                    }
                    .frame(width: 44, height: 44)
                }
                .buttonStyle(PlainButtonStyle())
                .padding(18)
            }
        }
        .frame(height: 216)
        .cornerRadius(20)
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Theme.lineStrong, lineWidth: 1))
    }

    private func heroDots(count: Int, current: Int) -> some View {
        HStack(spacing: 3) {
            ForEach(0..<count, id: \.self) { i in
                Button(action: { heroIndex = i }) {
                    Capsule()
                        .fill(i == current ? Theme.cyan : Theme.sub2.opacity(0.45))
                        .frame(width: i == current ? 16 : 4, height: 4)
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: 榜单

    private var rankTabs: some View {
        HStack(spacing: 8) {
            rankTab("热门电影", systemImage: "film", on: rankTop == "movie") { rankTop = "movie" }
            rankTab("热门电视剧", systemImage: "tv", on: rankTop == "tv") { rankTop = "tv" }
        }
    }

    private func rankTab(_ label: String, systemImage: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 14))
                Text(label)
                    .font(.system(size: 12, weight: .bold))
            }
            .foregroundColor(on ? Theme.cyan : Theme.sub)
            .frame(maxWidth: .infinity)
            .frame(height: 37)
            .background(on ? Theme.cyan.opacity(0.10) : Color.white.opacity(0.04))
            .overlay(
                RoundedRectangle(cornerRadius: 11)
                    .stroke(on ? Theme.cyan.opacity(0.45) : Theme.line, lineWidth: 1)
            )
            .cornerRadius(11)
        }
        .buttonStyle(PlainButtonStyle())
    }

    private var rankingRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 11) {
                ForEach(Array(rankItems.enumerated()), id: \.offset) { index, item in
                    Button(action: { route = .detail(item, 0) }) {
                        rankPosterCard(item, index: index)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
        }
    }

    private func rankPosterCard(_ item: SearchItem, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                RemoteImage(urlString: item.pic)
                    .frame(width: 112, height: 168)
                    .cornerRadius(13)
                LinearGradient(
                    colors: [Color.clear, Color.black.opacity(0.72)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .cornerRadius(13)

                VStack {
                    HStack {
                        Text(String(format: "%02d", index + 1))
                            .font(.system(size: 20, weight: .heavy))
                            .foregroundColor(index < 3 ? Theme.cyan : Color.white.opacity(0.85))
                        Spacer()
                    }
                    Spacer()
                }
                .padding(.horizontal, 9)
                .padding(.top, 7)

                HStack(spacing: 4) {
                    Text(item.sourceName)
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundColor(Color(hex: 0xDCE4EF))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(Color.black.opacity(0.6))
                        .cornerRadius(5)
                    Spacer()
                    Text(LatestFeed.formatAddTime(item.addtime))
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundColor(Theme.gold)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(Color.black.opacity(0.6))
                        .cornerRadius(6)
                }
                .padding(8)
            }
            .frame(width: 112, height: 168)
            .overlay(RoundedRectangle(cornerRadius: 13).stroke(Theme.line, lineWidth: 1))

            Text(item.name)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(Theme.text)
                .lineLimit(1)
                .padding(.top, 8)
            Text([item.typeName, item.year].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.system(size: 9.5))
                .foregroundColor(Theme.sub2)
                .lineLimit(1)
                .padding(.top, 3)
        }
        .frame(width: 112)
    }

    // MARK: 继续观看

    @ViewBuilder
    private var continueRow: some View {
        if store.history.isEmpty {
            Button(action: { selection = 1 }) {
                HStack {
                    Text("还没有观看记录，去发现页挑一部吧")
                        .font(.system(size: 11.5))
                        .foregroundColor(Theme.sub2)
                    Spacer()
                }
                .padding(.horizontal, 15)
                .frame(height: 76)
                .background(Color.white.opacity(0.035))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line, lineWidth: 1))
                .cornerRadius(14)
            }
            .buttonStyle(PlainButtonStyle())
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(Array(store.history.prefix(6))) { entry in
                        Button(action: { route = .detail(entry.item, entry.episodeIndex) }) {
                            continueCard(entry)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
            }
        }
    }

    private func continueCard(_ entry: HistoryEntry) -> some View {
        HStack(spacing: 11) {
            ZStack {
                RemoteImage(urlString: entry.item.pic)
                    .frame(width: 96, height: 60)
                Color.black.opacity(0.18)
                Image(systemName: "play.fill")
                    .font(.system(size: 18))
                    .foregroundColor(.white)
            }
            .frame(width: 96, height: 60)
            .cornerRadius(9)

            VStack(alignment: .leading, spacing: 6) {
                Text(entry.item.name)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(Theme.text)
                    .lineLimit(1)
                    .padding(.top, 4)
                Text("看到 \(entry.episodeLabel) · \(Int(entry.progress / 60)) 分钟")
                    .font(.system(size: 9.5))
                    .foregroundColor(Theme.sub2)
                    .lineLimit(1)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.12))
                        Capsule().fill(Theme.gradient)
                            .frame(width: max(6, geo.size.width * entry.progressRatio))
                    }
                }
                .frame(height: 3)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(9)
        .frame(width: 268, height: 78)
        .background(Theme.card)
        .overlay(RoundedRectangle(cornerRadius: 15).stroke(Theme.line, lineWidth: 1))
        .cornerRadius(15)
    }

    // MARK: 豆瓣

    private var doubanRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 11) {
                ForEach(highlights.prefix(10)) { item in
                    Button(action: { route = .title(item.title) }) {
                        VStack(alignment: .leading, spacing: 0) {
                            ZStack(alignment: .bottomLeading) {
                                RemoteImage(urlString: item.cover)
                                    .frame(width: 112, height: 168)
                                    .cornerRadius(13)
                                Text("★ \(item.rating)")
                                    .font(.system(size: 11, weight: .heavy))
                                    .foregroundColor(Theme.gold)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 3)
                                    .background(Color.black.opacity(0.6))
                                    .cornerRadius(6)
                                    .padding(9)
                            }
                            .frame(width: 112, height: 168)
                            .overlay(RoundedRectangle(cornerRadius: 13).stroke(Theme.line, lineWidth: 1))
                            Text(item.title)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundColor(Theme.text)
                                .lineLimit(1)
                                .padding(.top, 8)
                            Text(item.isTv ? "剧集 · 豆瓣高分" : "电影 · 豆瓣高分")
                                .font(.system(size: 9.5))
                                .foregroundColor(Theme.sub2)
                                .lineLimit(1)
                                .padding(.top, 3)
                        }
                        .frame(width: 112)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
        }
    }

    private var footNote: some View {
        Text("热播来自公开采集站实时收录 · 豆瓣高分仅作口碑参考 · 仅供个人学习测试")
            .font(.system(size: 10))
            .foregroundColor(Theme.sub2)
            .frame(maxWidth: .infinity)
            .padding(.top, 24)
    }

    // MARK: 数据

    @MainActor
    private func load(force: Bool = false) async {
        let token = UUID()
        loadToken = token
        isLoading = true
        errorMessage = nil

        let latest = await LatestFeed.load(
            sources: store.enabledSources,
            filterAdult: store.filterAdult,
            forceRefresh: force
        )
        let high = try? await APIClient.shared.doubanFeed(type: "movie", tag: "豆瓣高分")

        guard loadToken == token else { return }
        allLatest = latest
        highlights = high ?? []
        if latest.isEmpty {
            errorMessage = "数据源暂时不可用，请稍后重试或检查数据源设置"
        }
        isLoading = false
    }
}
