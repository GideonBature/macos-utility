import Foundation
import Combine

struct NetworkDayUsage: Codable, Equatable {
    var receivedBytes: Double = 0
    var sentBytes: Double = 0
    var totalBytes: Double { receivedBytes + sentBytes }

    init(receivedBytes: Double = 0, sentBytes: Double = 0) {
        self.receivedBytes = receivedBytes
        self.sentBytes = sentBytes
    }
}

struct NetworkUsageData: Codable {
    var version: Int = 1
    var days: [String: NetworkDayUsage] = [:]
    var firstTracked: Date? = nil
    var lastSaved: Date? = nil
}

struct NetworkUsagePoint: Identifiable, Equatable {
    var id: String { key }
    var key: String
    var date: Date
    var bytes: Double
}

/// Persistent daily traffic totals built from the bytes-per-second interval deltas
/// that NetworkSpeedMonitor already samples. Only this Mac's own interfaces
/// (the same set Network Speed shows in its live meter) are counted.
final class NetworkUsageHistory: ObservableObject {
    @Published private(set) var data: NetworkUsageData

    private let folder: URL
    private let fileURL: URL

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .iso8601)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return f
    }()

    init() {
        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let folder = appSupport.appendingPathComponent("NetworkSpeed", isDirectory: true)
        self.folder = folder
        self.fileURL = folder.appendingPathComponent("usage-history.json")
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)

        if let bytes = try? Data(contentsOf: fileURL),
           let loaded = try? JSONDecoder().decode(NetworkUsageData.self, from: bytes) {
            self.data = loaded
        } else {
            self.data = NetworkUsageData()
        }
    }

    static func dateKey(_ date: Date) -> String { dayFormatter.string(from: date) }

    private func dateFromKey(_ key: String) -> Date? { Self.dayFormatter.date(from: key) }

    /// Called every time the live monitor produces a reading. The values are the
    /// exact byte deltas accumulated since the previous sample.
    func add(receivedBytes: Double, sentBytes: Double, at date: Date = Date()) {
        let rx = max(0, receivedBytes)
        let tx = max(0, sentBytes)
        guard rx > 0 || tx > 0 else { return }

        let key = Self.dateKey(date)
        var updated = data
        var day = updated.days[key] ?? NetworkDayUsage()
        day.receivedBytes += rx
        day.sentBytes += tx
        updated.days[key] = day
        if updated.firstTracked == nil { updated.firstTracked = date }
        data = updated

        if let last = data.lastSaved, date.timeIntervalSince(last) < 30 { return }
        flush()
    }

    func flush() {
        var updated = data
        updated.lastSaved = Date()
        data = updated
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let bytes = try? enc.encode(updated) {
            try? bytes.write(to: fileURL, options: .atomic)
        }
    }

    private var isoCal: Calendar {
        var c = Calendar(identifier: .iso8601)
        c.timeZone = .current
        return c
    }

    var todayBytes: Double {
        data.days[Self.dateKey(Date())]?.totalBytes ?? 0
    }

    var thisWeekBytes: Double {
        let cal = isoCal
        guard let interval = cal.dateInterval(of: .weekOfYear, for: Date()) else { return 0 }
        return data.days.reduce(0) { total, item in
            guard let d = dateFromKey(item.key) else { return total }
            return (d >= interval.start && d < interval.end) ? total + item.value.totalBytes : total
        }
    }

    var thisMonthBytes: Double {
        let cal = isoCal
        let now = Date()
        let year = cal.component(.year, from: now)
        let month = cal.component(.month, from: now)
        return data.days.reduce(0) { total, item in
            guard let d = dateFromKey(item.key) else { return total }
            return cal.component(.year, from: d) == year && cal.component(.month, from: d) == month
                ? total + item.value.totalBytes : total
        }
    }

    var thisYearBytes: Double {
        let cal = isoCal
        let year = cal.component(.year, from: Date())
        return data.days.reduce(0) { total, item in
            guard let d = dateFromKey(item.key) else { return total }
            return cal.component(.year, from: d) == year ? total + item.value.totalBytes : total
        }
    }

    var trackedTotalBytes: Double {
        data.days.values.reduce(0) { $0 + $1.totalBytes }
    }

    var trackedDays: Int { data.days.count }

    func points(daysBack: Int) -> [NetworkUsagePoint] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        var out: [NetworkUsagePoint] = []
        for i in (0..<daysBack).reversed() {
            guard let d = cal.date(byAdding: .day, value: -i, to: today) else { continue }
            let key = Self.dateKey(d)
            out.append(NetworkUsagePoint(key: key, date: d,
                                         bytes: data.days[key]?.totalBytes ?? 0))
        }
        return out
    }

    var firstTrackedText: String {
        guard let d = data.firstTracked else { return "not started" }
        return Self.dateFormatter.string(from: d)
    }
}

func networkBytesString(_ bytes: Double) -> String {
    if !bytes.isFinite || bytes < 0 { return "0 B" }
    if bytes >= 1_000_000_000_000 { return String(format: "%.2f TB", bytes / 1_000_000_000_000) }
    if bytes >= 1_000_000_000 { return String(format: "%.2f GB", bytes / 1_000_000_000) }
    if bytes >= 1_000_000 { return String(format: "%.1f MB", bytes / 1_000_000) }
    if bytes >= 1_000 { return String(format: "%.1f KB", bytes / 1_000) }
    return String(format: "%.0f B", bytes)
}
