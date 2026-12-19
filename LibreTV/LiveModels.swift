import Foundation

// MARK: - 直播频道目录 / 节目单模型

struct LiveLine: Codable, Identifiable {
    var id: String { url }
    let url: String
    let source: String?
    let state: String?
    let kbps: Int?
    let ms: Int?
    let codec: String?
    let error: String?
}

struct LiveChannel: Codable, Identifiable {
    let id: String
    let name: String
    let shortName: String?
    let sub: String?
    let groups: [String]?
    let lines: [LiveLine]?

    var displayName: String {
        if let s = shortName, !s.isEmpty { return s }
        return name
    }
    var groupList: [String] { groups ?? [] }
    var lineList: [LiveLine] { lines ?? [] }
}

struct LiveGroup: Codable, Identifiable {
    let id: String
    let name: String
}

struct LiveChannelsResponse: Codable {
    let channels: [LiveChannel]?
    let groups: [LiveGroup]?
    let probing: Bool?
    let pendingProbes: Int?
}

struct EpgProgram: Codable, Identifiable {
    var id: String { "\(start)-\(title)" }
    let start: Int64
    let stop: Int64
    let title: String
    let desc: String?
}

struct LiveEpgResponse: Codable {
    let channelId: String?
    let programs: [EpgProgram]?
    let current: EpgProgram?
    let next: EpgProgram?
}
