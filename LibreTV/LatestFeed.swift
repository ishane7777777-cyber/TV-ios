import Foundation

/// 采集源「最近上新」聚合仓库：多源并发拉取、按上架时间合并、跨源去重、内存缓存兜底。
/// 分类体系为两级：一级 全部/电影/电视剧/综艺；二级 国剧/美剧/日韩剧/其他（电影与电视剧通用）。
enum LatestFeed {

    private static let cacheTTL: TimeInterval = 30 * 60
    private static let maxSources = 12   // 走服务端代理后源可达性高，让所有启用源参与，避免单源依赖
    private static let homeLimit = 60
    private static let maxPages = 12
    private static let prefetchPages = 4 // 首屏预拉页数：池子够大，各分类才有充足内容

    private static var cached: [SearchItem] = []
    private static var cachedAt: Date = .distantPast
    private static var pagesLoaded = 0

    static var lastUpdatedAt: Date { cachedAt }
    static var cachedCount: Int { cached.count }

    // MARK: - 加载

    /// 首次/过期时拉第 1 页；否则返回缓存。全部源失败时保留旧缓存兜底。
    @MainActor
    static func load(sources: [SourceConfig], filterAdult: Bool, forceRefresh: Bool = false) async -> [SearchItem] {
        let now = Date()
        if !forceRefresh && !cached.isEmpty && now.timeIntervalSince(cachedAt) < cacheTTL {
            return cached
        }
        // 首屏预拉多页：单源单页仅 20 条且动漫占比高，预拉多页并跨源合并后，
        // 电影/电视剧/综艺 各分类才有充足内容。fetchPage 内部已并发所有源，
        // 这里顺序拉各页以避免额外的并发语法风险。全部源失败时保留旧缓存兜底。
        var collected: [[SearchItem]] = []
        for p in 1...prefetchPages {
            collected.append(await fetchPage(sources: sources, filterAdult: filterAdult, page: p))
        }
        let fresh = merge(existing: [], incoming: collected.flatMap { $0 })
        if !fresh.isEmpty {
            cached = fresh
            cachedAt = Date()
            pagesLoaded = prefetchPages
        }
        return cached
    }

    /// 首页只取前 homeLimit 条。
    static func homeItems() -> [SearchItem] { Array(cached.prefix(homeLimit)) }

    /// 发现页用全量缓存（分页累积）。
    static func allItems() -> [SearchItem] { cached }

    /// 合并下一页，返回是否真的拉到了新内容。
    @MainActor
    static func loadMore(sources: [SourceConfig], filterAdult: Bool) async -> Bool {
        if cached.isEmpty {
            let first = await fetchPage(sources: sources, filterAdult: filterAdult, page: 1)
            if first.isEmpty { return false }
            cached = first
            pagesLoaded = 1
            cachedAt = Date()
            return true
        }
        guard pagesLoaded < maxPages else { return false }
        let next = pagesLoaded + 1
        let more = await fetchPage(sources: sources, filterAdult: filterAdult, page: next)
        if more.isEmpty { return false }
        let before = cached.count
        cached = merge(existing: cached, incoming: more)
        pagesLoaded = next
        cachedAt = Date()
        return cached.count > before
    }

    static func canLoadMore() -> Bool { pagesLoaded < maxPages }

    private static func fetchPage(sources: [SourceConfig], filterAdult: Bool, page: Int) async -> [SearchItem] {
        let picked = Array(sources.prefix(maxSources))
        guard !picked.isEmpty else { return [] }
        let lists = await withTaskGroup(of: [SearchItem].self) { group -> [[SearchItem]] in
            for source in picked {
                group.addTask {
                    do {
                        return try await APIClient.shared.fetchLatest(
                            source: source, page: page, filterAdult: filterAdult
                        )
                    } catch {
                        return []
                    }
                }
            }
            var result: [[SearchItem]] = []
            for await list in group { result.append(list) }
            return result
        }
        return merge(existing: [], incoming: lists.flatMap { $0 })
    }

    /// 按规范化片名跨源去重；同名保留上架时间最新的一条；再按时间倒序。
    private static func merge(existing: [SearchItem], incoming: [SearchItem]) -> [SearchItem] {
        var byName: [String: SearchItem] = [:]
        var order: [String] = []
        for item in existing + incoming {
            let key = AppStore.normalizedName(item.name)
            if key.isEmpty { continue }
            if byName[key] == nil { order.append(key) }
            if let old = byName[key] {
                if timeKey(item) > timeKey(old) { byName[key] = item }
            } else {
                byName[key] = item
            }
        }
        return order.compactMap { byName[$0] }.sorted { timeKey($0) > timeKey($1) }
    }

    private static func timeKey(_ item: SearchItem) -> String { item.addtime ?? "" }

    // MARK: - 两级分类

    /// 筛选分类项。
    struct Category: Identifiable, Hashable {
        let id: String
        let title: String
    }

    /// 一级筛选栏。
    static let topCategories: [Category] = [
        Category(id: "all", title: "全部"),
        Category(id: "movie", title: "电影"),
        Category(id: "tv", title: "电视剧"),
        Category(id: "variety", title: "综艺")
    ]

    /// 二级目录：电影与电视剧通用地区细分。all 表示当前一级的全部。
    static let subCategories: [Category] = [
        Category(id: "all", title: "全部"),
        Category(id: "guo", title: "国剧"),
        Category(id: "mei", title: "美剧"),
        Category(id: "rihan", title: "日韩剧"),
        Category(id: "other", title: "其他")
    ]

    /// 短剧/动漫内容不再展示。
    private static func isHidden(_ t: String) -> Bool { t == "short" || t == "anime" }

    /// 单维归类（保留给短剧竖屏判断：categoryOf(typeName) == "short"）。
    static func categoryOf(_ typeName: String?) -> String {
        let t = (typeName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return "movie" }
        if t.contains("短剧") { return "short" }
        if t.contains("综艺") { return "variety" }
        if t.contains("动漫") || t.contains("动画") || t.contains("少儿") || t.contains("卡通") { return "anime" }
        if t.contains("剧") { return "tv" }
        if t.contains("片") || t.contains("电影") || t.contains("纪录") { return "movie" }
        return "movie"
    }

    /// 一级归类。
    static func topOf(_ item: SearchItem) -> String {
        let c = categoryOf(item.typeName)
        if ["short", "anime", "variety", "movie"].contains(c) { return c }
        return "tv"
    }

    /// 二级地区归类：电视剧按 type_name，电影按 type_name + area。
    static func regionOf(_ item: SearchItem) -> String {
        let text = (item.typeName ?? "") + " " + (item.area ?? "")
        if ["国产", "大陆", "内地", "中国", "华语"].contains(where: { text.contains($0) }) { return "guo" }
        if ["欧美", "美剧", "美国", "英剧", "英国", "欧洲", "加拿大"].contains(where: { text.contains($0) }) { return "mei" }
        if ["日韩", "日剧", "韩剧", "日本", "韩国"].contains(where: { text.contains($0) }) { return "rihan" }
        return "other"
    }

    static func topLabel(_ id: String) -> String {
        topCategories.first { $0.id == id }?.title ?? ""
    }

    static func subLabel(_ id: String) -> String {
        subCategories.first { $0.id == id }?.title ?? ""
    }

    /// 卡片角标。
    static func badgeOf(_ item: SearchItem) -> String {
        let top = topOf(item)
        return top == "variety" ? "综艺" : subLabel(regionOf(item))
    }

    /// 两级筛选：先剔除短剧/动漫，再按一级、二级依次过滤。综艺忽略二级。
    static func filterByCategory(_ items: [SearchItem], top: String, sub: String) -> [SearchItem] {
        let visible = items.filter { !isHidden(categoryOf($0.typeName)) }
        let step1 = top == "all" ? visible : visible.filter { topOf($0) == top }
        if sub == "all" || top == "all" || top == "variety" { return step1 }
        return step1.filter { regionOf($0) == sub }
    }

    /// 供 UI 展示「MM-dd HH:mm」。
    static func formatAddTime(_ raw: String?) -> String {
        guard let raw = raw, !raw.isEmpty else { return "新收录" }
        let parts = raw.split(separator: " ").map(String.init)
        let date = (parts.first ?? "").suffix(5)
        let time = parts.count > 1 ? String(parts[1].prefix(5)) : ""
        return time.isEmpty ? (date.isEmpty ? "新收录" : String(date)) : "\(date) \(time)"
    }
}
