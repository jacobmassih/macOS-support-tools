import SwiftUI

@main
struct macos_support_toolsApp: App {
    @State private var accessibilityManager: AccessibilityManager
    @State private var keyboardManager: KeyboardManager
    @State private var mouseManager: MouseManager
    @State private var thermalManager: ThermalManager
    @State private var cleanupManager = CleanupManager()
    @State private var launchAtLogin = LaunchAtLogin()

    init() {
        let accessibilityManager = AccessibilityManager()
        let keyboardManager = KeyboardManager(accessibilityManager: accessibilityManager)
        let mouseManager = MouseManager(accessibilityManager: accessibilityManager)
        let thermalManager = ThermalManager()
        accessibilityManager.refresh()
        keyboardManager.startSystemServices()
        mouseManager.startSystemServices()

        _accessibilityManager = State(initialValue: accessibilityManager)
        _keyboardManager = State(initialValue: keyboardManager)
        _mouseManager = State(initialValue: mouseManager)
        _thermalManager = State(initialValue: thermalManager)
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarManager()
                .environment(accessibilityManager)
                .environment(keyboardManager)
                .environment(mouseManager)
                .environment(launchAtLogin)
                .environment(thermalManager)
        } label: {
            // The icon is the app's identity and stays put. Enabling system stats only
            // appends text beside it; with the readout off the menu bar item is the bare icon.
            if thermalManager.showSystemStatsInMenuBar {
                HStack(spacing: 4) {
                    Image(systemName: "wrench.and.screwdriver")
                    Text(thermalManager.menuBarTitle)
                        .monospacedDigit()
                }
            } else {
                Image(systemName: "wrench.and.screwdriver")
                    .accessibilityLabel("Support Tools")
            }
        }
        Window("Settings", id: "main") {
            SettingsRootView()
                .background(SettingsWindowDockView())
                .environment(accessibilityManager)
                .environment(keyboardManager)
                .environment(mouseManager)
                .environment(thermalManager)
                .environment(cleanupManager)
                .environment(launchAtLogin)
        }
        .windowResizability(.contentSize)
    }
}
