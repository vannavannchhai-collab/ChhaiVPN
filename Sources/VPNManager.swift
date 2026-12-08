import Foundation
import NetworkExtension
import Network
import Libbox

class LocalPlatformInterface: NSObject, LibboxPlatformInterfaceProtocol {
    var logHandler: ((String) -> Void)?
    func openTun(_ options: LibboxTunOptionsProtocol?, ret0_: UnsafeMutablePointer<Int32>?) throws {}
    func usePlatformAutoDetectControl() -> Bool { return false }
    func autoDetectControl(_ fd: Int32) throws {}
    func findConnectionOwner(_ ipProtocol: Int32, sourceAddress: String?, sourcePort: Int32, destinationAddress: String?, destinationPort: Int32, ret0_: UnsafeMutablePointer<Int32>?) throws {}
    func packageName(byUid uid: Int32, error: NSErrorPointer) -> String { return "" }
    func uid(byPackageName packageName: String?, ret0_: UnsafeMutablePointer<Int32>?) throws {}
    func useProcFS() -> Bool { return false }
    func writeLog(_ message: String?) {
        if let msg = message { DispatchQueue.main.async { self.logHandler?(msg) } }
    }
    func usePlatformDefaultInterfaceMonitor() -> Bool { return false }
    func startDefaultInterfaceMonitor(_ listener: LibboxInterfaceUpdateListenerProtocol?) throws {}
    func closeDefaultInterfaceMonitor(_ listener: LibboxInterfaceUpdateListenerProtocol?) throws {}
    func useGetter() -> Bool { return false }
    func getInterfaces() throws -> LibboxNetworkInterfaceIteratorProtocol { throw NSError(domain: "Libbox", code: 0) }
    func underNetworkExtension() -> Bool { return false }
    func includeAllNetworks() -> Bool { return false }
    func clearDNSCache() {}
    func readWIFIState() -> LibboxWIFIState? { return nil }
    func send(_ notification: LibboxNotification?) throws {}
    func systemCertificates() -> LibboxStringIteratorProtocol? { return nil }
    func localDNSTransport() -> LibboxLocalDNSTransportProtocol? { return nil }
}

class VPNManager: ObservableObject {
    @Published var isConnected = false
    @Published var isConnecting = false
    @Published var statusText = "Tap to Connect"
    @Published var errorMessage: String?
    @Published var servers: [ServerConfig] = []
    @Published var selectedServerID: UUID?
    @Published var routingMode: String = "Global"
    @Published var engineMode: String = "SystemVPN" // SystemVPN or LocalProxy
    @Published var subscriptionURL: String = ""
    @Published var isUpdatingSub = false
    @Published var connectedSeconds: Int = 0
    @Published var uploadBytes: Int64 = 0
    @Published var downloadBytes: Int64 = 0
    @Published var logs: [String] = []
    @Published var isTestingPing = false

    private var tunnelManager: NETunnelProviderManager?
    private var localBoxService: LibboxBoxService?
    private let localPlatform = LocalPlatformInterface()
    private var statsTimer: Timer?
    private var baseRx: Int64 = 0
    private var baseTx: Int64 = 0

    private let groupID = "group.com.chhaivpn.app"
    private let storageKey = "chhaivpn_saved_servers_v3"
    private let selectedKey = "chhaivpn_selected_id_v3"
    private let subURLKey = "chhaivpn_sub_url_v3"

    var selectedServer: ServerConfig? {
        servers.first(where: { $0.id == selectedServerID }) ?? servers.first
    }

    private var tunnelBundleID: String {
        let mainID = Bundle.main.bundleIdentifier ?? "com.chhaivpn.app"
        return mainID + ".tunnel"
    }

    init() {
        let baseDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].path
        let workDir = baseDir + "/sing-box-local"
        try? FileManager.default.createDirectory(atPath: workDir, withIntermediateDirectories: true)
        LibboxSetup(baseDir, workDir, NSTemporaryDirectory(), false)

        localPlatform.logHandler = { [weak self] msg in
            self?.appendLocalLog(msg)
        }

        loadServers()
        setupVPNManager()

        NotificationCenter.default.addObserver(
            forName: .NEVPNStatusDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.syncVPNStatus()
        }
    }

    func appendLocalLog(_ line: String) {
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss"
        logs.append("[\(df.string(from: Date()))] \(line)")
        if logs.count > 120 { logs.removeFirst(logs.count - 120) }
    }

    func setupVPNManager() {
        NETunnelProviderManager.loadAllFromPreferences { [weak self] managers, error in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if let error = error {
                    self.appendLocalLog("NE Load Warning: \(error.localizedDescription)")
                    return
                }
                if let existing = managers?.first {
                    self.tunnelManager = existing
                    self.syncVPNStatus()
                } else {
                    let manager = NETunnelProviderManager()
                    let proto = NETunnelProviderProtocol()
                    proto.providerBundleIdentifier = self.tunnelBundleID
                    proto.serverAddress = "ChhaiVPN"
                    manager.protocolConfiguration = proto
                    manager.localizedDescription = "ChhaiVPN"
                    manager.isEnabled = true
                    manager.saveToPreferences { err in
                        DispatchQueue.main.async {
                            if let err = err {
                                self.appendLocalLog("NE Save Warning: \(err.localizedDescription)")
                            } else {
                                self.tunnelManager = manager
                            }
                        }
                    }
                }
            }
        }
    }

    func syncVPNStatus() {
        guard engineMode == "SystemVPN", let status = tunnelManager?.connection.status else { return }
        switch status {
        case .connected:
            isConnected = true
            isConnecting = false
            statusText = "Connected • VPN Active"
            errorMessage = nil
            let initial = readUtunBytes()
            baseRx = initial.rx
            baseTx = initial.tx
            startStatsTimer()
        case .connecting, .reasserting:
            isConnecting = true
            statusText = "Connecting System VPN..."
        case .disconnecting:
            statusText = "Disconnecting..."
        case .disconnected, .invalid:
            if isConnecting {
                errorMessage = "System VPN blocked by ESign Cert. Switch to 'Proxy' mode or use NetworkExtension Cert."
            }
            isConnected = false
            isConnecting = false
            statusText = "Tap to Connect"
            stopStatsTimer()
        @unknown default:
            break
        }
        refreshTunnelLogs()
    }

    func refreshTunnelLogs() {
        if let shared = UserDefaults(suiteName: groupID)?.stringArray(forKey: "tunnel_logs"), !shared.isEmpty {
            self.logs = shared
        }
    }

    func loadServers() {
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode([ServerConfig].self, from: data) {
            self.servers = decoded
        }
        if let savedIDStr = UserDefaults.standard.string(forKey: selectedKey),
           let uuid = UUID(uuidString: savedIDStr) {
            self.selectedServerID = uuid
        } else {
            self.selectedServerID = self.servers.first?.id
        }
        self.subscriptionURL = UserDefaults.standard.string(forKey: subURLKey) ?? ""
    }

    func saveServers() {
        if let encoded = try? JSONEncoder().encode(servers) {
            UserDefaults.standard.set(encoded, forKey: storageKey)
        }
        if let id = selectedServerID {
            UserDefaults.standard.set(id.uuidString, forKey: selectedKey)
        }
        UserDefaults.standard.set(subscriptionURL, forKey: subURLKey)
    }

    func addServers(from text: String, groupName: String = "Manual") -> Bool {
        let parsed = VLESSParser.parseMultiple(from: text, groupName: groupName)
        if !parsed.isEmpty {
            servers.append(contentsOf: parsed)
            if selectedServerID == nil { selectedServerID = parsed.first?.id }
            saveServers()
            errorMessage = nil
            return true
        } else {
            errorMessage = "No valid vless:// links found."
            return false
        }
    }

    func updateSubscription(urlString: String) {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed) else {
            errorMessage = "Invalid Subscription URL"
            return
        }
        subscriptionURL = trimmed
        saveServers()
        isUpdatingSub = true
        errorMessage = nil

        URLSession.shared.dataTask(with: url) { [weak self] data, _, err in
            DispatchQueue.main.async {
                self?.isUpdatingSub = false
                if let err = err {
                    self?.errorMessage = "Sub Error: \(err.localizedDescription)"
                    return
                }
                guard let data = data, let body = String(data: data, encoding: .utf8) else {
                    self?.errorMessage = "Empty subscription response"
                    return
                }
                let newNodes = VLESSParser.parseMultiple(from: body, groupName: "Subscription")
                if newNodes.isEmpty {
                    self?.errorMessage = "No VLESS nodes in subscription"
                } else {
                    self?.servers.removeAll(where: { $0.groupName == "Subscription" })
                    self?.servers.append(contentsOf: newNodes)
                    if self?.selectedServer == nil {
                        self?.selectedServerID = newNodes.first?.id
                    }
                    self?.saveServers()
                }
            }
        }.resume()
    }

    func deleteServer(at offsets: IndexSet) {
        servers.remove(atOffsets: offsets)
        if !servers.contains(where: { $0.id == selectedServerID }) {
            selectedServerID = servers.first?.id
        }
        saveServers()
    }

    func selectServer(_ server: ServerConfig) {
        selectedServerID = server.id
        saveServers()
        if isConnected {
            stop()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self.start()
            }
        }
    }

    func toggle() {
        if isConnected || isConnecting { stop() } else { start() }
    }

    func start() {
        guard let server = selectedServer else {
            errorMessage = "Please add a VLESS config first."
            return
        }
        errorMessage = nil

        if engineMode == "LocalProxy" {
            startLocalProxy(server: server)
        } else {
            startSystemVPN(server: server)
        }
    }

    private func startSystemVPN(server: ServerConfig) {
        guard let manager = tunnelManager else {
            setupVPNManager()
            errorMessage = "Allow VPN permission popup, then tap Connect again."
            return
        }

        isConnecting = true
        statusText = "Starting System VPN..."

        do {
            let configJSON = try VLESSParser.buildSingBoxConfig(from: server.rawURI, routingMode: routingMode, useTun: true)
            let sharedDefaults = UserDefaults(suiteName: groupID)
            sharedDefaults?.set(configJSON, forKey: "active_singbox_config")
            sharedDefaults?.synchronize()

            if let proto = manager.protocolConfiguration as? NETunnelProviderProtocol {
                proto.providerBundleIdentifier = tunnelBundleID
                manager.protocolConfiguration = proto
            }
            manager.isEnabled = true
            manager.saveToPreferences { [weak self] err in
                if let err = err {
                    DispatchQueue.main.async {
                        self?.isConnecting = false
                        self?.errorMessage = "VPN Permission Denied: \(err.localizedDescription)"
                    }
                    return
                }
                manager.loadFromPreferences { _ in
                    do {
                        try manager.connection.startVPNTunnel()
                    } catch {
                        DispatchQueue.main.async {
                            self?.isConnecting = false
                            self?.errorMessage = "Tunnel Error: \(error.localizedDescription)"
                        }
                    }
                }
            }
        } catch {
            isConnecting = false
            errorMessage = error.localizedDescription
        }
    }

    private func startLocalProxy(server: ServerConfig) {
        do {
            let configJSON = try VLESSParser.buildSingBoxConfig(from: server.rawURI, routingMode: routingMode, useTun: false)
            var err: NSError?
            guard let service = LibboxNewService(configJSON, localPlatform, &err) else {
                throw err ?? NSError(domain: "ChhaiVPN", code: 2, userInfo: [NSLocalizedDescriptionKey: "Libbox start failed"])
            }
            try service.start()
            self.localBoxService = service
            self.isConnected = true
            self.isConnecting = false
            self.statusText = "Connected • 127.0.0.1:10808"
            self.connectedSeconds = 0
            appendLocalLog("Local Proxy running on 127.0.0.1:10808")
            startStatsTimer()
        } catch {
            self.isConnected = false
            self.isConnecting = false
            self.errorMessage = error.localizedDescription
        }
    }

    func stop() {
        if engineMode == "LocalProxy" {
            stopStatsTimer()
            try? localBoxService?.close()
            localBoxService = nil
            isConnected = false
            isConnecting = false
            statusText = "Tap to Connect"
            appendLocalLog("Local Proxy stopped.")
        } else {
            tunnelManager?.connection.stopVPNTunnel()
        }
    }

    func testAllPings() {
        guard !servers.isEmpty else { return }
        isTestingPing = true
        for index in servers.indices {
            let host = servers[index].address
            let port = UInt16(servers[index].port)
            let serverID = servers[index].id
            measureTCPPing(host: host, port: port) { [weak self] ms in
                DispatchQueue.main.async {
                    if let idx = self?.servers.firstIndex(where: { $0.id == serverID }) {
                        self?.servers[idx].pingMs = ms
                    }
                    self?.isTestingPing = false
                }
            }
        }
    }

    private func measureTCPPing(host: String, port: UInt16, completion: @escaping (Int) -> Void) {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else { completion(-1); return }
        let start = Date()
        let connection = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: .tcp)
        var finished = false
        connection.stateUpdateHandler = { state in
            guard !finished else { return }
            switch state {
            case .ready:
                finished = true
                let elapsed = Int(Date().timeIntervalSince(start) * 1000)
                connection.cancel()
                completion(max(1, elapsed))
            case .failed(_):
                finished = true
                connection.cancel()
                completion(-1)
            default: break
            }
        }
        connection.start(queue: .global(qos: .userInitiated))
        DispatchQueue.global().asyncAfter(deadline: .now() + 4.0) {
            if !finished { finished = true; connection.cancel(); completion(-1) }
        }
    }

    private func startStatsTimer() {
        statsTimer?.invalidate()
        connectedSeconds = 0
        statsTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self, self.isConnected else { return }
            self.connectedSeconds += 1
            if self.engineMode == "SystemVPN" {
                self.refreshTunnelLogs()
                let traffic = self.readUtunBytes()
                self.uploadBytes = max(0, traffic.tx - self.baseTx)
                self.downloadBytes = max(0, traffic.rx - self.baseRx)
            }
        }
    }

    private func stopStatsTimer() {
        statsTimer?.invalidate()
        statsTimer = nil
    }

    private func readUtunBytes() -> (rx: Int64, tx: Int64) {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else { return (0, 0) }
        defer { freeifaddrs(ifaddr) }
        var rx: Int64 = 0
        var tx: Int64 = 0
        for ptr in sequence(first: firstAddr, next: { $0.pointee.ifa_next }) {
            let name = String(cString: ptr.pointee.ifa_name)
            if name.hasPrefix("utun"), ptr.pointee.ifa_addr.pointee.sa_family == UInt8(AF_LINK),
               let data = ptr.pointee.ifa_data {
                let netData = data.assumingMemoryBound(to: if_data.self).pointee
                rx += Int64(netData.ifi_ibytes)
                tx += Int64(netData.ifi_obytes)
            }
        }
        return (rx, tx)
    }
}
