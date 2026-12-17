import AppKit
import SwiftUI
import Darwin
import ServiceManagement
import SystemConfiguration

// MARK: - Network counters

struct InterfaceCounter {
    let received: UInt32
    let transmitted: UInt32
}

struct SpeedReading {
    let downloadBytesPerSecond: Double
    let uploadBytesPerSecond: Double
    let matchedInterfaces: [String]
    /// Exact byte deltas accumulated since the previous sample (used for history).
    let receivedBytes: Double
    let sentBytes: Double
}

/// Reads the kernel's per-interface byte counters and turns two snapshots into
/// a bytes-per-second figure.
///
/// macOS exposes the byte counters in `if_data64`, but on this macOS release
/// those values still wrap at 32 bits. Keeping the counters as UInt32 and using
/// wrapping subtraction makes the rollover transparent.
final class NetworkSpeedMonitor {
    // Virtual/tunnel interfaces sit on top of a physical interface. Counting
    // both would double-count VPN traffic. Loopback is excluded by its flag.
    private static let ignoredPrefixes = [
        "gif", "stf", "anpi", "utun", "awdl", "llw", "bridge", "ap", "nan", "vmenet"
    ]

    private var previous: [String: InterfaceCounter] = [:]
    private var previousTime: TimeInterval?

    func reset() {
        previous = [:]
        previousTime = nil
    }

    /// Takes a snapshot. Returns nil for the first snapshot (there is no
    /// interval to compare against yet).
    func sample() -> SpeedReading? {
        let now = ProcessInfo.processInfo.systemUptime
        let current = Self.readCounters()
        let before = previous
        let beforeTime = previousTime
        previous = current
        previousTime = now

        guard let beforeTime else { return nil }
        let elapsed = now - beforeTime
        guard elapsed > 0.05 else { return nil }

        var download = 0.0
        var upload = 0.0
        var receivedBytes = 0.0
        var sentBytes = 0.0

        for (name, counter) in current {
            guard let old = before[name] else { continue }
            let rx = counter.received &- old.received
            let tx = counter.transmitted &- old.transmitted

            // An interface reset (for example Wi-Fi reconnect) can make the
            // counter jump by most of its 32-bit range. Ignore that one tick
            // instead of flashing an absurd speed. 2 GB/s is far above any
            // plausible throughput for this Mac.
            if rx > 2_000_000_000 || tx > 2_000_000_000 { continue }

            download += Double(rx) / elapsed
            upload += Double(tx) / elapsed
            receivedBytes += Double(rx)
            sentBytes += Double(tx)
        }

        return SpeedReading(
            downloadBytesPerSecond: download,
            uploadBytesPerSecond: upload,
            matchedInterfaces: current.keys.sorted(),
            receivedBytes: receivedBytes,
            sentBytes: sentBytes
        )
    }

    private static func readCounters() -> [String: InterfaceCounter] {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var length = 0
        guard sysctl(&mib, 6, nil, &length, nil, 0) == 0, length > 0 else { return [:] }

        var buffer = [UInt8](repeating: 0, count: length)
        guard sysctl(&mib, 6, &buffer, &length, nil, 0) == 0 else { return [:] }

        var counters: [String: InterfaceCounter] = [:]

        buffer.withUnsafeBytes { raw in
            var offset = 0
            while offset + MemoryLayout<if_msghdr>.size <= length {
                let header = raw.loadUnaligned(fromByteOffset: offset, as: if_msghdr.self)
                let messageLength = Int(header.ifm_msglen)
                guard messageLength > 0, offset + messageLength <= length else { break }

                if header.ifm_type == UInt8(RTM_IFINFO2),
                   messageLength >= MemoryLayout<if_msghdr2>.size {
                    let record = raw.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
                    var nameBuffer = [CChar](repeating: 0, count: Int(IFNAMSIZ) + 1)
                    if if_indextoname(UInt32(record.ifm_index), &nameBuffer) != nil {
                        let name = String(cString: nameBuffer)
                        let isLoopback = (record.ifm_flags & IFF_LOOPBACK) != 0
                        let isIgnored = ignoredPrefixes.contains { name.hasPrefix($0) }
                        if !isLoopback && !isIgnored {
                            counters[name] = InterfaceCounter(
                                received: UInt32(truncatingIfNeeded: record.ifm_data.ifi_ibytes),
                                transmitted: UInt32(truncatingIfNeeded: record.ifm_data.ifi_obytes)
                            )
                        }
                    }
                }

                offset += messageLength
            }
        }

        return counters
    }
}

// MARK: - Formatting

enum SpeedFormatter {
    /// A fixed-width numeric field so the menu bar doesn't wobble as the speed
    /// changes from 9.9 to 10.1 or from KB/s to MB/s.
    static func field(_ bytesPerSecond: Double, useBits: Bool) -> String {
        let units = useBits
            ? ["Kbps", "Mbps", "Gbps", "Tbps"]
            : ["KB/s", "MB/s", "GB/s", "TB/s"]

        var value = max(0, bytesPerSecond) * (useBits ? 8 : 1) / 1000
        var unitIndex = 0
        while value >= 999.5 && unitIndex < units.count - 1 {
            value /= 1000
            unitIndex += 1
        }

        let number = value < 100
            ? String(format: "%.1f", value)
            : String(format: "%.0f", value)
        let padded = number.count < 5
            ? String(repeating: " ", count: 5 - number.count) + number
            : number
        return padded + " " + units[unitIndex]
    }

    static func compact(_ bytesPerSecond: Double, useBits: Bool) -> String {
        field(bytesPerSecond, useBits: useBits).trimmingCharacters(in: .whitespaces)
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private enum DisplayMode: String {
        case combined
        case separate
        case downloadOnly
    }

    private enum Key {
        static let displayMode = "displayMode"
        static let useBits = "useBits"
        static let refreshInterval = "refreshInterval"
    }

    private let defaults = UserDefaults.standard
    private let monitor = NetworkSpeedMonitor()
    private let usageHistory = NetworkUsageHistory()
    private var historyWindow: NSWindow?
    private let statusFont = NSFont.monospacedDigitSystemFont(
        ofSize: NSFont.menuBarFont(ofSize: 0).pointSize,
        weight: .regular
    )
    private var statusItem: NSStatusItem!
    private let menu = NSMenu()
    private var timer: Timer?
    private var latest: SpeedReading?
    private var isMenuOpen = false
    private var lastStatusText: String?

    private var downloadItem: NSMenuItem!
    private var uploadItem: NSMenuItem!
    private var totalItem: NSMenuItem!
    private var interfaceItem: NSMenuItem!
    private var useBitsItem: NSMenuItem!
    private var displayModeItems: [(DisplayMode, NSMenuItem)] = []
    private var intervalItems: [NSMenuItem] = []
    private var loginItem: NSMenuItem!
    private var approveLoginItem: NSMenuItem?
    private var historyTodayItem: NSMenuItem!
    private var historyMonthItem: NSMenuItem!

    private let intervalChoices: [Double] = [1, 2, 5]

    func applicationDidFinishLaunching(_ notification: Notification) {
        defaults.register(defaults: [
            Key.useBits: false,
            Key.refreshInterval: 1.0
        ])

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.autosaveName = "NetworkSpeed"
        if let button = statusItem.button {
            button.image = Self.menuBarIcon()
            button.imagePosition = .imageLeading
            button.imageHugsTitle = true
            button.imageScaling = .scaleProportionallyDown
            button.setAccessibilityLabel("Network Speed")
        }
        buildMenu()
        statusItem.menu = menu

        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(systemDidWake),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )

        _ = monitor.sample() // establish the first baseline
        renderStatusTitle()
        scheduleTimer()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            self?.tick()
        }

        // Diagnostic hook: lets a screenshot test show the menu without
        // relying on a synthetic mouse click.
        if CommandLine.arguments.contains("--show-menu") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                guard let self, let button = self.statusItem.button else { return }
                self.menu.popUp(
                    positioning: nil,
                    at: NSPoint(x: 0, y: button.bounds.maxY + 4),
                    in: button
                )
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) { [weak self] in
                self?.menu.cancelTracking()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        usageHistory.flush()
        timer?.invalidate()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }

    // MARK: Status title

    private var displayMode: DisplayMode {
        guard let raw = defaults.string(forKey: Key.displayMode),
              let mode = DisplayMode(rawValue: raw) else {
            return .combined
        }
        return mode
    }

    private func refreshInterval() -> Double {
        let stored = defaults.double(forKey: Key.refreshInterval)
        return intervalChoices.contains(stored) ? stored : 1.0
    }

    private func scheduleTimer() {
        timer?.invalidate()
        let interval = refreshInterval()
        let newTimer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            self?.tick()
        }
        newTimer.tolerance = interval * 0.1
        RunLoop.main.add(newTimer, forMode: .common)
        timer = newTimer
    }

    private func tick() {
        guard let reading = monitor.sample() else { return }
        latest = reading
        usageHistory.add(receivedBytes: reading.receivedBytes, sentBytes: reading.sentBytes)
        renderStatusTitle()
        if isMenuOpen { refreshMenuState() }
    }

    private func renderStatusTitle() {
        guard let button = statusItem?.button else { return }
        let useBits = defaults.bool(forKey: Key.useBits)
        let mode = displayMode
        let hasIcon = button.image != nil

        guard let reading = latest else {
            let placeholder: String
            switch mode {
            case .combined: placeholder = hasIcon ? "…" : "↓↑ …"
            case .separate: placeholder = "↓ …  ↑ …"
            case .downloadOnly: placeholder = "↓ …"
            }
            if lastStatusText != placeholder {
                lastStatusText = placeholder
                button.title = placeholder
            }
            return
        }

        let downField = SpeedFormatter.field(reading.downloadBytesPerSecond, useBits: useBits)
        let upField = SpeedFormatter.field(reading.uploadBytesPerSecond, useBits: useBits)
        let totalField = SpeedFormatter.field(
            reading.downloadBytesPerSecond + reading.uploadBytesPerSecond,
            useBits: useBits
        )
        let plainTitle: String
        switch mode {
        case .combined:
            plainTitle = hasIcon ? totalField : "↓↑ \(totalField)"
        case .separate:
            plainTitle = "↓ \(downField)  ↑ \(upField)"
        case .downloadOnly:
            plainTitle = "↓ \(downField)"
        }

        // Setting a menu bar title makes AppKit re-layout the status bar. Skip
        // the work when the displayed text is unchanged (for example while idle).
        guard plainTitle != lastStatusText else { return }
        lastStatusText = plainTitle

        let valueAttributes: [NSAttributedString.Key: Any] = [
            .font: statusFont,
            .foregroundColor: NSColor.labelColor
        ]
        let arrowAttributes: [NSAttributedString.Key: Any] = [
            .font: statusFont,
            .foregroundColor: NSColor.secondaryLabelColor
        ]

        let title = NSMutableAttributedString()
        switch mode {
        case .combined:
            if !hasIcon {
                title.append(NSAttributedString(string: "↓↑ ", attributes: arrowAttributes))
            }
            title.append(NSAttributedString(string: totalField, attributes: valueAttributes))
        case .separate:
            title.append(NSAttributedString(string: "↓ ", attributes: arrowAttributes))
            title.append(NSAttributedString(string: downField, attributes: valueAttributes))
            title.append(NSAttributedString(string: "  ↑ ", attributes: arrowAttributes))
            title.append(NSAttributedString(string: upField, attributes: valueAttributes))
        case .downloadOnly:
            title.append(NSAttributedString(string: "↓ ", attributes: arrowAttributes))
            title.append(NSAttributedString(string: downField, attributes: valueAttributes))
        }
        button.attributedTitle = title

        let down = SpeedFormatter.compact(reading.downloadBytesPerSecond, useBits: useBits)
        let up = SpeedFormatter.compact(reading.uploadBytesPerSecond, useBits: useBits)
        let total = SpeedFormatter.compact(
            reading.downloadBytesPerSecond + reading.uploadBytesPerSecond,
            useBits: useBits
        )
        button.toolTip = "Network Speed — total \(total), download \(down), upload \(up)"
        button.setAccessibilityValue("Total \(total), download \(down), upload \(up)")
    }

    private static func menuBarIcon() -> NSImage? {
        let configuration = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
        let image = NSImage(
            systemSymbolName: "speedometer",
            accessibilityDescription: "Network Speed"
        )?.withSymbolConfiguration(configuration)
        image?.isTemplate = true
        return image
    }

    // MARK: Menu

    private func buildMenu() {
        menu.autoenablesItems = false
        menu.delegate = self

        let heading = NSMenuItem(title: "Network Speed", action: nil, keyEquivalent: "")
        heading.isEnabled = false
        heading.attributedTitle = NSAttributedString(
            string: "Network Speed",
            attributes: [.font: NSFont.boldSystemFont(ofSize: 13)]
        )
        menu.addItem(heading)

        downloadItem = NSMenuItem(title: "Download: …", action: nil, keyEquivalent: "")
        downloadItem.isEnabled = true
        menu.addItem(downloadItem)

        uploadItem = NSMenuItem(title: "Upload: …", action: nil, keyEquivalent: "")
        uploadItem.isEnabled = true
        menu.addItem(uploadItem)

        totalItem = NSMenuItem(title: "Total: …", action: nil, keyEquivalent: "")
        totalItem.isEnabled = true
        menu.addItem(totalItem)

        interfaceItem = NSMenuItem(title: "Interface: …", action: nil, keyEquivalent: "")
        interfaceItem.isEnabled = true
        menu.addItem(interfaceItem)

        menu.addItem(.separator())

        historyTodayItem = NSMenuItem(title: "Today: …", action: nil, keyEquivalent: "")
        historyTodayItem.isEnabled = true
        menu.addItem(historyTodayItem)

        historyMonthItem = NSMenuItem(title: "This month: …", action: nil, keyEquivalent: "")
        historyMonthItem.isEnabled = true
        menu.addItem(historyMonthItem)

        let historyOpenItem = NSMenuItem(
            title: "Usage History…",
            action: #selector(showUsageHistory),
            keyEquivalent: ""
        )
        historyOpenItem.target = self
        menu.addItem(historyOpenItem)

        menu.addItem(.separator())

        let displayRoot = NSMenuItem(title: "Menu Bar Display", action: nil, keyEquivalent: "")
        let displayMenu = NSMenu(title: "Menu Bar Display")
        let displayChoices: [(DisplayMode, String)] = [
            (.combined, "Combined Total (↓ + ↑)"),
            (.separate, "Separate Speeds (↓ and ↑)"),
            (.downloadOnly, "Download Only (↓)")
        ]
        for (mode, title) in displayChoices {
            let item = NSMenuItem(
                title: title,
                action: #selector(chooseDisplayMode(_:)),
                keyEquivalent: ""
            )
            item.representedObject = mode.rawValue
            item.target = self
            displayMenu.addItem(item)
            displayModeItems.append((mode, item))
        }
        displayRoot.submenu = displayMenu
        menu.addItem(displayRoot)

        useBitsItem = NSMenuItem(
            title: "Use Bits per Second (Mbps)",
            action: #selector(toggleUseBits),
            keyEquivalent: ""
        )
        useBitsItem.target = self
        menu.addItem(useBitsItem)

        let intervalRoot = NSMenuItem(title: "Update Every", action: nil, keyEquivalent: "")
        let intervalMenu = NSMenu(title: "Update Every")
        for (index, seconds) in intervalChoices.enumerated() {
            let suffix = seconds == 1 ? "second" : "seconds"
            let item = NSMenuItem(
                title: "\(Int(seconds)) \(suffix)",
                action: #selector(chooseInterval(_:)),
                keyEquivalent: ""
            )
            item.tag = index
            item.target = self
            intervalMenu.addItem(item)
            intervalItems.append(item)
        }
        intervalRoot.submenu = intervalMenu
        menu.addItem(intervalRoot)

        menu.addItem(.separator())

        loginItem = NSMenuItem(
            title: "Launch at Login",
            action: #selector(toggleLoginItem),
            keyEquivalent: ""
        )
        loginItem.target = self
        menu.addItem(loginItem)

        approveLoginItem = NSMenuItem(
            title: "Open Login Items Settings…",
            action: #selector(openLoginItemsSettings),
            keyEquivalent: ""
        )
        approveLoginItem?.target = self
        approveLoginItem?.isHidden = true
        menu.addItem(approveLoginItem!)

        menu.addItem(.separator())

        let quit = NSMenuItem(
            title: "Quit Network Speed",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        menu.addItem(quit)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        refreshMenuState()
    }

    func menuWillOpen(_ menu: NSMenu) {
        isMenuOpen = true
        refreshMenuState()
    }

    func menuDidClose(_ menu: NSMenu) {
        isMenuOpen = false
    }

    private func refreshMenuState() {
        let useBits = defaults.bool(forKey: Key.useBits)

        if let reading = latest {
            downloadItem.title = "Download: \(SpeedFormatter.compact(reading.downloadBytesPerSecond, useBits: useBits))"
            uploadItem.title = "Upload: \(SpeedFormatter.compact(reading.uploadBytesPerSecond, useBits: useBits))"
            totalItem.title = "Total: \(SpeedFormatter.compact(reading.downloadBytesPerSecond + reading.uploadBytesPerSecond, useBits: useBits))"
        }

        interfaceItem.title = "Primary Interface: \(primaryInterfaceName() ?? "—")"
        historyTodayItem.title = "Today: \(networkBytesString(usageHistory.todayBytes))"
        historyMonthItem.title = "This month: \(networkBytesString(usageHistory.thisMonthBytes))"

        for (mode, item) in displayModeItems {
            item.state = mode == displayMode ? .on : .off
        }
        useBitsItem.state = useBits ? .on : .off

        let selected = refreshInterval()
        for item in intervalItems {
            item.state = intervalChoices[item.tag] == selected ? .on : .off
        }

        let status = SMAppService.mainApp.status
        loginItem.state = status == .enabled ? .on : .off
        approveLoginItem?.isHidden = status != .requiresApproval
    }

    @objc private func chooseDisplayMode(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let mode = DisplayMode(rawValue: raw) else { return }
        defaults.set(mode.rawValue, forKey: Key.displayMode)
        renderStatusTitle()
        refreshMenuState()
    }

    @objc private func toggleUseBits() {
        defaults.set(!defaults.bool(forKey: Key.useBits), forKey: Key.useBits)
        renderStatusTitle()
        refreshMenuState()
    }

    @objc private func chooseInterval(_ sender: NSMenuItem) {
        let value = intervalChoices[sender.tag]
        defaults.set(value, forKey: Key.refreshInterval)
        monitor.reset()
        _ = monitor.sample()
        scheduleTimer()
        refreshMenuState()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            self?.tick()
        }
    }

    @objc private func toggleLoginItem() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn’t update “Launch at Login”"
            alert.informativeText = error.localizedDescription
            alert.alertStyle = .warning
            alert.addButton(withTitle: "OK")
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
        refreshMenuState()
    }

    @objc private func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    @objc private func showUsageHistory() {
        if let window = historyWindow {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let view = NetworkUsageHistoryView(history: usageHistory)
        let hosting = NSHostingView(rootView: view)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 820, height: 620),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Network Speed — Usage History"
        window.contentView = hosting
        window.minSize = NSSize(width: 760, height: 560)
        window.isReleasedWhenClosed = false
        window.center()
        window.setFrameAutosaveName("NetworkSpeedUsageHistory")
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        historyWindow = window
    }

    @objc private func systemDidWake() {
        monitor.reset()
        _ = monitor.sample()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.tick()
        }
    }

    private func primaryInterfaceName() -> String? {
        guard let store = SCDynamicStoreCreate(nil, "NetworkSpeed" as CFString, nil, nil) else {
            return nil
        }
        for key in ["State:/Network/Global/IPv4", "State:/Network/Global/IPv6"] {
            if let value = SCDynamicStoreCopyValue(store, key as CFString) as? [String: Any],
               let name = value["PrimaryInterface"] as? String {
                return name
            }
        }
        return nil
    }
}

// MARK: - Entry point

private func runProbe() {
    let monitor = NetworkSpeedMonitor()
    _ = monitor.sample()
    Thread.sleep(forTimeInterval: 1.0)
    guard let reading = monitor.sample() else {
        fputs("probe: no sample\n", stderr)
        exit(1)
    }
    print("download_bytes_per_second=\(String(format: "%.0f", reading.downloadBytesPerSecond))")
    print("upload_bytes_per_second=\(String(format: "%.0f", reading.uploadBytesPerSecond))")
    print("interfaces=\(reading.matchedInterfaces.joined(separator: ","))")
    print("formatted=\(SpeedFormatter.compact(reading.downloadBytesPerSecond, useBits: false)) | \(SpeedFormatter.compact(reading.uploadBytesPerSecond, useBits: false))")
}

private func describeLoginItemStatus(_ status: SMAppService.Status) -> String {
    switch status {
    case .notRegistered: return "not-registered"
    case .enabled: return "enabled"
    case .requiresApproval: return "requires-approval"
    case .notFound: return "not-found"
    @unknown default: return "unknown-\(status.rawValue)"
    }
}

if CommandLine.arguments.contains("--login-item-status") {
    let status = SMAppService.mainApp.status
    print("login_item_status=\(describeLoginItemStatus(status)) (\(status.rawValue))")
    exit(0)
}

if CommandLine.arguments.contains("--format-check") {
    let samples: [Double] = [0, 500, 1_500, 99_000, 999_000, 1_000_000, 3_300_000, 10_000_000, 1_000_000_000]
    for value in samples {
        let bytes = SpeedFormatter.field(value, useBits: false)
        let bits = SpeedFormatter.field(value, useBits: true)
        precondition(bytes.count == 10 && bits.count == 10, "Formatter field width changed")
        print(String(format: "%11.0f", value), "bytes:", "[\(bytes)]", "bits:", "[\(bits)]")
    }
    exit(0)
}

if let flagIndex = CommandLine.arguments.firstIndex(of: "--login-item"),
   flagIndex + 1 < CommandLine.arguments.count {
    let shouldEnable = ["on", "1", "true", "enable"].contains(
        CommandLine.arguments[flagIndex + 1].lowercased()
    )
    do {
        if shouldEnable {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    } catch {
        fputs("Could not update login item: \(error.localizedDescription)\n", stderr)
        exit(1)
    }
    let status = SMAppService.mainApp.status
    print("login_item_status=\(describeLoginItemStatus(status)) (\(status.rawValue))")
    exit(0)
}

if CommandLine.arguments.contains("--probe") {
    runProbe()
    exit(0)
}

let app = NSApplication.shared
let appDelegate = AppDelegate()
app.delegate = appDelegate
app.setActivationPolicy(.accessory)
app.run()
