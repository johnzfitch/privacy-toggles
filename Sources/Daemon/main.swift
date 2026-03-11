import Darwin
import Foundation
import Shared

let socketPath = "/var/run/privacy-toggles.sock"

log("privacy-togglesd starting (pid \(getpid()), uid \(getuid()))")

// Require root
guard getuid() == 0 else {
    log("ERROR: must run as root (current uid=\(getuid()))")
    exit(1)
}

do {
    let server = try SocketServer(path: socketPath)
    let router = CommandRouter()

    // Socket permissions: root:staff 0660
    // This allows the user-level server (staff group member) to connect
    chmod(socketPath, 0o660)
    chown(socketPath, 0, 20)  // gid 20 = staff on macOS

    log("listening on \(socketPath)")

    server.onConnection = { conn in
        // Authenticate via getpeereid
        var uid: uid_t = 0
        var gid: gid_t = 0
        guard getpeereid(conn.fd, &uid, &gid) == 0 else {
            log("getpeereid failed: \(String(cString: strerror(errno)))")
            conn.close()
            return
        }

        log("connection from uid=\(uid) gid=\(gid)")

        // Only allow root (0) or staff group members
        guard uid == 0 || gid == 20 else {
            log("REJECTED connection from uid=\(uid)")
            conn.close()
            return
        }

        conn.onMessage = { data in
            router.handle(data, fromUID: uid)
        }
    }

    server.start()
    log("ready")

    // Run forever — launchd manages the process lifecycle
    dispatchMain()
} catch {
    log("FATAL: \(error)")
    exit(1)
}
