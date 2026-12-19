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

    /// 账号登录态
    @Published private(set) var currentUser: AuthUser?
    @Published private(set) var authToken: String?
    @Published private(set) var isSyncingHistory = false
    @Published private(set) var lastSyncAt: Date?

    /// 远程源配置版本信息（用于源管理页展示）
    @Published private(set) var sourceConfigVersion: Int = 0
    @Published private(set) var sourceConfigUpdatedAt: String = ""

    private var remoteConfig: CachedRemoteConfig?

    /// 删除墓碑：key=item.id，value=Unix 毫秒
    private var tombstones: [String: Int64] = [:]
    /// 正在应用服务端结果时置位，避免写回本地时再次触发上传
    private var isApplyingRemote = false
    private var syncDebounceTask: Task<Void, Never>?

    private enum Keys {
        static let sources = "libretv.sources.v1"
        static let favorites = "libretv.favorites.v1"
        static let history = "libretv.history.v1"
        static let filterAdult = "libretv.filterAdult"
        static let sourceStats = "libretv.sourceStats.v1"
        static let remoteConfig = "libretv.remoteConfig.v1"
        static let auth = "libretv.auth.v1"
        static let tombstones = "libretv.tombstones.v1"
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

        // 应用上次缓存的远程源配置（若有）
        if let data = defaults.data(forKey: Keys.remoteConfig),
           let cached = try? JSONDecoder().decode(CachedRemoteConfig.self, from: data),
           !cached.sources.isEmpty {
            remoteConfig = cached
            sourceConfigVersion = cached.version
            sourceConfigUpdatedAt = cached.updatedAt
            sources = Self.mergeWithRemote(sources: sources, remote: cached.sources).sources
        }

        // 加载本地登录态与删除墓碑
        if let data = defaults.data(forKey: Keys.auth),
           let session = try? JSONDecoder().decode(AuthSession.self, from: data),
           !session.token.isEmpty {
            authToken = session.token
            currentUser = session.user
        }
        if let data = defaults.data(forKey: Keys.tombstones),
           let decoded = try? JSONDecoder().decode([String: Int64].self, from: data) {
            tombstones = decoded
        }

        // 启动后静默拉取远程源配置，失败时继续使用本地缓存/内置源
        Task { [weak self] in
            _ = await self?.refreshSources()
        }

        // 有 token 时校验登录态，401 清理
        if authToken != nil {
            Task { [weak self] in
                await self?.validateSession()
            }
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
        if let cached = remoteConfig, !cached.sources.isEmpty {
            sources = cached.sources.map { source in
                var next = source
                next.isBuiltIn = true
                return next
            }
        } else {
            sources = SourceConfig.bundled
        }
    }

    // MARK: 远程源配置

    private struct MergeOutcome {
        var sources: [SourceConfig]
        var changed: Bool
        var added: Int
        var removed: Int
    }

    private static func mergeWithRemote(sources current: [SourceConfig], remote: [SourceConfig]) -> MergeOutcome {
        let remoteKeys = Set(remote.map { $0.key })
        let localBuiltin = Dictionary(
            current.filter { $0.isBuiltIn }.map { ($0.key, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let custom = current.filter { !$0.isBuiltIn }
        var added = 0
        var removed = 0
        var changed = false
        var merged: [SourceConfig] = []
        merged.reserveCapacity(remote.count + custom.count)
        for r in remote {
            if let local = localBuiltin[r.key] {
                var next = r
                next.isBuiltIn = true
                next.enabled = r.enabled ? local.enabled : false
                if local.name != r.name || local.url != r.url ||
                    (local.detail ?? "") != (r.detail ?? "") || local.enabled != next.enabled {
                    changed = true
                }
                merged.append(next)
            } else {
                var next = r
                next.isBuiltIn = true
                merged.append(next)
                added += 1
                changed = true
            }
        }
        for key in localBuiltin.keys where !remoteKeys.contains(key) {
            removed += 1
            changed = true
        }
        merged.append(contentsOf: custom)
        if merged != current { changed = true }
        return MergeOutcome(sources: merged, changed: changed, added: added, removed: removed)
    }

    private func applyRemoteConfig(_ remote: RemoteSourceConfig) -> SourceRefreshResult {
        let valid: [SourceConfig] = remote.sources.compactMap { raw in
            let key = raw.key.trimmingCharacters(in: .whitespacesAndNewlines)
            let name = raw.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let url = raw.url.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty, !name.isEmpty, url.lowercased().hasPrefix("http") else { return nil }
            let detail = raw.detail?.trimmingCharacters(in: .whitespacesAndNewlines)
            return SourceConfig(
                key: key,
                name: name,
                url: url,
                detail: (detail?.isEmpty ?? true) ? nil : detail,
                enabled: raw.enabled,
                isBuiltIn: true
            )
        }
        guard !valid.isEmpty else {
            return SourceRefreshResult(ok: false, version: sourceConfigVersion,
                                       updatedAt: sourceConfigUpdatedAt, error: "源配置为空")
        }
        let outcome = Self.mergeWithRemote(sources: sources, remote: valid)
        let listChanged = outcome.sources != sources
        if listChanged { sources = outcome.sources }
        let cached = CachedRemoteConfig(version: remote.version, updatedAt: remote.updatedAt,
                                        fetchedAt: Date(), sources: valid)
        remoteConfig = cached
        sourceConfigVersion = remote.version
        sourceConfigUpdatedAt = remote.updatedAt
        persist(cached, key: Keys.remoteConfig)
        return SourceRefreshResult(
            ok: true,
            changed: outcome.changed || listChanged,
            added: outcome.added,
            removed: outcome.removed,
            version: remote.version,
            updatedAt: remote.updatedAt
        )
    }

    func refreshSources() async -> SourceRefreshResult {
        do {
            let remote = try await APIClient.shared.fetchSourceConfig()
            return await MainActor.run { self.applyRemoteConfig(remote) }
        } catch {
            let message: String
            if let urlError = error as? URLError {
                switch urlError.code {
                case .timedOut: message = "请求超时"
                case .notConnectedToInternet, .networkConnectionLost: message = "网络不可用"
                default: message = "网络异常"
                }
            } else if error is DecodingError {
                message = "源配置格式异常"
            } else {
                message = "同步失败"
            }
            return await MainActor.run {
                SourceRefreshResult(ok: false, version: sourceConfigVersion,
                                    updatedAt: sourceConfigUpdatedAt, error: message)
            }
        }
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

    private static func nowMs() -> Int64 {
        Int64(Date().timeIntervalSince1970 * 1000)
    }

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
        tombstones[item.id] = Self.nowMs()
        persistTombstones()
        scheduleHistorySync()
    }

    func removeHistory(_ entry: HistoryEntry) {
        history.removeAll { $0.item.id == entry.item.id }
        tombstones[entry.item.id] = Self.nowMs()
        persistTombstones()
        scheduleHistorySync()
    }

    func clearHistory() {
        let now = Self.nowMs()
        for entry in history {
            tombstones[entry.item.id] = now
        }
        persistTombstones()
        history = []
        scheduleHistorySync()
    }

    // MARK: 账号与观看记录同步

    var isLoggedIn: Bool { authToken != nil }

    /// 登录 / 注册。成功返回 nil，失败返回可展示的错误文案。
    func authenticate(register: Bool, username: String, password: String, nickname: String?) async -> String? {
        do {
            let session: AuthSession
            if register {
                session = try await APIClient.shared.register(username: username, password: password, nickname: nickname)
            } else {
                session = try await APIClient.shared.login(username: username, password: password)
            }
            await MainActor.run {
                self.authToken = session.token
                self.currentUser = session.user
                self.persistAuth()
            }
            await syncHistoryNow()
            return nil
        } catch {
            return Self.authErrorText(error)
        }
    }

    /// 启动校验：token 失效（401）时清理登录态，网络异常时保留。
    func validateSession() async {
        guard let token = authToken else { return }
        do {
            let user = try await APIClient.shared.fetchMe(token: token)
            await MainActor.run { self.currentUser = user }
            await syncHistoryNow()
        } catch APIError.badStatus(let code) where code == 401 {
            await MainActor.run { self.clearAuth() }
        } catch {
            // 网络异常时保留本地登录态，等待用户下次操作
        }
    }

    func signOut() async {
        if let token = authToken {
            await APIClient.shared.logout(token: token)
        }
        await MainActor.run { self.clearAuth() }
    }

    private func clearAuth() {
        authToken = nil
        currentUser = nil
        lastSyncAt = nil
        UserDefaults.standard.removeObject(forKey: Keys.auth)
    }

    private func persistAuth() {
        guard let token = authToken, let user = currentUser else { return }
        if let data = try? JSONEncoder().encode(AuthSession(token: token, user: user)) {
            UserDefaults.standard.set(data, forKey: Keys.auth)
        }
    }

    private func persistTombstones() {
        if let data = try? JSONEncoder().encode(tombstones) {
            UserDefaults.standard.set(data, forKey: Keys.tombstones)
        }
    }

    private static func authErrorText(_ error: Error) -> String {
        if let urlError = error as? URLError {
            switch urlError.code {
            case .timedOut: return "请求超时，请稍后重试"
            case .notConnectedToInternet, .networkConnectionLost: return "网络不可用"
            default: return "网络异常，请稍后重试"
            }
        }
        if let localized = error as? LocalizedError, let message = localized.errorDescription, !message.isEmpty {
            return message
        }
        return "操作失败，请稍后重试"
    }

    /// 本地观看记录变更后防抖 1.5 秒再同步
    func scheduleHistorySync() {
        guard authToken != nil, !isApplyingRemote else { return }
        syncDebounceTask?.cancel()
        syncDebounceTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            if Task.isCancelled { return }
            await self?.syncHistoryNow()
        }
    }

    func syncHistoryNow() async {
        guard let token = authToken, !isApplyingRemote else { return }
        await MainActor.run { self.isSyncingHistory = true }

        let localItems: [HistorySyncItem] = history.map { entry in
            HistorySyncItem(
                key: entry.item.id,
                item: entry.item,
                episodeIndex: entry.episodeIndex,
                progress: entry.progress,
                duration: entry.duration,
                updatedAt: Int64(entry.updatedAt.timeIntervalSince1970 * 1000)
            )
        }
        let localKeys = Set(localItems.map { $0.key })
        // 本地仍有观看记录的 key 不作为删除上传，避免刚更新的进度被墓碑覆盖
        let deleted: [HistoryTombstone] = tombstones
            .filter { !localKeys.contains($0.key) }
            .map { HistoryTombstone(key: $0.key, updatedAt: $0.value) }

        do {
            let response = try await APIClient.shared.pushHistory(token: token, items: localItems, deleted: deleted)
            await MainActor.run {
                self.isApplyingRemote = true
                defer {
                    self.isApplyingRemote = false
                    self.isSyncingHistory = false
                }
                if let items = response.items {
                    let merged: [HistoryEntry] = items.compactMap { syncItem in
                        guard !syncItem.key.isEmpty else { return nil }
                        return HistoryEntry(
                            item: syncItem.item,
                            episodeIndex: syncItem.episodeIndex,
                            progress: syncItem.progress,
                            duration: syncItem.duration,
                            updatedAt: Date(timeIntervalSince1970: Double(syncItem.updatedAt) / 1000)
                        )
                    }.sorted { $0.updatedAt > $1.updatedAt }
                    self.history = merged
                }
                if let serverDeleted = response.deleted {
                    let itemKeys = Set((response.items ?? []).map { $0.key })
                    var next: [String: Int64] = [:]
                    for tomb in serverDeleted where !itemKeys.contains(tomb.key) {
                        next[tomb.key] = tomb.updatedAt
                    }
                    self.tombstones = next
                    self.persistTombstones()
                }
                self.lastSyncAt = Date()
            }
        } catch APIError.badStatus(let code) where code == 401 {
            await MainActor.run {
                self.clearAuth()
                self.isSyncingHistory = false
            }
        } catch {
            await MainActor.run { self.isSyncingHistory = false }
        }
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
