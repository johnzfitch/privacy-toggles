import Foundation
import Shared

/// Handles toggles that don't need root — executed directly by the server process.
struct UserToggles: Sendable {

    func execute(toggleId: String, enabled: Bool) -> (success: Bool, error: String?) {
        guard let toggle = togglesByID[toggleId] else {
            return (false, "Unknown toggle: \(toggleId)")
        }
        guard toggle.level == .user else {
            return (false, "Toggle \(toggleId) is not user-level")
        }

        switch toggle.method {
        case .defaults:
            return writeDefaults(toggle, enabled: enabled)
        case .launchctl:
            return manageLaunchAgent(toggle, enabled: enabled)
        default:
            return (false, "Unsupported method for user toggle: \(toggle.method)")
        }
    }

    func readState(toggleId: String) -> String {
        guard let toggle = togglesByID[toggleId] else { return "unknown" }

        switch toggle.method {
        case .defaults:
            return readDefaultsState(toggle)
        case .launchctl:
            return readLaunchAgentState(toggle)
        default:
            return "unknown"
        }
    }

    // MARK: - defaults write (user-level)

    private func writeDefaults(_ toggle: ToggleDefinition, enabled: Bool) -> (success: Bool, error: String?) {
        guard let domain = toggle.defaultsDomain,
              let key = toggle.defaultsKey,
              let type = toggle.defaultsType else {
            return (false, "Missing defaults config for \(toggle.id)")
        }

        let value = enabled ? (toggle.onValue ?? "1") : (toggle.offValue ?? "0")

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
        process.arguments = ["write", domain, key, "-\(type)", value]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
                ? (true, nil)
                : (false, "defaults write failed (exit \(process.terminationStatus))")
        } catch {
            return (false, "defaults write error: \(error)")
        }
    }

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

            if let onValue = toggle.onValue {
                return value == onValue ? "true" : "false"
            }
            return value
        } catch {
            return "unknown"
        }
    }

    // MARK: - launchctl (user-level agents)

    private func manageLaunchAgent(_ toggle: ToggleDefinition, enabled: Bool) -> (success: Bool, error: String?) {
        guard let label = toggle.launchLabel else {
            return (false, "Missing launch label for \(toggle.id)")
        }

        let uid = getuid()
        let plistPath = NSHomeDirectory() + "/Library/LaunchAgents/\(label).plist"

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")

        if enabled {
            process.arguments = ["bootstrap", "gui/\(uid)", plistPath]
        } else {
            process.arguments = ["bootout", "gui/\(uid)", plistPath]
        }

        let errPipe = Pipe()
        process.standardOutput = FileHandle.nullDevice
        process.standardError = errPipe

        do {
            try process.run()
            process.waitUntilExit()
            if process.terminationStatus == 0 {
                return (true, nil)
            } else {
                let errMsg = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                return (false, "launchctl failed: \(errMsg.trimmingCharacters(in: .whitespacesAndNewlines))")
            }
        } catch {
            return (false, "launchctl error: \(error)")
        }
    }

    private func readLaunchAgentState(_ toggle: ToggleDefinition) -> String {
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
}
