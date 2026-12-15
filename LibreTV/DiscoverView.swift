import SwiftUI

struct DiscoverView: View {
    @EnvironmentObject private var store: AppStore

    @State private var topCategory = "all"
    @State private var subCategory = "all"
    @State private var items: [SearchItem] = []
    @State private var isLoading = true
    @State private var isLoadingMore = false
    @State private var errorMessage: String?

    @State private var query = ""
    @State private var groups: [SearchGroup] = []
    @State private var isSearching = false
    @State private var hasSearched = false
    @State private var searchError: String?
    @FocusState private var searchFocused: Bool
    @State private var debounceTask: Task<Void, Never>?
    @State private var searchToken = UUID()

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    private var visible: [SearchItem] {
        LatestFeed.filterByCategory(items, top: topCategory, sub: subCategory)
    }

    var body: some View {
        NavigationView {
            ZStack {
                AppBackground()
                VStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        brandRow
                        discoverTitle
                        searchBar
                        if !hasSearched {
                            segCategories
                            if topCategory == "movie" || topCategory == "tv" {
                                subChips
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                    .padding(.bottom, 8)
                    .background(Theme.bg.opacity(0.96))

                    if hasSearched {
                        searchResults
                    } else {
                        browseGrid
                    }
                }
            }
            .navigationBarHidden(true)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") { searchFocused = false }
                }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .task {
            await load()
            if store.focusDiscoverSearch {
                store.focusDiscoverSearch = false
                searchFocused = true
            }
        }
        .onChange(of: store.focusDiscoverSearch) { focus in
            if focus {
                store.focusDiscoverSearch = false
                searchFocused = true
            }
        }
        .onDisappear { searchFocused = false }
    }

    // MARK: 顶部

    private var brandRow: some View {
        HStack(spacing: 10) {
            BrandMark(size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text("MyTV")
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundColor(Theme.text)
                Text("PREMIUM CINEMA")
                    .font(.system(size: 9, weight: .bold))
                    .tracking(2)
                    .foregroundColor(Theme.sub2)
            }
            Spacer()
        }
    }

    private var discoverTitle: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 0) {
                    Text("发")
                        .font(.system(size: 31, weight: .heavy))
                        .foregroundColor(Theme.text)
                    Text("现")
                        .font(.system(size: 31, weight: .heavy))
                        .foregroundStyle(Theme.gradient)
                }
                Text("采集站实时上新 · 分类浏览 · 全网搜索")
                    .font(.system(size: 10.5))
                    .foregroundColor(Theme.sub2)
            }
            Spacer()
            Button(action: { Task { await load() } }) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11)
                        .fill(Color.white.opacity(0.05))
                        .frame(width: 34, height: 34)
                    RoundedRectangle(cornerRadius: 11)
                        .stroke(Theme.line, lineWidth: 1)
                        .frame(width: 34, height: 34)
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Theme.cyan)
                }
            }
            .buttonStyle(PlainButtonStyle())
            .padding(.bottom, 4)
        }
        .padding(.top, 20)
    }

    private var searchBar: some View {
        HStack(spacing: 9) {
            HStack(spacing: 11) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(Theme.cyan)
                TextField("搜索电影、剧集、演员…", text: $query)
                    .font(.system(size: 12.5))
                    .foregroundColor(Theme.text)
                    .accentColor(Theme.cyan)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                    .submitLabel(.search)
                    .focused($searchFocused)
                    .onSubmit { runSearch(immediately: true) }
                    .onChange(of: query) { _ in runSearch(immediately: false) }
                if !query.isEmpty {
                    Button(action: { query = ""; resetSearch() }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 15))
                            .foregroundColor(Theme.sub2)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 48)
            .background(Color.white.opacity(0.055))
            .overlay(
                RoundedRectangle(cornerRadius: 15)
                    .stroke(Theme.cyan.opacity(0.5), lineWidth: 1)
            )
            .cornerRadius(15)

            Button(action: { runSearch(immediately: true) }) {
                ZStack {
                    RoundedRectangle(cornerRadius: 15)
                        .fill(Theme.gradient)
                        .frame(width: 48, height: 48)
                    Image(systemName: "arrow.right")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(Color(hex: 0x06121A))
                }
            }
            .buttonStyle(PlainButtonStyle())
        }
        .padding(.top, 14)
    }

    private var segCategories: some View {
        HStack(spacing: 5) {
            ForEach(LatestFeed.topCategories) { cat in
                let on = topCategory == cat.id
                Button(action: {
                    topCategory = cat.id
                    subCategory = "all"
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: topIcon(cat.id))
                            .font(.system(size: 14, weight: .semibold))
                        Text(cat.title)
                            .font(.system(size: 12, weight: .bold))
                    }
                    .frame(maxWidth: .infinity, minHeight: 36)
                    .foregroundColor(on ? Theme.cyan : Theme.sub)
                    .background(
                        RoundedRectangle(cornerRadius: 11)
                            .fill(on ? Theme.card2 : Color.white.opacity(0.04))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 11)
                            .stroke(on ? Theme.cyan.opacity(0.42) : Theme.line, lineWidth: 1)
                    )
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
        .padding(5)
        .background(Color.white.opacity(0.04))
        .cornerRadius(15)
        .overlay(RoundedRectangle(cornerRadius: 15).stroke(Theme.line, lineWidth: 1))
        .padding(.top, 18)
    }

    private func topIcon(_ id: String) -> String {
        switch id {
        case "movie": return "film"
        case "tv": return "tv"
        case "variety": return "sparkles"
        default: return "square.grid.2x2"
        }
    }

    private var subChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(LatestFeed.subCategories) { cat in
                    let on = subCategory == cat.id
                    Button(action: { subCategory = cat.id }) {
                        Text(cat.title)
                            .font(.system(size: 11, weight: on ? .heavy : .medium))
                            .foregroundColor(on ? Color(hex: 0x06121A) : Theme.sub)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(on ? AnyView(Theme.gradient) : AnyView(Color.white.opacity(0.035)))
                            .cornerRadius(50)
                            .overlay(
                                RoundedRectangle(cornerRadius: 50)
                                    .stroke(on ? Color.clear : Theme.line, lineWidth: 1)
                            )
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
        }
        .padding(.top, 11)
    }

    // MARK: 上新网格

    private var browseGrid: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 7) {
                    Circle().fill(Theme.cyan).frame(width: 6, height: 6)
                    Text("\(store.enabledSources.count) 个源实时聚合 · 按上架时间排序")
                        .font(.system(size: 10.5))
                        .foregroundColor(Theme.sub2)
                    Spacer()
                }
                .padding(.top, 8)

                if isLoading && items.isEmpty {
                    LoadingStateView(text: "正在发现好片")
                        .padding(.top, 20)
                } else if let error = errorMessage, items.isEmpty {
                    MessageStateView(
                        icon: "wifi.exclamationmark",
                        title: "加载失败",
                        message: error,
                        actionTitle: "重试",
                        action: { Task { await load() } }
                    )
                } else if visible.isEmpty {
                    MessageStateView(
                        icon: "film",
                        title: "「\(categoryTitle)」暂时没有内容",
                        message: "换个分类看看，或点右上角刷新"
                    )
                } else {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 14) {
                        ForEach(visible) { item in
                            NavigationLink(destination: DetailView(
                                initial: item,
                                alternatives: [item]
                            )) {
                                feedPoster(item)
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                    }
                    Button(action: { Task { await loadMore() } }) {
                        HStack(spacing: 7) {
                            Image(systemName: "plus.circle")
                                .font(.system(size: 13, weight: .semibold))
                            Text(isLoadingMore ? "加载中..." : "加载更多")
                                .font(.system(size: 11.5, weight: .bold))
                        }
                        .foregroundColor(Theme.cyan)
                        .frame(maxWidth: .infinity)
                        .frame(height: 42)
                        .background(Color.white.opacity(0.045))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Theme.lineStrong, lineWidth: 1)
                        )
                        .cornerRadius(12)
                    }
                    .buttonStyle(PlainButtonStyle())
                    .disabled(isLoadingMore)
                    .padding(.top, 6)
                }

                Text("内容由多平台实时聚合 · 每日更新")
                    .font(.system(size: 9.5))
                    .foregroundColor(Theme.sub2)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
                    .padding(.top, 12)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 30)
        }
        .refreshable { await load() }
        .simultaneousGesture(TapGesture().onEnded { searchFocused = false })
    }

    @ViewBuilder
    private func feedPoster(_ item: SearchItem) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                RemoteImage(urlString: item.pic)
                    .frame(height: 132)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .cornerRadius(13)
                LinearGradient(
                    colors: [Color.clear, Color(hex: 0x05070B).opacity(0.7)],
                    startPoint: .top, endPoint: .bottom
                )
                .cornerRadius(13)

                VStack {
                    HStack {
                        Text("NEW")
                            .font(.system(size: 8, weight: .heavy))
                            .foregroundColor(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Theme.gradient)
                            .cornerRadius(5)
                        Spacer()
                    }
                    Spacer()
                    Text(item.sourceName)
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundColor(Color(hex: 0xDCE4EF))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color(hex: 0x05070B).opacity(0.6))
                        .cornerRadius(4)
                }
                .padding(7)
            }
            .overlay(RoundedRectangle(cornerRadius: 13).stroke(Theme.line, lineWidth: 1))

            Text(item.name)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(Theme.text)
                .lineLimit(1)
                .padding(.top, 7)
            Text(LatestFeed.formatAddTime(item.addtime).isEmpty
                ? LatestFeed.badgeOf(item)
                : LatestFeed.formatAddTime(item.addtime))
                .font(.system(size: 9))
                .foregroundColor(Theme.sub2)
                .lineLimit(1)
                .padding(.top, 3)
        }
    }

    private var categoryTitle: String {
        var title = LatestFeed.topLabel(topCategory)
        if subCategory != "all" {
            title += " · \(LatestFeed.subLabel(subCategory))"
        }
        return title
    }

    // MARK: 搜索结果

    private var searchResults: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 7) {
                    Circle().fill(Theme.cyan).frame(width: 6, height: 6)
                    Text("在 \(store.enabledSources.count) 个源中找到 \(groups.count) 组结果 · 点击进详情播放")
                        .font(.system(size: 11))
                        .foregroundColor(Theme.sub)
                    Spacer()
                }

                if isSearching {
                    LoadingStateView(text: "正在 \(store.enabledSources.count) 个源中搜索")
                        .padding(.top, 10)
                } else if let error = searchError {
                    MessageStateView(
                        icon: "exclamationmark.triangle",
                        title: "搜索失败",
                        message: error,
                        actionTitle: "重试",
                        action: { runSearch(immediately: true) }
                    )
                } else if groups.isEmpty {
                    MessageStateView(
                        icon: "magnifyingglass",
                        title: "没有找到相关资源",
                        message: "换个关键词试试，或检查是否启用了数据源"
                    )
                } else {
                    ForEach(groups) { group in
                        NavigationLink(destination: DetailView(
                            initial: group.first,
                            alternatives: group.items
                        )) {
                            ResultGroupRow(group: group)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                    Text("结果来自你启用的数据源，播放速度取决于源站")
                        .font(.system(size: 10))
                        .foregroundColor(Theme.sub2)
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)
                        .padding(.top, 6)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 30)
        }
        .simultaneousGesture(TapGesture().onEnded { searchFocused = false })
    }

    // MARK: 行为

    @MainActor
    private func load() async {
        isLoading = true
        errorMessage = nil
        let result = await LatestFeed.load(
            sources: store.enabledSources,
            filterAdult: store.filterAdult
        )
        items = LatestFeed.allItems()
        if result.isEmpty {
            errorMessage = "数据源暂时不可用，请稍后重试或检查数据源设置"
        }
        isLoading = false
    }

    @MainActor
    private func loadMore() async {
        guard !isLoadingMore else { return }
        isLoadingMore = true
        let added = await LatestFeed.loadMore(sources: store.enabledSources, filterAdult: store.filterAdult)
        if added { items = LatestFeed.allItems() }
        isLoadingMore = false
    }

    private func runSearch(immediately: Bool) {
        debounceTask?.cancel()
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else {
            resetSearch()
            return
        }
        debounceTask = Task {
            if !immediately {
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
            if Task.isCancelled { return }
            await performSearch(trimmed)
        }
    }

    @MainActor
    private func performSearch(_ keyword: String) async {
        guard !store.enabledSources.isEmpty else {
            groups = []
            hasSearched = true
            searchError = "还没有启用的数据源，请到「我的 - 数据源管理」中开启"
            return
        }
        let token = UUID()
        searchToken = token
        isSearching = true
        searchError = nil
        hasSearched = true
        do {
            let found = try await APIClient.shared.searchStaged(
                keyword: keyword,
                sources: store.enabledSources,
                filterAdult: store.filterAdult
            ) { merged in
                guard self.searchToken == token else { return }
                self.groups = AppStore.group(merged)
            }
            guard searchToken == token else { return }
            groups = AppStore.group(found)
            if found.isEmpty { searchError = "没有找到相关资源，换个关键词试试" }
        } catch {
            guard searchToken == token else { return }
            searchError = error.localizedDescription
            groups = []
        }
        guard searchToken == token else { return }
        isSearching = false
    }

    private func resetSearch() {
        debounceTask?.cancel()
        groups = []
        hasSearched = false
        isSearching = false
        searchError = nil
    }
}
