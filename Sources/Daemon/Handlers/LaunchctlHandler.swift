import Foundation
import Shared

struct LaunchctlHandler {
    func load(_ request: DaemonRequest) -> DaemonResponse {
        guard let label = request.params["label"],
              let type = request.params["type"] else {
            return .fail(request.id, error: "Missing params: label, type")
        }
        guard Allowlists.launchLabels.contains(label) else {
            return .fail(request.id, error: "Label not in allowlist: \(label)")
        }
        guard type == "system" else {
            return .fail(request.id, error: "Only system-type services supported via daemon")
        }

        // Find the plist path
        let plistPath = "/System/Library/LaunchDaemons/\(label).plist"
        guard FileManager.default.fileExists(atPath: plistPath) else {
            return .fail(request.id, error: "Plist not found: \(plistPath)")
        }

        let result = runProcess(
            id: request.id,
            path: "/bin/launchctl",
            args: ["load", "-w", plistPath]
        )
        if result.success { log("launchctl-load: \(label)") }
        return result
    }

    func unload(_ request: DaemonRequest) -> DaemonResponse {
        guard let label = request.params["label"],
              let type = request.params["type"] else {
            return .fail(request.id, error: "Missing params: label, type")
        }
        guard Allowlists.launchLabels.contains(label) else {
            return .fail(request.id, error: "Label not in allowlist: \(label)")
        }
        guard type == "system" else {
            return .fail(request.id, error: "Only system-type services supported via daemon")
        }

        let plistPath = "/System/Library/LaunchDaemons/\(label).plist"

        let result = runProcess(
            id: request.id,
            path: "/bin/launchctl",
            args: ["unload", "-w", plistPath]
        )
        if result.success { log("launchctl-unload: \(label)") }
        return result
    }

    func status(_ request: DaemonRequest) -> DaemonResponse {
        guard let label = request.params["label"] else {
            return .fail(request.id, error: "Missing param: label")
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = ["list", label]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            process.waitUntilExit()
            let loaded = process.terminationStatus == 0
            return .ok(request.id, data: ["loaded": loaded ? "true" : "false"])
        } catch {
            return .fail(request.id, error: "launchctl-status error: \(error)")
        }
    }
}
