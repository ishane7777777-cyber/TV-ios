import Foundation

/// 榜单分类。hot 为豆瓣实时热门电视榜（Hero 用），其余为 subject_collection 固定榜。
enum HotCategory: String, CaseIterable {
    case hot = "热播"
    case domestic = "国产剧"
    case american = "美剧"
    case variety = "综艺"
    case documentary = "纪录片"

    var collectionId: String? {
        switch self {
        case .hot: return nil
        case .domestic: return "tv_domestic"
        case .american: return "tv_american"
        case .variety: return "tv_variety_show"
        case .documentary: return "tv_documentary"
        }
    }
}

private struct DiskHotEntry: Codable {
    let at: Date
    let items: [HotRankItem]
}

/// 真实热播榜仓库：豆瓣权威榜单定排名，采集源在后台按剧名匹配播放链接。
/// 热度完全来自权威榜单，采集源只负责「能不能播」，不用 vod_hits 之类站点灌数。
enum HotRanking {

    private static let cacheTTL: TimeInterval = 30 * 60
    private static let diskTTL: TimeInterval = 24 * 60 * 60
    private static let maxRank = 20
    private static let maxMatchSources = 4
    private static let maxMatchItems = 8
    private static let diskKey = "mytv.hotCache.v1"

    @MainActor private static var cache: [HotCategory: [HotRankItem]] = [:]
    @MainActor private static var cacheAt: [HotCategory: Date] = [:]
    @MainActor private static var inflight: [HotCategory: Task<[HotRankItem], Never>] = [:]
    @MainActor private static var diskCache: [String: DiskHotEntry] = [:]
    @MainActor private static var diskLoaded = false

    @MainActor static func lastUpdatedAt(_ category: HotCategory = .hot) -> Date {
        cacheAt[category] ?? .distantPast
    }

    @MainActor
    private static func ensureDiskLoaded() {
        guard !diskLoaded else { return }
        diskLoaded = true
        guard let raw = UserDefaults.standard.data(forKey: diskKey),
              let decoded = try? JSONDecoder().decode([String: DiskHotEntry].self, from: raw) else { return }
        diskCache = decoded
    }

    @MainActor
    private static func saveDisk(_ category: HotCategory, _ items: [HotRankItem], at: Date) {
        let stripped = items.map { entry -> HotRankItem in
            var copy = entry
            copy.matches = []
            return copy
        }
        diskCache[category.rawValue] = DiskHotEntry(at: at, items: stripped)
        guard let data = try? JSONEncoder().encode(diskCache) else { return }
        UserDefaults.standard.set(data, forKey: diskKey)
    }

    /// 返回榜单。冷启动优先用磁盘缓存；联网只等豆瓣榜单本体，播放源匹配放后台，
    /// 这样首页 Hero 和分类榜都能先显示，不再被几十个搜索请求拖住。
    @MainActor
    static func load(
        _ category: HotCategory = .hot,
        sources: [SourceConfig],
        filterAdult: Bool,
        forceRefresh: Bool = false
    ) async -> [HotRankItem] {
        ensureDiskLoaded()
        let now = Date()
        let cached = cache[category]
        if !forceRefresh,
           let items = cached, !items.isEmpty,
           let at = cacheAt[category], now.timeIntervalSince(at) < cacheTTL {
            return items
        }
        if let disk = diskCache[category.rawValue], !disk.items.isEmpty,
           !forceRefresh, now.timeIntervalSince(disk.at) < diskTTL {
            cache[category] = disk.items
            cacheAt[category] = disk.at
            scheduleMatch(category, disk.items, sources: sources, filterAdult: filterAdult)
            return disk.items
        }
        if let task = inflight[category], !forceRefresh {
            return await task.value
        }

        let task = Task { @MainActor in
            let ranking: [HotRankItem]
            if let collectionId = category.collectionId {
                ranking = (try? await APIClient.shared.doubanCollection(collectionId: collectionId, pageSize: maxRank)) ?? []
            } else {
                ranking = (try? await APIClient.shared.doubanHotRanking(pageSize: maxRank)) ?? []
            }
            if ranking.isEmpty {
                return cached ?? diskCache[category.rawValue]?.items ?? []
            }
            let at = Date()
            cache[category] = ranking
            cacheAt[category] = at
            saveDisk(category, ranking, at: at)
            scheduleMatch(category, ranking, sources: sources, filterAdult: filterAdult)
            return ranking
        }
        inflight[category] = task
        defer { inflight[category] = nil }
        return await task.value
    }

    @MainActor static func items(_ category: HotCategory = .hot) -> [HotRankItem] {
        cache[category] ?? []
    }

    @MainActor
    private static func scheduleMatch(
        _ category: HotCategory,
        _ ranking: [HotRankItem],
        sources: [SourceConfig],
        filterAdult: Bool
    ) {
        guard ranking.contains(where: { $0.matches.isEmpty }) else { return }
        Task { @MainActor in
            let updated = await attachPlayLinks(ranking, sources: sources, filterAdult: filterAdult)
            cache[category] = updated
            cacheAt[category] = Date()
            saveDisk(category, updated, at: cacheAt[category]!)
        }
    }

    /// 后台限量匹配：只处理前 8 条，每批 2 条并发，失败/无匹配的条目保持空 matches，
    /// 界面退化为跳到发现页按剧名搜索，不影响浏览。
    @MainActor
    private static func attachPlayLinks(
        _ ranking: [HotRankItem],
        sources: [SourceConfig],
        filterAdult: Bool
    ) async -> [HotRankItem] {
        let picked = Array(sources.filter { $0.enabled && !$0.url.isEmpty }.prefix(maxMatchSources))
        guard !picked.isEmpty else { return ranking }
        var result = ranking
        let limit = min(maxMatchItems, ranking.count)
        var offset = 0
        while offset < limit {
            let end = min(offset + 2, limit)
            let slice = Array(ranking[offset..<end])
            let pairs = await withTaskGroup(of: (Int, HotRankItem).self) { group -> [(Int, HotRankItem)] in
                for (localIndex, entry) in slice.enumerated() {
                    group.addTask {
                        let hits = (try? await APIClient.shared.search(
                            keyword: entry.title,
                            sources: picked,
                            filterAdult: filterAdult
                        )) ?? []
                        let key = AppStore.normalizedName(entry.title)
                        let exact = hits.filter { AppStore.normalizedName($0.name) == key }
                        let pool = exact.isEmpty
                            ? hits.filter { AppStore.normalizedName($0.name).hasPrefix(key) }
                            : exact
                        var seen = Set<String>()
                        let matches = pool.filter { item in
                            let id = item.sourceKey + item.vodId
                            if seen.contains(id) { return false }
                            seen.insert(id)
                            return true
                        }
                        var copy = entry
                        copy.matches = Array(matches.prefix(5))
                        return (offset + localIndex, copy)
                    }
                }
                var collected: [(Int, HotRankItem)] = []
                for await pair in group { collected.append(pair) }
                return collected
            }
            for (index, item) in pairs where result.indices.contains(index) {
                result[index] = item
            }
            offset = end
        }
        return result
    }
}
