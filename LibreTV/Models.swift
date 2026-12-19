import Foundation

// MARK: - 数据源

struct SourceConfig: Identifiable, Codable, Hashable {
    var key: String
    var name: String
    var url: String
    var detail: String?
    var enabled: Bool
    var isBuiltIn: Bool

    var id: String { key }

    init(key: String, name: String, url: String, detail: String? = nil,
         enabled: Bool = true, isBuiltIn: Bool = true) {
        self.key = key
        self.name = name
        self.url = url
        self.detail = detail
        self.enabled = enabled
        self.isBuiltIn = isBuiltIn
    }

    enum CodingKeys: String, CodingKey {
        case key, name, url, detail, enabled, isBuiltIn
    }

    // 兼容远程配置：detail / enabled / isBuiltIn 缺省时按默认值处理
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        key = try container.decode(String.self, forKey: .key)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        url = try container.decodeIfPresent(String.self, forKey: .url) ?? ""
        detail = try container.decodeIfPresent(String.self, forKey: .detail)
        enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        isBuiltIn = try container.decodeIfPresent(Bool.self, forKey: .isBuiltIn) ?? true
    }

    var apiBody: [String: Any] {
        var body: [String: Any] = ["key": key, "name": name, "url": url]
        if let detail = detail, !detail.isEmpty { body["detail"] = detail }
        return body
    }

    static let bundled: [SourceConfig] = [
        SourceConfig(key: "lz", name: "量子资源", url: "https://cj.lzcaiji.com/api.php/provide/vod", detail: "https://cj.lzcaiji.com"),
        SourceConfig(key: "ff", name: "非凡资源", url: "https://api.ffzyapi.com/api.php/provide/vod", detail: "https://api.ffzyapi.com"),
        SourceConfig(key: "mt", name: "茅台资源", url: "https://caiji.maotaizy.cc/api.php/provide/vod", detail: "https://mtzy.me"),
        SourceConfig(key: "ik", name: "iKun资源", url: "https://ikunzyapi.com/api.php/provide/vod", detail: "https://ikunzy.com"),
        SourceConfig(key: "iq", name: "爱奇艺", url: "https://iqiyizyapi.com/api.php/provide/vod", detail: "https://iqiyizyapi.com"),
        SourceConfig(key: "dytt", name: "电影天堂", url: "http://caiji.dyttzyapi.com/api.php/provide/vod", detail: "http://caiji.dyttzyapi.com"),
        SourceConfig(key: "md", name: "魔都资源", url: "https://www.mdzyapi.com/api.php/provide/vod", detail: "https://www.mdzyapi.com"),
        SourceConfig(key: "my", name: "猫眼资源", url: "https://api.maoyanapi.top/api.php/provide/vod", detail: "https://www.maoyanzy.com"),
        SourceConfig(key: "js", name: "极速资源", url: "https://jszyapi.com/api.php/provide/vod", detail: "https://jszyapi.com"),
        SourceConfig(key: "gs", name: "光速资源", url: "https://api.guangsuapi.com/api.php/provide/vod", detail: "https://api.guangsuapi.com"),
        SourceConfig(key: "wj", name: "无尽资源", url: "https://api.wujinapi.me/api.php/provide/vod", detail: "https://api.wujinapi.me"),
        SourceConfig(key: "huya", name: "虎牙资源", url: "https://www.huyaapi.com/api.php/provide/vod", detail: "https://www.huyaapi.com")
    ]
}

// MARK: - 远程源配置

struct RemoteSourceConfig: Codable {
    var version: Int
    var updatedAt: String
    var sources: [SourceConfig]
}

struct CachedRemoteConfig: Codable {
    var version: Int
    var updatedAt: String
    var fetchedAt: Date?
    var sources: [SourceConfig]
}

struct SourceRefreshResult {
    var ok: Bool
    var changed: Bool = false
    var added: Int = 0
    var removed: Int = 0
    var version: Int = 0
    var updatedAt: String = ""
    var error: String? = nil
}

// MARK: - 搜索

struct SearchItem: Identifiable, Codable, Hashable {
    var sourceKey: String
    var sourceName: String
    var vodId: String
    var name: String
    var pic: String?
    var typeName: String?
    var year: String?
    var area: String?
    var remarks: String?
    var sourceUrl: String?
    var addtime: String?

    var id: String { "\(sourceKey)-\(vodId)" }

    var metaLine: String {
        [year, area, typeName].compactMap { value -> String? in
            guard let value = value, !value.isEmpty else { return nil }
            return value
        }.joined(separator: " · ")
    }

    enum CodingKeys: String, CodingKey {
        case sourceKey, sourceName, vodId, name, pic, typeName, year, area, remarks, sourceUrl, addtime
    }

    init(sourceKey: String, sourceName: String, vodId: String, name: String,
         pic: String? = nil, typeName: String? = nil, year: String? = nil,
         area: String? = nil, remarks: String? = nil, sourceUrl: String? = nil,
         addtime: String? = nil) {
        self.sourceKey = sourceKey
        self.sourceName = sourceName
        self.vodId = vodId
        self.name = name
        self.pic = pic
        self.typeName = typeName
        self.year = year
        self.area = area
        self.remarks = remarks
        self.sourceUrl = sourceUrl
        self.addtime = addtime
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sourceKey = c.flexibleString(.sourceKey) ?? ""
        sourceName = c.flexibleString(.sourceName) ?? "未知源"
        vodId = c.flexibleString(.vodId) ?? c.flexibleString(.sourceKey) ?? ""
        name = c.flexibleString(.name) ?? "未命名"
        pic = c.flexibleString(.pic)
        typeName = c.flexibleString(.typeName)
        year = c.flexibleString(.year)
        area = c.flexibleString(.area)
        remarks = c.flexibleString(.remarks)
        sourceUrl = c.flexibleString(.sourceUrl)
        addtime = c.flexibleString(.addtime)
    }
}

struct SearchGroup: Identifiable {
    let name: String
    var items: [SearchItem]

    var id: String { name }

    var first: SearchItem { items[0] }

    var sourcesLabel: String {
        if items.count > 1 { return "\(items.count) 个源" }
        return items[0].sourceName
    }
}

// MARK: - 详情

struct Episode: Identifiable, Hashable {
    let index: Int
    let url: String
    var id: Int { index }
    var title: String { "第\(index + 1)集" }
}

struct VideoDetail: Codable {
    var episodes: [String]
    var videoInfo: VideoInfo

    enum CodingKeys: String, CodingKey {
        case episodes, videoInfo
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        episodes = (try? c.decode([String].self, forKey: .episodes)) ?? []
        videoInfo = (try? c.decode(VideoInfo.self, forKey: .videoInfo)) ?? VideoInfo()
    }

    var episodeList: [Episode] {
        episodes.enumerated().compactMap { index, url in
            let trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            return Episode(index: index, url: trimmed)
        }
    }
}

struct VideoInfo: Codable {
    var title: String?
    var cover: String?
    var desc: String?
    var typeName: String?
    var year: String?
    var area: String?
    var director: String?
    var actor: String?
    var remarks: String?
    var sourceKey: String?
    var sourceName: String?
    var sourceUrl: String?

    init() {}

    enum CodingKeys: String, CodingKey {
        case title, cover, desc, typeName, year, area, director, actor, remarks, sourceKey, sourceName, sourceUrl
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = c.flexibleString(.title)
        cover = c.flexibleString(.cover)
        desc = c.flexibleString(.desc)
        typeName = c.flexibleString(.typeName)
        year = c.flexibleString(.year)
        area = c.flexibleString(.area)
        director = c.flexibleString(.director)
        actor = c.flexibleString(.actor)
        remarks = c.flexibleString(.remarks)
        sourceKey = c.flexibleString(.sourceKey)
        sourceName = c.flexibleString(.sourceName)
        sourceUrl = c.flexibleString(.sourceUrl)
    }

    var cleanDesc: String {
        guard let desc = desc else { return "" }
        var text = desc
        text = text.replacingOccurrences(of: "<br />", with: "\n")
        text = text.replacingOccurrences(of: "<br/>", with: "\n")
        text = text.replacingOccurrences(of: "<br>", with: "\n")
        text = text.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: "&nbsp;", with: " ")
        text = text.replacingOccurrences(of: "&amp;", with: "&")
        text = text.replacingOccurrences(of: "&quot;", with: "\"")
        text = text.replacingOccurrences(of: "&#39;", with: "'")
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - 豆瓣推荐

struct DoubanItem: Identifiable, Codable, Hashable {
    var id: String
    var title: String
    var cover: String
    var rating: String
    var isTv: Bool

    enum CodingKeys: String, CodingKey {
        case id, title, cover, rating, isTv
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.flexibleString(.id) ?? UUID().uuidString
        title = c.flexibleString(.title) ?? "未命名"
        cover = c.flexibleString(.cover) ?? ""
        rating = c.flexibleString(.rating) ?? ""
        isTv = (try? c.decode(Bool.self, forKey: .isTv)) ?? false
    }
}

// MARK: - 真实热播榜

/// 热度由豆瓣实时热门电视榜的排名决定；采集源只提供播放链接，
/// 不参与热度判断（vod_hits 是站点计数/采集灌数，不是全网热度）。
struct HotRankItem: Identifiable, Hashable, Codable {
    let rank: Int
    let doubanId: String
    let title: String
    let cover: String              // 已转成代理 URL，规避豆瓣图片防盗链
    let rating: String             // "6.5"；未开分为 "0"
    let ratingCount: Int
    let subtitle: String           // "2026 / 中国大陆 / 剧情 古装 / 张黎 / 成毅 林更新"
    let episodesInfo: String       // "26集全" / "更新至15集"
    let isNew: Bool
    var matches: [SearchItem] = [] // 按剧名匹配到的可播源

    var id: String { "hot-\(rank)-\(doubanId)" }
    var primary: SearchItem? { matches.first }
    var sourceCount: Int { matches.count }
    var hasPlayable: Bool { !matches.isEmpty }

    private var parts: [String] {
        subtitle.components(separatedBy: " / ").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    }
    var year: String { parts.indices.contains(0) ? parts[0] : "" }
    var area: String { parts.indices.contains(1) ? parts[1] : "" }
    var genre: String { parts.indices.contains(2) ? parts[2] : "" }
    var director: String { parts.indices.contains(3) ? parts[3] : "" }
    var actors: String { parts.count > 4 ? Array(parts[4...]).joined(separator: " / ") : "" }

    var ratingDisplay: String { (rating == "0" || rating.isEmpty) ? "—" : rating }
    var metaLine: String { [year, area, genre, episodesInfo].filter { !$0.isEmpty }.joined(separator: " · ") }
    var isUpdating: Bool { episodesInfo.contains("更") }
}

// MARK: - 历史记录

struct HistoryEntry: Identifiable, Codable, Hashable {
    var item: SearchItem
    var episodeIndex: Int
    var progress: Double
    var duration: Double
    var updatedAt: Date

    var id: String { item.id }

    var progressRatio: Double {
        guard duration > 0 else { return 0 }
        return min(max(progress / duration, 0), 1)
    }

    var episodeLabel: String {
        "第 \(episodeIndex + 1) 集"
    }
}

// MARK: - 应用更新

struct UpdateRelease: Codable {
    var name: String?
    var version: String
    var build: Int?
    var url: String?
    var externalUrl: String?
    var publishedAt: String?
    var summary: String?
    var notes: [String]?
    var tip: String?

    enum CodingKeys: String, CodingKey {
        case name, version, build, url, externalUrl, publishedAt, summary, notes, tip
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try? c.decode(String.self, forKey: .name)
        version = (try? c.decode(String.self, forKey: .version)) ?? ""
        if let n = try? c.decode(Int.self, forKey: .build) {
            build = n
        } else if let s = try? c.decode(String.self, forKey: .build) {
            build = Int(s)
        } else {
            build = nil
        }
        url = try? c.decode(String.self, forKey: .url)
        externalUrl = try? c.decode(String.self, forKey: .externalUrl)
        publishedAt = try? c.decode(String.self, forKey: .publishedAt)
        summary = try? c.decode(String.self, forKey: .summary)
        notes = try? c.decode([String].self, forKey: .notes)
        tip = try? c.decode(String.self, forKey: .tip)
    }
}

struct UpdateCheckResult {
    var ok: Bool
    var hasUpdate: Bool
    var latest: UpdateRelease?
    var downloadPage: String?
    var error: String?
}

// MARK: - 账号

struct AuthUser: Codable, Equatable {
    var id: String
    var username: String
    var nickname: String?

    var displayName: String {
        if let nickname = nickname, !nickname.isEmpty { return nickname }
        return username
    }

    enum CodingKeys: String, CodingKey { case id, username, nickname }

    init(id: String, username: String, nickname: String?) {
        self.id = id
        self.username = username
        self.nickname = nickname
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let s = try? c.decode(String.self, forKey: .id) {
            id = s
        } else if let n = try? c.decode(Int64.self, forKey: .id) {
            id = String(n)
        } else {
            id = ""
        }
        username = (try? c.decode(String.self, forKey: .username)) ?? ""
        nickname = try? c.decode(String.self, forKey: .nickname)
    }
}

struct AuthSession: Codable {
    var token: String
    var user: AuthUser
}

// MARK: - 观看记录同步

struct HistorySyncItem: Codable {
    var key: String
    var item: SearchItem
    var episodeIndex: Int
    var progress: Double
    var duration: Double
    var updatedAt: Int64
}

struct HistoryTombstone: Codable {
    var key: String
    var updatedAt: Int64
}

struct HistorySyncResponse: Codable {
    var ok: Bool
    var items: [HistorySyncItem]?
    var deleted: [HistoryTombstone]?
    var updatedAt: Int64?
    var error: String?
}

// MARK: - 解码辅助

extension KeyedDecodingContainer {
    func flexibleString(_ key: Key) -> String? {
        if let value = try? decode(String.self, forKey: key) { return value }
        if let value = try? decode(Int.self, forKey: key) { return String(value) }
        if let value = try? decode(Double.self, forKey: key) { return String(value) }
        return nil
    }
}
