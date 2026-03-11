import Foundation
import Shared

struct SpctlHandler {
    func enable(_ request: DaemonRequest) -> DaemonResponse {
        let result = runProcess(id: request.id, path: "/usr/sbin/spctl", args: ["--master-enable"])
        if result.success { log("spctl: enabled") }
        return result
    }

    func disable(_ request: DaemonRequest) -> DaemonResponse {
        // Note: On macOS 15+ Sequoia, spctl --master-disable may require manual
        // confirmation in System Settings. The command may still succeed but
        // Gatekeeper may not actually be disabled without UI interaction.
        let result = runProcess(id: request.id, path: "/usr/sbin/spctl", args: ["--master-disable"])
        if result.success { log("spctl: disabled (check System Settings on macOS 15+)") }
        return result
    }

    func status(_ request: DaemonRequest) -> DaemonResponse {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/spctl")
        process.arguments = ["--status"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        do {
            try process.run()
            process.waitUntilExit()
            let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            // Output: "assessments enabled" or "assessments disabled"
            let enabled = output.contains("enabled")
            return .ok(request.id, data: ["enabled": enabled ? "true" : "false", "raw": output])
        } catch {
            return .fail(request.id, error: "spctl-status error: \(error)")
        }
    }
}
