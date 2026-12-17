import SwiftUI
import AppKit

@main
struct ZLTRouterUsageApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = UsageStore.shared

    var body: some Scene {
        MenuBarExtra {
            MenuBarContent().environmentObject(store)
        } label: {
            Text(store.menuBarText)
        }
        .menuBarExtraStyle(.window)

        Window("ZLT Router Usage", id: "dashboard") {
            DashboardView().environmentObject(store)
        }
        .defaultSize(width: 800, height: 660)

        Window("ZLT Router Usage Settings", id: "settings") {
            SettingsView().environmentObject(store)
        }
        .defaultSize(width: 520, height: 420)
        .windowResizability(.contentSize)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSLog("X25Usage: app launched, starting store")
        UsageStore.shared.diag("applicationDidFinishLaunching")
        UsageStore.shared.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        UsageStore.shared.shutdown()
    }
}
