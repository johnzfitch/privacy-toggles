import Foundation

// MARK: - Toggle classification

public enum ToggleLevel: String, Codable, Sendable {
    case user           // No sudo needed
    case privileged     // Requires daemon (sudo)
    case blocked        // DNS/PF block via daemon
    case manual         // System Settings UI only
    case infoOnly       // Display-only, no action
}

public enum ToggleMethod: String, Codable, Sendable {
    case defaults
    case launchctl
    case spctl
    case systemsetup
    case hosts
    case pf
    case manual
    case none
}

// MARK: - Toggle definition

public struct ToggleDefinition: Codable, Sendable {
    public let id: String
    public let category: String
    public let name: String
    public let endpoint: String
    public let risk: String
    public let level: ToggleLevel
    public let method: ToggleMethod

    // For defaults-based toggles
    public let defaultsDomain: String?
    public let defaultsKey: String?
    public let defaultsType: String?
    public let onValue: String?
    public let offValue: String?

    // For launchctl-based toggles
    public let launchLabel: String?
    public let launchType: String?

    // For DNS/PF blocking (noToggle items with known endpoints)
    public let blockDomains: [String]?

    public init(
        id: String, category: String, name: String, endpoint: String, risk: String,
        level: ToggleLevel, method: ToggleMethod,
        defaultsDomain: String? = nil, defaultsKey: String? = nil,
        defaultsType: String? = nil, onValue: String? = nil, offValue: String? = nil,
        launchLabel: String? = nil, launchType: String? = nil,
        blockDomains: [String]? = nil
    ) {
        self.id = id; self.category = category; self.name = name
        self.endpoint = endpoint; self.risk = risk
        self.level = level; self.method = method
        self.defaultsDomain = defaultsDomain; self.defaultsKey = defaultsKey
        self.defaultsType = defaultsType; self.onValue = onValue; self.offValue = offValue
        self.launchLabel = launchLabel; self.launchType = launchType
        self.blockDomains = blockDomains
    }
}

// MARK: - Full registry (69 toggles from privacy-toggles.html DATA object)

public let toggleRegistry: [ToggleDefinition] = [

    // ═══════════════════════════════════════
    // APPLE-DIAG (5 items)
    // ═══════════════════════════════════════
    ToggleDefinition(
        id: "autosubmit", category: "apple-diag", name: "Crash & Diagnostic Reports",
        endpoint: "radarsubmissions.apple.com", risk: "med",
        level: .privileged, method: .defaults,
        defaultsDomain: "/Library/Application Support/CrashReporter/DiagnosticMessagesHistory.plist",
        defaultsKey: "AutoSubmit", defaultsType: "int", onValue: "1", offValue: "0"
    ),
    ToggleDefinition(
        id: "seedauto", category: "apple-diag", name: "Apple Seed Auto-Submit",
        endpoint: "iphonesubmissions.apple.com", risk: "high",
        level: .privileged, method: .defaults,
        defaultsDomain: "/Library/Application Support/CrashReporter/DiagnosticMessagesHistory.plist",
        defaultsKey: "SeedAutoSubmit", defaultsType: "int", onValue: "1", offValue: "0"
    ),
    ToggleDefinition(
        id: "thirdparty", category: "apple-diag", name: "Third-Party Data Sharing",
        endpoint: "pancake.apple.com", risk: "med",
        level: .privileged, method: .defaults,
        defaultsDomain: "/Library/Application Support/CrashReporter/DiagnosticMessagesHistory.plist",
        defaultsKey: "ThirdPartyDataSubmit", defaultsType: "int", onValue: "1", offValue: "0"
    ),
    ToggleDefinition(
        id: "analyticsd", category: "apple-diag", name: "CoreAnalytics (analyticsd)",
        endpoint: "pancake.apple.com", risk: "med",
        level: .blocked, method: .none,
        blockDomains: ["pancake.apple.com", "metrics.apple.com"]
    ),
    ToggleDefinition(
        id: "rtcreporting", category: "apple-diag", name: "RTC Reporting",
        endpoint: "gateway-oblivious.apple.com", risk: "low",
        level: .blocked, method: .none,
        blockDomains: ["gateway-oblivious.apple.com"]
    ),

    // ═══════════════════════════════════════
    // APPLE-CLOUD (6 items)
    // ═══════════════════════════════════════
    ToggleDefinition(
        id: "cloudtelemetry", category: "apple-cloud", name: "Cloud Telemetry Service",
        endpoint: "gateway-oblivious.apple.com", risk: "med",
        level: .blocked, method: .none,
        blockDomains: ["gateway-oblivious.apple.com", "metrics.icloud.com"]
    ),
    ToggleDefinition(
        id: "pcc", category: "apple-cloud", name: "Private Cloud Compute",
        endpoint: "Apple PCC infrastructure", risk: "info",
        level: .blocked, method: .none,
        blockDomains: ["apple-relay.apple.com", "apple-relay.cloudflare.com"]  // PCC relay endpoints
    ),
    ToggleDefinition(
        id: "modelcatalog", category: "apple-cloud", name: "ML Model Catalog",
        endpoint: "Apple CDN", risk: "low",
        level: .blocked, method: .none,
        blockDomains: ["ml.cdn-apple.com"]
    ),
    ToggleDefinition(
        id: "biome", category: "apple-cloud", name: "Biome Sync",
        endpoint: "api.apple-cloudkit.com", risk: "high",
        level: .blocked, method: .none,
        blockDomains: ["api.apple-cloudkit.com"]
    ),
    ToggleDefinition(
        id: "aireporting", category: "apple-cloud", name: "Apple Intelligence Reporting",
        endpoint: "Internal", risk: "med",
        level: .infoOnly, method: .none
    ),
    ToggleDefinition(
        id: "fedstats", category: "apple-cloud", name: "FedStats Differential Privacy",
        endpoint: "gateway-oblivious.apple.com", risk: "high",
        level: .blocked, method: .none,
        blockDomains: ["gateway-oblivious.apple.com"]
    ),

    // ═══════════════════════════════════════
    // SPOTLIGHT-SIRI (4 items)
    // ═══════════════════════════════════════
    ToggleDefinition(
        id: "spotlight-suggest", category: "spotlight-siri", name: "Spotlight Suggestions",
        endpoint: "Apple Suggestions API", risk: "high",
        level: .user, method: .defaults,
        defaultsDomain: "com.apple.lookup.shared",
        defaultsKey: "LookupSuggestionsDisabled", defaultsType: "bool",
        onValue: "false", offValue: "true"  // inverted: disabled=true means OFF
    ),
    ToggleDefinition(
        id: "siri-improve", category: "spotlight-siri", name: "Improve Siri & Dictation",
        endpoint: "Apple Siri servers", risk: "high",
        level: .user, method: .defaults,
        defaultsDomain: "com.apple.assistant.support",
        defaultsKey: "Siri Data Sharing Opt-In Status", defaultsType: "int",
        onValue: "2", offValue: "0"
    ),
    ToggleDefinition(
        id: "siri-visible", category: "spotlight-siri", name: "Siri Menu Bar Icon",
        endpoint: "N/A", risk: "low",
        level: .user, method: .defaults,
        defaultsDomain: "com.apple.Siri",
        defaultsKey: "StatusMenuVisible", defaultsType: "bool",
        onValue: "true", offValue: "false"
    ),
    ToggleDefinition(
        id: "suggestd", category: "spotlight-siri", name: "suggestd (Contacts/Calendar)",
        endpoint: "Apple API", risk: "med",
        level: .blocked, method: .none,
        blockDomains: ["api-glb-ausw2c.smoot.apple.com", "api.smoot.apple.com"]
    ),

    // ═══════════════════════════════════════
    // SECURITY (3 items)
    // ═══════════════════════════════════════
    ToggleDefinition(
        id: "ocsp", category: "security", name: "OCSP Certificate Check",
        endpoint: "ocsp.apple.com", risk: "info",
        level: .privileged, method: .hosts,
        blockDomains: ["ocsp.apple.com", "ocsp2.apple.com"]
    ),
    ToggleDefinition(
        id: "gatekeeper", category: "security", name: "GateKeeper Notarization",
        endpoint: "gdmf.apple.com", risk: "info",
        level: .privileged, method: .spctl
    ),
    ToggleDefinition(
        id: "xprotect", category: "security", name: "XProtect + MRT Updates",
        endpoint: "mesu.apple.com", risk: "low",
        level: .blocked, method: .none,
        blockDomains: ["mesu.apple.com", "xprotect.apple.com", "swdist.apple.com"]
    ),

    // ═══════════════════════════════════════
    // ICLOUD (5 items)
    // ═══════════════════════════════════════
    ToggleDefinition(
        id: "icloud-all", category: "icloud", name: "iCloud (ALL services)",
        endpoint: "api.apple-cloudkit.com", risk: "high",
        level: .blocked, method: .none,
        blockDomains: ["api.apple-cloudkit.com", "gateway.icloud.com", "www.icloud.com",
                       "setup.icloud.com", "p.icloud.com", "ckdatabase.icloud.com"]
    ),
    ToggleDefinition(
        id: "icloud-desktop", category: "icloud", name: "iCloud Desktop & Documents",
        endpoint: "api.apple-cloudkit.com", risk: "med",
        level: .manual, method: .manual
    ),
    // Note: iCloud services share api.apple-cloudkit.com - blocking it breaks ALL iCloud
    ToggleDefinition(
        id: "safari-bookmarks", category: "icloud", name: "Safari Bookmarks Sync",
        endpoint: "api.apple-cloudkit.com", risk: "low",
        level: .infoOnly, method: .none  // Can't block individually - shares endpoint with all iCloud
    ),
    ToggleDefinition(
        id: "icloud-photos", category: "icloud", name: "iCloud Photos",
        endpoint: "api.apple-cloudkit.com", risk: "med",
        level: .infoOnly, method: .none  // Can't block individually - shares endpoint with all iCloud
    ),
    ToggleDefinition(
        id: "icloud-keychain", category: "icloud", name: "iCloud Keychain Sync",
        endpoint: "api.apple-cloudkit.com", risk: "low",
        level: .infoOnly, method: .none  // Can't block individually - shares endpoint with all iCloud
    ),

    // ═══════════════════════════════════════
    // SYS-SETTINGS (3 items)
    // ═══════════════════════════════════════
    ToggleDefinition(
        id: "settings-analytics", category: "sys-settings", name: "System Settings Analytics",
        endpoint: "CoreAnalytics internal", risk: "med",
        level: .infoOnly, method: .none
    ),
    ToggleDefinition(
        id: "appstore-metrics", category: "sys-settings", name: "App Store Engagement",
        endpoint: "Apple App Store", risk: "med",
        level: .blocked, method: .none,
        blockDomains: ["notes-analytics-events.apple.com", "news-analytics-events.apple.com"]
    ),
    ToggleDefinition(
        id: "location", category: "sys-settings", name: "Location Services",
        endpoint: "ls.apple.com", risk: "high",
        level: .privileged, method: .defaults,
        defaultsDomain: "/var/db/locationd/Library/Preferences/ByHost/com.apple.locationd",
        defaultsKey: "LocationServicesEnabled", defaultsType: "int",
        onValue: "1", offValue: "0"
    ),

    // ═══════════════════════════════════════
    // NETWORK/SHARING (5 items)
    // ═══════════════════════════════════════
    ToggleDefinition(
        id: "smb", category: "network", name: "SMB File Sharing (port 445)",
        endpoint: "LAN inbound", risk: "high",
        level: .privileged, method: .launchctl,
        launchLabel: "com.apple.smbd", launchType: "system"
    ),
    ToggleDefinition(
        id: "ssh", category: "network", name: "SSH Remote Login (port 22)",
        endpoint: "LAN/WAN inbound", risk: "high",
        level: .privileged, method: .systemsetup
    ),
    ToggleDefinition(
        id: "airplay", category: "network", name: "AirPlay Receiver (5000/7000)",
        endpoint: "LAN inbound", risk: "med",
        level: .manual, method: .manual
    ),
    ToggleDefinition(
        id: "netbios", category: "network", name: "NetBIOS (UDP 137-138)",
        endpoint: "LAN broadcast", risk: "med",
        level: .blocked, method: .none,
        blockDomains: []  // PF rule only, no DNS domain
    ),
    ToggleDefinition(
        id: "mdns", category: "network", name: "mDNS/Bonjour (UDP 5353)",
        endpoint: "LAN multicast", risk: "low",
        level: .infoOnly, method: .none
    ),

    // ═══════════════════════════════════════
    // ANTHROPIC (4 items)
    // ═══════════════════════════════════════
    ToggleDefinition(
        id: "claude-api", category: "anthropic", name: "Claude API",
        endpoint: "api.anthropic.com", risk: "info",
        level: .blocked, method: .none,
        blockDomains: ["api.anthropic.com", "a-api.anthropic.com", "a-cdn.anthropic.com"]
    ),
    ToggleDefinition(
        id: "claude-sentry", category: "anthropic", name: "Claude Sentry Error Reporting",
        endpoint: "o1158394.ingest.us.sentry.io", risk: "med",
        level: .blocked, method: .none,
        blockDomains: ["o1158394.ingest.us.sentry.io"]
    ),
    ToggleDefinition(
        id: "claude-updates", category: "anthropic", name: "Claude Auto-Updates",
        endpoint: "downloads.claude.ai", risk: "low",
        level: .blocked, method: .none,
        blockDomains: ["downloads.claude.ai", "s-cdn.anthropic.com"]
    ),
    ToggleDefinition(
        id: "claude-crx", category: "anthropic", name: "Electron CRX Updates",
        endpoint: "clients2.google.com", risk: "low",
        level: .blocked, method: .none,
        blockDomains: ["clients2.google.com"]
    ),

    // ═══════════════════════════════════════
    // OPENAI (5 items)
    // ═══════════════════════════════════════
    ToggleDefinition(
        id: "chatgpt-api", category: "openai", name: "ChatGPT API",
        endpoint: "api.openai.com", risk: "info",
        level: .blocked, method: .none,
        blockDomains: ["api.openai.com", "chat.openai.com", "chatgpt.com", "ab.chatgpt.com"]
    ),
    ToggleDefinition(
        id: "chatgpt-sentry", category: "openai", name: "Sentry Error Reporting",
        endpoint: "sentry.io", risk: "med",
        level: .blocked, method: .none,
        blockDomains: ["o33249.ingest.us.sentry.io"]
    ),
    ToggleDefinition(
        id: "chatgpt-segment", category: "openai", name: "Segment Analytics",
        endpoint: "api.segment.io", risk: "high",
        level: .blocked, method: .none,
        blockDomains: ["api.segment.io", "cdn.segment.com"]
    ),
    ToggleDefinition(
        id: "chatgpt-datadog", category: "openai", name: "Datadog Monitoring",
        endpoint: "datadoghq.com", risk: "high",
        level: .blocked, method: .none,
        blockDomains: ["browser-intake-datadoghq.com", "http-intake.logs.us5.datadoghq.com"]
    ),
    ToggleDefinition(
        id: "chatgpt-agent", category: "openai", name: "ChatGPT LaunchAgent",
        endpoint: "N/A", risk: "med",
        level: .user, method: .launchctl,
        launchLabel: "com.openai.chat-helper", launchType: "gui"
    ),

    // ═══════════════════════════════════════
    // GOOGLE / HELIUM (4 items)
    // ═══════════════════════════════════════
    ToggleDefinition(
        id: "helium-uma", category: "google", name: "Helium UMA Metrics",
        endpoint: "Google UMA servers", risk: "high",
        level: .user, method: .defaults,
        defaultsDomain: "net.imput.helium",
        defaultsKey: "metrics_reporting_enabled", defaultsType: "bool",
        onValue: "true", offValue: "false",
        blockDomains: ["clientlog.googleapis.com", "play.googleapis.com", "www.gstatic.com"]
    ),
    ToggleDefinition(
        id: "helium-variations", category: "google", name: "Helium Experiment Config",
        endpoint: "Google Variations servers", risk: "med",
        level: .blocked, method: .none,
        blockDomains: ["clientservices.googleapis.com", "optimizationguide-pa.googleapis.com"]
    ),
    ToggleDefinition(
        id: "helium-safebrowsing", category: "google", name: "Safe Browsing",
        endpoint: "safebrowsing.googleapis.com", risk: "low",
        level: .blocked, method: .none,
        blockDomains: ["safebrowsing.googleapis.com", "safebrowsingohttpgateway.googleapis.com"]
    ),
    ToggleDefinition(
        id: "antigravity-shipit", category: "google", name: "Antigravity ShipIt Updater",
        endpoint: "Google update servers", risk: "low",
        level: .blocked, method: .none,
        blockDomains: ["update.googleapis.com", "dl.google.com", "tools.google.com"]
    ),
    ToggleDefinition(
        id: "firebase", category: "google", name: "Firebase Analytics (GoodNotes, etc.)",
        endpoint: "firebaseinstallations.googleapis.com", risk: "med",
        level: .blocked, method: .none,
        blockDomains: [
            "firebaseinstallations.googleapis.com", "firebaseremoteconfig.googleapis.com",
            "fcmtoken.googleapis.com", "device-provisioning.googleapis.com",
            "firebaselogging-pa.googleapis.com", "app-measurement.com"
        ]
    ),

    // ═══════════════════════════════════════
    // MICROSOFT (3 items)
    // ═══════════════════════════════════════
    ToggleDefinition(
        id: "teams-aria", category: "microsoft", name: "Teams Aria Telemetry",
        endpoint: "aria.microsoft.com", risk: "high",
        level: .blocked, method: .none,
        blockDomains: [
            "mobile.pipe.aria.microsoft.com", "browser.events.data.microsoft.com",
            "mobile.events.data.microsoft.com", "eu-mobile.events.data.microsoft.com",
            "in.appcenter.ms", "self.events.data.microsoft.com"
        ]
    ),
    ToggleDefinition(
        id: "teams-watson", category: "microsoft", name: "Teams Watson Crashes",
        endpoint: "watson.microsoft.com", risk: "med",
        level: .blocked, method: .none,
        blockDomains: ["watson.microsoft.com"]
    ),
    ToggleDefinition(
        id: "teams-updater", category: "microsoft", name: "Teams Updater Daemon",
        endpoint: "Microsoft update CDN", risk: "low",
        level: .blocked, method: .none,
        blockDomains: ["config.edge.skype.com", "go.microsoft.com"]
    ),
    ToggleDefinition(
        id: "office-telemetry", category: "microsoft", name: "Office Telemetry",
        endpoint: "ecs.office.com", risk: "med",
        level: .blocked, method: .none,
        blockDomains: [
            "ecs.office.com", "odc.officeapps.live.com", "nexus.officeapps.live.com",
            "c.bing.com", "config.office.com", "officeclient.microsoft.com"
        ]
    ),

    // ═══════════════════════════════════════
    // OTHER APPS (6 items)
    // ═══════════════════════════════════════
    ToggleDefinition(
        id: "ghostty-sparkle", category: "other", name: "Ghostty Update Checks",
        endpoint: "release.files.ghostty.org", risk: "low",
        level: .user, method: .defaults,
        defaultsDomain: "com.mitchellh.ghostty",
        defaultsKey: "SUEnableAutomaticChecks", defaultsType: "bool",
        onValue: "true", offValue: "false"
    ),
    ToggleDefinition(
        id: "adobe-daemons", category: "other", name: "Adobe CC Daemons",
        endpoint: "Adobe servers", risk: "med",
        level: .blocked, method: .none,
        blockDomains: [
            "cc-api-data.adobe.io", "dcs.adobedc.net", "sstats.adobe.com",
            "geo2.adobe.com", "lcs-cops.adobe.io", "acroipm2.adobe.com",
            "server.messaging.adobe.com", "assets.adobedtm.com"
        ]
    ),
    ToggleDefinition(
        id: "zoom-daemon", category: "other", name: "Zoom Daemon",
        endpoint: "*.zoom.us", risk: "med",
        level: .blocked, method: .none,
        blockDomains: ["log-gateway.zoom.us"]
    ),
    ToggleDefinition(
        id: "mullvad", category: "other", name: "Mullvad VPN IP Check",
        endpoint: "am.i.mullvad.net", risk: "low",
        level: .blocked, method: .none,
        blockDomains: ["am.i.mullvad.net", "ipv4.am.i.mullvad.net", "ipv6.am.i.mullvad.net"]
    ),
    ToggleDefinition(
        id: "teamviewer", category: "other", name: "TeamViewer Service",
        endpoint: "TeamViewer servers", risk: "med",
        level: .blocked, method: .none,
        blockDomains: ["client.teamviewer.com"]
    ),
    ToggleDefinition(
        id: "betterdisplay", category: "other", name: "BetterDisplay",
        endpoint: "betterdisplay.pro", risk: "low",
        level: .blocked, method: .none,
        blockDomains: ["betterdisplay.pro"]
    ),

    // ═══════════════════════════════════════
    // CLEAN APPS (6 items — info only)
    // ═══════════════════════════════════════
    ToggleDefinition(id: "quicktime", category: "clean", name: "QuickTime Player",
                     endpoint: "None", risk: "none", level: .infoOnly, method: .none),
    ToggleDefinition(id: "preview", category: "clean", name: "Preview",
                     endpoint: "None", risk: "none", level: .infoOnly, method: .none),
    ToggleDefinition(id: "textedit", category: "clean", name: "TextEdit",
                     endpoint: "None", risk: "none", level: .infoOnly, method: .none),
    ToggleDefinition(id: "dictionary", category: "clean", name: "Dictionary",
                     endpoint: "None", risk: "none", level: .infoOnly, method: .none),
    ToggleDefinition(id: "finder", category: "clean", name: "Finder",
                     endpoint: "None", risk: "none", level: .infoOnly, method: .none),
    ToggleDefinition(id: "trash", category: "clean", name: "Trash",
                     endpoint: "None", risk: "none", level: .infoOnly, method: .none),
]

// Lookup helpers
public let togglesByID: [String: ToggleDefinition] = {
    Dictionary(uniqueKeysWithValues: toggleRegistry.map { ($0.id, $0) })
}()
