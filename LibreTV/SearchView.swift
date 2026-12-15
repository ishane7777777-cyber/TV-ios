import SwiftUI

struct SearchView: View {
    var body: some View {
        NavigationView {
            SearchContentView(showsBackBar: false)
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
}

struct SearchContentView: View {
    var showsBackBar: Bool = true
    var autoFocus: Bool = false

    @Environment(\.presentationMode) private var presentationMode
    @EnvironmentObject private var store: AppStore
    @FocusState private var searchFocused: Bool
    @State private var query = ""
    @State private var groups: [SearchGroup] = []
    @State private var isSearching = false
    @State private var hasSearched = false
    @State private var errorMessage: String?
    @State private var debounceTask: Task<Void, Never>?
    @State private var searchToken = UUID()

    private let hotKeywords = ["沙丘", "繁花", "奥本海默", "流浪地球", "庆余年", "周处除三害"]

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 0) {
                searchHeader
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        if query.trimmingCharacters(in: .whitespaces).isEmpty {
                            emptyState
                        } else if isSearching {
                            LoadingStateView(text: "正在 \(store.enabledSources.count) 个源中搜索")
                                .padding(.top, 20)
                        } else if let error = errorMessage {
                            MessageStateView(
                                icon: "exclamationmark.triangle",
                                title: "搜索失败",
                                message: error,
                                actionTitle: "重试",
                                action: { runSearch(immediately: true) }
                            )
                        } else if groups.isEmpty && hasSearched {
                            MessageStateView(
                                icon: "magnifyingglass",
                                title: "没有找到相关资源",
                                message: "换个关键词试试，或检查是否启用了数据源"
                            )
                        } else {
                            resultHeader
                            ForEach(groups) { group in
                                NavigationLink(destination: DetailView(
                                    initial: group.first,
                                    alternatives: group.items
                                )) {
                                    ResultGroupRow(group: group)
                                }
                                .buttonStyle(PlainButtonStyle())
                            }
                            footer
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 14)
                    .padding(.bottom, 30)
                }
                .simultaneousGesture(
                    TapGesture().onEnded { searchFocused = false }
                )
            }
        }
        .navigationBarHidden(true)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") { searchFocused = false }
            }
        }
        .onDisappear { searchFocused = false }
        .onAppear {
            guard autoFocus else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                searchFocused = true
            }
        }
    }

    // MARK: 搜索头

    private var searchHeader: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                if showsBackBar {
                    Button(action: { presentationMode.wrappedValue.dismiss() }) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(Theme.text)
                            .frame(width: 26, height: 32, alignment: .leading)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
                Text("搜索")
                    .font(.system(size: 26, weight: .heavy))
                    .foregroundColor(Theme.text)
                Text("\(store.enabledSources.count) 个源在线")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(Theme.cyan)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Theme.cyan.opacity(0.12))
                    .cornerRadius(5)
                Spacer()
            }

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
                    if !query.isEmpty {
                        Button(action: { query = ""; reset() }) {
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

                Button(action: {
                    if searchFocused {
                        searchFocused = false
                    } else {
                        runSearch(immediately: true)
                    }
                }) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Theme.gradient)
                            .frame(width: searchFocused ? 54 : 46, height: 46)
                        if searchFocused {
                            Text("取消")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(Color(hex: 0x06121A))
                        } else {
                            Image(systemName: "arrow.right")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(Color(hex: 0x06121A))
                        }
                    }
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 10)
        .padding(.bottom, 4)
        .background(Theme.bg.opacity(0.96))
        .onChange(of: query) { value in
            debounceTask?.cancel()
            let trimmed = value.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else {
                reset()
                return
            }
            debounceTask = Task {
                try? await Task.sleep(nanoseconds: 500_000_000)
                if Task.isCancelled { return }
                await performSearch(trimmed)
            }
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 12) {
                Text("热门搜索")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(Theme.text)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 82), spacing: 8)], alignment: .leading, spacing: 8) {
                    ForEach(hotKeywords, id: \.self) { keyword in
                        Button(action: {
                            query = keyword
                            searchFocused = false
                            runSearch(immediately: true)
                        }) {
                            Text(keyword)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(Color(hex: 0xAEB8C8))
                                .padding(.horizontal, 12)
                                .frame(height: 34)
                                .frame(maxWidth: .infinity)
                                .background(Color.white.opacity(0.055))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(Theme.line, lineWidth: 1)
                                )
                                .cornerRadius(10)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("搜索说明")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(Theme.text)
                tipRow(icon: "bolt.horizontal", text: "并行搜索所有已启用的数据源")
                tipRow(icon: "rectangle.stack", text: "同名结果自动合并，可按源切换线路")
                tipRow(icon: "play.rectangle", text: "选中剧集即可使用内置播放器观看")
            }

            Spacer(minLength: 20)
        }
        .padding(.top, 12)
    }

    private func tipRow(icon: String, text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .light))
                .foregroundColor(Theme.cyan)
                .frame(width: 24)
            Text(text)
                .font(.system(size: 12))
                .foregroundColor(Theme.sub)
        }
    }

    private var resultHeader: some View {
        HStack {
            Text("找到 \(groups.count) 个结果")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(Theme.sub)
            Spacer()
            Text("按相关度排序")
                .font(.system(size: 10))
                .foregroundColor(Theme.sub2)
        }
    }

    private var footer: some View {
        Text("结果来自你启用的数据源，播放速度取决于源站")
            .font(.system(size: 10))
            .foregroundColor(Theme.sub2)
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
    }

    // MARK: 行为

    private func runSearch(immediately: Bool) {
        debounceTask?.cancel()
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        debounceTask = Task {
            if !immediately {
                try? await Task.sleep(nanoseconds: 300_000_000)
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
            errorMessage = "还没有启用的数据源，请到「我的 - 数据源管理」中开启"
            return
        }
        let token = UUID()
        searchToken = token
        isSearching = true
        errorMessage = nil
        hasSearched = true
        do {
            let items = try await APIClient.shared.searchStaged(
                keyword: keyword,
                sources: store.enabledSources,
                filterAdult: store.filterAdult
            ) { merged in
                guard self.searchToken == token else { return }
                self.groups = AppStore.group(merged)
            }
            guard searchToken == token else { return }
            groups = AppStore.group(items)
            if items.isEmpty { errorMessage = "没有找到相关资源，换个关键词试试" }
        } catch {
            guard searchToken == token else { return }
            errorMessage = error.localizedDescription
            groups = []
        }
        guard searchToken == token else { return }
        isSearching = false
    }

    private func reset() {
        groups = []
        hasSearched = false
        isSearching = false
        errorMessage = nil
    }
}

// MARK: - 标题搜索（从豆瓣片单进入）

struct TitleSearchView: View {
    @EnvironmentObject private var store: AppStore
    let title: String

    @State private var groups: [SearchGroup] = []
    @State private var isLoading = true
    @State private var errorMessage: String?

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    if isLoading {
                        LoadingStateView(text: "正在查找《\(title)》的片源")
                            .padding(.top, 30)
                    } else if let error = errorMessage {
                        MessageStateView(
                            icon: "wifi.exclamationmark",
                            title: "搜索失败",
                            message: error,
                            actionTitle: "重试",
                            action: { Task { await search() } }
                        )
                    } else if groups.isEmpty {
                        MessageStateView(
                            icon: "film",
                            title: "暂时没有找到片源",
                            message: "可以尝试在搜索页更换关键词"
                        )
                    } else {
                        Text("《\(title)》共找到 \(groups.count) 个结果")
                            .font(.system(size: 12))
                            .foregroundColor(Theme.sub)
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
                .padding(.top, 16)
                .padding(.bottom, 30)
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarHidden(false)
        .task { await search() }
    }

    @MainActor
    private func search() async {
        isLoading = true
        errorMessage = nil
        do {
            let items = try await APIClient.shared.search(
                keyword: title,
                sources: store.enabledSources,
                filterAdult: store.filterAdult
            )
            groups = AppStore.group(items)
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
}

// MARK: - 结果行

struct ResultGroupRow: View {
    let group: SearchGroup

    var body: some View {
        HStack(spacing: 12) {
            RemoteImage(urlString: group.first.pic)
                .frame(width: 62, height: 88)
                .cornerRadius(9)
                .overlay(
                    RoundedRectangle(cornerRadius: 9)
                        .stroke(Theme.line, lineWidth: 1)
                )

            VStack(alignment: .leading, spacing: 6) {
                Text(group.name)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Theme.text)
                    .lineLimit(1)

                Text(group.first.metaLine.isEmpty ? "影视资源" : group.first.metaLine)
                    .font(.system(size: 11))
                    .foregroundColor(Theme.sub)

                if let remarks = group.first.remarks, !remarks.isEmpty {
                    Text(remarks)
                        .font(.system(size: 10))
                        .foregroundColor(Theme.sub2)
                        .lineLimit(1)
                }

                HStack(spacing: 5) {
                    ForEach(group.items.prefix(3)) { item in
                        SourceBadge(text: item.sourceName)
                    }
                    if group.items.count > 3 {
                        Text("+\(group.items.count - 3)")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundColor(Theme.sub)
                    }
                }
            }

            Spacer(minLength: 4)

            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(Theme.sub2)
        }
        .padding(10)
        .background(Color.white.opacity(0.035))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(Theme.line, lineWidth: 1)
        )
        .cornerRadius(14)
    }
}
