import Foundation

/// 真实热播榜仓库：豆瓣实时热门榜定排名，采集源按剧名并发匹配播放链接。
/// 热度完全来自权威榜单，采集源只负责「能不能播」，不用 vod_hits 之类站点灌数。
enum HotRanking {

    private static let cacheTTL: TimeInterval = 60 * 60
    private static let maxRank = 20
    private static let maxMatchSources = 6

    @MainActor private static var cached: [HotRankItem] = []
    @MainActor private static var cachedAt: Date = .distantPast

    @MainActor static var lastUpdatedAt: Date { cachedAt }

    /// 返回榜单（含匹配到的播放源）。缓存 1 小时；全部失败时保留旧缓存兜底。
    @MainActor
    static func load(sources: [SourceConfig], filterAdult: Bool, forceRefresh: Bool = false) async -> [HotRankItem] {
        let now = Date()
        if !forceRefresh && !cached.isEmpty && now.timeIntervalSince(cachedAt) < cacheTTL {
            return cached
        }
        let ranking = (try? await APIClient.shared.doubanHotRanking(pageSize: maxRank)) ?? []
        if ranking.isEmpty { return cached }

        let picked = Array(sources.filter { $0.enabled && !$0.url.isEmpty }.prefix(maxMatchSources))
        let withLinks = picked.isEmpty ? ranking : await attachPlayLinks(ranking, sources: picked, filterAdult: filterAdult)
        cached = withLinks
        cachedAt = Date()
        return cached
    }

    @MainActor static func items() -> [HotRankItem] { cached }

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
