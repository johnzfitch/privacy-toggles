import Foundation
import Hummingbird
import Shared

let port = 9470
let host = "127.0.0.1"

// Resolve the HTML frontend path
let htmlPath: String = {
    // Check relative to working directory first
    let candidates = [
        NSHomeDirectory() + "/privacy/privacy-toggles.html",
        NSHomeDirectory() + "/privacy/privacy-toggles/Resources/privacy-toggles.html",
        "./Resources/privacy-toggles.html",
    ]
    for path in candidates {
        if FileManager.default.fileExists(atPath: path) {
            return path
        }
    }
    // Fallback
    return candidates[0]
}()

print("privacy-server starting on http://\(host):\(port)")
print("  frontend: \(htmlPath)")
print("  daemon socket: /var/run/privacy-toggles.sock")

let daemon = DaemonClient()
let userToggles = UserToggles()

let router = buildRouter(
    daemon: daemon,
    userToggles: userToggles,
    htmlPath: htmlPath
)

let app = Application(
    router: router,
    configuration: .init(
        address: .hostname(host, port: port)
    )
)

try await app.runService()
