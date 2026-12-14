import Foundation

enum SharedStore {
    static let appGroupId = "group.com.vannchhai.chhaivpn"

    private static var defaults: UserDefaults {
        UserDefaults(suiteName: appGroupId) ?? .standard
    }

    private enum Keys {
        static let servers = "chhaivpn_servers_v1"
        static let subscriptions = "chhaivpn_subscriptions_v1"
        static let selectedServerId = "chhaivpn_selected_id"
        static let settings = "chhaivpn_settings_v1"
        static let activeConfigJson = "chhaivpn_active_config_json"
        static let activeDns = "chhaivpn_active_dns"
        static let tunnelError = "chhaivpn_tunnel_error"
        static let logs = "chhaivpn_logs_v1"
    }

    static func saveServers(_ servers: [ServerProfile]) {
        if let data = try? JSONEncoder().encode(servers) {
            defaults.set(data, forKey: Keys.servers)
        }
    }

    static func loadServers() -> [ServerProfile] {
        guard let data = defaults.data(forKey: Keys.servers),
              let decoded = try? JSONDecoder().decode([ServerProfile].self, from: data) else {
            return []
        }
        return decoded
    }

    static func saveSubscriptions(_ items: [SubscriptionItem]) {
        if let data = try? JSONEncoder().encode(items) {
            defaults.set(data, forKey: Keys.subscriptions)
        }
    }

    static func loadSubscriptions() -> [SubscriptionItem] {
        guard let data = defaults.data(forKey: Keys.subscriptions),
              let decoded = try? JSONDecoder().decode([SubscriptionItem].self, from: data) else {
            return []
        }
        return decoded
    }

    static func saveSelectedServerId(_ id: String?) {
        defaults.set(id, forKey: Keys.selectedServerId)
    }

    static func loadSelectedServerId() -> String? {
        defaults.string(forKey: Keys.selectedServerId)
    }

    static func saveSettings(_ settings: AppSettings) {
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: Keys.settings)
        }
    }

    static func loadSettings() -> AppSettings {
        guard let data = defaults.data(forKey: Keys.settings),
              let decoded = try? JSONDecoder().decode(AppSettings.self, from: data) else {
            return AppSettings()
        }
        return decoded
    }

    static func saveActiveConfig(json: String, dns: String) {
        defaults.set(json, forKey: Keys.activeConfigJson)
        defaults.set(dns, forKey: Keys.activeDns)
    }

    static func loadActiveConfigJson() -> String? {
        defaults.string(forKey: Keys.activeConfigJson)
    }

    static func loadActiveDns() -> String {
        defaults.string(forKey: Keys.activeDns) ?? "1.1.1.1"
    }

    static func setTunnelError(_ msg: String?) {
        defaults.set(msg, forKey: Keys.tunnelError)
        if let msg, !msg.isEmpty {
            appendLog("[Tunnel Error] \(msg)")
        }
    }

    static func loadTunnelError() -> String? {
        defaults.string(forKey: Keys.tunnelError)
    }

    static func appendLog(_ message: String) {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        let stamp = formatter.string(from: Date())
        var current = defaults.stringArray(forKey: Keys.logs) ?? []
        current.append("[\(stamp)] \(message)")
        if current.count > 120 {
            current.removeFirst(current.count - 120)
        }
        defaults.set(current, forKey: Keys.logs)
    }

    static func loadLogs() -> [String] {
        defaults.stringArray(forKey: Keys.logs) ?? []
    }

    static func clearLogs() {
        defaults.removeObject(forKey: Keys.logs)
    }
}
