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
    var isLocked: Bool = false
    var expiresAt: TimeInterval? = nil
    var lockNote: String? = nil

    init(
        id: String,
        name: String,
        protocolType: VpnProtocol,
        address: String,
        port: Int,
        uuidOrPassword: String,
        network: String,
        security: String,
        sni: String,
        host: String,
        path: String,
        flow: String,
        publicKey: String,
        shortId: String,
        fingerprint: String,
        rawUri: String,
        latencyMs: Int? = nil,
        isBuiltIn: Bool,
        isLocked: Bool = false,
        expiresAt: TimeInterval? = nil,
        lockNote: String? = nil
    ) {
        self.id = id
        self.name = name
        self.protocolType = protocolType
        self.address = address
        self.port = port
        self.uuidOrPassword = uuidOrPassword
        self.network = network
        self.security = security
        self.sni = sni
        self.host = host
        self.path = path
        self.flow = flow
        self.publicKey = publicKey
        self.shortId = shortId
        self.fingerprint = fingerprint
        self.rawUri = rawUri
        self.latencyMs = latencyMs
        self.isBuiltIn = isBuiltIn
        self.isLocked = isLocked
        self.expiresAt = expiresAt
        self.lockNote = lockNote
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        protocolType = try c.decode(VpnProtocol.self, forKey: .protocolType)
        address = try c.decode(String.self, forKey: .address)
        port = try c.decode(Int.self, forKey: .port)
        uuidOrPassword = try c.decode(String.self, forKey: .uuidOrPassword)
        network = try c.decode(String.self, forKey: .network)
        security = try c.decode(String.self, forKey: .security)
        sni = try c.decode(String.self, forKey: .sni)
        host = try c.decode(String.self, forKey: .host)
        path = try c.decode(String.self, forKey: .path)
        flow = try c.decode(String.self, forKey: .flow)
        publicKey = try c.decode(String.self, forKey: .publicKey)
        shortId = try c.decode(String.self, forKey: .shortId)
        fingerprint = try c.decode(String.self, forKey: .fingerprint)
        rawUri = try c.decode(String.self, forKey: .rawUri)
        latencyMs = try c.decodeIfPresent(Int.self, forKey: .latencyMs)
        isBuiltIn = try c.decodeIfPresent(Bool.self, forKey: .isBuiltIn) ?? false
        isLocked = try c.decodeIfPresent(Bool.self, forKey: .isLocked) ?? false
        expiresAt = try c.decodeIfPresent(TimeInterval.self, forKey: .expiresAt)
        lockNote = try c.decodeIfPresent(String.self, forKey: .lockNote)
    }

    var isExpired: Bool {
        guard let exp = expiresAt else { return false }
        return Date().timeIntervalSince1970 > exp
    }

    var expiryText: String? {
        guard let exp = expiresAt else { return nil }
        if Date().timeIntervalSince1970 > exp {
            return "ផុតកំណត់ហើយ"
        }
        let formatter = DateFormatter()
        formatter.dateFormat = "dd/MM/yyyy"
        return "ផុតកំណត់ \(formatter.string(from: Date(timeIntervalSince1970: exp)))"
    }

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
