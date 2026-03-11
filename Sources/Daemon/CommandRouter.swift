import Foundation
import Shared

struct CommandRouter {
    let defaultsHandler = DefaultsHandler()
    let hostsHandler = HostsHandler()
    let pfHandler = PFHandler()
    let launchctlHandler = LaunchctlHandler()
    let spctlHandler = SpctlHandler()
    let systemSetupHandler = SystemSetupHandler()
    let stateReader = StateReader()

    func handle(_ data: Data, fromUID uid: uid_t) -> Data {
        guard let request = try? JSONDecoder().decode(DaemonRequest.self, from: data) else {
            return encode(.fail("unknown", error: "Invalid JSON"))
        }

        log("[\(request.id.prefix(8))] uid=\(uid) cmd=\(request.command)")

        let response: DaemonResponse
        switch request.command {
        // Defaults
        case "defaults-write":
            response = defaultsHandler.write(request)
        case "defaults-read":
            response = defaultsHandler.read(request)

        // /etc/hosts
        case "hosts-block":
            response = hostsHandler.block(request)
        case "hosts-unblock":
            response = hostsHandler.unblock(request)
        case "hosts-status":
            response = hostsHandler.status(request)

        // PF firewall
        case "pf-load-anchor":
            response = pfHandler.loadAnchor(request)
        case "pf-flush-anchor":
            response = pfHandler.flushAnchor(request)
        case "pf-status":
            response = pfHandler.status(request)

        // launchctl
        case "launchctl-load":
            response = launchctlHandler.load(request)
        case "launchctl-unload":
            response = launchctlHandler.unload(request)
        case "launchctl-status":
            response = launchctlHandler.status(request)

        // spctl
        case "spctl-enable":
            response = spctlHandler.enable(request)
        case "spctl-disable":
            response = spctlHandler.disable(request)
        case "spctl-status":
            response = spctlHandler.status(request)

        // systemsetup
        case "systemsetup-ssh":
            response = systemSetupHandler.setSSH(request)
        case "systemsetup-ssh-status":
            response = systemSetupHandler.sshStatus(request)

        // State
        case "state-read-all":
            response = stateReader.readAll(request)

        default:
            response = .fail(request.id, error: "Unknown command: \(request.command)")
        }

        return encode(response)
    }

    private func encode(_ response: DaemonResponse) -> Data {
        (try? JSONEncoder().encode(response)) ?? Data()
    }
}

func log(_ message: String) {
    let ts = ISO8601DateFormatter().string(from: Date())
    FileHandle.standardError.write(Data("[\(ts)] \(message)\n".utf8))
}
