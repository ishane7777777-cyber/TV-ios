import SwiftUI

struct FeedFilter: Identifiable, Hashable {
    let id: String
    let title: String
    let type: String
    let tag: String

    static let all: [FeedFilter] = [
        FeedFilter(id: "movie", title: "电影", type: "movie", tag: "热门"),
        FeedFilter(id: "tv", title: "剧集", type: "tv", tag: "国产剧"),
        FeedFilter(id: "high", title: "豆瓣高分", type: "movie", tag: "豆瓣高分"),
        FeedFilter(id: "new", title: "最新", type: "movie", tag: "最新")
    ]
}

private enum HomeRoute: Hashable {
    case title(String)
    case detail(SearchItem, Int)
}

struct HomeView: View {
    @EnvironmentObject private var store: AppStore
    @Binding var selection: Int

    @State private var filter: FeedFilter = FeedFilter.all[0]
    @State private var movies: [DoubanItem] = []
    @State private var shows: [DoubanItem] = []
    @State private var highlights: [DoubanItem] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var loadToken = UUID()
    @State private var route: HomeRoute?
    @State private var showSearch = false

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
                            if isLoading && movies.isEmpty {
                                LoadingStateView(text: "正在准备今日片单")
                                    .padding(.top, 40)
                            } else if let error = errorMessage, movies.isEmpty {
                                MessageStateView(
                                    icon: "wifi.exclamationmark",
                                    title: "内容加载失败",
                                    message: error,
                                    actionTitle: "重新加载",
                                    action: { Task { await load() } }
                                )
                            } else {
                                if let hero = movies.first {
                                    heroCard(hero)
                                }
                                filterRow
                                if !movies.isEmpty {
                                    genreRow
                                }
                                continueRow
                                if !shows.isEmpty {
                                    showRow
                                }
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
        .onChange(of: filter) { _ in
            Task { await reloadSelected() }
        }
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

    private func heroCard(_ item: DoubanItem) -> some View {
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

                VStack {
                    HStack {
                        HStack(spacing: 5) {
                            Image(systemName: "star.fill")
                                .font(.system(size: 8))
                            Text("豆瓣 \(item.rating)")
                                .font(.system(size: 10, weight: .bold))
                        }
                        .foregroundColor(Theme.gold)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Color.black.opacity(0.5))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(Theme.gold.opacity(0.45), lineWidth: 1)
                        )
                        .cornerRadius(8)

                        Spacer()

                        Text("4K HDR · 杜比")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(Color.black.opacity(0.5))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(Color.white.opacity(0.18), lineWidth: 1)
                            )
                            .cornerRadius(8)
                    }
                    Spacer()
                }
                .padding(14)

                VStack(alignment: .leading, spacing: 6) {
                    Text(filter.id == "tv" ? "本周热剧 · 全网可搜" : "本月热映 · 全网可搜")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(1)
                        .foregroundColor(Theme.gold)
                    Text(item.title)
                        .font(.system(size: 27, weight: .heavy))
                        .foregroundColor(.white)
                        .lineLimit(2)
                    Text(filter.id == "tv" ? "剧集 · 多源聚合" : "电影 · 多源聚合")
                        .font(.system(size: 11))
                        .foregroundColor(Color(hex: 0xEBF2FA).opacity(0.72))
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
                            Image(systemName: "plus")
                                .font(.system(size: 10, weight: .bold))
                            Text("找片源")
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
                    }
                    .padding(.top, 6)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 16)

                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        HStack(spacing: 4) {
                            Capsule().fill(Theme.cyan).frame(width: 14, height: 4)
                            Capsule().fill(Color.white.opacity(0.35)).frame(width: 4, height: 4)
                            Capsule().fill(Color.white.opacity(0.35)).frame(width: 4, height: 4)
                        }
                    }
                }
                .padding(18)
            }
            .frame(height: 224)
            .cornerRadius(22)
            .shadow(color: Color.black.opacity(0.6), radius: 24, x: 0, y: 18)
        }
        .buttonStyle(PlainButtonStyle())
    }

    // MARK: 筛选

    private var filterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(FeedFilter.all) { item in
                    Button(action: { filter = item }) {
                        ChipView(title: item.title, isOn: filter.id == item.id)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
        }
    }

    private var genreRow: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "正在热播", action: "全部") {
                selection = 2
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 11) {
                    ForEach(movies.prefix(8)) { item in
                        Button(action: { route = .title(item.title) }) {
                            PosterCard(
                                title: item.title,
                                subtitle: filter.id == "tv" ? "剧集" : "电影",
                                cover: item.cover,
                                rating: item.rating,
                                tag: filter.id == "tv" ? nil : "4K"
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

    private var showRow: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "热门剧集", action: "更多") {
                selection = 1
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 11) {
                    ForEach(shows.prefix(8)) { item in
                        Button(action: { route = .title(item.title) }) {
                            PosterCard(
                                title: item.title,
                                subtitle: "剧集",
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

    private var highlightRow: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "高分电影", action: "更多") {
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
        Text("内容来自公开聚合接口，仅供个人学习与测试使用")
            .font(.system(size: 10))
            .foregroundColor(Theme.sub2)
            .frame(maxWidth: .infinity)
            .padding(.top, 12)
    }

    // MARK: 数据

    @MainActor
    private func load() async {
        let token = UUID()
        loadToken = token
        isLoading = true
        errorMessage = nil
        do {
            async let hot = APIClient.shared.doubanFeed(type: filter.type, tag: filter.tag)
            async let tv = APIClient.shared.doubanFeed(type: "tv", tag: "国产剧")
            async let high = APIClient.shared.doubanFeed(type: "movie", tag: "豆瓣高分")
            let (hotItems, tvItems, highItems) = try await (hot, tv, high)
            guard loadToken == token else { return }
            movies = hotItems
            shows = tvItems
            highlights = highItems
        } catch {
            guard loadToken == token else { return }
            errorMessage = error.localizedDescription
        }
        guard loadToken == token else { return }
        isLoading = false
    }

    @MainActor
    private func reloadSelected() async {
        let token = UUID()
        loadToken = token
        isLoading = true
        errorMessage = nil
        do {
            let result = try await APIClient.shared.doubanFeed(type: filter.type, tag: filter.tag)
            guard loadToken == token else { return }
            movies = result
        } catch {
            guard loadToken == token else { return }
            errorMessage = error.localizedDescription
        }
        guard loadToken == token else { return }
        isLoading = false
    }
}
