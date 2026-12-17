import Foundation

@main
struct OnceCLI {
    static func main() async {
        let cfg = RouterConfig(baseURL: "http://192.168.1.1",
                               username: ProcessInfo.processInfo.environment["X25_USER"] ?? "admin",
                               password: ProcessInfo.processInfo.environment["X25_PASS"] ?? "admin",
                               refreshSeconds: 60)
        let client = RouterClient(config: cfg)
        do {
            let s = try await client.login()
            print("login ok; session=\(s.sessionId.prefix(8))…")
            let r = try await client.fetchUsage(session: s)
            print(String(format: "totalMB=%.2f upMB=%.2f downMB=%.2f limitEnabled=%@ limitMB=%@ startDay=%@",
                         r.totalMB, r.upMB, r.downMB,
                         r.limitEnabled ? "true" : "false",
                         r.limitMB.map { String(format: "%.0f", $0) } ?? "nil",
                         r.billingStartDay.map(String.init) ?? "nil"))
            print("formatted=\(usageMBString(r.totalMB))")
            await client.logout(session: s)
            print("logout sent")
        } catch {
            fputs("ERROR: \(error.localizedDescription)\n", stderr)
            exit(1)
        }
    }
}
