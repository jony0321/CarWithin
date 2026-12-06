import Foundation
import Darwin

@main
struct CarLifeDiscoverySmoke {
    static func main() throws {
        let output = CarLifeOutput()
        output.onLog = { print($0); fflush(stdout) }
        if CommandLine.arguments.count > 1 {
            output.start(targetAddress: CommandLine.arguments[1], width: 1280, height: 720, fps: 30)
            Thread.sleep(forTimeInterval: 40)
            output.stop()
            Thread.sleep(forTimeInterval: 0.3)
            return
        }
        let fd = socket(AF_INET, SOCK_DGRAM, 0)
        precondition(fd >= 0)
        defer { close(fd) }
        var timeout = timeval(tv_sec: 2, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = UInt16(8999).bigEndian
        inet_pton(AF_INET, "127.0.0.1", &address.sin_addr)
        func query(_ text: String) -> String? {
            let data = Data(text.utf8)
            let sent = data.withUnsafeBytes { bytes in
                withUnsafePointer(to: &address) { pointer in
                    pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        sendto(fd, bytes.baseAddress, bytes.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                    }
                }
            }
            precondition(sent == data.count)
            var bytes = [UInt8](repeating: 0, count: 2048)
            let count = recv(fd, &bytes, bytes.count, 0)
            return count >= 0 ? String(decoding: bytes.prefix(count), as: UTF8.self) : nil
        }
        output.start(targetAddress: "127.0.0.1", width: 1280, height: 720, fps: 30)
        Thread.sleep(forTimeInterval: 0.4)
        precondition(query("not a discovery") == nil)
        precondition(query("{\"carlifehost\":\"carlife\",\"status\":\"ready\"}") == nil)
        let reply = try JSONSerialization.jsonObject(with: Data(query("{\"carlifehost\":\"query\"}")!.utf8)) as! [String: String]
        precondition(reply["status"] == "ready" && reply["carlifehost"] == "carlife")
        output.stop()
        Thread.sleep(forTimeInterval: 0.3)
        output.start(targetAddress: "127.0.0.2", width: 1280, height: 720, fps: 30)
        Thread.sleep(forTimeInterval: 0.3)
        precondition(query("carlifehost") == nil, "Must reject a different explicitly selected peer")
        output.stop()
        Thread.sleep(forTimeInterval: 0.3)
        output.start(targetAddress: "127.0.0.1", width: 1280, height: 720, fps: 30)
        Thread.sleep(forTimeInterval: 0.3)
        precondition(query("carlifehost") != nil, "Restart must rebind the discovery port")
        output.stop()
        Thread.sleep(forTimeInterval: 0.3)
        print("PASS: discovery response, source filtering, unrelated packets, echo prevention and restart")
        output.start(targetAddress: nil, width: 1280, height: 720, fps: 30, connectionMode: .wired)
        Thread.sleep(forTimeInterval: 0.5)
        let control = socket(AF_INET, SOCK_STREAM, 0)
        precondition(control >= 0)
        defer { close(control) }
        setsockopt(control, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        var endpoint = address
        endpoint.sin_port = UInt16(7200).bigEndian
        let connected = withUnsafePointer(to: &endpoint) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(control, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        precondition(connected == 0, "Wired mode must expose the loopback command port")
        // A legacy head unit announces version 1.0; the phone replies with protocol match status.
        let hello = try CarLifeFraming.encode(CarLifeMessage(channel: 1, id: 98305,
            payload: CarLifeProtoWriter().number(1, 1).number(2, 0).data))
        let sent = hello.withUnsafeBytes { send(control, $0.baseAddress, $0.count, 0) }
        precondition(sent == hello.count)
        var replyBytes = [UInt8](repeating: 0, count: 2048)
        var replyBuffer = Data()
        while replyBuffer.count < 8 {
            let count = recv(control, &replyBytes, replyBytes.count, 0)
            precondition(count > 0, "Wired handshake reply")
            replyBuffer.append(contentsOf: replyBytes.prefix(count))
        }
        var message = try CarLifeFraming.take(from: &replyBuffer, channel: 1)
        while message == nil {
            let count = recv(control, &replyBytes, replyBytes.count, 0)
            precondition(count > 0)
            replyBuffer.append(contentsOf: replyBytes.prefix(count))
            message = try CarLifeFraming.take(from: &replyBuffer, channel: 1)
        }
        precondition(message?.id == 65538, "Wired CarLife protocol negotiation")
        output.stop()
        Thread.sleep(forTimeInterval: 0.3)
        print("PASS: wired USBMux loopback command channel and protocol negotiation")
    }
}
