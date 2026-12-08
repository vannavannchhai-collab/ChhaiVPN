import Foundation
import NetworkExtension
import Darwin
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
        let mtuVal = options.getMTU() > 0 ? options.getMTU() : 4096
        settings.mtu = NSNumber(value: mtuVal)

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

        // Find active utun kernel control socket descriptor reliably on iOS 16-18+
        var foundFD: Int32 = -1
        var ctlInfo = ctl_info()
        withUnsafeMutablePointer(to: &ctlInfo.ctl_name) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: MemoryLayout.size(ofValue: ctlInfo.ctl_name)) { cstr in
                strcpy(cstr, "com.apple.net.utun_control")
            }
        }

        for fd: Int32 in 3...4096 {
            var addr = sockaddr_ctl()
            var len = socklen_t(MemoryLayout<sockaddr_ctl>.size)
            let res = withUnsafeMutablePointer(to: &addr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                    getpeername(fd, sa, &len)
                }
            }
            if res == 0 && addr.sc_family == AF_SYSTEM {
                foundFD = fd
                break
            }
        }

        if foundFD < 0 {
            throw NSError(domain: "ChhaiVPN", code: 11, userInfo: [NSLocalizedDescriptionKey: "Failed to locate utun file descriptor"])
        }

        writeLogCallback?("Opened utun interface fd=\(foundFD)")
        ret0_?.pointee = dup(foundFD)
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
            let err = NSError(domain: "ChhaiVPN", code: 1, userInfo: [NSLocalizedDescriptionKey: "Missing active_singbox_config in App Group"])
            appendSharedLog("Error: \(err.localizedDescription)")
            completionHandler(err)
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
            appendSharedLog("System VPN Connected (4G/Wi-Fi Active)")
            completionHandler(nil)
        } catch {
            appendSharedLog("Start Tunnel Failed: \(error.localizedDescription)")
            completionHandler(error)
        }
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        try? boxService?.close()
        boxService = nil
        appendSharedLog("System VPN Disconnected.")
        completionHandler()
    }

    private func appendSharedLog(_ line: String) {
        let defaults = UserDefaults(suiteName: groupID)
        var logs = defaults?.stringArray(forKey: "tunnel_logs") ?? []
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss"
        logs.append("[\(df.string(from: Date()))] \(line)")
        if logs.count > 120 { logs.removeFirst(logs.count - 120) }
        defaults?.set(logs, forKey: "tunnel_logs")
        defaults?.synchronize()
    }
}
