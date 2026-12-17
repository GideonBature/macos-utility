import Foundation
import CryptoKit

struct RouterSession: Codable {
    var sessionId: String
    var token: String?
}

enum RouterClientError: LocalizedError {
    case invalidURL(String)
    case network(String)
    case badResponse(String)
    case server(String)
    case authRequired
    case missingField(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL(let s): return "Invalid router URL: \(s)"
        case .network(let s): return "Network error: \(s)"
        case .badResponse(let s): return "Bad router response: \(s)"
        case .server(let s): return "Router error: \(s)"
        case .authRequired: return "The router session has ended (another login replaced it, or it expired)."
        case .missingField(let s): return "Router response missing \(s)"
        }
    }
}

struct RouterClient {
    let config: RouterConfig

    init(config: RouterConfig) { self.config = config }

    private var endpoint: URL? {
        var s = config.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return nil }
        if !s.lowercased().hasPrefix("http://") && !s.lowercased().hasPrefix("https://") {
            s = "http://" + s
        }
        while s.hasSuffix("/") { s.removeLast() }
        return URL(string: s + "/cgi-bin/http.cgi")
    }

    private func call(_ payload: [String: Any], timeout: TimeInterval = 20) async throws -> [String: Any] {
        guard let url = endpoint else {
            throw RouterClientError.invalidURL(config.baseURL)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw RouterClientError.network(error.localizedDescription)
        }
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw RouterClientError.badResponse("HTTP \(http.statusCode)")
        }
        guard let object = try? JSONSerialization.jsonObject(with: data),
              let dict = object as? [String: Any] else {
            let prefix = String(data: data.prefix(160), encoding: .utf8) ?? ""
            throw RouterClientError.badResponse(prefix)
        }
        return dict
    }

    private static func doubleValue(_ value: Any?) -> Double? {
        if let n = value as? NSNumber { return n.doubleValue }
        if let s = value as? String { return Double(s.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return nil
    }

    private static func stringValue(_ value: Any?) -> String? {
        if let s = value as? String { return s }
        if let n = value as? NSNumber { return n.stringValue }
        return nil
    }

    /// Reproduces the X25 PRO web login flow:
    ///   232 -> token; 100 -> new sessionId; 233 -> POST token for later POST calls.
    func login() async throws -> RouterSession {
        let challenge = try await call([
            "cmd": 232, "method": "GET", "sessionId": "", "language": "en"
        ])
        guard let loginToken = challenge["token"] as? String, !loginToken.isEmpty else {
            throw RouterClientError.missingField("login token")
        }

        let digest = SHA256.hash(data: Data((loginToken + config.password).utf8))
        let passwd = digest.map { String(format: "%02x", $0) }.joined()

        var randomBytes = [UInt8](repeating: 0, count: 32)
        for i in randomBytes.indices { randomBytes[i] = UInt8.random(in: 0...255) }
        let preSession = randomBytes.map { String(format: "%02x", $0) }.joined()

        let result = try await call([
            "cmd": 100, "method": "POST", "sessionId": preSession,
            "username": config.username, "passwd": passwd,
            "isAutoUpgrade": "0", "subcmd": 0, "language": "en"
        ])
        if (result["success"] as? Bool) != true {
            let msg = (result["message"] as? String) ?? "unknown"
            throw RouterClientError.server("login failed: \(msg)")
        }
        guard let returned = result["sessionId"] as? String, !returned.isEmpty else {
            throw RouterClientError.missingField("returned sessionId")
        }

        // Get the POST token too, so logout/other POST commands can work.
        var postToken: String?
        if let t = try? await call([
            "cmd": 233, "method": "GET", "sessionId": returned, "language": "en"
        ]) {
            postToken = t["token"] as? String
        }
        return RouterSession(sessionId: returned, token: postToken)
    }

    /// Reads the router-wide monthly usage counter. This is one aggregate counter for
    /// all clients, not per-device data. Also returns upload/download and quota details.
    func fetchUsage(session: RouterSession) async throws -> UsageReading {
        let r = try await call([
            "cmd": config.usageCommand, "method": "GET", "sessionId": session.sessionId, "language": "en"
        ])
        if (r["success"] as? Bool) != true {
            let msg = (r["message"] as? String) ?? "unknown"
            if msg == "NO_AUTH" { throw RouterClientError.authRequired }
            throw RouterClientError.server(msg)
        }

        let upName = config.upField.isEmpty ? "ul_mon_flow" : config.upField
        let downName = config.downField.isEmpty ? "dl_mon_flow" : config.downField
        let totalName = config.totalField.isEmpty ? "mon_download_flow" : config.totalField
        let up = Self.doubleValue(r[upName]) ?? Self.doubleValue(r["ul_mon_flow"]) ?? 0
        let down = Self.doubleValue(r[downName]) ?? Self.doubleValue(r["dl_mon_flow"]) ?? 0
        guard let total = Self.doubleValue(r[totalName]) ?? Self.doubleValue(r["mon_download_flow"]) ?? (up + down > 0 ? up + down : nil) else {
            throw RouterClientError.missingField(totalName)
        }

        let switchOn = Self.stringValue(r["limitSwitch"]) == "1"
        var limitMB: Double?
        if let limitSize = Self.doubleValue(r["limitSize"]) {
            let unit = Int(Self.stringValue(r["flow_limit_unit"]) ?? "1") ?? 1
            let factor: Double = unit == 0 ? 1 : (unit == 1 ? 1024 : 1_048_576)
            limitMB = limitSize * factor
        }
        let startDay = Int(Self.stringValue(r["startDate"]) ?? "")

        return UsageReading(time: Date(), totalMB: total, upMB: up, downMB: down,
                            limitEnabled: switchOn, limitMB: limitMB,
                            billingStartDay: startDay)
    }

    private static func hostFromBaseURL(_ base: String) -> String {
        var s = base.trimmingCharacters(in: .whitespacesAndNewlines)
        if !s.contains("://") { s = "http://" + s }
        return URL(string: s)?.host ?? s
    }

    /// Reads the router's own identity and the current mobile-network state.
    /// Best-effort: returns what it can, never throws.
    func fetchIdentity(session: RouterSession) async -> RouterIdentity {
        var id = RouterIdentity(host: Self.hostFromBaseURL(config.baseURL))
        if let r = try? await call([
            "cmd": 43, "method": "GET", "sessionId": session.sessionId, "language": "en"
        ]), (r["success"] as? Bool) == true {
            id.model = (r["board_type"] as? String) ?? id.model
            id.firmware = (r["real_fwversion"] as? String) ?? id.firmware
            id.configVersion = (r["config_version"] as? String) ?? id.configVersion
        }
        if let r = try? await call([
            "cmd": 401, "method": "GET", "sessionId": session.sessionId, "language": "en"
        ]), (r["success"] as? Bool) == true {
            id.operatorName = (r["network_operator"] as? String) ?? id.operatorName
            id.networkType = (r["network_type_str"] as? String) ?? id.networkType
        }
        return id
    }

    func logout(session: RouterSession) async {
        _ = try? await call([
            "cmd": 101, "method": "POST", "sessionId": session.sessionId,
            "token": session.token ?? "", "language": "en"
        ])
    }
}
