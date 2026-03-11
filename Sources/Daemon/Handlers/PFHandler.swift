import Foundation
import Shared

struct PFHandler {
    private let anchorPath = "/etc/pf.anchors/com.privacy.toggles"
    private let anchorName = "com.privacy.toggles"

    func loadAnchor(_ request: DaemonRequest) -> DaemonResponse {
        guard let content = request.params["content"] else {
            return .fail(request.id, error: "Missing param: content")
        }

        // Validate: only allow table definitions and block/drop rules
        guard validateAnchorContent(content) else {
            return .fail(request.id, error: "Invalid anchor content: forbidden keywords detected")
        }

        do {
            // Write anchor file
            try content.write(toFile: anchorPath, atomically: true, encoding: .utf8)
            chown(anchorPath, 0, 0)
            chmod(anchorPath, 0o644)

            // Load anchor with pfctl
            let load = runProcess(
                id: request.id,
                path: "/sbin/pfctl",
                args: ["-a", anchorName, "-f", anchorPath]
            )

            // Enable PF if not already (reference counted with -E)
            let enable = Process()
            enable.executableURL = URL(fileURLWithPath: "/sbin/pfctl")
            enable.arguments = ["-E"]
            enable.standardOutput = FileHandle.nullDevice
            enable.standardError = FileHandle.nullDevice
            try? enable.run()
            enable.waitUntilExit()

            log("pf-load-anchor: loaded \(content.components(separatedBy: "\n").count) lines")
            return load.success ? .ok(request.id, data: ["status": "loaded"]) : load
        } catch {
            return .fail(request.id, error: "pf-load-anchor error: \(error)")
        }
    }

    func flushAnchor(_ request: DaemonRequest) -> DaemonResponse {
        let result = runProcess(
            id: request.id,
            path: "/sbin/pfctl",
            args: ["-a", anchorName, "-F", "all"]
        )
        if result.success {
            log("pf-flush-anchor: flushed")
        }
        return result.success ? .ok(request.id, data: ["status": "flushed"]) : result
    }

    func status(_ request: DaemonRequest) -> DaemonResponse {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/sbin/pfctl")
        process.arguments = ["-a", anchorName, "-sr"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            process.waitUntilExit()
            let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return .ok(request.id, data: [
                "rules": output,
                "active": output.isEmpty ? "false" : "true"
            ])
        } catch {
            return .fail(request.id, error: "pf-status error: \(error)")
        }
    }

    // MARK: - Validation

    private func validateAnchorContent(_ content: String) -> Bool {
        // Only allow: table definitions, "block drop" rules
        // Reject: pass, nat, rdr, route-to, binat, scrub, queue
        let forbidden = ["pass ", "nat ", "rdr ", "route-to", "binat ", "scrub ", "queue "]
        let lower = content.lowercased()
        for keyword in forbidden {
            // Skip if inside a comment
            for line in lower.components(separatedBy: "\n") {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("#") { continue }
                if trimmed.contains(keyword) { return false }
            }
        }
        return true
    }
}
