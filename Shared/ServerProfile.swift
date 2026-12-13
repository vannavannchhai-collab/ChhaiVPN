import Foundation

enum VpnProtocol: String, Codable, CaseIterable {
    case vless = "VLESS"
    case vmess = "VMess"
    case trojan = "Trojan"
    case shadowsocks = "Shadowsocks"
}

enum RoutingMode: String, Codable, CaseIterable {
    case bypassLan = "Bypass LAN"
    case global = "Global"

    var khmerTitle: String {
        switch self {
        case .bypassLan: return "ឆ្លងកាត់ LAN (Bypass LAN)"
        case .global: return "ទាំងអស់ (Global)"
        }
    }
}

struct ServerProfile: Identifiable, Codable, Equatable {
    let id: String
    var name: String
    var protocolType: VpnProtocol
    var address: String
    var port: Int
    var uuidOrPassword: String
    var network: String
    var security: String
    var sni: String
    var host: String
    var path: String
    var flow: String
    var publicKey: String
    var shortId: String
    var fingerprint: String
    var rawUri: String
    var latencyMs: Int?
    var isBuiltIn: Bool

    var flagEmoji: String {
        let lower = name.lowercased()
        if lower.contains("sg") || lower.contains("singapore") || name.contains("សិង្ហបុរី") { return "🇸🇬" }
        if lower.contains("jp") || lower.contains("tokyo") || lower.contains("japan") { return "🇯🇵" }
        if lower.contains("hk") || lower.contains("hong") { return "🇭🇰" }
        if lower.contains("us") || lower.contains("america") || lower.contains("san jose") { return "🇺🇸" }
        if lower.contains("de") || lower.contains("frankfurt") || lower.contains("germany") { return "🇩🇪" }
        if lower.contains("kh") || lower.contains("cambodia") || name.contains("ខ្មែរ") { return "🇰🇭" }
        if lower.contains("th") || lower.contains("bangkok") { return "🇹🇭" }
        if lower.contains("vn") || lower.contains("vietnam") { return "🇻🇳" }
        return "🌐"
    }
}

struct AppSettings: Codable, Equatable {
    var dnsServer: String = "1.1.1.1"
    var fallbackDns: String = "8.8.8.8"
    var routingMode: RoutingMode = .bypassLan
    var autoSyncRemote: Bool = true
}
