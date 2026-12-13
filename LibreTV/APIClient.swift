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

    // MARK: 搜索

    func search(keyword: String, sources: [SourceConfig], filterAdult: Bool) async throws -> [SearchItem] {
        guard let url = URL(string: base + "/api/search") else { throw APIError.invalidURL }

        let payload: [String: Any] = [
            "wd": keyword,
            "sources": sources.map { $0.apiBody },
            "filterAdult": filterAdult
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let data = try await perform(request)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw APIError.decoding("搜索数据格式异常")
        }
        if let message = root["error"] as? String, !message.isEmpty {
            throw APIError.server(message)
        }
        guard let list = root["list"] as? [[String: Any]] else {
            return []
        }
        let listData = try JSONSerialization.data(withJSONObject: list)
        do {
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
            throw APIError.decoding(error.localizedDescription)
        }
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

    // MARK: 短剧分类（直连源站 Apple CMS 分类接口）

    func dramaList(source: SourceConfig, page: Int) async throws -> [SearchItem] {
        let base = source.url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let baseURL = URL(string: base) else { throw APIError.invalidURL }

        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)
        components?.queryItems = [URLQueryItem(name: "ac", value: "list")]
        guard let listURL = components?.url else { throw APIError.invalidURL }
        var listRequest = URLRequest(url: listURL)
        listRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        listRequest.setValue("okhttp/4.9.0", forHTTPHeaderField: "User-Agent")
        let listData = try await perform(listRequest)
        guard let listRoot = try JSONSerialization.jsonObject(with: listData) as? [String: Any],
              let classes = listRoot["class"] as? [[String: Any]],
              let dramaClass = classes.first(where: { ($0["type_name"] as? String) == "短剧" }),
              let typeId = dramaClass["type_id"] else {
            throw APIError.empty("该源没有短剧分类")
        }

        components?.queryItems = [
            URLQueryItem(name: "ac", value: "videolist"),
            URLQueryItem(name: "t", value: Self.stringValue(typeId)),
            URLQueryItem(name: "pg", value: String(page))
        ]
        guard let videoURL = components?.url else { throw APIError.invalidURL }
        var videoRequest = URLRequest(url: videoURL)
        videoRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        videoRequest.setValue("okhttp/4.9.0", forHTTPHeaderField: "User-Agent")
        let videoData = try await perform(videoRequest)
        guard let videoRoot = try JSONSerialization.jsonObject(with: videoData) as? [String: Any],
              let list = videoRoot["list"] as? [[String: Any]] else {
            return []
        }
        return list.map { item in
            SearchItem(
                sourceKey: source.key,
                sourceName: source.name,
                vodId: Self.stringValue(item["vod_id"]),
                name: (item["vod_name"] as? String) ?? "",
                pic: item["vod_pic"] as? String,
                typeName: Self.stringValue(item["type_name"]),
                year: Self.stringValue(item["vod_year"]),
                area: Self.stringValue(item["vod_area"]),
                remarks: Self.stringValue(item["vod_remarks"])
            )
        }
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
