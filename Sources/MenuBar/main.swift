import AppKit
import Shared

// MARK: - App Delegate

@MainActor
class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private nonisolated(unsafe) let daemon = DaemonClient()
    private var stateTimer: Timer?
    private var blockedCount = 0
    private var totalBlockable = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "shield.lefthalf.filled",
                                   accessibilityDescription: "Privacy Toggles")
            button.image?.size = NSSize(width: 18, height: 18)
            button.image?.isTemplate = true
        }

        buildMenu()
        refreshState()

        // Poll state every 30 seconds
        stateTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            self?.refreshState()
        }
    }

    // MARK: - Menu

    private func buildMenu() {
        let menu = NSMenu()
        menu.delegate = self

        // Status header
        let headerItem = NSMenuItem(title: "Privacy Toggles", action: nil, keyEquivalent: "")
        headerItem.isEnabled = false
        headerItem.attributedTitle = NSAttributedString(
            string: "Privacy Toggles",
            attributes: [.font: NSFont.boldSystemFont(ofSize: 13)]
        )
        menu.addItem(headerItem)

        let statusItem = NSMenuItem(title: "Loading...", action: nil, keyEquivalent: "")
        statusItem.tag = 100  // tag for updating
        statusItem.isEnabled = false
        menu.addItem(statusItem)

        menu.addItem(.separator())

        // Quick block sections
        addBlockSection(menu, title: "Apple Telemetry", items: [
            ("analyticsd", "CoreAnalytics"),
            ("cloudtelemetry", "Cloud Telemetry"),
            ("rtcreporting", "RTC Reporting"),
            ("fedstats", "FedStats"),
            ("biome", "Biome Sync"),
        ])

        addBlockSection(menu, title: "Third-Party", items: [
            ("chatgpt-segment", "ChatGPT Segment"),
            ("chatgpt-datadog", "ChatGPT Datadog"),
            ("claude-sentry", "Claude Sentry"),
            ("teams-aria", "Teams Aria"),
            ("office-telemetry", "Office Telemetry"),
            ("adobe-daemons", "Adobe CC"),
            ("firebase", "Firebase"),
        ])

        menu.addItem(.separator())

        // Dashboard link
        let dashboardItem = NSMenuItem(title: "Open Dashboard...", action: #selector(openDashboard), keyEquivalent: "d")
        dashboardItem.target = self
        menu.addItem(dashboardItem)

        // Refresh
        let refreshItem = NSMenuItem(title: "Refresh", action: #selector(refreshTapped), keyEquivalent: "r")
        refreshItem.target = self
        menu.addItem(refreshItem)

        menu.addItem(.separator())

        // Block All / Unblock All
        let blockAllItem = NSMenuItem(title: "Block All Telemetry", action: #selector(blockAll), keyEquivalent: "")
        blockAllItem.target = self
        menu.addItem(blockAllItem)

        let unblockAllItem = NSMenuItem(title: "Unblock All", action: #selector(unblockAll), keyEquivalent: "")
        unblockAllItem.target = self
        menu.addItem(unblockAllItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quitItem)

        self.statusItem.menu = menu
    }

    private func addBlockSection(_ menu: NSMenu, title: String, items: [(String, String)]) {
        let header = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        header.isEnabled = false
        header.attributedTitle = NSAttributedString(
            string: title,
            attributes: [
                .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
                .foregroundColor: NSColor.secondaryLabelColor
            ]
        )
        menu.addItem(header)

        for (id, label) in items {
            let item = NSMenuItem(title: "  \(label)", action: #selector(toggleBlock(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = id
            item.tag = id.hashValue
            menu.addItem(item)
        }
    }

    // MARK: - Actions

    @objc private func openDashboard() {
        NSWorkspace.shared.open(URL(string: "http://127.0.0.1:9470")!)
    }

    @objc private func refreshTapped() {
        refreshState()
    }

    @objc private func toggleBlock(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        guard let toggle = togglesByID[id] else { return }
        guard let domains = toggle.blockDomains, !domains.isEmpty else { return }

        let isBlocked = sender.state == .on
        let client = daemon

        Task.detached {
            for domain in domains {
                let req = DaemonRequest(
                    command: isBlocked ? "hosts-unblock" : "hosts-block",
                    params: ["domain": domain]
                )
                _ = try? client.sendSync(req)
            }
            await MainActor.run { [weak self] in
                self?.refreshState()
            }
        }
    }

    @objc private func blockAll() {
        let client = daemon
        Task.detached {
            for toggle in toggleRegistry where toggle.level == .blocked {
                guard let domains = toggle.blockDomains, !domains.isEmpty else { continue }
                for domain in domains {
                    let req = DaemonRequest(command: "hosts-block", params: ["domain": domain])
                    _ = try? client.sendSync(req)
                }
            }
            await MainActor.run { [weak self] in
                self?.refreshState()
            }
        }
    }

    @objc private func unblockAll() {
        let client = daemon
        Task.detached {
            for toggle in toggleRegistry where toggle.level == .blocked {
                guard let domains = toggle.blockDomains, !domains.isEmpty else { continue }
                for domain in domains {
                    let req = DaemonRequest(command: "hosts-unblock", params: ["domain": domain])
                    _ = try? client.sendSync(req)
                }
            }
            await MainActor.run { [weak self] in
                self?.refreshState()
            }
        }
    }

    // MARK: - State

    private func refreshState() {
        let client = daemon
        Task.detached {
            let req = DaemonRequest(command: "state-read-all")
            guard let resp = try? client.sendSync(req),
                  let data = resp.data else {
                await MainActor.run { [weak self] in
                    self?.updateStatus(blocked: 0, total: 0, online: false)
                }
                return
            }

            let blockableIDs = Set(toggleRegistry.filter { $0.level == .blocked }
                .compactMap { $0.blockDomains != nil && !$0.blockDomains!.isEmpty ? $0.id : nil })

            var blocked = 0
            let total = blockableIDs.count
            for id in blockableIDs {
                if data[id] == "blocked" {
                    blocked += 1
                }
            }

            await MainActor.run { [weak self] in
                self?.updateStatus(blocked: blocked, total: total, online: true)
                self?.updateMenuItems(data)
            }
        }
    }

    private func updateStatus(blocked: Int, total: Int, online: Bool) {
        blockedCount = blocked
        totalBlockable = total

        // Update icon
        if let button = statusItem.button {
            let symbolName: String
            if !online {
                symbolName = "shield.slash"
            } else if blocked == total && total > 0 {
                symbolName = "shield.checkered"
            } else if blocked > 0 {
                symbolName = "shield.lefthalf.filled"
            } else {
                symbolName = "shield"
            }
            button.image = NSImage(systemSymbolName: symbolName,
                                   accessibilityDescription: "Privacy Toggles")
            button.image?.size = NSSize(width: 18, height: 18)
            button.image?.isTemplate = true
        }

        // Update status text
        if let menu = statusItem.menu,
           let item = menu.item(withTag: 100) {
            if !online {
                item.title = "Daemon offline"
            } else {
                item.title = "\(blocked)/\(total) endpoints blocked"
            }
        }
    }

    private func updateMenuItems(_ data: [String: String]) {
        guard let menu = statusItem.menu else { return }
        for i in 0..<menu.numberOfItems {
            let item = menu.items[i]
            guard let id = item.representedObject as? String else { continue }
            if data[id] == "blocked" {
                item.state = .on
            } else {
                item.state = .off
            }
        }
    }
}

// MARK: - NSMenuDelegate

extension AppDelegate: NSMenuDelegate {
    func menuWillOpen(_ menu: NSMenu) {
        refreshState()
    }
}

// MARK: - Entry Point

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
