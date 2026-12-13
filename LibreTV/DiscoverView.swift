import SwiftUI

struct DiscoverView: View {
    @State private var type: String = "movie"
    @State private var tag: String = "热门"
    @State private var items: [DoubanItem] = []
    @State private var isLoading = true
    @State private var isLoadingMore = false
    @State private var errorMessage: String?
    @State private var pageStart = 0
    @State private var loadToken = UUID()

    private let pageSize = 24

    private var tags: [String] {
        if type == "tv" {
            return ["国产剧", "美剧", "韩剧", "日剧", "英剧", "日本动画"]
        }
        return ["热门", "最新", "豆瓣高分"]
    }

    private let columns = [
        GridItem(.flexible(), spacing: 11),
        GridItem(.flexible(), spacing: 11),
        GridItem(.flexible(), spacing: 11)
    ]

    var body: some View {
        NavigationView {
            ZStack {
                AppBackground()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        header
                        typeSwitch
                        tagRow

                        if isLoading && items.isEmpty {
                            LoadingStateView(text: "正在发现好片")
                                .padding(.top, 30)
                        } else if let error = errorMessage, items.isEmpty {
                            MessageStateView(
                                icon: "wifi.exclamationmark",
                                title: "加载失败",
                                message: error,
                                actionTitle: "重试",
                                action: { Task { await load(reset: true) } }
                            )
                        } else if items.isEmpty {
                            MessageStateView(
                                icon: "film",
                                title: "这个分类暂时没有内容",
                                message: "换个标签看看，或直接去搜索片名"
                            )
                        } else {
                            LazyVGrid(columns: columns, alignment: .leading, spacing: 18) {
                                ForEach(items) { item in
                                    NavigationLink(destination: TitleSearchView(title: item.title)) {
                                        PosterCard(
                                            title: item.title,
                                            subtitle: type == "tv" ? "剧集" : "电影",
                                            cover: item.cover,
                                            rating: item.rating
                                        )
                                    }
                                    .buttonStyle(PlainButtonStyle())
                                }
                            }
                            if items.count >= pageSize {
                                Button(action: { Task { await loadMore() } }) {
                                    Text(isLoadingMore ? "加载中..." : "加载更多")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(Theme.cyan)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 42)
                                        .background(Theme.cyan.opacity(0.10))
                                        .cornerRadius(12)
                                }
                                .buttonStyle(PlainButtonStyle())
                                .padding(.top, 4)
                            }
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                    .padding(.bottom, 30)
                }
                .refreshable { await load(reset: true) }
            }
            .navigationBarHidden(true)
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .task { await load(reset: true) }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 5) {
                Text("发现")
                    .font(.system(size: 28, weight: .heavy))
                    .foregroundColor(Theme.text)
                Text("豆瓣口碑片单 · 多源搜索观看")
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

    private var typeSwitch: some View {
        HStack(spacing: 8) {
            typeButton(title: "电影", value: "movie")
            typeButton(title: "剧集", value: "tv")
            NavigationLink(destination: DramaView()) {
                Text("短剧")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Theme.sub)
                    .padding(.horizontal, 18)
                    .frame(height: 36)
                    .background(Color.clear)
                    .overlay(
                        RoundedRectangle(cornerRadius: 11)
                            .stroke(Theme.line, lineWidth: 1)
                    )
                    .cornerRadius(11)
            }
            .buttonStyle(PlainButtonStyle())
            Spacer()
        }
    }

    private func typeButton(title: String, value: String) -> some View {
        Button(action: {
            guard type != value else { return }
            type = value
            tag = value == "tv" ? "国产剧" : "热门"
            Task { await load(reset: true) }
        }) {
            Text(title)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(type == value ? Theme.text : Theme.sub)
                .padding(.horizontal, 18)
                .frame(height: 36)
                .background(type == value ? Theme.card2 : Color.clear)
                .overlay(
                    RoundedRectangle(cornerRadius: 11)
                        .stroke(type == value ? Theme.lineStrong : Theme.line, lineWidth: 1)
                )
                .cornerRadius(11)
        }
        .buttonStyle(PlainButtonStyle())
    }

    private var tagRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(tags, id: \.self) { value in
                    Button(action: {
                        guard tag != value else { return }
                        tag = value
                        Task { await load(reset: true) }
                    }) {
                        ChipView(title: value, isOn: tag == value)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
        }
    }

    @MainActor
    private func load(reset: Bool) async {
        let token = UUID()
        loadToken = token
        if reset {
            isLoading = true
            errorMessage = nil
            pageStart = 0
        } else {
            isLoadingMore = true
        }
        do {
            let result = try await APIClient.shared.doubanFeed(
                type: type,
                tag: tag,
                pageSize: pageSize,
                pageStart: reset ? 0 : pageStart
            )
            guard loadToken == token else { return }
            if reset {
                items = result
            } else {
                let existing = Set(items.map { $0.id })
                items.append(contentsOf: result.filter { !existing.contains($0.id) })
            }
            pageStart = items.count
        } catch {
            guard loadToken == token else { return }
            errorMessage = error.localizedDescription
        }
        guard loadToken == token else { return }
        isLoading = false
        isLoadingMore = false
    }

    @MainActor
    private func loadMore() async {
        guard !isLoadingMore else { return }
        await load(reset: false)
    }
}
