import NetworkExtension
import Libbox

class TunnelPlatformInterface: NSObject, LibboxPlatformInterfaceProtocol {
    weak var provider: PacketTunnelProvider?
    var writeLogCallback: ((String) -> Void)?

    init(provider: PacketTunnelProvider) {
        self.provider = provider
    }

    func openTun(_ options: LibboxTunOptionsProtocol?, ret0_: UnsafeMutablePointer<Int32>?) throws {
        guard let provider = provider, let options = options else {
            throw NSError(domain: "ChhaiVPN", code: 10, userInfo: [NSLocalizedDescriptionKey: "Missing TUN options"])
        }

        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "127.0.0.1")
        settings.mtu = NSNumber(value: options.getMTU())

        let ipv4 = NEIPv4Settings(addresses: ["172.19.0.1"], subnetMasks: ["255.255.255.252"])
        ipv4.includedRoutes = [NEIPv4Route.default()]
        settings.ipv4Settings = ipv4

        let dns = NEDNSSettings(servers: ["1.1.1.1", "8.8.8.8"])
        dns.matchDomains = [""]
        settings.dnsSettings = dns

        let semaphore = DispatchSemaphore(value: 0)
        var setError: Error?
        provider.setTunnelNetworkSettings(settings) { err in
            setError = err
            semaphore.signal()
        }
        semaphore.wait()

        if let err = setError { throw err }

        if let fd = provider.packetFlow.value(forKeyPath: "socket.fileDescriptor") as? Int32 {
            ret0_?.pointee = fd
        } else {
            var buf = [CChar](repeating: 0, count: Int(IFNAMSIZ))
            for fd: Int32 in 0...1024 {
                var len = socklen_t(buf.count)
                if getsockopt(fd, 2 /* SYSPROTO_CONTROL */, 2 /* UTUN_OPT_IFNAME */, &buf, &len) == 0 {
                    ret0_?.pointee = fd
                    break
                }
            }
        }
    }

    func usePlatformAutoDetectControl() -> Bool { return false }
    func autoDetectControl(_ fd: Int32) throws {}
    func findConnectionOwner(_ ipProtocol: Int32, sourceAddress: String?, sourcePort: Int32, destinationAddress: String?, destinationPort: Int32, ret0_: UnsafeMutablePointer<Int32>?) throws {}
    func packageName(byUid uid: Int32, error: NSErrorPointer) -> String { return "" }
    func uid(byPackageName packageName: String?, ret0_: UnsafeMutablePointer<Int32>?) throws {}
    func useProcFS() -> Bool { return false }
    func writeLog(_ message: String?) {
        if let msg = message { writeLogCallback?(msg) }
    }
    func usePlatformDefaultInterfaceMonitor() -> Bool { return false }
    func startDefaultInterfaceMonitor(_ listener: LibboxInterfaceUpdateListenerProtocol?) throws {}
    func closeDefaultInterfaceMonitor(_ listener: LibboxInterfaceUpdateListenerProtocol?) throws {}
    func useGetter() -> Bool { return false }
    func getInterfaces() throws -> LibboxNetworkInterfaceIteratorProtocol { throw NSError(domain: "Libbox", code: 0) }
    func underNetworkExtension() -> Bool { return true }
    func includeAllNetworks() -> Bool { return false }
    func clearDNSCache() {}
    func readWIFIState() -> LibboxWIFIState? { return nil }
    func send(_ notification: LibboxNotification?) throws {}
    func systemCertificates() -> LibboxStringIteratorProtocol? { return nil }
    func localDNSTransport() -> LibboxLocalDNSTransportProtocol? { return nil }
}

class PacketTunnelProvider: NEPacketTunnelProvider {
    private var boxService: LibboxBoxService?
    private var platform: TunnelPlatformInterface?
    private let groupID = "group.com.chhaivpn.app"

    override func startTunnel(options: [String : NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        let sharedDefaults = UserDefaults(suiteName: groupID)
        let baseDir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)?.path ?? NSTemporaryDirectory()
        let workDir = baseDir + "/sing-box"
        try? FileManager.default.createDirectory(atPath: workDir, withIntermediateDirectories: true)
        LibboxSetup(baseDir, workDir, NSTemporaryDirectory(), false)

        guard let configJSON = sharedDefaults?.string(forKey: "active_singbox_config"), !configJSON.isEmpty else {
            completionHandler(NSError(domain: "ChhaiVPN", code: 1, userInfo: [NSLocalizedDescriptionKey: "No active VPN config found in App Group"]))
            return
        }

        let plat = TunnelPlatformInterface(provider: self)
        plat.writeLogCallback = { [weak self] msg in
            self?.appendSharedLog(msg)
        }
        self.platform = plat

        do {
            var err: NSError?
            guard let service = LibboxNewService(configJSON, plat, &err) else {
                throw err ?? NSError(domain: "ChhaiVPN", code: 2, userInfo: [NSLocalizedDescriptionKey: "LibboxNewService failed"])
            }
            try service.start()
            self.boxService = service
            appendSharedLog("Real VPN Tunnel started successfully.")
            completionHandler(nil)
        } catch {
            appendSharedLog("Tunnel error: \(error.localizedDescription)")
            completionHandler(error)
        }
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        try? boxService?.close()
        boxService = nil
        appendSharedLog("Real VPN Tunnel stopped.")
        completionHandler()
    }

    private func appendSharedLog(_ line: String) {
        let defaults = UserDefaults(suiteName: groupID)
        var logs = defaults?.stringArray(forKey: "tunnel_logs") ?? []
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss"
        logs.append("[\(df.string(from: Date()))] \(line)")
        if logs.count > 100 { logs.removeFirst(logs.count - 100) }
        defaults?.set(logs, forKey: "tunnel_logs")
    }
}
