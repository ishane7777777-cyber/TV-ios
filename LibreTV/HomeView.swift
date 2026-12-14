import SwiftUI

private enum HomeRoute: Hashable {
    case title(String)
    case detail(SearchItem, Int)
}

struct HomeView: View {
    @EnvironmentObject private var store: AppStore
    @Binding var selection: Int

    @State private var topCategory = "all"
    @State private var subCategory = "all"
    @State private var allLatest: [SearchItem] = []
    @State private var highlights: [DoubanItem] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var loadToken = UUID()
    @State private var route: HomeRoute?
    @State private var showSearch = false

    private var displayLatest: [SearchItem] {
        LatestFeed.filterByCategory(allLatest, top: topCategory, sub: subCategory)
    }

    var body: some View {
        NavigationView {
            ZStack {
                AppBackground()
                VStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 12) {
                        header
                        searchEntry
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                    .padding(.bottom, 12)

                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 22) {
                            if isLoading && allLatest.isEmpty && highlights.isEmpty {
                                LoadingStateView(text: "正在获取全网最新上架")
                                    .padding(.top, 40)
                            } else {
                                if let hero = displayLatest.first {
                                    latestHeroCard(hero)
                                } else if let hero = highlights.first {
                                    doubanHeroCard(hero)
                                }

                                topFilterRow
                                if topCategory == "movie" || topCategory == "tv" {
                                    subFilterRow
                                }

                                if !displayLatest.isEmpty {
                                    latestRow
                                } else {
                                    MessageStateView(
                                        icon: "wifi.exclamationmark",
                                        title: "暂无上新内容",
                                        message: errorMessage ?? "请稍后重试，或到「我的 · 数据源管理」检查可用的源",
                                        actionTitle: "重新加载",
                                        action: { Task { await load() } }
                                    )
                                }

                                continueRow
                                if !highlights.isEmpty {
                                    highlightRow
                                }
                                footNote
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.bottom, 28)
                    }
                    .refreshable { await load() }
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
        .task { await load() }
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

    // MARK: 顶部

    private var header: some View {
        HStack(spacing: 10) {
            BrandMark(size: 27)
            Text("MyTV")
                .font(.system(size: 20, weight: .heavy))
                .foregroundColor(Theme.text)
            Text("NATIVE")
                .font(.system(size: 9, weight: .bold))
                .tracking(2)
                .foregroundColor(Theme.sub2)
            Spacer()
        }
        .padding(.top, 6)
    }

    private var searchEntry: some View {
        Button(action: { showSearch = true }) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Color(hex: 0x6D788B))
                Text("搜索电影、剧集、演员")
                    .font(.system(size: 13))
                    .foregroundColor(Color(hex: 0x6D788B))
                Spacer()
                ZStack {
                    RoundedRectangle(cornerRadius: 9)
                        .fill(Theme.gradientSoft)
                        .frame(width: 28, height: 28)
                    Image(systemName: "arrow.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Color(hex: 0xC9D7FF))
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 46)
            .background(Color.white.opacity(0.055))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(Theme.line, lineWidth: 1)
            )
            .cornerRadius(14)
        }
        .buttonStyle(PlainButtonStyle())
    }

    // MARK: Hero

    private func latestHeroCard(_ item: SearchItem) -> some View {
        Button(action: { route = .detail(item, 0) }) {
            ZStack(alignment: .bottomLeading) {
                RemoteImage(urlString: item.pic)
                    .frame(height: 224)
                    .frame(maxWidth: .infinity)
                LinearGradient(
                    colors: [
                        Color(hex: 0x04060A).opacity(0.04),
                        Color(hex: 0x04060A).opacity(0.38),
                        Color(hex: 0x04060A).opacity(0.96)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                VStack {
                    HStack {
                        HStack(spacing: 5) {
                            Image(systemName: "star.fill")
                                .font(.system(size: 8))
                            Text("最近上新")
                                .font(.system(size: 10, weight: .bold))
                        }
                        .foregroundColor(Theme.cyan)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Color.black.opacity(0.5))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(Theme.cyan.opacity(0.5), lineWidth: 1)
                        )
                        .cornerRadius(8)
                        Spacer()
                        SourceBadge(text: item.sourceName)
                    }
                    Spacer()
                }
                .padding(14)

                VStack(alignment: .leading, spacing: 6) {
                    Text("全网新收录 · 多源可搜")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(1)
                        .foregroundColor(Theme.cyan)
                    Text(item.name)
                        .font(.system(size: 25, weight: .heavy))
                        .foregroundColor(.white)
                        .lineLimit(2)
                    let meta = [LatestFeed.formatAddTime(item.addtime), item.typeName, item.remarks]
                        .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                    if !meta.isEmpty {
                        Text(meta)
                            .font(.system(size: 11))
                            .foregroundColor(Color(hex: 0xEBF2FA).opacity(0.72))
                            .lineLimit(1)
                    }
                    HStack(spacing: 9) {
                        HStack(spacing: 6) {
                            Image(systemName: "play.fill")
                                .font(.system(size: 10, weight: .bold))
                            Text("立即播放")
                                .font(.system(size: 12, weight: .bold))
                        }
                        .foregroundColor(Color(hex: 0x05121A))
                        .padding(.horizontal, 16)
                        .frame(height: 36)
                        .background(Theme.gradient)
                        .cornerRadius(11)

                        HStack(spacing: 6) {
                            Text("换一批")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .background(Color.white.opacity(0.12))
                        .overlay(
                            RoundedRectangle(cornerRadius: 11)
                                .stroke(Color.white.opacity(0.2), lineWidth: 1)
                        )
                        .cornerRadius(11)
                        .onTapGesture { Task { await load(force: true) } }
                    }
                    .padding(.top, 6)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 16)
            }
            .frame(height: 224)
            .cornerRadius(22)
            .shadow(color: Color.black.opacity(0.6), radius: 24, x: 0, y: 18)
        }
        .buttonStyle(PlainButtonStyle())
    }

    private func doubanHeroCard(_ item: DoubanItem) -> some View {
        Button(action: { route = .title(item.title) }) {
            ZStack(alignment: .bottomLeading) {
                RemoteImage(urlString: item.cover)
                    .frame(height: 224)
                    .frame(maxWidth: .infinity)
                LinearGradient(
                    colors: [
                        Color(hex: 0x04060A).opacity(0.02),
                        Color(hex: 0x04060A).opacity(0.35),
                        Color(hex: 0x04060A).opacity(0.95)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                VStack(alignment: .leading, spacing: 6) {
                    Text("本月热映 · 全网可搜")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(1)
                        .foregroundColor(Theme.gold)
                    Text(item.title)
                        .font(.system(size: 27, weight: .heavy))
                        .foregroundColor(.white)
                        .lineLimit(2)
                    Text("电影 · 多源聚合")
                        .font(.system(size: 11))
                        .foregroundColor(Color(hex: 0xEBF2FA).opacity(0.72))
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 16)
            }
            .frame(height: 224)
            .cornerRadius(22)
            .shadow(color: Color.black.opacity(0.6), radius: 24, x: 0, y: 18)
        }
        .buttonStyle(PlainButtonStyle())
    }

    // MARK: 筛选

    private var topFilterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(LatestFeed.topCategories) { cat in
                    Button(action: {
                        topCategory = cat.id
                        subCategory = "all"
                    }) {
                        ChipView(title: cat.title, isOn: topCategory == cat.id)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
        }
    }

    private var subFilterRow: some View {
        HStack(spacing: 7) {
            Text("地区")
                .font(.system(size: 11))
                .foregroundColor(Theme.sub2)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(LatestFeed.subCategories) { cat in
                        Button(action: { subCategory = cat.id }) {
                            ChipView(title: cat.title, isOn: subCategory == cat.id)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
            }
        }
    }

    private var latestRow: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "最近上新", action: nil)
            Text("来自各资源站实时收录 · 按上架时间排序")
                .font(.system(size: 10))
                .foregroundColor(Theme.sub2)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 11) {
                    ForEach(Array(displayLatest.prefix(20))) { item in
                        Button(action: { route = .detail(item, 0) }) {
                            PosterCard(
                                title: item.name,
                                subtitle: "\(item.sourceName) · \(LatestFeed.formatAddTime(item.addtime))",
                                cover: item.pic,
                                tag: LatestFeed.badgeOf(item)
                            )
                            .frame(width: 112)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
                .padding(.bottom, 2)
            }
        }
    }

    @ViewBuilder
    private var continueRow: some View {
        if !store.history.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "继续观看", action: "观看记录") {
                    selection = 3
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(store.history.prefix(6)) { entry in
                            Button(action: { route = .detail(entry.item, entry.episodeIndex) }) {
                                historyCard(entry)
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                    }
                }
            }
        }
    }

    private func historyCard(_ entry: HistoryEntry) -> some View {
        ZStack(alignment: .bottomLeading) {
            RemoteImage(urlString: entry.item.pic)
                .frame(width: 210, height: 118)
            LinearGradient(
                colors: [Color.black.opacity(0.05), Color.black.opacity(0.85)],
                startPoint: .top,
                endPoint: .bottom
            )
            VStack(alignment: .leading, spacing: 6) {
                Spacer()
                Text(entry.item.name)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text(entry.episodeLabel)
                    .font(.system(size: 10))
                    .foregroundColor(Theme.sub)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.2))
                        Capsule().fill(Theme.gradient)
                            .frame(width: max(6, geo.size.width * entry.progressRatio))
                    }
                }
                .frame(height: 3)
            }
            .padding(10)
        }
        .frame(width: 210, height: 118)
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Theme.line, lineWidth: 1)
        )
    }

    private var highlightRow: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "豆瓣高分", action: "更多") {
                selection = 1
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 11) {
                    ForEach(highlights.prefix(8)) { item in
                        Button(action: { route = .title(item.title) }) {
                            PosterCard(
                                title: item.title,
                                subtitle: "豆瓣 \(item.rating)",
                                cover: item.cover,
                                rating: item.rating
                            )
                            .frame(width: 112)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
            }
        }
    }

    private var footNote: some View {
        Text("上新来自公开采集站实时收录 · 豆瓣高分仅作口碑参考 · 仅供个人学习测试")
            .font(.system(size: 10))
            .foregroundColor(Theme.sub2)
            .frame(maxWidth: .infinity)
            .padding(.top, 12)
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
