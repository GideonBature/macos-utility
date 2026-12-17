import Foundation
import Combine

enum ConnectionState: Equatable {
    case idle
    case connecting
    case connected
    case authRequired
    case error(String)
}

@MainActor
final class UsageStore: ObservableObject {
    static let shared = UsageStore()

    @Published private(set) var config: RouterConfig
    @Published private(set) var stored: StoredUsage
    @Published private(set) var reading: UsageReading?
    @Published private(set) var state: ConnectionState = .idle
    @Published private(set) var isPaused = false
    @Published private(set) var lastAttempt: Date?
    @Published private(set) var lastErrorMessage: String?
    @Published private(set) var loginCount: Int = 0
    @Published private(set) var identity: RouterIdentity?

    let folder: URL
    private let configURL: URL
    private let dataURL: URL
    private var session: RouterSession?
    private var loopTask: Task<Void, Never>?

    static let keyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .iso8601)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let displayDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return f
    }()

    private init() {
        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let folder = appSupport.appendingPathComponent("ZLTRouterUsage", isDirectory: true)
        // One-time migration from the app's former name (X25 PRO Usage).
        let legacyFolder = appSupport.appendingPathComponent("X25ProUsage", isDirectory: true)
        if !fm.fileExists(atPath: folder.path), fm.fileExists(atPath: legacyFolder.path) {
            try? fm.copyItem(at: legacyFolder, to: folder)
        }
        self.folder = folder
        self.configURL = folder.appendingPathComponent("config.json")
        self.dataURL = folder.appendingPathComponent("usage.json")
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)

        if let data = try? Data(contentsOf: configURL),
           let c = try? JSONDecoder().decode(RouterConfig.self, from: data) {
            self.config = c
        } else {
            self.config = RouterConfig()
        }
        if let data = try? Data(contentsOf: dataURL),
           let s = try? JSONDecoder().decode(StoredUsage.self, from: data) {
            self.stored = s
        } else {
            self.stored = StoredUsage()
        }
        self.reading = self.stored.lastReading
        saveConfig()
    }

    // MARK: - Diagnostics

    func diag(_ text: String) {
        let fmt = ISO8601DateFormatter()
        let line = fmt.string(from: Date()) + " " + text + "\n"
        let url = folder.appendingPathComponent("debug.log")
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(Data(line.utf8))
            try? handle.close()
        } else {
            try? Data(line.utf8).write(to: url)
        }
    }

    // MARK: - Persistence

    private func saveConfig() {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(config) {
            try? data.write(to: configURL, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600],
                                                    ofItemAtPath: configURL.path)
        }
    }

    private func saveData() {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(stored) {
            try? data.write(to: dataURL, options: .atomic)
        }
    }

    // MARK: - Polling lifecycle

    func start() {
        guard loopTask == nil else { return }
        loopTask = Task { [weak self] in
            await self?.loop()
        }
    }

    private func loop() async {
        if !isPaused { await refresh() }
        while !Task.isCancelled {
            let seconds = max(10, min(3600, config.refreshSeconds))
            do {
                try await Task.sleep(nanoseconds: UInt64(seconds) * 1_000_000_000)
            } catch {
                break
            }
            if isPaused { continue }
            if state == .authRequired { continue }
            await refresh()
        }
    }

    func refreshNow() {
        guard !isPaused else { return }
        Task { await refresh() }
    }

    func reconnect() {
        session = nil
        if case .authRequired = state { state = .idle }
        Task { await refresh() }
    }

    func pause() {
        guard !isPaused else { return }
        isPaused = true
        let old = session
        session = nil
        if let old = old {
            let client = RouterClient(config: config)
            Task { await client.logout(session: old) }
        }
        lastErrorMessage = "Paused. The router session is released so you can use the web UI."
    }

    func resume() {
        guard isPaused else { return }
        isPaused = false
        session = nil
        state = .idle
        Task { await refresh() }
    }

    func updateConfig(_ newConfig: RouterConfig) async {
        config = newConfig
        saveConfig()
        session = nil
        isPaused = false
        state = .idle
        lastErrorMessage = nil
        await refresh()
    }

    func shutdown() {
        loopTask?.cancel()
        loopTask = nil
        guard let old = session else { return }
        session = nil
        let client = RouterClient(config: config)
        let sem = DispatchSemaphore(value: 0)
        Task.detached {
            await client.logout(session: old)
            sem.signal()
        }
        _ = sem.wait(timeout: .now() + 2)
    }

    private func refresh() async {
        if isPaused { return }
        if state == .connecting { return }
        if state == .authRequired { return }
        state = .connecting
        lastAttempt = Date()
        diag("refresh: state=connecting session=\(session == nil ? "none" : "have")")
        lastErrorMessage = nil
        let client = RouterClient(config: config)
        NSLog("ZLTRouterUsage: refresh start, server %@", config.baseURL)
        do {
            var current = session
            if current == nil {
                let fresh = try await client.login()
                current = fresh
                session = fresh
                loginCount += 1
                diag("login success")
                identity = await client.fetchIdentity(session: fresh)
                diag("identity: \(identity?.model ?? "?") @ \(identity?.host ?? "?")")
            }
            guard let current = current else {
                throw RouterClientError.authRequired
            }
            let r = try await client.fetchUsage(session: current)
            diag(String(format: "fetched totalMB=%.2f upMB=%.2f downMB=%.2f", r.totalMB, r.upMB, r.downMB))
            NSLog("ZLTRouterUsage: fetched totalMB=%.2f upMB=%.2f downMB=%.2f", r.totalMB, r.upMB, r.downMB)
            apply(r)
            state = .connected
        } catch let error as RouterClientError {
            diag("RouterClientError: \(error.localizedDescription)")
            NSLog("ZLTRouterUsage: RouterClientError %@", String(describing: error))
            if case .authRequired = error {
                session = nil
                state = .authRequired
                lastErrorMessage = "Session ended — another web login replaced the app's session (or it expired). Press Reconnect when the router UI is free."
            } else {
                if case .server(let m) = error, m == "NO_AUTH" {
                    session = nil
                    state = .authRequired
                    lastErrorMessage = "Session ended — press Reconnect."
                } else {
                    state = .error(error.localizedDescription)
                    lastErrorMessage = error.localizedDescription
                }
            }
        } catch {
            diag("error: \(error.localizedDescription)")
            state = .error(error.localizedDescription)
            lastErrorMessage = error.localizedDescription
        }
    }

    // MARK: - Aggregation

    private func apply(_ r: UsageReading) {
        let key = Self.dateKey(r.time)
        if let last = stored.lastReading {
            let delta = r.totalMB - last.totalMB
            if delta >= 0 {
                var d = stored.days[key] ?? DayUsage()
                d.totalMB += delta
                let du = r.upMB - last.upMB
                let dd = r.downMB - last.downMB
                if du >= 0 { d.upMB += du }
                if dd >= 0 { d.downMB += dd }
                stored.days[key] = d
            }
            // delta < 0 means the monthly counter reset (new billing cycle).
            // We simply use the new value as the new baseline.
        }
        if stored.firstTracked == nil { stored.firstTracked = r.time }
        stored.lastReading = r
        reading = r
        saveData()
    }

    static func dateKey(_ date: Date) -> String { keyFormatter.string(from: date) }

    private func dateFromKey(_ key: String) -> Date? { Self.keyFormatter.date(from: key) }

    private var isoCal: Calendar {
        var c = Calendar(identifier: .iso8601)
        c.timeZone = .current
        return c
    }

    var todayMB: Double {
        stored.days[Self.dateKey(Date())]?.totalMB ?? 0
    }

    var thisWeekMB: Double {
        let cal = isoCal
        guard let interval = cal.dateInterval(of: .weekOfYear, for: Date()) else { return 0 }
        return stored.days.reduce(0) { partial, item in
            guard let d = dateFromKey(item.key) else { return partial }
            return (d >= interval.start && d < interval.end) ? partial + item.value.totalMB : partial
        }
    }

    var thisYearMB: Double {
        let cal = isoCal
        let year = cal.component(.year, from: Date())
        return stored.days.reduce(0) { partial, item in
            guard let d = dateFromKey(item.key) else { return partial }
            return cal.component(.year, from: d) == year ? partial + item.value.totalMB : partial
        }
    }

    var trackedTotalMB: Double {
        stored.days.values.reduce(0) { $0 + $1.totalMB }
    }

    var trackedDays: Int { stored.days.count }

    func points(daysBack: Int) -> [DailyPoint] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        var out: [DailyPoint] = []
        for i in (0..<daysBack).reversed() {
            guard let d = cal.date(byAdding: .day, value: -i, to: today) else { continue }
            let key = Self.dateKey(d)
            out.append(DailyPoint(key: key, date: d,
                                  totalMB: stored.days[key]?.totalMB ?? 0))
        }
        return out
    }

    var routerHostText: String {
        if let host = URL(string: config.baseURL)?.host { return host }
        return config.baseURL
            .replacingOccurrences(of: "http://", with: "")
            .replacingOccurrences(of: "https://", with: "")
            .split(separator: "/").first.map(String.init) ?? config.baseURL
    }

    var firstTrackedText: String {
        guard let d = stored.firstTracked else { return "not started" }
        return Self.displayDateFormatter.string(from: d)
    }

    var lastUpdatedText: String {
        guard let t = reading?.time else { return "never" }
        return Self.displayDateFormatter.string(from: t)
    }

    var menuBarText: String {
        if isPaused { return "Paused" }
        switch state {
        case .authRequired: return "Reconnect"
        case .connecting where reading == nil: return "…"
        case .error where reading == nil: return "Offline"
        default:
            if let r = reading { return usageMBString(r.totalMB) }
            return "X25"
        }
    }

    var stateText: String {
        if isPaused { return "Paused" }
        switch state {
        case .idle: return "Idle"
        case .connecting: return "Connecting…"
        case .connected: return "Connected"
        case .authRequired: return "Session ended"
        case .error(let s): return s
        }
    }
}
