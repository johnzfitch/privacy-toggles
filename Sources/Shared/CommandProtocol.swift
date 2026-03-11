import Foundation

// MARK: - Wire Protocol
// Length-prefixed JSON over Unix socket:
// [4 bytes big-endian UInt32 length][UTF-8 JSON payload]

public struct DaemonRequest: Codable, Sendable {
    public let id: String
    public let command: String
    public let params: [String: String]

    public init(id: String = UUID().uuidString, command: String, params: [String: String] = [:]) {
        self.id = id
        self.command = command
        self.params = params
    }
}

public struct DaemonResponse: Codable, Sendable {
    public let id: String
    public let success: Bool
    public let data: [String: String]?
    public let error: String?

    public init(id: String, success: Bool, data: [String: String]? = nil, error: String? = nil) {
        self.id = id
        self.success = success
        self.data = data
        self.error = error
    }

    public static func ok(_ id: String, data: [String: String]? = nil) -> DaemonResponse {
        DaemonResponse(id: id, success: true, data: data)
    }

    public static func fail(_ id: String, error: String) -> DaemonResponse {
        DaemonResponse(id: id, success: false, error: error)
    }
}

// MARK: - Frame encoding/decoding

public enum FrameCodec {
    public static func encode(_ data: Data) -> Data {
        var length = UInt32(data.count).bigEndian
        var frame = Data(bytes: &length, count: 4)
        frame.append(data)
        return frame
    }

    /// Attempt to decode a frame from a buffer. Returns (payload, bytesConsumed) or nil if incomplete.
    public static func decode(_ buffer: Data) -> (Data, Int)? {
        guard buffer.count >= 4 else { return nil }
        let length = buffer.withUnsafeBytes { $0.load(as: UInt32.self).bigEndian }
        let totalLength = 4 + Int(length)
        guard buffer.count >= totalLength else { return nil }
        let payload = buffer.subdata(in: 4..<totalLength)
        return (payload, totalLength)
    }
}
