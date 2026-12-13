import Foundation
import NetworkExtension
import SwiftyXrayKit

class PacketTunnelProvider: NEPacketTunnelProvider {
    private var bridge: XrayBridge?

    override func startTunnel(options: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        let conf = (protocolConfiguration as? NETunnelProviderProtocol)?.providerConfiguration
        let configJson = (conf?["configJSON"] as? String) ?? SharedStore.loadActiveConfigJson()
        let dns = (conf?["dns"] as? String) ?? SharedStore.loadActiveDns()

        guard let configJson, !configJson.isEmpty else {
            let err = NSError(domain: "com.vannchhai.chhaivpn", code: 1, userInfo: [NSLocalizedDescriptionKey: "មិនមាន Config សម្រាប់ភ្ជាប់"])
            SharedStore.setTunnelError(err.localizedDescription)
            completionHandler(err)
            return
        }

        let networkSettings = makeNetworkSettings(dns: dns)
        setTunnelNetworkSettings(networkSettings) { [weak self] error in
            guard let self else { return }
            if let error {
                SharedStore.setTunnelError(error.localizedDescription)
                completionHandler(error)
                return
            }

            do {
                let dataDir = FileManager.default.temporaryDirectory.appendingPathComponent("xray_data", isDirectory: true)
                try? FileManager.default.createDirectory(at: dataDir, withIntermediateDirectories: true)
                let finalConfigURL = dataDir.appendingPathComponent("config.json")

                let xrayBridge = XrayBridge(packetFlow: self.packetFlow)
                try xrayBridge.start(
                    config: .json(configJson),
                    dataDir: dataDir,
                    finalConfigPath: finalConfigURL,
                    preset: .mobile
                )
                self.bridge = xrayBridge
                SharedStore.setTunnelError(nil)
                completionHandler(nil)
            } catch {
                SharedStore.setTunnelError(error.localizedDescription)
                completionHandler(error)
            }
        }
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        bridge?.stop()
        bridge = nil
        completionHandler()
    }

    private func makeNetworkSettings(dns: String) -> NEPacketTunnelNetworkSettings {
        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "127.0.0.1")
        settings.mtu = 1500

        let ipv4 = NEIPv4Settings(addresses: ["10.0.0.2"], subnetMasks: ["255.255.255.252"])
        ipv4.includedRoutes = [NEIPv4Route.default()]
        settings.ipv4Settings = ipv4

        let dnsSettings = NEDNSSettings(servers: [dns])
        dnsSettings.matchDomains = [""]
        settings.dnsSettings = dnsSettings

        return settings
    }
}
