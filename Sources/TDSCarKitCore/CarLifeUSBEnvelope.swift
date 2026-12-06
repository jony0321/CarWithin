import Foundation

/// CarLife EAN/AOA transport header: channel and inner-frame length, both UInt32 BE.
/// The inner frame retains the normal 8/12-byte CarLife channel header.
public struct CarLifeUSBEnvelope: Equatable {
    public enum Failure: Error { case invalidChannel, invalidLength }
    public static let maximumPayloadBytes = 4 * 1024 * 1024
    public let channel: Int
    public let payload: Data

    public init(channel: Int, payload: Data) throws {
        guard (1...7).contains(channel) else { throw Failure.invalidChannel }
        guard (8...Self.maximumPayloadBytes).contains(payload.count) else { throw Failure.invalidLength }
        self.channel = channel
        self.payload = payload
    }

    public func encoded() -> Data {
        var result = Data()
        for value in [UInt32(channel), UInt32(payload.count)] {
            result.append(contentsOf: [UInt8(truncatingIfNeeded: value >> 24), UInt8(truncatingIfNeeded: value >> 16),
                                      UInt8(truncatingIfNeeded: value >> 8), UInt8(truncatingIfNeeded: value)])
        }
        result.append(payload)
        return result
    }

    /// An incomplete frame remains in the buffer. Malformed lengths fail before allocation.
    public static func take(from buffer: inout Data) throws -> Self? {
        guard buffer.count >= 8 else { return nil }
        let header = [UInt8](buffer.prefix(8))
        func number(_ offset: Int) -> Int {
            (0..<4).reduce(0) { ($0 << 8) | Int(header[offset + $1]) }
        }
        let channel = number(0), length = number(4)
        guard (1...7).contains(channel) else { throw Failure.invalidChannel }
        guard (8...maximumPayloadBytes).contains(length) else { throw Failure.invalidLength }
        guard buffer.count >= 8 + length else { return nil }
        let start = buffer.startIndex + 8
        let result = try Self(channel: channel, payload: Data(buffer[start..<(start + length)]))
        buffer.removeFirst(8 + length)
        return result
    }
}
