import Darwin
import Foundation
import Network
import NetworkExtension
import SwiftUI

enum VpnConnectionStatus {
    case disconnected
    case connecting
    case connected
    case disconnecting

    var khmerLabel: String {
        switch self {
        case .disconnected: return "មិនទាន់ភ្ជាប់"
        case .connecting: return "កំពុងភ្ជាប់..."
        case .connected: return "បានការពារ"
        case .disconnecting: return "កំពុងផ្តាច់..."
        }
    }
}

struct PublicIPInfo: Decodable {
    let ip: String
    let city: String?
    let region: String?
    let country: String?
    let org: String?
}

@MainActor
final class VpnManager: ObservableObject {
    @Published var servers: [ServerProfile] = []
    @Published var subscriptions: [SubscriptionItem] = []
    @Published var selectedServerId: String?
    @Published var settings: AppSettings = SharedStore.loadSettings()
    @Published var status: VpnConnectionStatus = .disconnected
    @Published var connectedSeconds: Int = 0
    @Published var downloadHistory: [Double] = Array(repeating: 0, count: 14)
    @Published var uploadHistory: [Double] = Array(repeating: 0, count: 14)
    @Published var downloadSpeedText: String = "0 KB/s"
    @Published var uploadSpeedText: String = "0 KB/s"
    @Published var totalDownloadText: String = "0 KB"
    @Published var totalUploadText: String = "0 KB"
    @Published var errorMessage: String?
    @Published var toastMessage: String?
    @Published var isSyncing: Bool = false
    @Published var isPinging: Bool = false

    private var manager: NETunnelProviderManager?
    private var timer: Timer?
    private var statusObserver: NSObjectProtocol?
    private var lastRxBytes: UInt64?
    private var lastTxBytes: UInt64?
    private var sessionStartRx: UInt64?
    private var sessionStartTx: UInt64?
    private var lastSampleTime: CFAbsoluteTime?

    var selectedServer: ServerProfile? {
        servers.first(where: { $0.id == selectedServerId }) ?? servers.first
    }

    init() {
        loadInitialData()
        loadTunnelManager()
        if settings.autoSyncRemote {
            Task { await updateAllSubscriptions(silent: true) }
        }
    }

    deinit {
        if let obs = statusObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    private func loadInitialData() {
        var subs = SharedStore.loadSubscriptions()
        if subs.isEmpty && !BuiltInServers.remoteConfigURL.isEmpty {
            subs = [
                SubscriptionItem(
                    id: "official_default",
                    name: "ChhaiVPN Official",
                    url: BuiltInServers.remoteConfigURL,
                    lastUpdated: nil,
                    serverCount: 0,
                    autoUpdate: true
                )
            ]
            SharedStore.saveSubscriptions(subs)
        }
        subscriptions = subs

        var saved = SharedStore.loadServers()
        if saved.isEmpty {
            saved = BuiltInServers.getDefaultServers()
            SharedStore.saveServers(saved)
        }
        servers = saved
        selectedServerId = SharedStore.loadSelectedServerId() ?? saved.first?.id
    }

    func selectServer(_ server: ServerProfile) {
        selectedServerId = server.id
        SharedStore.saveSelectedServerId(server.id)
    }

    func showToast(_ message: String) {
        toastMessage = message
        Task {
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            if self.toastMessage == message {
                self.toastMessage = nil
            }
        }
    }

    @discardableResult
    func importLinks(_ rawText: String) -> Int {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://"),
           !trimmed.contains("\n") {
            Task {
                let count = await addSubscription(name: "Subscription", url: trimmed)
                if count > 0 {
                    showToast("បាននាំចូល Subscription (\(count) ម៉ាស៊ីនមេ)")
                } else {
                    showToast("មិនអាចទាញទិន្នន័យពី Subscription បានទេ")
                }
            }
            return 0
        }

        let parsed = ConfigParser.parseMultiple(trimmed, markBuiltIn: false, subscriptionId: nil)
        guard !parsed.isEmpty else { return 0 }
        var updated = servers
        var added = 0
        for item in parsed where !updated.contains(where: { $0.id == item.id }) {
            updated.insert(item, at: 0)
            added += 1
        }
        servers = updated
        if selectedServerId == nil {
            selectedServerId = updated.first?.id
            SharedStore.saveSelectedServerId(selectedServerId)
        }
        SharedStore.saveServers(updated)
        SharedStore.appendLog("Imported \(added) server(s)")
        return parsed.count
    }

    func handleIncomingURL(_ url: URL) {
        let raw = url.absoluteString
        if url.scheme?.lowercased() == "chhaivpn" {
            if let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
               let target = comps.queryItems?.first(where: { $0.name == "url" })?.value {
                let count = importLinks(target)
                if count > 0 { showToast("បានបន្ថែម \(count) ម៉ាស៊ីនមេ") }
                return
            }
        }
        let count = importLinks(raw)
        if count > 0 {
            showToast("បានបន្ថែម \(count) ម៉ាស៊ីនមេ")
        }
    }

    func saveEditedServer(_ edited: ServerProfile) {
        var updated = edited
        updated.rawUri = ConfigParser.buildUri(from: edited)
        if let idx = servers.firstIndex(where: { $0.id == edited.id }) {
            servers[idx] = updated
        } else {
            servers.insert(updated, at: 0)
            selectedServerId = updated.id
            SharedStore.saveSelectedServerId(updated.id)
        }
        SharedStore.saveServers(servers)
        SharedStore.appendLog("Saved server: \(updated.name)")
    }

    func duplicateServer(_ server: ServerProfile) {
        var copy = server
        let newId = UUID().uuidString
        copy = ServerProfile(
            id: newId,
            name: "\(server.name) (Copy)",
            protocolType: server.protocolType,
            address: server.address,
            port: server.port,
            uuidOrPassword: server.uuidOrPassword,
            network: server.network,
            security: server.security,
            sni: server.sni,
            host: server.host,
            path: server.path,
            flow: server.flow,
            publicKey: server.publicKey,
            shortId: server.shortId,
            fingerprint: server.fingerprint,
            rawUri: server.rawUri,
            latencyMs: nil,
            isBuiltIn: false,
            subscriptionId: nil,
            allowInsecure: server.allowInsecure
        )
        copy.rawUri = ConfigParser.buildUri(from: copy)
        servers.insert(copy, at: 0)
        SharedStore.saveServers(servers)
    }

    func deleteServer(_ server: ServerProfile) {
        servers.removeAll { $0.id == server.id }
        if selectedServerId == server.id {
            selectedServerId = servers.first?.id
            SharedStore.saveSelectedServerId(selectedServerId)
        }
        SharedStore.saveServers(servers)
    }

    func addSubscription(name: String, url: String) async -> Int {
        let cleanUrl = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanUrl.isEmpty else { return 0 }
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Subscription" : name
        let item = SubscriptionItem(name: cleanName, url: cleanUrl, autoUpdate: true)
        subscriptions.append(item)
        SharedStore.saveSubscriptions(subscriptions)
        return await updateSubscription(item)
    }

    func deleteSubscription(_ sub: SubscriptionItem) {
        subscriptions.removeAll { $0.id == sub.id }
        servers.removeAll { $0.subscriptionId == sub.id }
        if selectedServerId == nil || !servers.contains(where: { $0.id == selectedServerId }) {
            selectedServerId = servers.first?.id
            SharedStore.saveSelectedServerId(selectedServerId)
        }
        SharedStore.saveSubscriptions(subscriptions)
        SharedStore.saveServers(servers)
    }

    func toggleSubscriptionAutoUpdate(_ sub: SubscriptionItem) {
        if let idx = subscriptions.firstIndex(where: { $0.id == sub.id }) {
            subscriptions[idx].autoUpdate.toggle()
            SharedStore.saveSubscriptions(subscriptions)
        }
    }

    @discardableResult
    func updateSubscription(_ sub: SubscriptionItem) async -> Int {
        guard let url = URL(string: sub.url) else { return 0 }
        isSyncing = true
        defer { isSyncing = false }

        do {
            var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 15)
            req.setValue("ChhaiVPN/1.0 (V2Box-Compatible)", forHTTPHeaderField: "User-Agent")
            let (data, _) = try await URLSession.shared.data(for: req)
            guard let text = String(data: data, encoding: .utf8) else { return 0 }
            let isOfficial = (sub.id == "official_default")
            let parsed = ConfigParser.parseMultiple(text, markBuiltIn: isOfficial, subscriptionId: sub.id)
            guard !parsed.isEmpty else { return 0 }

            let others = servers.filter { $0.subscriptionId != sub.id }
            servers = parsed + others
            if selectedServerId == nil || !servers.contains(where: { $0.id == selectedServerId }) {
                selectedServerId = servers.first?.id
                SharedStore.saveSelectedServerId(selectedServerId)
            }
            SharedStore.saveServers(servers)

            if let idx = subscriptions.firstIndex(where: { $0.id == sub.id }) {
                subscriptions[idx].lastUpdated = Date()
                subscriptions[idx].serverCount = parsed.count
                SharedStore.saveSubscriptions(subscriptions)
            }
            SharedStore.appendLog("Updated subscription '\(sub.name)': \(parsed.count) servers")
            return parsed.count
        } catch {
            SharedStore.appendLog("Subscription '\(sub.name)' failed: \(error.localizedDescription)")
            return 0
        }
    }

    @discardableResult
    func updateAllSubscriptions(silent: Bool = false) async -> Int {
        let targets = silent ? subscriptions.filter { $0.autoUpdate } : subscriptions
        var total = 0
        for sub in targets {
            total += await updateSubscription(sub)
        }
        return total
    }

    func syncRemoteServers() async {
        let count = await updateAllSubscriptions(silent: false)
        if count > 0 {
            showToast("បានធ្វើបច្ចុប្បន្នភាព \(count) ម៉ាស៊ីនមេ")
        }
    }

    func pingAllServers(autoSelectFastest: Bool = false) {
        guard !isPinging else { return }
        isPinging = true
        for idx in servers.indices {
            servers[idx].latencyMs = nil
        }

        let snapshot = servers
        let activeId = selectedServerId
        let isVpnConnected = (status == .connected)

        Task {
            await withTaskGroup(of: (String, Int).self) { group in
                for server in snapshot {
                    group.addTask {
                        if isVpnConnected && server.id == activeId {
                            let ms = await Self.measureHttp204Delay()
                            return (server.id, ms)
                        } else {
                            let ms = await Self.measureRealServerPing(server: server)
                            return (server.id, ms)
                        }
                    }
                }
                for await (id, ms) in group {
                    await MainActor.run {
                        if let idx = self.servers.firstIndex(where: { $0.id == id }) {
                            self.servers[idx].latencyMs = ms
                        }
                    }
                }
            }
            await MainActor.run {
                if autoSelectFastest {
                    if let fastest = self.servers.filter({ ($0.latencyMs ?? -1) > 0 }).min(by: { ($0.latencyMs ?? 99999) < ($1.latencyMs ?? 99999) }) {
                        self.selectServer(fastest)
                        self.showToast("បានរើសម៉ាស៊ីនមេលឿនបំផុត៖ \(fastest.name) (\(fastest.latencyMs ?? 0) ms)")
                    } else {
                        self.showToast("រកមិនឃើញម៉ាស៊ីនមេដែលឆ្លើយតបទេ")
                    }
                }
                SharedStore.saveServers(self.servers)
                self.isPinging = false
            }
        }
    }

    func checkPublicIP() async -> PublicIPInfo? {
        guard let url = URL(string: "https://ipinfo.io/json") else { return nil }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 8)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        do {
            let (data, _) = try await URLSession.shared.data(for: req)
            return try JSONDecoder().decode(PublicIPInfo.self, from: data)
        } catch {
            return nil
        }
    }

    func activeConfigJson() -> String {
        if let server = selectedServer {
            return XrayConfigBuilder.buildJSON(profile: server, settings: settings)
        }
        return SharedStore.loadActiveConfigJson() ?? "{}"
    }

    private nonisolated static func measureHttp204Delay() async -> Int {
        guard let url = URL(string: "https://www.gstatic.com/generate_204") else { return -1 }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 4.0)
        req.httpMethod = "HEAD"
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 4.0
        config.timeoutIntervalForResource = 4.0
        let session = URLSession(configuration: config)
        let start = CFAbsoluteTimeGetCurrent()
        do {
            let (_, resp) = try await session.data(for: req)
            let elapsed = max(1, Int((CFAbsoluteTimeGetCurrent() - start) * 1000))
            if let http = resp as? HTTPURLResponse, (200...399).contains(http.statusCode) {
                return elapsed
            }
            return -1
        } catch {
            return -1
        }
    }

    private nonisolated static func measureRealServerPing(server: ServerProfile) async -> Int {
        guard let nwPort = NWEndpoint.Port(rawValue: UInt16(clamping: server.port)) else { return -1 }

        let useTLS = (server.security.lowercased() == "tls")
        let useWS = (server.network.lowercased() == "ws" || server.network.lowercased() == "httpupgrade")

        let params: NWParameters
        if useTLS {
            let tlsOptions = NWProtocolTLS.Options()
            let sni = server.sni.isEmpty ? server.address : server.sni
            sec_protocol_options_set_tls_server_name(tlsOptions.securityProtocolOptions, sni)
            params = NWParameters(tls: tlsOptions, tcp: NWProtocolTCP.Options())
        } else {
            params = NWParameters.tcp
        }

        return await withCheckedContinuation { continuation in
            let connection = NWConnection(host: NWEndpoint.Host(server.address), port: nwPort, using: params)
            let queue = DispatchQueue(label: "chhaivpn.realping.\(UUID().uuidString)")
            let lock = NSLock()
            var finished = false
            let connectStart = CFAbsoluteTimeGetCurrent()

            func finish(_ ms: Int) {
                lock.lock()
                defer { lock.unlock() }
                guard !finished else { return }
                finished = true
                connection.cancel()
                continuation.resume(returning: ms)
            }

            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    if useWS {
                        let reqHost = server.host.isEmpty ? (server.sni.isEmpty ? server.address : server.sni) : server.host
                        let reqPath = server.path.isEmpty ? "/" : (server.path.hasPrefix("/") ? server.path : "/\(server.path)")
                        let probe = "GET \(reqPath) HTTP/1.1\r\nHost: \(reqHost)\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\n\r\n"
                        let probeStart = CFAbsoluteTimeGetCurrent()
                        connection.send(content: probe.data(using: .utf8), completion: .contentProcessed { sendErr in
                            if sendErr != nil {
                                finish(-1)
                                return
                            }
                            connection.receive(minimumIncompleteLength: 1, maximumLength: 1024) { data, _, _, recvErr in
                                guard recvErr == nil, let data, let resp = String(data: data, encoding: .utf8) else {
                                    finish(-1)
                                    return
                                }
                                let rtt = max(1, Int((CFAbsoluteTimeGetCurrent() - probeStart) * 1000))
                                let firstLine = resp.components(separatedBy: "\r\n").first ?? ""
                                if firstLine.contains(" 502 ") || firstLine.contains(" 503 ") ||
                                   firstLine.contains(" 520 ") || firstLine.contains(" 521 ") ||
                                   firstLine.contains(" 522 ") || firstLine.contains(" 523 ") || firstLine.contains(" 524 ") {
                                    finish(-1)
                                } else {
                                    finish(rtt)
                                }
                            }
                        })
                    } else {
                        let rtt = max(1, Int((CFAbsoluteTimeGetCurrent() - connectStart) * 1000))
                        finish(rtt)
                    }
                case .failed:
                    finish(-1)
                default:
                    break
                }
            }

            connection.start(queue: queue)
            queue.asyncAfter(deadline: .now() + 4.0) {
                finish(-1)
            }
        }
    }

    func updateSettings(_ newSettings: AppSettings) {
        settings = newSettings
        SharedStore.saveSettings(newSettings)
    }

    private func loadTunnelManager() {
        NETunnelProviderManager.loadAllFromPreferences { [weak self] managers, error in
            Task { @MainActor in
                guard let self else { return }
                if let existing = managers?.first {
                    self.manager = existing
                    self.updateStatus(existing.connection.status)
                } else {
                    self.manager = NETunnelProviderManager()
                }
                self.observeStatus()
            }
        }
    }

    private func observeStatus() {
        if let obs = statusObserver {
            NotificationCenter.default.removeObserver(obs)
        }
        statusObserver = NotificationCenter.default.addObserver(
            forName: .NEVPNStatusDidChange,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let conn = notification.object as? NEVPNConnection else { return }
            Task { @MainActor in
                self?.updateStatus(conn.status)
            }
        }
    }

    private func updateStatus(_ neStatus: NEVPNStatus) {
        switch neStatus {
        case .connected:
            status = .connected
            SharedStore.appendLog("VPN Connected")
            startTimer()
        case .connecting, .reasserting:
            status = .connecting
        case .disconnecting:
            status = .disconnecting
        default:
            status = .disconnected
            stopTimer()
            if let tunnelErr = SharedStore.loadTunnelError(), !tunnelErr.isEmpty {
                errorMessage = tunnelErr
            }
        }
    }

    func toggleConnection() {
        errorMessage = nil
        if status == .connected || status == .connecting {
            SharedStore.appendLog("Stopping VPN tunnel...")
            manager?.connection.stopVPNTunnel()
            return
        }

        guard let server = selectedServer else {
            errorMessage = "សូមជ្រើសរើសម៉ាស៊ីនមេជាមុនសិន"
            return
        }

        let json = XrayConfigBuilder.buildJSON(profile: server, settings: settings)
        SharedStore.saveActiveConfig(json: json, dns: settings.dnsServer)
        SharedStore.appendLog("Connecting to \(server.name) (\(server.protocolType.rawValue))")

        let tunnelManager = manager ?? NETunnelProviderManager()
        let proto = NETunnelProviderProtocol()
        proto.providerBundleIdentifier = "com.vannchhai.chhaivpn.tunnel"
        proto.serverAddress = server.address
        proto.providerConfiguration = [
            "configJSON": json,
            "dns": settings.dnsServer
        ]

        tunnelManager.protocolConfiguration = proto
        tunnelManager.localizedDescription = "ChhaiVPN - \(server.name)"
        tunnelManager.isEnabled = true

        status = .connecting
        tunnelManager.saveToPreferences { [weak self] saveError in
            Task { @MainActor in
                guard let self else { return }
                if let saveError {
                    self.status = .disconnected
                    self.errorMessage = "មិនអាចបើក System VPN (ត្រូវការវិញ្ញាបនបត្រ NetworkExtension): \(saveError.localizedDescription)"
                    SharedStore.appendLog("Save preferences failed: \(saveError.localizedDescription)")
                    return
                }
                tunnelManager.loadFromPreferences { loadError in
                    Task { @MainActor in
                        if let loadError {
                            self.status = .disconnected
                            self.errorMessage = loadError.localizedDescription
                            return
                        }
                        self.manager = tunnelManager
                        do {
                            try tunnelManager.connection.startVPNTunnel()
                        } catch {
                            self.status = .disconnected
                            self.errorMessage = error.localizedDescription
                            SharedStore.appendLog("Start tunnel failed: \(error.localizedDescription)")
                        }
                    }
                }
            }
        }
    }

    private func startTimer() {
        timer?.invalidate()
        let initial = Self.readUtunTrafficBytes()
        lastRxBytes = initial.rx
        lastTxBytes = initial.tx
        sessionStartRx = initial.rx
        sessionStartTx = initial.tx
        lastSampleTime = CFAbsoluteTimeGetCurrent()

        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.status == .connected else { return }
                self.connectedSeconds += 1

                let now = CFAbsoluteTimeGetCurrent()
                let current = Self.readUtunTrafficBytes()
                var dKbps = 0.0
                var uKbps = 0.0

                if let prevRx = self.lastRxBytes,
                   let prevTx = self.lastTxBytes,
                   let prevTime = self.lastSampleTime {
                    let dt = max(0.2, now - prevTime)
                    let rxDelta = current.rx >= prevRx ? (current.rx - prevRx) : 0
                    let txDelta = current.tx >= prevTx ? (current.tx - prevTx) : 0
                    dKbps = Double(rxDelta) / 1024.0 / dt
                    uKbps = Double(txDelta) / 1024.0 / dt
                }

                if let startRx = self.sessionStartRx, current.rx >= startRx {
                    self.totalDownloadText = Self.formatBytes(current.rx - startRx)
                }
                if let startTx = self.sessionStartTx, current.tx >= startTx {
                    self.totalUploadText = Self.formatBytes(current.tx - startTx)
                }

                self.lastRxBytes = current.rx
                self.lastTxBytes = current.tx
                self.lastSampleTime = now

                self.downloadHistory.removeFirst()
                self.downloadHistory.append(dKbps)
                self.uploadHistory.removeFirst()
                self.uploadHistory.append(uKbps)
                self.downloadSpeedText = Self.formatSpeed(kbps: dKbps)
                self.uploadSpeedText = Self.formatSpeed(kbps: uKbps)
            }
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
        lastRxBytes = nil
        lastTxBytes = nil
        sessionStartRx = nil
        sessionStartTx = nil
        lastSampleTime = nil
        connectedSeconds = 0
        downloadHistory = Array(repeating: 0, count: 14)
        uploadHistory = Array(repeating: 0, count: 14)
        downloadSpeedText = "0 KB/s"
        uploadSpeedText = "0 KB/s"
        totalDownloadText = "0 KB"
        totalUploadText = "0 KB"
    }

    private static func formatSpeed(kbps: Double) -> String {
        if kbps >= 1024.0 {
            return String(format: "%.2f MB/s", kbps / 1024.0)
        }
        return String(format: "%.0f KB/s", kbps)
    }

    private static func formatBytes(_ bytes: UInt64) -> String {
        let kb = Double(bytes) / 1024.0
        if kb < 1024.0 {
            return String(format: "%.0f KB", kb)
        }
        let mb = kb / 1024.0
        if mb < 1024.0 {
            return String(format: "%.2f MB", mb)
        }
        return String(format: "%.2f GB", mb / 1024.0)
    }

    private static func readUtunTrafficBytes() -> (rx: UInt64, tx: UInt64) {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else {
            return (0, 0)
        }
        defer { freeifaddrs(ifaddr) }

        var totalRx: UInt64 = 0
        var totalTx: UInt64 = 0
        var ptr: UnsafeMutablePointer<ifaddrs>? = firstAddr

        while let current = ptr {
            let flags = Int32(current.pointee.ifa_flags)
            let isUp = (flags & (IFF_UP | IFF_RUNNING)) == (IFF_UP | IFF_RUNNING)
            if isUp,
               let addr = current.pointee.ifa_addr,
               addr.pointee.sa_family == UInt8(AF_LINK),
               let rawData = current.pointee.ifa_data {
                let name = String(cString: current.pointee.ifa_name)
                if name.hasPrefix("utun") {
                    let data = rawData.assumingMemoryBound(to: if_data.self).pointee
                    totalRx &+= UInt64(data.ifi_ibytes)
                    totalTx &+= UInt64(data.ifi_obytes)
                }
            }
            ptr = current.pointee.ifa_next
        }
        return (totalRx, totalTx)
    }

    var formattedDuration: String {
        let h = connectedSeconds / 3600
        let m = (connectedSeconds % 3600) / 60
        let s = connectedSeconds % 60
        return String(format: "%02d:%02d:%02d", h, m, s)
    }
}
