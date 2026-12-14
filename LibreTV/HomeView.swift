import SwiftUI

private enum HomeRoute: Hashable {
    case title(String)
    case detail(SearchItem, [SearchItem], Int)
}

struct HomeView: View {
    @EnvironmentObject private var store: AppStore
    @Binding var selection: Int

    @State private var hotItems: [HotRankItem] = []
    @State private var highlights: [DoubanItem] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var loadToken = UUID()
    @State private var route: HomeRoute?
    @State private var heroIndex = 0
    @State private var heroTimer: Timer?

    @State private var rankCategory: HotCategory = .domestic
    @State private var rankItems: [HotRankItem] = []
    @State private var rankLoading = false

    private let rankTabs: [HotCategory] = [.domestic, .american, .variety, .documentary]

    private var heroItems: [HotRankItem] { Array(hotItems.prefix(6)) }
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
                            if isLoading && hotItems.isEmpty && highlights.isEmpty {
                                LoadingStateView(text: "正在获取豆瓣实时热播榜")
                                    .padding(.top, 46)
                            } else {
                                hotSectionTitle {
                                    heroIndex = 0
                                    Task { await load(force: true) }
                                }
                                .padding(.bottom, 13)

                                if !heroItems.isEmpty {
                                    hotHeroCard(heroItems[safeHeroIndex]) { openHot(heroItems[safeHeroIndex]) }
                                    heroDots(count: heroItems.count, current: safeHeroIndex)
                                        .padding(.top, 10)
                                } else if let douban = highlights.first {
                                    hotHeroCard(nil, douban: douban) { route = .title(douban.title) }
                                } else {
                                    MessageStateView(
                                        icon: "wifi.exclamationmark",
                                        title: "暂无热播内容",
                                        message: errorMessage ?? "请稍后重试，或检查网络连接",
                                        actionTitle: "重新加载",
                                        action: { Task { await load(force: true) } }
                                    )
                                }

                                rankSectionTitle
                                    .padding(.top, 26)
                                    .padding(.bottom, 12)
                                rankCategoryTabs
                                    .padding(.bottom, 13)
                                if !rankItems.isEmpty {
                                    hotRankingRow(items: rankItems)
                                } else if rankLoading {
                                    LoadingStateView(text: "正在获取\(rankCategory.rawValue)榜")
                                        .frame(height: 90)
                                } else {
                                    MessageStateView(
                                        icon: "wifi.exclamationmark",
                                        title: "暂无\(rankCategory.rawValue)榜",
                                        message: "稍后重试或检查网络",
                                        actionTitle: "重新加载",
                                        action: { Task { await loadRank(force: true) } }
                                    )
                                }

                                sectionTitle("继续观看", action: "观看记录") { selection = 2 }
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
        .task {
            await load()
            startHeroTimer()
        }
        .onDisappear { heroTimer?.invalidate() }
    }

    // MARK: 路由

    private var routeBinding: Binding<Bool> {
        Binding(get: { route != nil }, set: { isActive in if !isActive { route = nil } })
    }

    @ViewBuilder
    private var routeDestination: some View {
        switch route {
        case .title(let title):
            TitleSearchView(title: title)
        case .detail(let item, let alternatives, let episode):
            DetailView(initial: item, alternatives: alternatives, initialEpisode: episode)
        case .none:
            EmptyView()
        }
    }

    private func openHot(_ entry: HotRankItem) {
        if let first = entry.primary {
            route = .detail(first, entry.matches, 0)
        } else {
            route = .title(entry.title)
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
            Button(action: { selection = 2 }) {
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
                Text("看部好剧")
                    .font(.system(size: 23, weight: .heavy))
                    .foregroundStyle(
                        LinearGradient(colors: [Theme.cyan, Theme.violet, Theme.pink], startPoint: .leading, endPoint: .trailing)
                    )
            }
        }
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private var searchEntry: some View {
        Button(action: {
            store.focusDiscoverSearch = true
            selection = 1
        }) {
            HStack(spacing: 11) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(Theme.cyan)
                Text("搜索剧名、演员、导演…")
                    .font(.system(size: 12.5))
                    .foregroundColor(Theme.sub2)
                Spacer()
                RoundedRectangle(cornerRadius: 8)
                    .fill(Theme.gradientSoft)
                    .frame(width: 24, height: 24)
            }
            .padding(.horizontal, 14)
            .frame(height: 45)
            .background(Color.white.opacity(0.055))
            .overlay(RoundedRectangle(cornerRadius: 15).stroke(Theme.lineStrong, lineWidth: 1))
            .cornerRadius(15)
        }
        .buttonStyle(PlainButtonStyle())
    }

    private func hotSectionTitle(_ onRefresh: @escaping () -> Void) -> some View {
        HStack(spacing: 9) {
            RoundedRectangle(cornerRadius: 3)
                .fill(Theme.gradient)
                .frame(width: 3, height: 16)
            Text("正在热播")
                .font(.system(size: 16, weight: .heavy))
                .foregroundColor(Theme.text)
            Text("豆瓣实时榜")
                .font(.system(size: 8.5, weight: .bold))
                .foregroundColor(Theme.cyan)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.cyan.opacity(0.3), lineWidth: 1))
            Spacer()
            Button(action: onRefresh) {
                HStack(spacing: 2) {
                    Text("换一批")
                        .font(.system(size: 10.5))
                        .foregroundColor(Theme.sub2)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Theme.cyan)
                }
            }
            .buttonStyle(PlainButtonStyle())
        }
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

    private func hotHeroCard(_ entry: HotRankItem?, douban: DoubanItem? = nil, onPlay: @escaping () -> Void) -> some View {
        let cover = entry?.cover ?? douban?.cover
        let title = entry?.title ?? douban?.title ?? ""
        let score = entry?.ratingDisplay ?? douban?.rating ?? "—"
        let meta: String = {
            if let entry = entry {
                return [entry.metaLine, entry.director, entry.actors]
                    .filter { !$0.isEmpty }.joined(separator: " · ")
            }
            return "豆瓣高分 · 口碑佳作"
        }()
        let sourceLabel: String = {
            if entry == nil { return "豆瓣实时榜" }
            if let entry = entry, entry.sourceCount > 0 { return "\(entry.sourceCount)个源可播" }
            return "豆瓣实时榜"
        }()

        return ZStack(alignment: .bottomLeading) {
            RemoteImage(urlString: cover)
                .frame(height: 224)
                .frame(maxWidth: .infinity)
            LinearGradient(
                colors: [
                    Color(hex: 0x04060A).opacity(0.03),
                    Color(hex: 0x04060A).opacity(0.44),
                    Color(hex: 0x04060A).opacity(0.97)
                ],
                startPoint: .top, endPoint: .bottom
            )

            VStack {
                HStack(spacing: 6) {
                    HStack(spacing: 4) {
                        Image(systemName: "star.fill").font(.system(size: 9))
                        Text("热播 TOP \(entry?.rank ?? 1)")
                            .font(.system(size: 9.5, weight: .heavy))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(LinearGradient(colors: [Theme.red, Theme.pink], startPoint: .leading, endPoint: .trailing))
                    .cornerRadius(8)
                    if let entry = entry, entry.isUpdating {
                        Text("更新中")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundColor(Color(hex: 0x6EE7B7))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(Color.black.opacity(0.5))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.lineStrong, lineWidth: 1))
                            .cornerRadius(8)
                    }
                    Text(sourceLabel)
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
                Text("全网热播 · 每小时更新")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1)
                    .foregroundColor(Theme.cyan)
                HStack(spacing: 8) {
                    Text("★ \(score)")
                        .font(.system(size: 15, weight: .heavy))
                        .foregroundColor(Theme.gold)
                    Text(title)
                        .font(.system(size: 23, weight: .heavy))
                        .foregroundColor(.white)
                        .lineLimit(1)
                }
                if !meta.isEmpty {
                    Text(meta)
                        .font(.system(size: 10))
                        .foregroundColor(Color(hex: 0xEBF2FA).opacity(0.74))
                        .lineLimit(1)
                        .padding(.trailing, 50)
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 17)

            Button(action: onPlay) {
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
        }
        .frame(height: 224)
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

    // MARK: 热播榜

    private var rankSectionTitle: some View {
        HStack(spacing: 9) {
            RoundedRectangle(cornerRadius: 3)
                .fill(LinearGradient(colors: [Theme.cyan, Theme.violet, Theme.pink], startPoint: .bottom, endPoint: .top))
                .frame(width: 3, height: 16)
            Text("豆瓣分类榜")
                .font(.system(size: 16, weight: .heavy))
                .foregroundColor(Theme.text)
            Text("每小时更新")
                .font(.system(size: 8.5, weight: .bold))
                .foregroundColor(Theme.cyan)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.cyan.opacity(0.3), lineWidth: 1))
            Spacer()
        }
    }

    private var rankCategoryTabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(rankTabs, id: \.self) { cat in
                    let active = cat == rankCategory
                    Button(action: {
                        rankCategory = cat
                        Task { await loadRank() }
                    }) {
                        Text(cat.rawValue)
                            .font(.system(size: 12, weight: active ? .heavy : .medium))
                            .foregroundColor(active ? Theme.text : Theme.sub2)
                            .padding(.horizontal, 15)
                            .padding(.vertical, 8)
                            .background(
                                Group {
                                    if active {
                                        LinearGradient(colors: [Theme.cyan.opacity(0.28), Theme.violet.opacity(0.28)], startPoint: .leading, endPoint: .trailing)
                                    } else {
                                        Color.white.opacity(0.055)
                                    }
                                }
                            )
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(active ? Theme.cyan.opacity(0.5) : Theme.line, lineWidth: 1))
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
        }
    }

    private func hotRankingRow(items: [HotRankItem]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 11) {
                ForEach(items.prefix(20)) { entry in
                    Button(action: { openHot(entry) }) {
                        hotRankPosterCard(entry)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
        }
    }

    private func hotRankPosterCard(_ entry: HotRankItem) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                RemoteImage(urlString: entry.cover)
                    .frame(width: 112, height: 168)
                    .cornerRadius(13)
                LinearGradient(colors: [Color.clear, Color.black.opacity(0.78)], startPoint: .top, endPoint: .bottom)
                    .cornerRadius(13)

                VStack {
                    HStack {
                        Text(String(format: "%02d", entry.rank))
                            .font(.system(size: 20, weight: .heavy))
                            .foregroundColor(entry.rank <= 3 ? Theme.cyan : Color.white.opacity(0.85))
                        Spacer()
                    }
                    Spacer()
                }
                .padding(.horizontal, 9)
                .padding(.top, 7)

                HStack {
                    Spacer()
                    if entry.isNew {
                        Text("NEW")
                            .font(.system(size: 8, weight: .heavy))
                            .foregroundColor(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 3)
                            .background(Theme.red)
                            .cornerRadius(5)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.top, 30)

                HStack(spacing: 4) {
                    Text(entry.episodesInfo.isEmpty ? "热播中" : entry.episodesInfo)
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundColor(Color(hex: 0xDCE4EF))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(Color.black.opacity(0.6))
                        .cornerRadius(5)
                    Spacer()
                    Text(entry.ratingDisplay)
                        .font(.system(size: 10, weight: .bold))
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

            Text(entry.title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(Theme.text)
                .lineLimit(1)
                .padding(.top, 8)
            Text(entry.sourceCount > 0 ? "\(entry.sourceCount)个源可播" : (entry.area.isEmpty ? "豆瓣热播" : entry.area))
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
                        Button(action: { route = .detail(entry.item, [entry.item], entry.episodeIndex) }) {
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
                RemoteImage(urlString: entry.item.pic).frame(width: 96, height: 60)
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

    // MARK: 豆瓣高分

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
        Text("热播排名来自豆瓣实时热门榜 · 播放源由采集站按剧名匹配 · 仅供个人学习测试")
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

        let hot = await HotRanking.load(.hot, sources: store.enabledSources, filterAdult: store.filterAdult, forceRefresh: force)
        let high = try? await APIClient.shared.doubanFeed(type: "movie", tag: "豆瓣高分")

        guard loadToken == token else { return }
        hotItems = hot
        highlights = high ?? []
        if hot.isEmpty { errorMessage = "热播榜暂时不可用，请稍后重试或检查网络" }
        isLoading = false

        await loadRank()
    }

    @MainActor
    private func loadRank(force: Bool = false) async {
        let cached = HotRanking.items(rankCategory)
        if !cached.isEmpty && !force {
            rankItems = cached
            return
        }
        rankLoading = true
        let items = await HotRanking.load(
            rankCategory,
            sources: store.enabledSources,
            filterAdult: store.filterAdult,
            forceRefresh: force
        )
        rankItems = items
        rankLoading = false
    }
}
