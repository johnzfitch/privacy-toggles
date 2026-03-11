import Darwin
import Foundation
import Shared

/// Unix socket client that talks to the privileged daemon.
/// Thread-safe via a serial queue.
public final class DaemonClient: Sendable {
    public let socketPath: String
    private let queue = DispatchQueue(label: "com.privacy.server.daemon-client")

    public init(socketPath: String = "/var/run/privacy-toggles.sock") {
        self.socketPath = socketPath
    }

    /// Async wrapper — moves blocking socket I/O off the NIO event loop.
    public func sendAsync(_ request: DaemonRequest) async throws -> DaemonResponse {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    let response = try self.performSend(request)
                    continuation.resume(returning: response)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    public func sendSync(_ request: DaemonRequest) throws -> DaemonResponse {
        try queue.sync {
            try performSend(request)
        }
    }

    /// Raw socket I/O — must NOT be called on the NIO event loop.
    private func performSend(_ request: DaemonRequest) throws -> DaemonResponse {
        let fd = try connect()
        defer { Darwin.close(fd) }

        // Encode and send
        let requestData = try JSONEncoder().encode(request)
        let frame = FrameCodec.encode(requestData)
        let written = frame.withUnsafeBytes { ptr -> Int in
            Darwin.write(fd, ptr.baseAddress!, ptr.count)
        }
        guard written == frame.count else {
            throw ClientError.writeFailed
        }

        // Read response
        var buffer = Data()
        var readBuf = [UInt8](repeating: 0, count: 4096)
        while true {
            let n = Darwin.read(fd, &readBuf, readBuf.count)
            if n <= 0 { break }
            buffer.append(contentsOf: readBuf[0..<n])

            if let (payload, _) = FrameCodec.decode(buffer) {
                return try JSONDecoder().decode(DaemonResponse.self, from: payload)
            }
        }

        throw ClientError.incompleteResponse
    }

    private func connect() throws -> Int32 {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw ClientError.socketCreationFailed }

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        addr.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)

        let pathBytes = socketPath.utf8CString
        withUnsafeMutablePointer(to: &addr.sun_path) { ptr in
            let raw = UnsafeMutableRawPointer(ptr)
            raw.copyMemory(from: Array(pathBytes), byteCount: min(pathBytes.count, 104))
        }

        let result = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                Darwin.connect(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }

        guard result == 0 else {
            Darwin.close(fd)
            throw ClientError.connectionFailed(errno)
        }

        return fd
    }

    public enum ClientError: Error, CustomStringConvertible {
        case socketCreationFailed
        case connectionFailed(Int32)
        case writeFailed
        case incompleteResponse

        public var description: String {
            switch self {
            case .socketCreationFailed: return "Failed to create Unix socket"
            case .connectionFailed(let e): return "Connection failed: \(String(cString: strerror(e)))"
            case .writeFailed: return "Write to daemon socket failed"
            case .incompleteResponse: return "Incomplete response from daemon"
            }
        }
    }
}
