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
        // Strict validation: only allow comments, table definitions, and block drop rules
        // Use regex pattern matching instead of keyword search to prevent bypass
        let lines = content.components(separatedBy: "\n")

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            // Empty lines are ok
            if trimmed.isEmpty { continue }

            // Comments are ok
            if trimmed.hasPrefix("#") { continue }

            // Table definitions: table <name> { ... } or table <name> const { ... }
            if trimmed.range(of: #"^table\s+<[a-zA-Z0-9_-]+>\s+(const\s+)?\{"#, options: .regularExpression) != nil {
                continue
            }

            // Closing braces from table definitions
            if trimmed == "}" { continue }

            // Block drop rules only
            if trimmed.range(of: #"^block\s+drop\s+"#, options: .regularExpression) != nil {
                continue
            }

            // Anything else is forbidden
            return false
        }

        return true
    }
}
