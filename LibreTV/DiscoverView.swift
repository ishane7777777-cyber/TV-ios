import SwiftUI

struct DiscoverView: View {
    @EnvironmentObject private var store: AppStore

    // 上新浏览状态（两级分类）
    @State private var topCategory = "all"
    @State private var subCategory = "all"
    @State private var items: [SearchItem] = []
    @State private var isLoading = true
    @State private var isLoadingMore = false
    @State private var errorMessage: String?

    // 搜索状态
    @State private var query = ""
    @State private var groups: [SearchGroup] = []
    @State private var isSearching = false
    @State private var hasSearched = false
    @State private var searchError: String?
    @FocusState private var searchFocused: Bool
    @State private var debounceTask: Task<Void, Never>?
    @State private var searchToken = UUID()

    private let columns = [
        GridItem(.flexible(), spacing: 11),
        GridItem(.flexible(), spacing: 11),
        GridItem(.flexible(), spacing: 11)
    ]

    private var visible: [SearchItem] {
        LatestFeed.filterByCategory(items, top: topCategory, sub: subCategory)
    }

    var body: some View {
        NavigationView {
            ZStack {
                AppBackground()
                VStack(spacing: 0) {
                    // 固定顶部：标题 + 搜索框（+ 未搜索时的分类栏）
                    VStack(alignment: .leading, spacing: 12) {
                        header
                        searchBar
                        if !hasSearched {
                            topFilterRow
                            if topCategory == "movie" || topCategory == "tv" {
                                subFilterRow
                            }
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                    .padding(.bottom, 6)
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
        .task { await load() }
        .onDisappear { searchFocused = false }
    }

    // MARK: 顶部

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 5) {
                Text("发现")
                    .font(.system(size: 28, weight: .heavy))
                    .foregroundColor(Theme.text)
                Text("采集站上新 · 分类浏览 · 全网搜索")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.sub)
            }
            Spacer()
            Image(systemName: "sparkles")
                .font(.system(size: 18, weight: .light))
                .foregroundColor(Theme.violet)
        }
        .padding(.top, 8)
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 9) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Theme.sub)
                TextField("搜索电影、剧集、演员", text: $query)
                    .font(.system(size: 13))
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
                            .font(.system(size: 14))
                            .foregroundColor(Theme.sub2)
                    }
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

            Button(action: { runSearch(immediately: true) }) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Theme.gradient)
                        .frame(width: 46, height: 46)
                    Image(systemName: "arrow.right")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(Color(hex: 0x06121A))
                }
            }
            .buttonStyle(PlainButtonStyle())
        }
    }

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

    // MARK: 上新网格

    private var browseGrid: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                Text("采集站实时收录 · 按上架时间排序")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.sub2)
                    .padding(.top, 8)

                if isLoading && items.isEmpty {
                    LoadingStateView(text: "正在发现好片")
                        .padding(.top, 30)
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
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 18) {
                        ForEach(visible) { item in
                            NavigationLink(destination: DetailView(
                                initial: item,
                                alternatives: [item]
                            )) {
                                PosterCard(
                                    title: item.name,
                                    subtitle: LatestFeed.formatAddTime(item.addtime),
                                    cover: item.pic,
                                    tag: LatestFeed.badgeOf(item)
                                )
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                    }
                    if LatestFeed.canLoadMore() {
                        Button(action: { Task { await loadMore() } }) {
                            Text(isLoadingMore ? "加载中..." : "加载更多")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(Theme.cyan)
                                .frame(maxWidth: .infinity)
                                .frame(height: 42)
                                .background(Color.white.opacity(0.05))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .stroke(Theme.line, lineWidth: 1)
                                )
                                .cornerRadius(12)
                        }
                        .buttonStyle(PlainButtonStyle())
                        .disabled(isLoadingMore)
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 30)
        }
        .refreshable { await load() }
        .simultaneousGesture(TapGesture().onEnded { searchFocused = false })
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
            VStack(alignment: .leading, spacing: 18) {
                if isSearching {
                    LoadingStateView(text: "正在 \(store.enabledSources.count) 个源中搜索")
                        .padding(.top, 20)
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
                    HStack {
                        Text("找到 \(groups.count) 个结果 · 点击进详情播放")
                            .font(.system(size: 12))
                            .foregroundColor(Theme.sub)
                        Spacer()
                    }
                    ForEach(groups) { group in
                        NavigationLink(destination: DetailView(
                            initial: group.first,
                            alternatives: group.items
                        )) {
                            ResultGroupRow(group: group)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
            }
            .padding(.horizontal, 18)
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
            let found = try await APIClient.shared.search(
                keyword: keyword,
                sources: store.enabledSources,
                filterAdult: store.filterAdult
            )
            guard searchToken == token else { return }
            groups = AppStore.group(found)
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
