import Foundation
import Shared

struct DefaultsHandler {
    func write(_ request: DaemonRequest) -> DaemonResponse {
        guard let domain = request.params["domain"],
              let key = request.params["key"],
              let type = request.params["type"],
              let value = request.params["value"] else {
            return .fail(request.id, error: "Missing params: domain, key, type, value")
        }

        guard Allowlists.defaultsDomains.contains(domain) else {
            return .fail(request.id, error: "Domain not in allowlist: \(domain)")
        }
        guard Allowlists.defaultsKeys[domain]?.contains(key) == true else {
            return .fail(request.id, error: "Key not in allowlist: \(key)")
        }
        guard Allowlists.defaultsTypes.contains(type) else {
            return .fail(request.id, error: "Invalid type: \(type)")
        }

        // Validate value based on type
        guard validateValue(value, forType: type) else {
            return .fail(request.id, error: "Invalid value '\(value)' for type \(type)")
        }

        return runProcess(
            id: request.id,
            path: "/usr/bin/defaults",
            args: ["write", domain, key, "-\(type)", value]
        )
    }

    func read(_ request: DaemonRequest) -> DaemonResponse {
        guard let domain = request.params["domain"],
              let key = request.params["key"] else {
            return .fail(request.id, error: "Missing params: domain, key")
        }

        guard Allowlists.defaultsDomains.contains(domain) else {
            return .fail(request.id, error: "Domain not in allowlist: \(domain)")
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
        process.arguments = ["read", domain, key]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()

        do {
            try process.run()
            process.waitUntilExit()
            let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if process.terminationStatus == 0 {
                return .ok(request.id, data: ["value": output])
            } else {
                return .fail(request.id, error: "defaults read failed (exit \(process.terminationStatus))")
            }
        } catch {
            return .fail(request.id, error: "defaults read error: \(error)")
        }
    }

    // MARK: - Value Validation

    private func validateValue(_ value: String, forType type: String) -> Bool {
        switch type {
        case "int":
            // Must be a valid integer (positive or negative)
            return Int(value) != nil
        case "bool":
            // Must be a recognized boolean value
            let validBools = ["true", "false", "YES", "NO", "1", "0"]
            return validBools.contains(value)
        case "string":
            // Max 1024 characters, no null bytes
            return value.count <= 1024 && !value.contains("\0")
        default:
            return false
        }
    }
}

// Shared process runner
func runProcess(id: String, path: String, args: [String]) -> DaemonResponse {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = args
    let outPipe = Pipe()
    let errPipe = Pipe()
    process.standardOutput = outPipe
    process.standardError = errPipe

    do {
        try process.run()
        process.waitUntilExit()
        if process.terminationStatus == 0 {
            let output = String(data: outPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return .ok(id, data: output.isEmpty ? nil : ["output": output])
        } else {
            let errOutput = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return .fail(id, error: "\(path) failed (exit \(process.terminationStatus)): \(errOutput)")
        }
    } catch {
        return .fail(id, error: "\(path) error: \(error)")
    }
}
