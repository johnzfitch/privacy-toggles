import Foundation
import Hummingbird
import Shared

struct ToggleRequest: Decodable {
    let enabled: Bool
}

struct BatchToggleRequest: Decodable {
    let toggles: [String: Bool]
}

func buildRouter(
    daemon: DaemonClient,
    userToggles: UserToggles,
    htmlPath: String
) -> Router<BasicRequestContext> {
    let router = Router()

    // ═══════════════════════════════════════
    // Frontend
    // ═══════════════════════════════════════

    router.get("/") { _, _ -> Response in
        guard let html = try? String(contentsOfFile: htmlPath, encoding: .utf8) else {
            return Response(status: .internalServerError, body: .init(byteBuffer: .init(string: "HTML not found")))
        }
        let injected = injectAPIAdapter(into: html)
        return Response(
            status: .ok,
            headers: [.contentType: "text/html; charset=utf-8"],
            body: .init(byteBuffer: .init(string: injected))
        )
    }

    // ═══════════════════════════════════════
    // State endpoints
    // ═══════════════════════════════════════

    router.get("/api/state") { _, _ -> Response in
        var state: [String: String] = [:]

        // Read user-level toggles directly
        for toggle in toggleRegistry where toggle.level == .user {
            state[toggle.id] = userToggles.readState(toggleId: toggle.id)
        }

        // Read privileged + blocked toggles via daemon
        do {
            let request = DaemonRequest(command: "state-read-all")
            let response = try await daemon.sendAsync(request)
            if let data = response.data {
                state.merge(data) { _, new in new }
            }
        } catch {
            for toggle in toggleRegistry where toggle.level == .privileged || toggle.level == .blocked {
                state[toggle.id] = "daemon_unavailable"
            }
        }

        // Manual and info-only toggles
        for toggle in toggleRegistry where toggle.level == .manual || toggle.level == .infoOnly {
            if state[toggle.id] == nil {
                state[toggle.id] = toggle.level == .manual ? "manual" : "info"
            }
        }

        return jsonResponse(state)
    }

    router.get("/api/state/:id") { _, context -> Response in
        let id = context.parameters.get("id") ?? ""
        guard let toggle = togglesByID[id] else {
            return jsonResponse(["error": "Unknown toggle: \(id)"], status: .notFound)
        }

        let value: String
        switch toggle.level {
        case .user:
            value = userToggles.readState(toggleId: id)
        case .privileged, .blocked:
            do {
                let req = DaemonRequest(command: "state-read-all")
                let resp = try await daemon.sendAsync(req)
                value = resp.data?[id] ?? "unknown"
            } catch {
                value = "daemon_unavailable"
            }
        case .manual:
            value = "manual"
        case .infoOnly:
            value = "info"
        }

        return jsonResponse(["id": id, "state": value])
    }

    // ═══════════════════════════════════════
    // Toggle endpoints
    // ═══════════════════════════════════════

    router.post("/api/toggle/:id") { request, context -> Response in
        let id = context.parameters.get("id") ?? ""
        guard let toggle = togglesByID[id] else {
            return jsonResponse(["error": "Unknown toggle: \(id)"], status: .notFound)
        }

        let body = try? await request.decode(as: ToggleRequest.self, context: context)
        guard let enabled = body?.enabled else {
            return jsonResponse(["error": "Missing body: {\"enabled\": true/false}"], status: .badRequest)
        }

        switch toggle.level {
        case .user:
            let result = userToggles.execute(toggleId: id, enabled: enabled)
            if result.success {
                return jsonResponse(["id": id, "enabled": String(enabled), "status": "ok"])
            } else {
                return jsonResponse(["error": result.error ?? "Unknown error"], status: .internalServerError)
            }

        case .privileged:
            return await executePrivilegedToggle(daemon: daemon, toggle: toggle, enabled: enabled)

        case .blocked:
            return await executeBlockToggle(daemon: daemon, toggle: toggle, block: !enabled)

        case .manual:
            return jsonResponse(["error": "Toggle \(id) requires System Settings"], status: .unprocessableContent)

        case .infoOnly:
            return jsonResponse(["error": "Toggle \(id) is informational only"], status: .unprocessableContent)
        }
    }

    router.post("/api/toggle/batch") { request, context -> Response in
        let body = try? await request.decode(as: BatchToggleRequest.self, context: context)
        guard let toggles = body?.toggles else {
            return jsonResponse(["error": "Missing body"], status: .badRequest)
        }

        var results: [String: String] = [:]
        for (id, enabled) in toggles {
            guard let toggle = togglesByID[id] else {
                results[id] = "unknown_toggle"
                continue
            }

            switch toggle.level {
            case .user:
                let r = userToggles.execute(toggleId: id, enabled: enabled)
                results[id] = r.success ? "ok" : (r.error ?? "failed")
            case .privileged:
                let resp = await executePrivilegedToggle(daemon: daemon, toggle: toggle, enabled: enabled)
                results[id] = resp.status == .ok ? "ok" : "failed"
            case .blocked:
                let resp = await executeBlockToggle(daemon: daemon, toggle: toggle, block: !enabled)
                results[id] = resp.status == .ok ? "ok" : "failed"
            default:
                results[id] = "not_toggleable"
            }
        }

        return jsonResponse(results)
    }

    // ═══════════════════════════════════════
    // Block endpoints (for noToggle items)
    // ═══════════════════════════════════════

    router.post("/api/block/:id") { _, context -> Response in
        let id = context.parameters.get("id") ?? ""
        guard let toggle = togglesByID[id] else {
            return jsonResponse(["error": "Unknown toggle"], status: .notFound)
        }
        return await executeBlockToggle(daemon: daemon, toggle: toggle, block: true)
    }

    router.delete("/api/block/:id") { _, context -> Response in
        let id = context.parameters.get("id") ?? ""
        guard let toggle = togglesByID[id] else {
            return jsonResponse(["error": "Unknown toggle"], status: .notFound)
        }
        return await executeBlockToggle(daemon: daemon, toggle: toggle, block: false)
    }

    // ═══════════════════════════════════════
    // PF status
    // ═══════════════════════════════════════

    router.get("/api/pf/status") { _, _ -> Response in
        do {
            let req = DaemonRequest(command: "pf-status")
            let resp = try await daemon.sendAsync(req)
            return jsonResponse(resp.data ?? [:])
        } catch {
            return jsonResponse(["error": "Daemon unavailable"], status: .serviceUnavailable)
        }
    }

    // ═══════════════════════════════════════
    // Health check
    // ═══════════════════════════════════════

    router.get("/api/health") { _, _ -> Response in
        var daemonOk = false
        do {
            let req = DaemonRequest(command: "state-read-all")
            let resp = try await daemon.sendAsync(req)
            daemonOk = resp.success
        } catch {}
        return jsonResponse([
            "server": "ok",
            "daemon": daemonOk ? "ok" : "unavailable"
        ])
    }

    return router
}

// ═══════════════════════════════════════
// Helpers (async — safe for NIO event loop)
// ═══════════════════════════════════════

private func executePrivilegedToggle(daemon: DaemonClient, toggle: ToggleDefinition, enabled: Bool) async -> Response {
    do {
        let req: DaemonRequest
        switch toggle.method {
        case .defaults:
            let value = enabled ? (toggle.onValue ?? "1") : (toggle.offValue ?? "0")
            req = DaemonRequest(command: "defaults-write", params: [
                "domain": toggle.defaultsDomain ?? "",
                "key": toggle.defaultsKey ?? "",
                "type": toggle.defaultsType ?? "int",
                "value": value
            ])
        case .hosts:
            req = DaemonRequest(
                command: enabled ? "hosts-unblock" : "hosts-block",
                params: ["domain": toggle.blockDomains?.first ?? ""]
            )
        case .spctl:
            req = DaemonRequest(command: enabled ? "spctl-enable" : "spctl-disable")
        case .launchctl:
            req = DaemonRequest(
                command: enabled ? "launchctl-load" : "launchctl-unload",
                params: ["label": toggle.launchLabel ?? "", "type": toggle.launchType ?? "system"]
            )
        case .systemsetup:
            req = DaemonRequest(command: "systemsetup-ssh", params: ["enabled": enabled ? "on" : "off"])
        default:
            return jsonResponse(["error": "Unsupported method"], status: .internalServerError)
        }

        let resp = try await daemon.sendAsync(req)
        if resp.success {
            return jsonResponse(["id": toggle.id, "enabled": String(enabled), "status": "ok"])
        } else {
            return jsonResponse(["error": resp.error ?? "Daemon error"], status: .internalServerError)
        }
    } catch {
        return jsonResponse(["error": "Daemon unavailable: \(error)"], status: .serviceUnavailable)
    }
}

private func executeBlockToggle(daemon: DaemonClient, toggle: ToggleDefinition, block: Bool) async -> Response {
    guard let domains = toggle.blockDomains, !domains.isEmpty else {
        return jsonResponse(["error": "No block domains for \(toggle.id)"], status: .unprocessableContent)
    }

    var results: [String: String] = [:]
    for domain in domains {
        do {
            let req = DaemonRequest(
                command: block ? "hosts-block" : "hosts-unblock",
                params: ["domain": domain]
            )
            let resp = try await daemon.sendAsync(req)
            results[domain] = resp.success ? "ok" : (resp.error ?? "failed")
        } catch {
            results[domain] = "daemon_unavailable"
        }
    }

    return jsonResponse(["id": toggle.id, "blocked": String(block), "domains": results.description])
}

private func jsonResponse(_ dict: [String: String], status: HTTPResponse.Status = .ok) -> Response {
    let data = (try? JSONEncoder().encode(dict)) ?? Data()
    return Response(
        status: status,
        headers: [
            .contentType: "application/json",
            .init("Access-Control-Allow-Origin")!: "*",
        ],
        body: .init(byteBuffer: .init(data: data))
    )
}
