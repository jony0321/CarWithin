import Foundation
import XCTest
@testable import TDSCarKitCore

final class CarLifeUSBEnvelopeTests: XCTestCase {
    /// Vector follows Baidu's EanConnectManager: BE channel, BE size, then the original frame.
    func testControlVectorAndEveryFragmentBoundary() throws {
        let vector = Data([0, 0, 0, 1, 0, 0, 0, 8, 0, 0, 0, 0, 0, 1, 0, 2])
        for boundary in 0..<vector.count {
            var buffer = Data(vector.prefix(boundary))
            XCTAssertNil(try CarLifeUSBEnvelope.take(from: &buffer))
            XCTAssertEqual(buffer, vector.prefix(boundary))
            buffer.append(vector.dropFirst(boundary))
            let envelope = try XCTUnwrap(CarLifeUSBEnvelope.take(from: &buffer))
            XCTAssertEqual(envelope.channel, 1)
            XCTAssertEqual(envelope.payload, Data([0, 0, 0, 0, 0, 1, 0, 2]))
            XCTAssertEqual(envelope.encoded(), vector)
            XCTAssertTrue(buffer.isEmpty)
        }
    }

    func testTouchAndVideoStayOnTheirOwnChannelsWithCoalescedInput() throws {
        let touch = try CarLifeUSBEnvelope(channel: 6, payload: Data([0, 0, 0, 0, 0, 6, 0, 1]))
        let video = try CarLifeUSBEnvelope(channel: 2, payload: Data(repeating: 0x55, count: 40))
        var buffer = touch.encoded() + video.encoded() + Data([0, 0, 0])
        XCTAssertEqual(try CarLifeUSBEnvelope.take(from: &buffer), touch)
        XCTAssertEqual(try CarLifeUSBEnvelope.take(from: &buffer), video)
        XCTAssertNil(try CarLifeUSBEnvelope.take(from: &buffer))
        XCTAssertEqual(buffer, Data([0, 0, 0]))
    }

    func testRejectsUntrustedHeaderBeforeWaitingForPayload() throws {
        for header: [UInt8] in [
            [0, 0, 0, 0, 0, 0, 0, 8], // Invalid channel.
            [0, 0, 0, 8, 0, 0, 0, 8],
            [0, 0, 0, 1, 0, 0, 0, 0], // Missing inner CarLife header.
            [0, 0, 0, 1, 0, 0, 0, 7],
            [0, 0, 0, 1, 0xff, 0xff, 0xff, 0xff], // Huge allocation claim.
            [0, 0, 0, 1, 0, 0x40, 0, 1]
        ] {
            var buffer = Data(header)
            XCTAssertThrowsError(try CarLifeUSBEnvelope.take(from: &buffer))
        }
        XCTAssertThrowsError(try CarLifeUSBEnvelope(channel: 0, payload: Data(repeating: 0, count: 8)))
        XCTAssertThrowsError(try CarLifeUSBEnvelope(channel: 1, payload: Data()))
    }
}
