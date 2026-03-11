import Darwin
import Foundation
import Shared

final class Connection {
    let fd: Int32
    private var buffer = Data()
    private var readSource: DispatchSourceRead?
    var onMessage: ((Data) -> Data)?
    var onClose: (() -> Void)?

    init(fd: Int32) {
        self.fd = fd
    }

    func startReading(on queue: DispatchQueue) {
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setEventHandler { [weak self] in
            self?.handleRead()
        }
        source.setCancelHandler { [weak self] in
            if let fd = self?.fd { Darwin.close(fd) }
        }
        source.resume()
        self.readSource = source
    }

    private func handleRead() {
        var buf = [UInt8](repeating: 0, count: 4096)
        let n = read(fd, &buf, buf.count)
        if n <= 0 {
            readSource?.cancel()
            onClose?()
            return
        }
        buffer.append(contentsOf: buf[0..<n])

        // Process all complete frames in buffer
        while let (payload, consumed) = FrameCodec.decode(buffer) {
            buffer = buffer.dropFirst(consumed) as Data
            if let handler = onMessage {
                let response = handler(payload)
                let frame = FrameCodec.encode(response)
                frame.withUnsafeBytes { ptr in
                    _ = Darwin.write(fd, ptr.baseAddress!, ptr.count)
                }
            }
        }
    }

    func close() {
        readSource?.cancel()
        onClose?()
    }
}

final class SocketServer {
    private let path: String
    private let serverFD: Int32
    private let queue = DispatchQueue(label: "com.privacy.togglesd.socket", qos: .userInitiated)
    private var acceptSource: DispatchSourceRead?
    private var connections: [ObjectIdentifier: Connection] = [:]
    var onConnection: ((Connection) -> Void)?

    init(path: String) throws {
        self.path = path

        // Remove stale socket
        unlink(path)

        // Create socket
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else {
            throw NSError(domain: POSIXError.errorDomain, code: Int(errno))
        }
        self.serverFD = fd

        // Bind
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        addr.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)

        let pathBytes = path.utf8CString
        withUnsafeMutablePointer(to: &addr.sun_path) { ptr in
            let raw = UnsafeMutableRawPointer(ptr)
            raw.copyMemory(from: Array(pathBytes), byteCount: min(pathBytes.count, 104))
        }

        let bindResult = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                bind(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard bindResult == 0 else {
            Darwin.close(fd)
            throw NSError(domain: POSIXError.errorDomain, code: Int(errno))
        }

        // Listen
        guard listen(fd, 5) == 0 else {
            Darwin.close(fd)
            throw NSError(domain: POSIXError.errorDomain, code: Int(errno))
        }
    }

    func start() {
        let source = DispatchSource.makeReadSource(fileDescriptor: serverFD, queue: queue)
        source.setEventHandler { [weak self] in
            self?.acceptConnection()
        }
        source.setCancelHandler { [weak self] in
            if let fd = self?.serverFD { Darwin.close(fd) }
            unlink(self?.path ?? "")
        }
        source.resume()
        self.acceptSource = source

        // Clean up socket on termination
        signal(SIGTERM) { _ in
            unlink("/var/run/privacy-toggles.sock")
            exit(0)
        }
        signal(SIGINT) { _ in
            unlink("/var/run/privacy-toggles.sock")
            exit(0)
        }
    }

    private func acceptConnection() {
        var clientAddr = sockaddr_un()
        var clientAddrLen = socklen_t(MemoryLayout<sockaddr_un>.size)

        let clientFD = withUnsafeMutablePointer(to: &clientAddr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                accept(serverFD, sockPtr, &clientAddrLen)
            }
        }
        guard clientFD >= 0 else { return }

        let conn = Connection(fd: clientFD)
        let connID = ObjectIdentifier(conn)
        connections[connID] = conn

        conn.onClose = { [weak self] in
            self?.connections.removeValue(forKey: connID)
        }

        conn.startReading(on: queue)
        onConnection?(conn)
    }
}
