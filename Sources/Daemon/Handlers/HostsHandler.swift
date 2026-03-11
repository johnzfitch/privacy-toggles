import Foundation
import Shared

struct HostsHandler {
    private let hostsPath = "/etc/hosts"
    private let marker = "# privacy-toggles:managed"

    func block(_ request: DaemonRequest) -> DaemonResponse {
        guard let domain = request.params["domain"] else {
            return .fail(request.id, error: "Missing param: domain")
        }
        guard DomainValidator.isValid(domain) else {
            return .fail(request.id, error: "Invalid domain: \(domain)")
        }
        guard Allowlists.hostsDomains.contains(domain) else {
            return .fail(request.id, error: "Domain not in allowlist: \(domain)")
        }

        do {
            var lines = try readHostsLines()

            // Check if already blocked
            if lines.contains(where: { $0.contains(domain) && $0.contains(marker) }) {
                return .ok(request.id, data: ["status": "already_blocked"])
            }

            lines.append("0.0.0.0 \(domain) \(marker)")
            lines.append("::0 \(domain) \(marker)")

            try writeHostsAtomically(lines)
            flushDNS()
            log("hosts-block: \(domain)")
            return .ok(request.id, data: ["status": "blocked"])
        } catch {
            return .fail(request.id, error: "hosts-block error: \(error)")
        }
    }

    func unblock(_ request: DaemonRequest) -> DaemonResponse {
        guard let domain = request.params["domain"] else {
            return .fail(request.id, error: "Missing param: domain")
        }
        guard DomainValidator.isValid(domain) else {
            return .fail(request.id, error: "Invalid domain: \(domain)")
        }

        do {
            var lines = try readHostsLines()
            let before = lines.count
            lines.removeAll { $0.contains(domain) && $0.contains(marker) }

            if lines.count == before {
                return .ok(request.id, data: ["status": "not_blocked"])
            }

            try writeHostsAtomically(lines)
            flushDNS()
            log("hosts-unblock: \(domain)")
            return .ok(request.id, data: ["status": "unblocked"])
        } catch {
            return .fail(request.id, error: "hosts-unblock error: \(error)")
        }
    }

    func status(_ request: DaemonRequest) -> DaemonResponse {
        guard let domain = request.params["domain"] else {
            return .fail(request.id, error: "Missing param: domain")
        }

        do {
            let lines = try readHostsLines()
            let blocked = lines.contains { $0.contains(domain) && $0.contains(marker) }
            return .ok(request.id, data: ["blocked": blocked ? "true" : "false"])
        } catch {
            return .fail(request.id, error: "hosts-status error: \(error)")
        }
    }

    // MARK: - Private

    private func readHostsLines() throws -> [String] {
        let content = try String(contentsOfFile: hostsPath, encoding: .utf8)
        return content.components(separatedBy: "\n")
    }

    private func writeHostsAtomically(_ lines: [String]) throws {
        let content = lines.joined(separator: "\n")
        let tempPath = hostsPath + ".privacy-toggles.tmp"

        try content.write(toFile: tempPath, atomically: true, encoding: .utf8)

        // Preserve ownership and permissions
        chown(tempPath, 0, 0)
        chmod(tempPath, 0o644)

        // Atomic rename
        guard rename(tempPath, hostsPath) == 0 else {
            unlink(tempPath)
            throw NSError(domain: POSIXError.errorDomain, code: Int(errno))
        }
    }

    private func flushDNS() {
        // dscacheutil -flushcache
        let flush = Process()
        flush.executableURL = URL(fileURLWithPath: "/usr/bin/dscacheutil")
        flush.arguments = ["-flushcache"]
        flush.standardOutput = FileHandle.nullDevice
        flush.standardError = FileHandle.nullDevice
        try? flush.run()
        flush.waitUntilExit()

        // killall -HUP mDNSResponder
        let kill = Process()
        kill.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        kill.arguments = ["-HUP", "mDNSResponder"]
        kill.standardOutput = FileHandle.nullDevice
        kill.standardError = FileHandle.nullDevice
        try? kill.run()
        kill.waitUntilExit()
    }
}
