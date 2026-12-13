import SwiftUI

struct DramaView: View {
    @EnvironmentObject private var store: AppStore

    @State private var source: SourceConfig?
    @State private var items: [SearchItem] = []
    @State private var isLoading = true
    @State private var isLoadingMore = false
    @State private var errorMessage: String?
    @State private var page = 1
    @State private var loadToken = UUID()

    private let columns = [
        GridItem(.flexible(), spacing: 11),
        GridItem(.flexible(), spacing: 11),
        GridItem(.flexible(), spacing: 11)
    ]

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    header

                    if isLoading && items.isEmpty {
                        LoadingStateView(text: "正在加载短剧")
                            .padding(.top, 40)
                    } else if let error = errorMessage, items.isEmpty {
                        MessageStateView(
                            icon: "wifi.exclamationmark",
                            title: "短剧加载失败",
                            message: error,
                            actionTitle: "重试",
                            action: { Task { await load() } }
                        )
                    } else if items.isEmpty {
                        MessageStateView(
                            icon: "film",
                            title: "暂时没有短剧",
                            message: "换个时间再来看看吧"
                        )
                    } else {
                        grid
                        if items.count >= 20 {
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
            .refreshable { await load() }
        }
        .navigationTitle("短剧")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("短剧")
                .font(.system(size: 24, weight: .heavy))
                .foregroundColor(Theme.text)
            Text(source.map { "片源来自 \($0.name)" } ?? "热门短剧 · 多源聚合")
                .font(.system(size: 12))
                .foregroundColor(Theme.sub)
        }
    }

    private var grid: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 18) {
            ForEach(items) { item in
                NavigationLink(destination: DetailView(initial: item, alternatives: [item])) {
                    PosterCard(
                        title: item.name,
                        subtitle: item.remarks?.isEmpty == false ? item.remarks! : "短剧",
                        cover: item.pic,
                        rating: ""
                    )
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
    }

    @MainActor
    private func load() async {
        let token = UUID()
        loadToken = token
        isLoading = true
        errorMessage = nil
        source = nil
        items = []
        page = 1

        for src in store.enabledSources {
            guard loadToken == token else { return }
            do {
                let list = try await APIClient.shared.dramaList(source: src, page: 1)
                guard loadToken == token else { return }
                if !list.isEmpty {
                    source = src
                    items = list
                    page = 2
                    isLoading = false
                    return
                }
            } catch {
                // 该源无短剧分类或请求失败，继续尝试下一个源
            }
        }
        guard loadToken == token else { return }
        isLoading = false
        errorMessage = "未能从已启用的源加载短剧，请稍后重试"
    }

    @MainActor
    private func loadMore() async {
        guard !isLoadingMore, let source = source else { return }
        isLoadingMore = true
        do {
            let more = try await APIClient.shared.dramaList(source: source, page: page)
            let existing = Set(items.map { $0.id })
            items.append(contentsOf: more.filter { !existing.contains($0.id) })
            page += 1
        } catch {
            // 加载更多失败，保持现状
        }
        isLoadingMore = false
    }
}
