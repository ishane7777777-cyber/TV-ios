import Foundation
import Combine

final class AppStore: ObservableObject {
    /// 供数据层（APIClient）读写健康度与搜索缓存使用；UI 仍走 EnvironmentObject 注入实例。
    static let shared = AppStore()

    @Published var sources: [SourceConfig] {
        didSet { persist(sources, key: Keys.sources) }
    }
    @Published var favorites: [SearchItem] {
        didSet { persist(favorites, key: Keys.favorites) }
    }
    @Published var history: [HistoryEntry] {
        didSet { persist(history, key: Keys.history) }
    }
    @Published var filterAdult: Bool {
        didSet { UserDefaults.standard.set(filterAdult, forKey: Keys.filterAdult) }
    }

    /// 首页搜索入口跳到发现页时置位，发现页消费后清零（纯 UI 状态，不持久化）
    @Published var focusDiscoverSearch = false

    private enum Keys {
        static let sources = "libretv.sources.v1"
        static let favorites = "libretv.favorites.v1"
        static let history = "libretv.history.v1"
        static let filterAdult = "libretv.filterAdult"
        static let sourceStats = "libretv.sourceStats.v1"
    }

    init() {
        let defaults = UserDefaults.standard
        filterAdult = defaults.object(forKey: Keys.filterAdult) as? Bool ?? true

        var loadedSources: [SourceConfig] = []
        if let data = defaults.data(forKey: Keys.sources),
           let decoded = try? JSONDecoder().decode([SourceConfig].self, from: data),
           !decoded.isEmpty {
            loadedSources = decoded
        } else {
            loadedSources = SourceConfig.bundled
        }

        // 升级时补齐内置源，保留用户自己的开关与自定义源
        let existingKeys = Set(loadedSources.map { $0.key })
        for bundled in SourceConfig.bundled where !existingKeys.contains(bundled.key) {
            loadedSources.append(bundled)
        }
        sources = loadedSources

        if let data = defaults.data(forKey: Keys.favorites),
           let decoded = try? JSONDecoder().decode([SearchItem].self, from: data) {
            favorites = decoded
        } else {
            favorites = []
        }

        if let data = defaults.data(forKey: Keys.history),
           let decoded = try? JSONDecoder().decode([HistoryEntry].self, from: data) {
            history = decoded.sorted { $0.updatedAt > $1.updatedAt }
        } else {
            history = []
        }

        if let data = defaults.data(forKey: Keys.sourceStats),
           let decoded = try? JSONDecoder().decode([String: SourceStat].self, from: data) {
            sourceStats = decoded
        }
    }

    // MARK: 数据源

    var enabledSources: [SourceConfig] {
        sources.filter { $0.enabled && !$0.url.isEmpty }
    }

    func source(forKey key: String) -> SourceConfig? {
        sources.first { $0.key == key }
    }

    func toggleSource(_ source: SourceConfig) {
        guard let index = sources.firstIndex(where: { $0.key == source.key }) else { return }
        sources[index].enabled.toggle()
    }

    func addSource(name: String, url: String, detail: String?) {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedURL = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty, !trimmedURL.isEmpty else { return }
        let key = "custom_\(Int(Date().timeIntervalSince1970))"
        let detailValue = (detail?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
        sources.append(
            SourceConfig(key: key, name: trimmedName, url: trimmedURL, detail: detailValue,
                         enabled: true, isBuiltIn: false)
        )
    }

    func updateSource(_ source: SourceConfig, name: String, url: String, detail: String?) {
        guard let index = sources.firstIndex(where: { $0.key == source.key }) else { return }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedURL = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty, !trimmedURL.isEmpty else { return }
        sources[index].name = trimmedName
        sources[index].url = trimmedURL
        let detailValue = (detail?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
        sources[index].detail = detailValue
    }

    func deleteSource(_ source: SourceConfig) {
        sources.removeAll { $0.key == source.key }
    }

    func resetSources() {
        sources = SourceConfig.bundled
    }

    // MARK: 源健康度与搜索缓存

    struct SourceStat: Codable {
        var ok: Int = 0
        var fail: Int = 0
        var latency: Double = 6000
    }

    private struct CachedSearch: Codable {
        let at: TimeInterval
        let items: [SearchItem]
    }

    private var sourceStats: [String: SourceStat] = [:]
    private var searchCache: [String: CachedSearch] = [:]

    func recordSourceResult(key: String, ok: Bool, latencyMs: Double) {
        guard !key.isEmpty else { return }
        var stat = sourceStats[key] ?? SourceStat()
        if ok {
            stat.ok += 1
            stat.fail = max(0, stat.fail - 1)
            if latencyMs > 0 {
                stat.latency = stat.latency * 0.7 + latencyMs * 0.3
            }
        } else {
            stat.fail += 1
        }
        sourceStats[key] = stat
        persist(sourceStats, key: Keys.sourceStats)
    }

    func sourceScore(key: String) -> Int {
        guard let s = sourceStats[key], s.ok + s.fail > 0 else { return 50 }
        let rate = Double(s.ok) / Double(s.ok + s.fail)
        return Int(rate * 100 - min(s.latency, 20000) / 300)
    }

    func rankedSources(_ list: [SourceConfig]) -> [SourceConfig] {
        list.sorted { sourceScore(key: $0.key) > sourceScore(key: $1.key) }
    }

    func searchCacheKey(keyword: String, filterAdult: Bool) -> String {
        "\(filterAdult ? 1 : 0)|\(keyword.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())"
    }

    func cachedSearch(key: String, ttl: TimeInterval = 600) -> [SearchItem]? {
        guard let c = searchCache[key], Date().timeIntervalSince1970 - c.at < ttl else { return nil }
        return c.items
    }

    func cacheSearch(key: String, items: [SearchItem]) {
        searchCache[key] = CachedSearch(at: Date().timeIntervalSince1970, items: items)
    }

    // MARK: 收藏

    func isFavorite(_ item: SearchItem) -> Bool {
        favorites.contains { $0.id == item.id }
    }

    func toggleFavorite(_ item: SearchItem) {
        if let index = favorites.firstIndex(where: { $0.id == item.id }) {
            favorites.remove(at: index)
        } else {
            favorites.insert(item, at: 0)
        }
    }

    // MARK: 历史

    func historyEntry(for item: SearchItem) -> HistoryEntry? {
        history.first { $0.item.id == item.id }
    }

    func recordProgress(item: SearchItem, episodeIndex: Int, progress: Double, duration: Double) {
        guard progress > 5 else { return }
        let entry = HistoryEntry(
            item: item,
            episodeIndex: episodeIndex,
            progress: progress,
            duration: duration,
            updatedAt: Date()
        )
        if let index = history.firstIndex(where: { $0.item.id == item.id }) {
            history[index] = entry
        } else {
            history.insert(entry, at: 0)
        }
        history.sort { $0.updatedAt > $1.updatedAt }
        if history.count > 60 {
            history = Array(history.prefix(60))
        }
    }

    func removeHistory(_ entry: HistoryEntry) {
        history.removeAll { $0.item.id == entry.item.id }
    }

    func clearHistory() {
        history = []
    }

    // MARK: 搜索分组

    static func group(_ items: [SearchItem]) -> [SearchGroup] {
        var order: [String] = []
        var buckets: [String: [SearchItem]] = [:]
        var seenSources: [String: Set<String>] = [:]
        for item in items {
            let key = normalizedName(item.name)
            if buckets[key] == nil {
                order.append(key)
                seenSources[key] = []
            }
            if seenSources[key]?.contains(item.sourceKey) == true {
                continue
            }
            seenSources[key]?.insert(item.sourceKey)
            buckets[key, default: []].append(item)
        }
        return order.compactMap { key in
            guard let items = buckets[key], let first = items.first else { return nil }
            return SearchGroup(name: first.name, items: items)
        }
    }

    static func normalizedName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let stripped = trimmed.replacingOccurrences(of: " ", with: "")
        return stripped.lowercased()
    }

    // MARK: 持久化

    private func persist<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}
