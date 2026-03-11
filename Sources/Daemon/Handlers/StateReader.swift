import Foundation
import Shared

struct StateReader {
    private let hostsHandler = HostsHandler()

    func readAll(_ request: DaemonRequest) -> DaemonResponse {
        var state: [String: String] = [:]

        for toggle in toggleRegistry {
            switch toggle.level {
            case .privileged:
                switch toggle.method {
                case .defaults:
                    state[toggle.id] = readDefaultsState(toggle)
                case .hosts:
                    state[toggle.id] = readHostsState(toggle)
                case .spctl:
                    state[toggle.id] = readSpctlState()
                case .launchctl:
                    state[toggle.id] = readLaunchctlState(toggle)
                case .systemsetup:
                    state[toggle.id] = readSSHState()
                default:
                    break
                }

            case .blocked:
                // Check if any of the block domains are in /etc/hosts
                state[toggle.id] = readBlockState(toggle)

            case .user, .manual, .infoOnly:
                // User-level toggles are read by the HTTP server directly
                break
            }
        }

        return .ok(request.id, data: state)
    }

    // MARK: - Private readers

    private func readDefaultsState(_ toggle: ToggleDefinition) -> String {
        guard let domain = toggle.defaultsDomain,
              let key = toggle.defaultsKey else { return "unknown" }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
        process.arguments = ["read", domain, key]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { return "unknown" }
            let value = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            // Compare with onValue to determine if "enabled"
            if let onValue = toggle.onValue {
                return value == onValue ? "true" : "false"
            }
            return value
        } catch {
            return "unknown"
        }
    }

    private func readHostsState(_ toggle: ToggleDefinition) -> String {
        guard let domains = toggle.blockDomains, let first = domains.first else { return "unknown" }

        do {
            let content = try String(contentsOfFile: "/etc/hosts", encoding: .utf8)
            let blocked = content.contains(first) && content.contains("privacy-toggles:managed")
            // For OCSP: blocked in hosts = toggle is OFF (OCSP disabled)
            return blocked ? "false" : "true"
        } catch {
            return "unknown"
        }
    }

    private func readSpctlState() -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/spctl")
        process.arguments = ["--status"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        do {
            try process.run()
            process.waitUntilExit()
            let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            return output.contains("enabled") ? "true" : "false"
        } catch {
            return "unknown"
        }
    }

    private func readLaunchctlState(_ toggle: ToggleDefinition) -> String {
        guard let label = toggle.launchLabel else { return "unknown" }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = ["list", label]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0 ? "true" : "false"
        } catch {
            return "unknown"
        }
    }

    private func readSSHState() -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/systemsetup")
        process.arguments = ["-getremotelogin"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            process.waitUntilExit()
            let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            return output.lowercased().contains(": on") ? "true" : "false"
        } catch {
            return "unknown"
        }
    }

    private func readBlockState(_ toggle: ToggleDefinition) -> String {
        guard let domains = toggle.blockDomains, !domains.isEmpty else { return "unblocked" }

        do {
            let content = try String(contentsOfFile: "/etc/hosts", encoding: .utf8)
            let anyBlocked = domains.contains { domain in
                content.contains(domain) && content.contains("privacy-toggles:managed")
            }
            return anyBlocked ? "blocked" : "unblocked"
        } catch {
            return "unknown"
        }
    }
}
