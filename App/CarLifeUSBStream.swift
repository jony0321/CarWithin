import Foundation

#if os(iOS) && !targetEnvironment(macCatalyst)
import ExternalAccessory

/// EAN transport. Streams and accessory notifications are owned by the main run loop.
/// Bytes and write completions are delivered to CarLifeOutput's serial queue.
final class CarLifeUSBStream: NSObject, StreamDelegate {
    private let queue: DispatchQueue
    private var running = false
    private var session: EASession?
    private var accessoryID: UInt?
    private var inputOpened = false, outputOpened = false, ready = false
    private var observers: [NSObjectProtocol] = []
    private var openingTimeout: DispatchWorkItem?
    private struct Write {
        let data: Data
        var offset = 0
        let completion: (Bool) -> Void
    }
    private var writes: [Write] = []
    private var queuedBytes = 0
    var onReady: ((String) -> Void)?
    var onData: ((Data) -> Void)?
    var onClosed: ((String) -> Void)?
    var onLog: ((String) -> Void)?

    init(queue: DispatchQueue) { self.queue = queue; super.init() }

    func start() { DispatchQueue.main.async { self.startOnMain() } }
    // Keep the owner alive until scheduled streams and notifications have been removed.
    func stop() { DispatchQueue.main.async { self.stopOnMain() } }

    private func startOnMain() {
        stopOnMain()
        running = true
        let center = NotificationCenter.default
        for name in [Notification.Name.EAAccessoryDidConnect, .EAAccessoryDidDisconnect] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.scan()
            })
        }
        EAAccessoryManager.shared().registerForLocalNotifications()
        scan()
    }

    private func scan() {
        guard running else { return }
        let accessories = EAAccessoryManager.shared().connectedAccessories.filter(\.isConnected)
        if let id = accessoryID {
            if accessories.contains(where: { $0.connectionID == id }) { return }
            close(reason: CWL("USB 配件已断开"))
        }
        let declared = Set(Bundle.main.object(forInfoDictionaryKey: "UISupportedExternalAccessoryProtocols") as? [String] ?? [])
        for accessory in accessories {
            report("USB accessory: \(accessory.name); protocols=\(accessory.protocolStrings.joined(separator: ","))")
            let protocols = accessory.protocolStrings.filter { declared.contains($0) || $0.lowercased().contains("carlife") }
            guard !protocols.isEmpty else { continue }
            report("CarLife USB: \(accessory.name); protocols=\(protocols.joined(separator: ","))")
            guard let name = protocols.first(where: { declared.contains($0) }) else {
                report(CWL("车机提供的 CarLife 配件协议未在此构建中声明，需要按日志中的协议名重新配置。"))
                continue
            }
            guard let session = EASession(accessory: accessory, forProtocol: name),
                  let input = session.inputStream, let output = session.outputStream else {
                report(CWL("车机未允许此 App 打开 CarLife 配件会话；请退出官方 CarLife 后重试。"))
                continue
            }
            self.session = session
            accessoryID = accessory.connectionID
            for stream in [input as Stream, output as Stream] {
                stream.delegate = self
                stream.schedule(in: .main, forMode: .common)
                stream.open()
            }
            let timeout = DispatchWorkItem { [weak self, weak session] in
                guard let self, let session, self.session === session, !self.ready else { return }
                self.close(reason: CWL("USB 配件通道打开超时"))
            }
            openingTimeout = timeout
            DispatchQueue.main.asyncAfter(deadline: .now() + 10, execute: timeout)
            return
        }
        report(CWL("USB：等待车机开放 CarLife 配件或 USB 网络通道。请解锁 iPhone，插入数据线并打开车机 CarLife。"))
    }

    func stream(_ stream: Stream, handle eventCode: Stream.Event) {
        guard let session, stream === session.inputStream || stream === session.outputStream else { return }
        switch eventCode {
        case .openCompleted:
            if stream === session.inputStream { inputOpened = true }
            if stream === session.outputStream { outputOpened = true }
            if inputOpened && outputOpened && !ready {
                ready = true
                openingTimeout?.cancel(); openingTimeout = nil
                let name = session.accessory?.name ?? "USB"
                queue.async { [weak self] in self?.onReady?(name) }
                read()
                drain()
            }
        case .hasBytesAvailable: read()
        case .hasSpaceAvailable: drain()
        case .errorOccurred: close(reason: stream.streamError?.localizedDescription ?? CWL("USB 配件读写失败"))
        case .endEncountered: close(reason: CWL("车机关闭了 USB 配件通道"))
        default: break
        }
    }

    private func read() {
        // A head unit may send its hello as soon as the input stream opens.
        // Keep it buffered until onReady has been queued and the session exists.
        guard ready, let input = session?.inputStream else { return }
        var bytes = [UInt8](repeating: 0, count: 32 * 1024)
        var total = 0
        while input.hasBytesAvailable, total < 256 * 1024 {
            let count = input.read(&bytes, maxLength: bytes.count)
            guard count > 0 else {
                if count < 0 { close(reason: input.streamError?.localizedDescription ?? CWL("USB 读取失败")) }
                return
            }
            total += count
            let data = Data(bytes.prefix(count))
            queue.async { [weak self] in self?.onData?(data) }
        }
        if input.hasBytesAvailable {
            DispatchQueue.main.async { [weak self, weak input] in
                guard let self, self.session?.inputStream === input else { return }
                self.read()
            }
        }
    }

    func write(_ data: Data, completion: @escaping (Bool) -> Void) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.running, self.ready, self.session != nil else {
                self?.queue.async { completion(false) }
                return
            }
            guard self.queuedBytes + data.count <= 8 * 1024 * 1024 else {
                self.queue.async { completion(false) }
                self.close(reason: CWL("USB 发送积压，已断开以恢复视频"))
                return
            }
            self.queuedBytes += data.count
            self.writes.append(Write(data: data, completion: completion))
            self.drain()
        }
    }

    private func drain() {
        guard ready, let output = session?.outputStream else { return }
        var total = 0
        while output.hasSpaceAvailable, !writes.isEmpty, total < 256 * 1024 {
            let first = writes[0]
            let count = first.data.withUnsafeBytes { bytes -> Int in
                guard let start = bytes.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return 0 }
                return output.write(start + first.offset, maxLength: min(first.data.count - first.offset, 32 * 1024))
            }
            if count < 0 { close(reason: output.streamError?.localizedDescription ?? CWL("USB 写入失败")); return }
            if count == 0 { return }
            writes[0].offset += count
            queuedBytes -= count
            total += count
            if writes[0].offset == writes[0].data.count {
                let completion = writes.removeFirst().completion
                queue.async { completion(true) }
            }
        }
        if !writes.isEmpty, output.hasSpaceAvailable {
            DispatchQueue.main.async { [weak self, weak output] in
                guard let self, self.session?.outputStream === output else { return }
                self.drain()
            }
        }
    }

    private func close(reason: String?) {
        let wasOpen = session != nil
        openingTimeout?.cancel(); openingTimeout = nil
        if let session {
            for stream in [session.inputStream as Stream?, session.outputStream as Stream?].compactMap({ $0 }) {
                stream.delegate = nil
                stream.close()
                stream.remove(from: .main, forMode: .common)
            }
        }
        session = nil; accessoryID = nil
        inputOpened = false; outputOpened = false; ready = false
        let pending = writes; writes.removeAll(); queuedBytes = 0
        for write in pending { queue.async { write.completion(false) } }
        if wasOpen, let reason { queue.async { [weak self] in self?.onClosed?(reason) } }
    }

    private func stopOnMain() {
        running = false
        observers.forEach { NotificationCenter.default.removeObserver($0) }; observers.removeAll()
        EAAccessoryManager.shared().unregisterForLocalNotifications()
        close(reason: nil)
    }

    private func report(_ message: String) { queue.async { [weak self] in self?.onLog?(message) } }
}
#endif
