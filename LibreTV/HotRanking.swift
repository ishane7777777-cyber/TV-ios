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

/// 真实热播榜仓库：豆瓣权威榜单定排名，采集源按剧名并发匹配播放链接。
/// 热度完全来自权威榜单，采集源只负责「能不能播」，不用 vod_hits 之类站点灌数。
enum HotRanking {

    private static let cacheTTL: TimeInterval = 60 * 60
    private static let maxRank = 20
    private static let maxMatchSources = 6

    @MainActor private static var cache: [HotCategory: [HotRankItem]] = [:]
    @MainActor private static var cacheAt: [HotCategory: Date] = [:]

    @MainActor static func lastUpdatedAt(_ category: HotCategory = .hot) -> Date {
        cacheAt[category] ?? .distantPast
    }

    /// 返回榜单（含匹配到的播放源）。按分类缓存 1 小时；全部失败时保留旧缓存兜底。
    @MainActor
    static func load(
        _ category: HotCategory = .hot,
        sources: [SourceConfig],
        filterAdult: Bool,
        forceRefresh: Bool = false
    ) async -> [HotRankItem] {
        let now = Date()
        if !forceRefresh,
           let cached = cache[category], !cached.isEmpty,
           let at = cacheAt[category], now.timeIntervalSince(at) < cacheTTL {
            return cached
        }
        let ranking: [HotRankItem]
        if let collectionId = category.collectionId {
            ranking = (try? await APIClient.shared.doubanCollection(collectionId: collectionId, pageSize: maxRank)) ?? []
        } else {
            ranking = (try? await APIClient.shared.doubanHotRanking(pageSize: maxRank)) ?? []
        }
        if ranking.isEmpty { return cache[category] ?? [] }

        let picked = Array(sources.filter { $0.enabled && !$0.url.isEmpty }.prefix(maxMatchSources))
        let withLinks = picked.isEmpty ? ranking : await attachPlayLinks(ranking, sources: picked, filterAdult: filterAdult)
        cache[category] = withLinks
        cacheAt[category] = Date()
        return withLinks
    }

    @MainActor static func items(_ category: HotCategory = .hot) -> [HotRankItem] {
        cache[category] ?? []
    }

    /// 并发按剧名搜索采集源，挑出片名规范化的精确匹配；失败/无匹配的条目保持空 matches，
    /// 界面退化为跳到发现页按剧名搜索，不影响浏览。
    @MainActor
    private static func attachPlayLinks(_ ranking: [HotRankItem], sources: [SourceConfig], filterAdult: Bool) async -> [HotRankItem] {
        let pairs = await withTaskGroup(of: (Int, HotRankItem).self) { group -> [(Int, HotRankItem)] in
            for entry in ranking {
                group.addTask {
                    let hits = (try? await APIClient.shared.search(keyword: entry.title, sources: sources, filterAdult: filterAdult)) ?? []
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
                    return (entry.rank, copy)
                }
            }
            var result: [(Int, HotRankItem)] = []
            for await pair in group { result.append(pair) }
            return result
        }
        return pairs.sorted { $0.0 < $1.0 }.map { $0.1 }
    }
}
