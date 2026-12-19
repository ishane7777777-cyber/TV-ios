import Foundation

enum APIError: LocalizedError {
    case invalidURL
    case badStatus(Int)
    case server(String)
    case decoding(String)
    case empty(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "接口地址无效"
        case .badStatus(let code):
            return "服务返回异常（\(code)）"
        case .server(let message):
            return message
        case .decoding:
            return "数据解析失败"
        case .empty(let message):
            return message
        }
    }
}

/// 数据源测速结果：耗时 + 返回条数，失败时展示简短原因。
struct SourceSpeedResult {
    let latencyMs: Int
    let count: Int
    let error: String?
    let testing: Bool

    init(latencyMs: Int = 0, count: Int = 0, error: String? = nil, testing: Bool = false) {
        self.latencyMs = latencyMs
        self.count = count
        self.error = error
        self.testing = testing
    }

    var ok: Bool { !testing && error == nil && count > 0 }
    var display: String {
        if testing { return "测速中…" }
        if let error = error { return error }
        return count > 0 ? "\(latencyMs)ms · \(count)条" : "无数据"
    }
}

final class APIClient {
    static let shared = APIClient()

    private let session: URLSession
    private let base: String

    init(base: String = "https://tv.19lab.top") {
        self.base = base
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 90
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.waitsForConnectivity = false
        session = URLSession(configuration: config)
    }

    // MARK: 远程源配置

    static let sourceConfigURL = URL(string: "https://tv.19lab.top/api/sources")!

    func fetchSourceConfig() async throws -> RemoteSourceConfig {
        var request = URLRequest(url: APIClient.sourceConfigURL)
        request.httpMethod = "GET"
        request.timeoutInterval = 7
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(RemoteSourceConfig.self, from: data)
    }

    // MARK: 搜索

    private static let fastSourceCount = 5

    /// 聚合服务对传入源做 fan-out 并统一返回，源越少越快。按健康度分批。
    private func searchBatch(keyword: String, sources: [SourceConfig], filterAdult: Bool) async throws -> [SearchItem] {
        guard !sources.isEmpty else { return [] }
        guard let url = URL(string: base + "/api/search") else { throw APIError.invalidURL }
        let started = Date()

        let payload: [String: Any] = [
            "wd": keyword,
            "sources": sources.map { $0.apiBody },
            "filterAdult": filterAdult
        ]

        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        request.httpMethod = "POST"
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        do {
            let data = try await perform(request)
            guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw APIError.decoding("搜索数据格式异常")
            }
            if let message = root["error"] as? String, !message.isEmpty {
                throw APIError.server(message)
            }
            let cost = Date().timeIntervalSince(started) * 1000
            for s in sources { AppStore.shared.recordSourceResult(key: s.key, ok: true, latencyMs: cost) }
            guard let list = root["list"] as? [[String: Any]] else { return [] }
            let listData = try JSONSerialization.data(withJSONObject: list)
            let decoded = try JSONDecoder().decode([SearchItem].self, from: listData)
            return decoded.map { item in
                var copy = item
                if copy.sourceKey.isEmpty,
                   let match = sources.first(where: { $0.name == item.sourceName }) {
                    copy.sourceKey = match.key
                }
                return copy
            }
        } catch {
            for s in sources { AppStore.shared.recordSourceResult(key: s.key, ok: false, latencyMs: 20000) }
            throw error
        }
    }

    /// 兼容旧调用：全源搜索一次（内部已按健康度排序）。
    func search(keyword: String, sources: [SourceConfig], filterAdult: Bool) async throws -> [SearchItem] {
        try await searchBatch(keyword: keyword, sources: AppStore.shared.rankedSources(sources), filterAdult: filterAdult)
    }

    /// 渐进式搜索：先返回快源首批，慢源后台补量后通过 onAppend 回传合并结果。
    /// 命中缓存立即返回缓存并后台刷新。
    func searchStaged(
        keyword: String,
        sources: [SourceConfig],
        filterAdult: Bool,
        onAppend: @escaping ([SearchItem]) -> Void
    ) async throws -> [SearchItem] {
        let store = AppStore.shared
        let cacheKey = store.searchCacheKey(keyword: keyword, filterAdult: filterAdult)
        if let cached = store.cachedSearch(key: cacheKey) {
            let ranked = store.rankedSources(sources)
            Task {
                await self.refresh(keyword: keyword, sources: ranked, filterAdult: filterAdult,
                                   cacheKey: cacheKey, existing: cached, onAppend: onAppend)
            }
            return cached
        }
        let ranked = store.rankedSources(sources)
        let fast = Array(ranked.prefix(APIClient.fastSourceCount))
        let slow = Array(ranked.dropFirst(APIClient.fastSourceCount))
        // ?? 的右操作数是 @autoclosure，不能在其中 await，改成分步取值
        var first: [SearchItem] = []
        if let fastResult = try? await searchBatch(keyword: keyword, sources: fast, filterAdult: filterAdult) {
            first = fastResult
        }
        if first.isEmpty,
           let fullResult = try? await searchBatch(keyword: keyword, sources: ranked, filterAdult: filterAdult) {
            first = fullResult
        }
        if !first.isEmpty { store.cacheSearch(key: cacheKey, items: first) }
        if !slow.isEmpty {
            Task {
                await self.refresh(keyword: keyword, sources: slow, filterAdult: filterAdult,
                                   cacheKey: cacheKey, existing: first, onAppend: onAppend)
            }
        }
        return first
    }

    private func refresh(
        keyword: String,
        sources: [SourceConfig],
        filterAdult: Bool,
        cacheKey: String,
        existing: [SearchItem],
        onAppend: @escaping ([SearchItem]) -> Void
    ) async {
        guard !sources.isEmpty else { return }
        guard let more = try? await searchBatch(keyword: keyword, sources: sources, filterAdult: filterAdult),
              !more.isEmpty else { return }
        var seen = Set(existing.map { $0.sourceKey + $0.vodId })
        let added = more.filter { seen.insert($0.sourceKey + $0.vodId).inserted }
        let merged = existing + added
        AppStore.shared.cacheSearch(key: cacheKey, items: merged)
        await MainActor.run { onAppend(merged) }
    }

    // MARK: 详情

    func detail(item: SearchItem, source: SourceConfig) async throws -> VideoDetail {
        var components = URLComponents(string: base + "/api/detail")
        let sourceBody: [String: Any] = source.apiBody
        let sourceData = try JSONSerialization.data(withJSONObject: sourceBody)
        let sourceJSON = String(data: sourceData, encoding: .utf8) ?? "{}"

        components?.queryItems = [
            URLQueryItem(name: "id", value: item.vodId),
            URLQueryItem(name: "source", value: sourceJSON)
        ]
        guard let url = components?.url else { throw APIError.invalidURL }

        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let data = try await perform(request)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw APIError.decoding("详情数据格式异常")
        }
        if let message = root["error"] as? String, !message.isEmpty {
            throw APIError.server(message)
        }
        do {
            return try JSONDecoder().decode(VideoDetail.self, from: data)
        } catch {
            throw APIError.decoding(error.localizedDescription)
        }
    }

    // MARK: 采集源最近上新（Apple CMS videolist，走服务端代理）

    /// 读取采集站最新列表。优先走聚合服务端代理（服务端可达性远好于客户端直连，
    /// 实测客户端多数源因证书/网络失败，服务端代理全部可用），失败再回退直连。
    func fetchLatest(source: SourceConfig, page: Int = 1, filterAdult: Bool = true, typeId: String? = nil) async throws -> [SearchItem] {
        let base = source.url.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !base.isEmpty else { throw APIError.invalidURL }

        var query = "ac=videolist&pg=\(page)"
        if let typeId = typeId, !typeId.isEmpty {
            query += "&t=\(typeId)"
        }
        let target = base + "?" + query
        let data = await fetchVodData(target: target)

        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let list = root["list"] as? [[String: Any]] else {
            return []
        }
        return list.compactMap { item in
            let name = (item["vod_name"] as? String) ?? ""
            guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            let typeName = Self.stringValue(item["type_name"])
            if filterAdult && Self.isAdult(name: name, typeName: typeName) { return nil }
            return SearchItem(
                sourceKey: source.key,
                sourceName: source.name,
                vodId: Self.stringValue(item["vod_id"]),
                name: name,
                pic: item["vod_pic"] as? String,
                typeName: typeName,
                year: Self.stringValue(item["vod_year"]),
                area: Self.stringValue(item["vod_area"]),
                remarks: Self.stringValue(item["vod_remarks"]),
                addtime: Self.normalizeTime(item)
            )
        }
    }

    /// 先经服务端代理 `/api/proxy?url=`，失败回退客户端直连。
    private func fetchVodData(target: String) async -> Data {
        if let encoded = target.addingPercentEncoding(withAllowedCharacters: .alphanumerics),
           let proxyURL = URL(string: base + "/api/proxy?url=" + encoded) {
            var proxyRequest = URLRequest(url: proxyURL)
            proxyRequest.setValue("application/json", forHTTPHeaderField: "Accept")
            if let data = try? await perform(proxyRequest),
               let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
               root["list"] != nil {
                return data
            }
        }
        // 回退：客户端直连
        guard let url = URL(string: target) else { return Data() }
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("okhttp/4.9.0", forHTTPHeaderField: "User-Agent")
        return (try? await perform(request)) ?? Data()
    }

    // MARK: 数据源测速

    /// 测速走与上新一致的链路（代理优先、直连兜底），统计响应耗时与返回条数。
    func testSpeed(source: SourceConfig) async -> SourceSpeedResult {
        let base = source.url.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !base.isEmpty else {
            return SourceSpeedResult(error: "地址为空")
        }
        let start = Date()
        let data = await fetchVodData(target: base + "?ac=videolist&pg=1")
        let cost = Int(Date().timeIntervalSince(start) * 1000)
        guard !data.isEmpty,
              let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let list = root["list"] as? [[String: Any]] else {
            AppStore.shared.recordSourceResult(key: source.key, ok: false, latencyMs: 20000)
            return SourceSpeedResult(latencyMs: cost, error: "无数据")
        }
        AppStore.shared.recordSourceResult(key: source.key, ok: !list.isEmpty, latencyMs: Double(cost))
        return SourceSpeedResult(latencyMs: cost, count: list.count)
    }

    /// 规范化上架时间：真实字段是 vod_time / vod_pubdate / vod_time_add（Unix 秒）。
    /// 旧代码误读 vod_addtime（不存在），导致排序失效。
    private static func normalizeTime(_ item: [String: Any]) -> String {
        if let t = item["vod_time"] as? String, t.count >= 10 { return t }
        if let p = item["vod_pubdate"] as? String, !p.isEmpty { return p }
        if let raw = item["vod_time_add"] {
            let secs: TimeInterval?
            if let n = raw as? NSNumber { secs = n.doubleValue }
            else if let s = raw as? String { secs = Double(s) }
            else { secs = nil }
            if let s = secs, s > 0 {
                let d = Date(timeIntervalSince1970: s)
                let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm:ss"
                return f.string(from: d)
            }
        }
        return ""
    }

    private static func isAdult(name: String, typeName: String) -> Bool {
        let text = (name + " " + typeName).lowercased()
        let keywords = ["伦理", "成人", "色情", "情色", "福利", "嫩模", "写真", "内衣", "诱惑", "偷拍"]
        return keywords.contains { text.contains($0) }
    }

    private static func stringValue(_ value: Any?) -> String {
        guard let value = value else { return "" }
        if let s = value as? String { return s }
        if let n = value as? NSNumber { return n.stringValue }
        return String(describing: value)
    }

    // MARK: 豆瓣推荐

    /// 剧集接口在部分环境下会返回空列表，这里自动回退到 movie 类型下的剧集标签。
    func doubanFeed(type: String, tag: String, pageSize: Int = 12, pageStart: Int = 0) async throws -> [DoubanItem] {
        if type == "tv" {
            let primary = (try? await douban(type: "tv", tag: tag, pageSize: pageSize, pageStart: pageStart)) ?? []
            if !primary.isEmpty { return primary }
            let fallbackTag = tag == "热门" ? "国产剧" : tag
            return try await douban(type: "movie", tag: fallbackTag, pageSize: pageSize, pageStart: pageStart)
        }
        return try await douban(type: type, tag: tag, pageSize: pageSize, pageStart: pageStart)
    }

    func douban(type: String, tag: String, pageSize: Int = 12, pageStart: Int = 0) async throws -> [DoubanItem] {
        var components = URLComponents(string: base + "/api/douban")
        components?.queryItems = [
            URLQueryItem(name: "type", value: type),
            URLQueryItem(name: "tag", value: tag),
            URLQueryItem(name: "pageSize", value: String(pageSize)),
            URLQueryItem(name: "pageStart", value: String(pageStart))
        ]
        guard let url = components?.url else { throw APIError.invalidURL }

        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let data = try await perform(request)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = root["items"] as? [[String: Any]] else {
            throw APIError.decoding("推荐数据格式异常")
        }
        let itemsData = try JSONSerialization.data(withJSONObject: items)
        do {
            return try JSONDecoder().decode([DoubanItem].self, from: itemsData)
        } catch {
            throw APIError.decoding(error.localizedDescription)
        }
    }

    // MARK: 真实热播榜（豆瓣实时热门电视榜）

    /// 拉豆瓣实时热门电视榜。走服务端 /api/proxy 转发（豆瓣原生图片/接口带防盗链，
    /// 客户端直连会 418；服务端转发已实测可用）。
    func doubanHotRanking(pageSize: Int = 20) async throws -> [HotRankItem] {
        let target = "https://m.douban.com/rexxar/api/v2/subject/recent_hot/tv?start=0&limit=\(pageSize)"
        guard let encoded = target.addingPercentEncoding(withAllowedCharacters: .alphanumerics),
              let url = URL(string: base + "/api/proxy?url=" + encoded) else {
            throw APIError.invalidURL
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        request.setValue("https://movie.douban.com/", forHTTPHeaderField: "Referer")
        let data = try await perform(request)
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let items = root["items"] as? [[String: Any]] else {
            return []
        }
        return items.enumerated().compactMap { index, item in
            let title = Self.stringValue(item["title"])
            guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            let pic = item["pic"] as? [String: Any]
            let rawCover = Self.stringValue(pic?["large"])
            let cover = rawCover.isEmpty ? Self.stringValue(pic?["normal"]) : rawCover
            let ratingObj = item["rating"] as? [String: Any]
            return HotRankItem(
                rank: index + 1,
                doubanId: Self.stringValue(item["id"]),
                title: title,
                cover: cover.isEmpty ? "" : Self.proxyImage(cover),
                rating: Self.stringValue(ratingObj?["value"]),
                ratingCount: Int(Self.stringValue(ratingObj?["count"])) ?? 0,
                subtitle: Self.stringValue(item["card_subtitle"]),
                episodesInfo: Self.stringValue(item["episodes_info"]),
                isNew: (item["is_new"] as? Bool) ?? false
            )
        }
    }

    /// 豆瓣 subject_collection 分类榜：国产剧 tv_domestic / 美剧 tv_american /
    /// 综艺 tv_variety_show / 纪录片 tv_documentary。走现有 /api/proxy 转发。
    func doubanCollection(collectionId: String, pageSize: Int = 20) async throws -> [HotRankItem] {
        let target = "https://m.douban.com/rexxar/api/v2/subject_collection/\(collectionId)/items?start=0&count=\(pageSize)"
        guard let encoded = target.addingPercentEncoding(withAllowedCharacters: .alphanumerics),
              let url = URL(string: base + "/api/proxy?url=" + encoded) else {
            throw APIError.invalidURL
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        request.setValue("https://m.douban.com/", forHTTPHeaderField: "Referer")
        let data = try await perform(request)
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let items = root["subject_collection_items"] as? [[String: Any]] else {
            return []
        }
        let thisYear = String(Calendar.current.component(.year, from: Date()))
        return items.enumerated().compactMap { index, item in
            let title = Self.stringValue(item["title"])
            guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            let pic = item["pic"] as? [String: Any]
            let rawCover = Self.stringValue(pic?["large"])
            let cover = rawCover.isEmpty ? Self.stringValue(pic?["normal"]) : rawCover
            let ratingObj = item["rating"] as? [String: Any]
            return HotRankItem(
                rank: index + 1,
                doubanId: Self.stringValue(item["id"]),
                title: title,
                cover: cover.isEmpty ? "" : Self.proxyImage(cover),
                rating: Self.stringValue(ratingObj?["value"]),
                ratingCount: Int(Self.stringValue(ratingObj?["count"])) ?? 0,
                subtitle: Self.stringValue(item["card_subtitle"]),
                episodesInfo: Self.stringValue(item["episodes_info"]),
                isNew: Self.stringValue(item["year"]) == thisYear
            )
        }
    }

    /// 豆瓣图片有防盗链（无 Referer 返回 418），统一经服务端代理转发。
    static func proxyImage(_ url: String) -> String {
        guard let encoded = url.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else { return url }
        return "https://tv.19lab.top/api/proxy?url=" + encoded
    }

    // MARK: 检查更新

    func checkUpdate(version: String, build: String) async throws -> UpdateCheckResult {
        var components = URLComponents(string: base + "/api/update")
        components?.queryItems = [
            URLQueryItem(name: "platform", value: "ios"),
            URLQueryItem(name: "version", value: version),
            URLQueryItem(name: "build", value: build)
        ]
        guard let url = components?.url else { throw APIError.invalidURL }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let data = try await perform(request)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw APIError.decoding("更新信息格式异常")
        }
        if let ok = root["ok"] as? Bool, ok == false {
            throw APIError.server((root["error"] as? String) ?? "检查更新失败")
        }
        var latest: UpdateRelease?
        if let latestObj = root["latest"] as? [String: Any],
           let latestData = try? JSONSerialization.data(withJSONObject: latestObj) {
            latest = try? JSONDecoder().decode(UpdateRelease.self, from: latestData)
        }
        return UpdateCheckResult(
            ok: true,
            hasUpdate: (root["hasUpdate"] as? Bool) ?? false,
            latest: latest,
            downloadPage: root["downloadPage"] as? String,
            error: nil
        )
    }

    // MARK: 账号

    func register(username: String, password: String, nickname: String?, device: String = "ios") async throws -> AuthSession {
        var payload: [String: Any] = ["username": username, "password": password, "device": device]
        if let nickname = nickname, !nickname.isEmpty { payload["nickname"] = nickname }
        return try await authRequest(path: "/api/auth/register", payload: payload)
    }

    func login(username: String, password: String, device: String = "ios") async throws -> AuthSession {
        let payload: [String: Any] = ["username": username, "password": password, "device": device]
        return try await authRequest(path: "/api/auth/login", payload: payload)
    }

    private func authRequest(path: String, payload: [String: Any]) async throws -> AuthSession {
        guard let url = URL(string: base + path) else { throw APIError.invalidURL }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        let data = try await performAuth(request)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw APIError.decoding("账号数据格式异常")
        }
        guard let token = root["token"] as? String, !token.isEmpty,
              let userObj = root["user"] as? [String: Any],
              let userData = try? JSONSerialization.data(withJSONObject: userObj),
              let user = try? JSONDecoder().decode(AuthUser.self, from: userData) else {
            throw APIError.server((root["error"] as? String) ?? "账号操作失败")
        }
        return AuthSession(token: token, user: user)
    }

    func fetchMe(token: String) async throws -> AuthUser {
        let data = try await authorizedGET(path: "/api/auth/me", token: token)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let userObj = root["user"] as? [String: Any],
              let userData = try? JSONSerialization.data(withJSONObject: userObj),
              let user = try? JSONDecoder().decode(AuthUser.self, from: userData) else {
            throw APIError.decoding("账号信息格式异常")
        }
        return user
    }

    func logout(token: String) async {
        guard let url = URL(string: base + "/api/auth/logout") else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        _ = try? await performAuth(request)
    }

    // MARK: 观看记录同步

    private struct HistoryPushBody: Codable {
        var items: [HistorySyncItem]
        var deleted: [HistoryTombstone]
    }

    func fetchHistory(token: String) async throws -> HistorySyncResponse {
        let data = try await authorizedGET(path: "/api/history", token: token)
        return try decodeHistory(data)
    }

    func pushHistory(token: String, items: [HistorySyncItem], deleted: [HistoryTombstone]) async throws -> HistorySyncResponse {
        guard let url = URL(string: base + "/api/history") else { throw APIError.invalidURL }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(HistoryPushBody(items: items, deleted: deleted))
        let data = try await performAuth(request)
        return try decodeHistory(data)
    }

    private func decodeHistory(_ data: Data) throws -> HistorySyncResponse {
        do {
            return try JSONDecoder().decode(HistorySyncResponse.self, from: data)
        } catch {
            throw APIError.decoding("观看记录数据格式异常")
        }
    }

    private func authorizedGET(path: String, token: String) async throws -> Data {
        guard let url = URL(string: base + path) else { throw APIError.invalidURL }
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return try await performAuth(request)
    }

    /// 带鉴权的请求：401 保留原始状态码（调用方清理登录态），其余错误提取服务端 error 文案。
    private func performAuth(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError.badStatus(-1) }
        if http.statusCode == 401 { throw APIError.badStatus(401) }
        guard (200..<300).contains(http.statusCode) else {
            if let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let message = root["error"] as? String, !message.isEmpty {
                throw APIError.server(message)
            }
            throw APIError.badStatus(http.statusCode)
        }
        return data
    }

    // MARK: 直播

    func fetchLiveChannels() async throws -> LiveChannelsResponse {
        guard let url = URL(string: base + "/api/live/channels") else { throw APIError.invalidURL }
        var request = URLRequest(url: url)
        request.timeoutInterval = 40
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let data = try await perform(request)
        return try JSONDecoder().decode(LiveChannelsResponse.self, from: data)
    }

    func fetchLiveEpg(_ channelId: String) async throws -> LiveEpgResponse {
        guard let encoded = channelId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: base + "/api/live/epg?c=" + encoded) else {
            throw APIError.invalidURL
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let data = try await perform(request)
        return try JSONDecoder().decode(LiveEpgResponse.self, from: data)
    }

    /// 直播流统一走同源代理，避免明文 http 被 ATS 拦截
    func liveStreamURL(_ urlString: String) -> URL? {
        guard let encoded = urlString.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { return nil }
        return URL(string: base + "/api/live/stream?url=" + encoded)
    }

    // MARK: 内置

    private func perform(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw APIError.badStatus(-1)
        }
        guard (200..<300).contains(http.statusCode) else {
            throw APIError.badStatus(http.statusCode)
        }
        return data
    }
}
