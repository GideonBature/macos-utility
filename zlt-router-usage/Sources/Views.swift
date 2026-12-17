import SwiftUI
import Charts
import AppKit

struct StateBadge: View {
    @EnvironmentObject var store: UsageStore

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(dotColor)
                .frame(width: 7, height: 7)
            Text(store.stateText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    private var dotColor: Color {
        if store.isPaused { return .gray }
        switch store.state {
        case .connected: return .green
        case .connecting: return .yellow
        case .authRequired: return .orange
        case .error: return .red
        case .idle: return .gray
        }
    }
}

struct MiniStat: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.callout.weight(.semibold)).monospacedDigit().lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ConnectedRouterView: View {
    @EnvironmentObject var store: UsageStore
    var large: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Image(systemName: "network")
                    .foregroundStyle(.secondary)
                Text("Connected router: \(store.identity?.model ?? "ZLT Router") · \(store.routerHostText)")
                    .font(large ? .callout.weight(.semibold) : .caption.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            if large {
                let bits: [String] = [
                    store.identity?.firmware.map { "Firmware \($0)" },
                    store.identity?.configVersion.map { "Config \($0)" },
                    store.identity?.operatorName.map { op in
                        store.identity?.networkType.map { "\(op) · \($0)" } ?? op
                    }
                ].compactMap { $0 }
                if !bits.isEmpty {
                    Text(bits.joined(separator: "  ·  "))
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else if let fw = store.identity?.firmware {
                Text("Firmware \(fw)" + (store.identity?.networkType.map { " · \($0)" } ?? ""))
                    .font(.caption2).foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }
}

struct MenuBarContent: View {
    @EnvironmentObject var store: UsageStore
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("ZLT Router Usage").font(.headline)
                Spacer()
                StateBadge()
            }
            ConnectedRouterView()

            if let r = store.reading {
                VStack(alignment: .leading, spacing: 2) {
                    Text(usageMBString(r.totalMB))
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text("this month · router total, all devices")
                        .font(.caption).foregroundStyle(.secondary)
                }
                HStack(spacing: 12) {
                    Label(usageMBString(r.upMB), systemImage: "arrow.up")
                    Label(usageMBString(r.downMB), systemImage: "arrow.down")
                }
                .font(.callout)
                .foregroundStyle(.secondary)

                if let pct = r.limitPercent, let limit = r.limitMB {
                    ProgressView(value: min(max(pct, 0), 1))
                    Text(String(format: "%.1f%% of %@ limit", pct * 100, usageMBString(limit)))
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else {
                Text("No usage reading yet").font(.title3)
                Text("The app will read the router-wide month counter after login.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Divider()

            HStack(spacing: 16) {
                MiniStat(title: "Today", value: usageMBString(store.todayMB))
                MiniStat(title: "This week", value: usageMBString(store.thisWeekMB))
                MiniStat(title: "This year", value: usageMBString(store.thisYearMB))
            }

            if let msg = store.lastErrorMessage {
                Text(msg)
                    .font(.caption)
                    .foregroundStyle(store.state == .authRequired ? .orange : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text("Updated: \(store.lastUpdatedText)")
                .font(.caption2).foregroundStyle(.secondary)

            Divider()

            HStack {
                Button {
                    openWindow(id: "dashboard")
                    NSApp.activate(ignoringOtherApps: true)
                } label: {
                    Label("Dashboard", systemImage: "chart.bar.xaxis")
                }
                Spacer()
                Button {
                    store.refreshNow()
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .disabled(store.isPaused || store.state == .connecting)
            }

            HStack {
                if store.isPaused {
                    Button("Resume") { store.resume() }
                } else {
                    Button("Pause & release session") { store.pause() }
                        .help("Pause polling and log out the app's router session so the router web UI can be used.")
                }
                Spacer()
                if store.state == .authRequired {
                    Button("Reconnect") { store.reconnect() }
                }
                Button("Settings…") {
                    openWindow(id: "settings")
                    NSApp.activate(ignoringOtherApps: true)
                }
            }
            .font(.callout)

            Divider()

            Button("Quit ZLT Router Usage") { NSApp.terminate(nil) }
                .font(.callout)
        }
        .padding(14)
        .frame(width: 340)
    }
}

struct MetricCard: View {
    let title: String
    let value: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.callout).foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 25, weight: .bold, design: .rounded))
                .monospacedDigit()
                .minimumScaleFactor(0.65)
                .lineLimit(1)
            Text(subtitle).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.accentColor.opacity(0.09)))
    }
}

struct DashboardView: View {
    @EnvironmentObject var store: UsageStore
    @State private var range: Int = 30

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("ZLT Router Usage").font(.largeTitle.bold())
                        Text("Router-wide internet data usage across all connected devices")
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    StateBadge()
                }
                ConnectedRouterView(large: true)

                HStack(spacing: 12) {
                    MetricCard(title: "This month",
                               value: store.reading.map { usageMBString($0.totalMB) } ?? "—",
                               subtitle: "router billing-cycle total")
                    MetricCard(title: "Today",
                               value: usageMBString(store.todayMB),
                               subtitle: "tracked by this app")
                    MetricCard(title: "This week",
                               value: usageMBString(store.thisWeekMB),
                               subtitle: "tracked by this app")
                    MetricCard(title: "This year",
                               value: usageMBString(store.thisYearMB),
                               subtitle: "tracked by this app")
                }

                GroupBox {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Daily usage").font(.headline)
                            Spacer()
                            Picker("Range", selection: $range) {
                                Text("7 days").tag(7)
                                Text("30 days").tag(30)
                                Text("90 days").tag(90)
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 240)
                            .labelsHidden()
                        }

                        let pts = store.points(daysBack: range)
                        Chart(pts) { p in
                            BarMark(
                                x: .value("Day", p.date, unit: .day),
                                y: .value("GB", p.totalMB / 1024)
                            )
                            .foregroundStyle(Color.accentColor)
                        }
                        .frame(height: 230)
                        .chartYAxisLabel("GB")

                        Text("Only days sampled by this app appear here. Daily history starts at \(store.firstTrackedText). The router exposes only the current billing-cycle total, so earlier days cannot be reconstructed.")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                    .padding(10)
                }

                if let r = store.reading {
                    GroupBox {
                        HStack(alignment: .top, spacing: 24) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("This month (router counter)").font(.headline)
                                Text(usageMBString(r.totalMB))
                                    .font(.system(size: 26, weight: .bold, design: .rounded))
                                HStack(spacing: 14) {
                                    Label("Upload \(usageMBString(r.upMB))", systemImage: "arrow.up")
                                    Label("Download \(usageMBString(r.downMB))", systemImage: "arrow.down")
                                }
                                .font(.callout).foregroundStyle(.secondary)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 4) {
                                Text("Billing cycle starts day \(r.billingStartDay.map(String.init) ?? "?")")
                                    .font(.caption).foregroundStyle(.secondary)
                                if r.limitEnabled, let limit = r.limitMB {
                                    Text("Quota on · limit \(usageMBString(limit))")
                                        .font(.caption).foregroundStyle(.secondary)
                                } else {
                                    Text("Quota switch is off")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Text("Last reading: \(store.lastUpdatedText)")
                                    .font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                        .padding(10)
                    }
                }

                if store.state == .authRequired {
                    HStack {
                        Text(store.lastErrorMessage ?? "Session ended.")
                            .foregroundStyle(.orange)
                        Spacer()
                        Button("Reconnect") { store.reconnect() }
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.opacity(0.12)))
                } else if store.isPaused {
                    HStack {
                        Text("Tracking paused; the router session is released.")
                        Spacer()
                        Button("Resume") { store.resume() }
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.gray.opacity(0.12)))
                } else if case .error(let message) = store.state {
                    HStack {
                        Text("Last error: \(message)").foregroundStyle(.red)
                        Spacer()
                        Button("Refresh now") { store.refreshNow() }
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.red.opacity(0.10)))
                }

                HStack {
                    Text("History begins \(store.firstTrackedText) · \(store.trackedDays) day(s) · \(store.loginCount) login(s)")
                        .font(.caption2).foregroundStyle(.secondary)
                    Spacer()
                    Button("Refresh now") { store.refreshNow() }
                        .disabled(store.isPaused || store.state == .connecting)
                }
            }
            .padding(24)
        }
        .frame(minWidth: 760, minHeight: 560)
    }
}

struct SettingsView: View {
    @EnvironmentObject var store: UsageStore
    @State private var baseURL: String = ""
    @State private var username: String = ""
    @State private var password: String = ""
    @State private var refreshSeconds: Int = 60
    @State private var usageCommand: Int = 337
    @State private var totalField: String = "mon_download_flow"
    @State private var upField: String = "ul_mon_flow"
    @State private var downField: String = "dl_mon_flow"
    @State private var message: String = ""

    private var defaults: RouterConfig { RouterConfig() }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("ZLT Router Usage Settings").font(.title2.bold())
            Form {
                TextField("Router URL", text: $baseURL)
                TextField("Web username", text: $username)
                SecureField("Web password", text: $password)
                Stepper(value: $refreshSeconds, in: 10...3600, step: 10) {
                    Text("Refresh every \(refreshSeconds) seconds")
                }

                DisclosureGroup("Advanced API adapter (other ZLT-style routers)") {
                    TextField("Usage command", value: $usageCommand, format: .number)
                    TextField("Total MB field", text: $totalField)
                    TextField("Upload MB field", text: $upField)
                    TextField("Download MB field", text: $downField)
                    Button("Reset API fields to X25 PRO defaults") {
                        usageCommand = defaults.usageCommand
                        totalField = defaults.totalField
                        upField = defaults.upField
                        downField = defaults.downField
                    }
                    Text("Defaults are the verified ZLT X25 PRO (3.5.15) values: cmd 337, mon_download_flow, ul_mon_flow, dl_mon_flow. Other models that use the same JSON command/login envelope may work if you supply their values; not all routers are compatible.")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .formStyle(.grouped)

            Text("The app logs in through the router's normal web API (cmd 232 → 100) and reads the router-wide monthly counter (cmd 337 by default). Credentials are stored only on this Mac at ~/Library/Application Support/ZLTRouterUsage/config.json (file mode 600).")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Text("The X25 PRO allows only one active web session. While this app is polling it holds that session. Use “Pause & release session” in the menu before opening the router web UI; then press Resume.")
                .font(.caption).foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Button("Save & reconnect") {
                    let c = RouterConfig(baseURL: baseURL.trimmingCharacters(in: .whitespacesAndNewlines),
                                         username: username.trimmingCharacters(in: .whitespacesAndNewlines),
                                         password: password,
                                         refreshSeconds: max(10, refreshSeconds),
                                         usageCommand: max(0, usageCommand),
                                         totalField: totalField.trimmingCharacters(in: .whitespacesAndNewlines),
                                         upField: upField.trimmingCharacters(in: .whitespacesAndNewlines),
                                         downField: downField.trimmingCharacters(in: .whitespacesAndNewlines))
                    message = "Saving…"
                    Task {
                        await store.updateConfig(c)
                        message = "Saved."
                    }
                }
                Spacer()
                if !message.isEmpty { Text(message).font(.caption).foregroundStyle(.secondary) }
            }
        }
        .padding(22)
        .frame(width: 540, height: 560)
        .onAppear {
            baseURL = store.config.baseURL
            username = store.config.username
            password = store.config.password
            refreshSeconds = store.config.refreshSeconds
            usageCommand = store.config.usageCommand
            totalField = store.config.totalField
            upField = store.config.upField
            downField = store.config.downField
        }
    }
}
