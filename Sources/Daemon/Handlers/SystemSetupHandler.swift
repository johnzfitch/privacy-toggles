import Foundation
import Shared

struct SystemSetupHandler {
    func setSSH(_ request: DaemonRequest) -> DaemonResponse {
        guard let enabled = request.params["enabled"] else {
            return .fail(request.id, error: "Missing param: enabled (on/off)")
        }
        guard enabled == "on" || enabled == "off" else {
            return .fail(request.id, error: "Invalid value: must be 'on' or 'off'")
        }

        let result = runProcess(
            id: request.id,
            path: "/usr/sbin/systemsetup",
            args: ["-setremotelogin", enabled]
        )
        if result.success { log("systemsetup-ssh: \(enabled)") }
        return result
    }

    func sshStatus(_ request: DaemonRequest) -> DaemonResponse {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/systemsetup")
        process.arguments = ["-getremotelogin"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            process.waitUntilExit()
            let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            // Output: "Remote Login: On" or "Remote Login: Off"
            let enabled = output.lowercased().contains(": on")
            return .ok(request.id, data: ["enabled": enabled ? "true" : "false", "raw": output])
        } catch {
            return .fail(request.id, error: "systemsetup-ssh-status error: \(error)")
        }
    }
}
