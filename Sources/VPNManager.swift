import Foundation
import AVFoundation
import Network
import Libbox

class SimplePlatformInterface: NSObject, LibboxPlatformInterfaceProtocol {
    var logHandler: ((String) -> Void)?
    func openTun(_ options: LibboxTunOptionsProtocol?, ret0_: UnsafeMutablePointer<Int32>?) throws {}
    func usePlatformAutoDetectControl() -> Bool { return false }
    func autoDetectControl(_ fd: Int32) throws {}
    func findConnectionOwner(_ ipProtocol: Int32, sourceAddress: String?, sourcePort: Int32, destinationAddress: String?, destinationPort: Int32, ret0_: UnsafeMutablePointer<Int32>?) throws {}
    func packageName(byUid uid: Int32, error: NSErrorPointer) -> String { return "" }
    func uid(byPackageName packageName: String?, ret0_: UnsafeMutablePointer<Int32>?) throws {}
    func useProcFS() -> Bool { return false }
    func writeLog(_ message: String?) {
        if let msg = message {
            DispatchQueue.main.async { self.logHandler?(msg) }
        }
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
    @Published var subscriptionURL: String = ""
    @Published var isUpdatingSub = false
    @Published var connectedSeconds: Int = 0
    @Published var uploadBytes: Int64 = 0
    @Published var downloadBytes: Int64 = 0
    @Published var logs: [String] = []
    @Published var isTestingPing = false

    private var boxService: LibboxBoxService?
    private let platform = SimplePlatformInterface()
    private var audioPlayer: AVAudioPlayer?
    private var statsTimer: Timer?
    private let storageKey = "chhaivpn_saved_servers_v3"
    private let selectedKey = "chhaivpn_selected_id_v3"
    private let subURLKey = "chhaivpn_sub_url_v3"

    var selectedServer: ServerConfig? {
        servers.first(where: { $0.id == selectedServerID }) ?? servers.first
    }

    init() {
        let baseDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].path
        let workDir = baseDir + "/sing-box"
        let tempDir = NSTemporaryDirectory()
        try? FileManager.default.createDirectory(atPath: workDir, withIntermediateDirectories: true)
        LibboxSetup(baseDir, workDir, tempDir, false)

        platform.logHandler = { [weak self] msg in
            self?.appendLog(msg)
        }
        loadServers()
    }

    func appendLog(_ text: String) {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        logs.append("[\(formatter.string(from: Date()))] \(text)")
        if logs.count > 120 { logs.removeFirst(logs.count - 120) }
    }

    func refreshTunnelLogs() {
        appendLog("Status: \(statusText)")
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
            appendLog("Imported \(parsed.count) node(s)")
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
                    self?.appendLog("Subscription updated: \(newNodes.count) nodes")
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
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                self.start()
            }
        }
    }

    func toggle() {
        if isConnected { stop() } else { start() }
    }

    func start() {
        guard let server = selectedServer else {
            errorMessage = "Please add a VLESS config first."
            return
        }
        errorMessage = nil
        isConnecting = true
        do {
            let configJSON = try VLESSParser.buildLocalSingBoxConfig(from: server.rawURI, routingMode: routingMode, localPort: 10808)
            var err: NSError?
            guard let service = LibboxNewService(configJSON, platform, &err) else {
                throw err ?? NSError(domain: "ChhaiVPN", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to create Libbox Service"])
            }
            try service.start()
            self.boxService = service
            self.isConnecting = false
            self.isConnected = true
            self.statusText = "Connected • 127.0.0.1:10808"
            self.connectedSeconds = 0
            appendLog("Connected to \(server.name) on 127.0.0.1:10808")
            startSilentAudioKeepAlive()
            startStatsTimer()
        } catch {
            self.isConnecting = false
            self.isConnected = false
            self.errorMessage = error.localizedDescription
            self.statusText = "Connection Failed"
            appendLog("Error: \(error.localizedDescription)")
        }
    }

    func stop() {
        statsTimer?.invalidate()
        statsTimer = nil
        stopSilentAudioKeepAlive()
        try? boxService?.close()
        boxService = nil
        isConnected = false
        isConnecting = false
        statusText = "Disconnected"
        appendLog("Disconnected.")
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
        statsTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self, self.isConnected else { return }
            self.connectedSeconds += 1
        }
    }

    private func startSilentAudioKeepAlive() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            let wavData = createSilentWAVData(durationSeconds: 1.0, sampleRate: 8000)
            audioPlayer = try AVAudioPlayer(data: wavData)
            audioPlayer?.numberOfLoops = -1
            audioPlayer?.volume = 0.01
            audioPlayer?.prepareToPlay()
            audioPlayer?.play()
        } catch {
            appendLog("KeepAlive error: \(error.localizedDescription)")
        }
    }

    private func stopSilentAudioKeepAlive() {
        audioPlayer?.stop()
        audioPlayer = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func createSilentWAVData(durationSeconds: Double, sampleRate: Int) -> Data {
        let numSamples = Int(Double(sampleRate) * durationSeconds)
        let dataSize = numSamples * 2
        let fileSize = 36 + dataSize
        var data = Data()
        data.append("RIFF".data(using: .ascii)!)
        data.append(withUnsafeBytes(of: UInt32(fileSize).littleEndian) { Data($0) })
        data.append("WAVE".data(using: .ascii)!)
        data.append("fmt ".data(using: .ascii)!)
        data.append(withUnsafeBytes(of: UInt32(16).littleEndian) { Data($0) })
        data.append(withUnsafeBytes(of: UInt16(1).littleEndian) { Data($0) })
        data.append(withUnsafeBytes(of: UInt16(1).littleEndian) { Data($0) })
        data.append(withUnsafeBytes(of: UInt32(sampleRate).littleEndian) { Data($0) })
        data.append(withUnsafeBytes(of: UInt32(sampleRate * 2).littleEndian) { Data($0) })
        data.append(withUnsafeBytes(of: UInt16(2).littleEndian) { Data($0) })
        data.append(withUnsafeBytes(of: UInt16(16).littleEndian) { Data($0) })
        data.append("data".data(using: .ascii)!)
        data.append(withUnsafeBytes(of: UInt32(dataSize).littleEndian) { Data($0) })
        data.append(Data(count: dataSize))
        return data
    }
}
