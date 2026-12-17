import Foundation

struct RouterConfig: Codable, Equatable {
    var baseURL: String = "http://192.168.1.1"
    var username: String = "admin"
    var password: String = "admin"
    var refreshSeconds: Int = 60

    // Advanced API adapter (defaults are the verified ZLT X25 PRO firmware 3.5.15 values).
    // These let the app be tried against other ZLT-style web APIs that use the same
    // login flow / JSON envelope, without changing the binary.
    var usageCommand: Int = 337
    var totalField: String = "mon_download_flow"
    var upField: String = "ul_mon_flow"
    var downField: String = "dl_mon_flow"

    init(baseURL: String = "http://192.168.1.1",
         username: String = "admin",
         password: String = "admin",
         refreshSeconds: Int = 60,
         usageCommand: Int = 337,
         totalField: String = "mon_download_flow",
         upField: String = "ul_mon_flow",
         downField: String = "dl_mon_flow") {
        self.baseURL = baseURL
        self.username = username
        self.password = password
        self.refreshSeconds = refreshSeconds
        self.usageCommand = usageCommand
        self.totalField = totalField
        self.upField = upField
        self.downField = downField
    }

    enum CodingKeys: String, CodingKey {
        case baseURL, username, password, refreshSeconds
        case usageCommand, totalField, upField, downField
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        baseURL = try c.decodeIfPresent(String.self, forKey: .baseURL) ?? "http://192.168.1.1"
        username = try c.decodeIfPresent(String.self, forKey: .username) ?? "admin"
        password = try c.decodeIfPresent(String.self, forKey: .password) ?? "admin"
        refreshSeconds = try c.decodeIfPresent(Int.self, forKey: .refreshSeconds) ?? 60
        usageCommand = try c.decodeIfPresent(Int.self, forKey: .usageCommand) ?? 337
        totalField = try c.decodeIfPresent(String.self, forKey: .totalField) ?? "mon_download_flow"
        upField = try c.decodeIfPresent(String.self, forKey: .upField) ?? "ul_mon_flow"
        downField = try c.decodeIfPresent(String.self, forKey: .downField) ?? "dl_mon_flow"
    }
}

struct RouterIdentity: Codable, Equatable {
    var host: String
    var model: String?
    var firmware: String?
    var configVersion: String?
    var operatorName: String?
    var networkType: String?
}

struct UsageReading: Codable, Equatable {
    var time: Date
    var totalMB: Double
    var upMB: Double
    var downMB: Double
    var limitEnabled: Bool = false
    var limitMB: Double? = nil
    var billingStartDay: Int? = nil

    var limitPercent: Double? {
        guard limitEnabled, let limit = limitMB, limit > 0 else { return nil }
        return totalMB / limit
    }
}

struct DayUsage: Codable, Equatable {
    var totalMB: Double = 0
    var upMB: Double = 0
    var downMB: Double = 0

    init(totalMB: Double = 0, upMB: Double = 0, downMB: Double = 0) {
        self.totalMB = totalMB
        self.upMB = upMB
        self.downMB = downMB
    }
}

struct StoredUsage: Codable {
    var version: Int = 1
    var days: [String: DayUsage] = [:]
    var lastReading: UsageReading? = nil
    var firstTracked: Date? = nil

    init(version: Int = 1, days: [String: DayUsage] = [:],
         lastReading: UsageReading? = nil, firstTracked: Date? = nil) {
        self.version = version
        self.days = days
        self.lastReading = lastReading
        self.firstTracked = firstTracked
    }
}

struct DailyPoint: Identifiable, Equatable {
    var id: String { key }
    var key: String
    var date: Date
    var totalMB: Double
}

func usageMBString(_ mb: Double) -> String {
    if !mb.isFinite || mb < 0 { return "0 MB" }
    if mb >= 1024 * 1024 { return String(format: "%.2f TB", mb / 1_048_576) }
    if mb >= 1024 { return String(format: "%.1f GB", mb / 1024) }
    return String(format: "%.0f MB", mb)
}

func usageMBValue(_ mb: Double) -> String {
    if !mb.isFinite || mb < 0 { return "0" }
    if mb >= 1024 * 1024 { return String(format: "%.2f TB", mb / 1_048_576) }
    if mb >= 1024 { return String(format: "%.2f GB", mb / 1024) }
    return String(format: "%.1f MB", mb)
}
