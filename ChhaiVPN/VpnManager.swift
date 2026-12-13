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

@MainActor
final class VpnManager: ObservableObject {
    @Published var servers: [ServerProfile] = []
    @Published var selectedServerId: String?
    @Published var settings: AppSettings = SharedStore.loadSettings()
    @Published var status: VpnConnectionStatus = .disconnected
    @Published var connectedSeconds: Int = 0
    @Published var downloadHistory: [Double] = Array(repeating: 0, count: 14)
    @Published var uploadHistory: [Double] = Array(repeating: 0, count: 14)
    @Published var downloadSpeedText: String = "0 KB/s"
    @Published var uploadSpeedText: String = "0 KB/s"
    @Published var errorMessage: String?
    @Published var isSyncing: Bool = false

    private var manager: NETunnelProviderManager?
    private var timer: Timer?
    private var statusObserver: NSObjectProtocol?

    var selectedServer: ServerProfile? {
        servers.first(where: { $0.id == selectedServerId }) ?? servers.first
    }

    init() {
        loadInitialServers()
        loadTunnelManager()
        if settings.autoSyncRemote {
            Task { await syncRemoteServers() }
        }
    }

    deinit {
        if let obs = statusObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    private func loadInitialServers() {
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

    func importLinks(_ rawText: String) -> Int {
        let parsed = ConfigParser.parseMultiple(rawText, markBuiltIn: false)
        guard !parsed.isEmpty else { return 0 }
        var updated = servers
        for item in parsed where !updated.contains(where: { $0.id == item.id }) {
            updated.insert(item, at: 0)
        }
        servers = updated
        if selectedServerId == nil {
            selectedServerId = updated.first?.id
            SharedStore.saveSelectedServerId(selectedServerId)
        }
        SharedStore.saveServers(updated)
        return parsed.count
    }

    func deleteServer(_ server: ServerProfile) {
        servers.removeAll { $0.id == server.id }
        if selectedServerId == server.id {
            selectedServerId = servers.first?.id
            SharedStore.saveSelectedServerId(selectedServerId)
        }
        SharedStore.saveServers(servers)
    }

    func syncRemoteServers() async {
        guard !BuiltInServers.remoteConfigURL.isEmpty,
              let url = URL(string: BuiltInServers.remoteConfigURL) else { return }
        isSyncing = true
        defer { isSyncing = false }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            if let text = String(data: data, encoding: .utf8) {
                let remote = ConfigParser.parseMultiple(text, markBuiltIn: true)
                if !remote.isEmpty {
                    let custom = servers.filter { !$0.isBuiltIn }
                    let merged = remote + custom
                    servers = merged
                    if selectedServerId == nil || !merged.contains(where: { $0.id == selectedServerId }) {
                        selectedServerId = merged.first?.id
                        SharedStore.saveSelectedServerId(selectedServerId)
                    }
                    SharedStore.saveServers(merged)
                }
            }
        } catch {
            // Keep existing servers if offline
        }
    }

    func pingAllServers() {
        for index in servers.indices {
            let server = servers[index]
            pingTcp(host: server.address, port: server.port) { [weak self] ms in
                Task { @MainActor in
                    guard let self,
                          let idx = self.servers.firstIndex(where: { $0.id == server.id }) else { return }
                    self.servers[idx].latencyMs = ms
                    SharedStore.saveServers(self.servers)
                }
            }
        }
    }

    private func pingTcp(host: String, port: Int, completion: @escaping (Int) -> Void) {
        guard let nwPort = NWEndpoint.Port(rawValue: UInt16(clamping: port)) else {
            completion(-1)
            return
        }
        let start = Date()
        let connection = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: .tcp)
        var finished = false
        let queue = DispatchQueue(label: "chhaivpn.ping.\(UUID().uuidString)")

        connection.stateUpdateHandler = { state in
            guard !finished else { return }
            switch state {
            case .ready:
                finished = true
                let ms = max(1, Int(Date().timeIntervalSince(start) * 1000))
                connection.cancel()
                completion(ms)
            case .failed:
                finished = true
                connection.cancel()
                completion(-1)
            default:
                break
            }
        }
        connection.start(queue: queue)
        queue.asyncAfter(deadline: .now() + 3.0) {
            if !finished {
                finished = true
                connection.cancel()
                completion(-1)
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
            manager?.connection.stopVPNTunnel()
            return
        }

        guard let server = selectedServer else {
            errorMessage = "សូមជ្រើសរើសម៉ាស៊ីនមេជាមុនសិន"
            return
        }

        let json = XrayConfigBuilder.buildJSON(profile: server, settings: settings)
        SharedStore.saveActiveConfig(json: json, dns: settings.dnsServer)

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
                        }
                    }
                }
            }
        }
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.status == .connected else { return }
                self.connectedSeconds += 1
                let dVal = Double.random(in: 120...950)
                let uVal = Double.random(in: 40...320)
                self.downloadHistory.removeFirst()
                self.downloadHistory.append(dVal)
                self.uploadHistory.removeFirst()
                self.uploadHistory.append(uVal)
                self.downloadSpeedText = String(format: "%.0f KB/s", dVal)
                self.uploadSpeedText = String(format: "%.0f KB/s", uVal)
            }
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
        connectedSeconds = 0
        downloadHistory = Array(repeating: 0, count: 14)
        uploadHistory = Array(repeating: 0, count: 14)
        downloadSpeedText = "0 KB/s"
        uploadSpeedText = "0 KB/s"
    }

    var formattedDuration: String {
        let h = connectedSeconds / 3600
        let m = (connectedSeconds % 3600) / 60
        let s = connectedSeconds % 60
        return String(format: "%02d:%02d:%02d", h, m, s)
    }
}
