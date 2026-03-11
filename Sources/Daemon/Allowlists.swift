import Foundation
import Shared

/// Compile-time fixed allowlists. The daemon rejects any operation
/// targeting domains, keys, or labels not in these sets.
enum Allowlists {

    // MARK: - defaults write allowlists

    static let defaultsDomains: Set<String> = [
        "/Library/Application Support/CrashReporter/DiagnosticMessagesHistory.plist",
        "/var/db/locationd/Library/Preferences/ByHost/com.apple.locationd",
    ]

    static let defaultsKeys: [String: Set<String>] = [
        "/Library/Application Support/CrashReporter/DiagnosticMessagesHistory.plist": [
            "AutoSubmit", "SeedAutoSubmit", "ThirdPartyDataSubmit"
        ],
        "/var/db/locationd/Library/Preferences/ByHost/com.apple.locationd": [
            "LocationServicesEnabled"
        ],
    ]

    static let defaultsTypes: Set<String> = ["int", "bool", "string"]

    // MARK: - launchctl label allowlist

    static let launchLabels: Set<String> = [
        "com.apple.smbd",
    ]

    // MARK: - hosts domain allowlist (all blockable domains)

    static let hostsDomains: Set<String> = {
        var domains = Set<String>()
        for toggle in toggleRegistry {
            if let bd = toggle.blockDomains {
                domains.formUnion(bd)
            }
        }
        // Add the OCSP domains explicitly (they use hosts method directly)
        domains.insert("ocsp.apple.com")
        domains.insert("ocsp2.apple.com")
        return domains
    }()
}
