import Foundation

enum VpnProtocol: String, Codable, CaseIterable {
    case vless = "VLESS"
    case vmess = "VMess"
    case trojan = "Trojan"
    case shadowsocks = "Shadowsocks"
}

enum RoutingMode: String, Codable, CaseIterable {
    case bypassLan = "Bypass LAN"
    case bypassLanAndBlockAds = "Bypass LAN + Block Ads"
    case customRules = "Custom Rules"
    case global = "Global"

    var khmerTitle: String {
        switch self {
        case .bypassLan: return "ឆ្លងកាត់ LAN (Bypass LAN)"
        case .bypassLanAndBlockAds: return "ឆ្លងកាត់ LAN + ទប់ស្កាត់ពាណិជ្ជកម្ម"
        case .customRules: return "ច្បាប់ផ្ទាល់ខ្លួន (Custom Rules)"
        case .global: return "ទាំងអស់ (Global)"
        }
    }
}

enum ServerSortMode: String, Codable, CaseIterable {
    case manual = "manual"
    case ping = "ping"
    case name = "name"

    var khmerTitle: String {
        switch self {
        case .manual: return "លំនាំដើម"
        case .ping: return "Ping លឿនបំផុត"
        case .name: return "តាមឈ្មោះ (A-Z)"
        }
    }
}

struct SubscriptionItem: Identifiable, Codable, Equatable {
    let id: String
    var name: String
    var url: String
    var lastUpdated: Date?
    var serverCount: Int
    var autoUpdate: Bool

    init(
        id: String = UUID().uuidString,
        name: String,
        url: String,
        lastUpdated: Date? = nil,
        serverCount: Int = 0,
        autoUpdate: Bool = true
    ) {
        self.id = id
        self.name = name
        self.url = url
        self.lastUpdated = lastUpdated
        self.serverCount = serverCount
        self.autoUpdate = autoUpdate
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
    var subscriptionId: String?
    var allowInsecure: Bool

    enum CodingKeys: String, CodingKey {
        case id, name, protocolType, address, port, uuidOrPassword
        case network, security, sni, host, path, flow, publicKey, shortId, fingerprint
        case rawUri, latencyMs, isBuiltIn, subscriptionId, allowInsecure
    }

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
        isBuiltIn: Bool = false,
        subscriptionId: String? = nil,
        allowInsecure: Bool = false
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
        self.subscriptionId = subscriptionId
        self.allowInsecure = allowInsecure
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
        subscriptionId = try c.decodeIfPresent(String.self, forKey: .subscriptionId)
        allowInsecure = try c.decodeIfPresent(Bool.self, forKey: .allowInsecure) ?? false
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
        if lower.contains("kr") || lower.contains("korea") || lower.contains("seoul") { return "🇰🇷" }
        if lower.contains("uk") || lower.contains("london") || lower.contains("gb") { return "🇬🇧" }
        if lower.contains("tw") || lower.contains("taiwan") { return "🇹🇼" }
        return "🌐"
    }
}

struct AppSettings: Codable, Equatable {
    var dnsServer: String = "1.1.1.1"
    var fallbackDns: String = "8.8.8.8"
    var routingMode: RoutingMode = .bypassLan
    var autoSyncRemote: Bool = true
    var allowInsecure: Bool = false
    var enableMux: Bool = false
    var muxConcurrency: Int = 8
    var directDomains: String = ""
    var proxyDomains: String = ""
    var blockedDomains: String = ""
    var sortMode: ServerSortMode = .manual

    enum CodingKeys: String, CodingKey {
        case dnsServer, fallbackDns, routingMode, autoSyncRemote
        case allowInsecure, enableMux, muxConcurrency
        case directDomains, proxyDomains, blockedDomains, sortMode
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        dnsServer = try c.decodeIfPresent(String.self, forKey: .dnsServer) ?? "1.1.1.1"
        fallbackDns = try c.decodeIfPresent(String.self, forKey: .fallbackDns) ?? "8.8.8.8"
        routingMode = try c.decodeIfPresent(RoutingMode.self, forKey: .routingMode) ?? .bypassLan
        autoSyncRemote = try c.decodeIfPresent(Bool.self, forKey: .autoSyncRemote) ?? true
        allowInsecure = try c.decodeIfPresent(Bool.self, forKey: .allowInsecure) ?? false
        enableMux = try c.decodeIfPresent(Bool.self, forKey: .enableMux) ?? false
        muxConcurrency = try c.decodeIfPresent(Int.self, forKey: .muxConcurrency) ?? 8
        directDomains = try c.decodeIfPresent(String.self, forKey: .directDomains) ?? ""
        proxyDomains = try c.decodeIfPresent(String.self, forKey: .proxyDomains) ?? ""
        blockedDomains = try c.decodeIfPresent(String.self, forKey: .blockedDomains) ?? ""
        sortMode = try c.decodeIfPresent(ServerSortMode.self, forKey: .sortMode) ?? .manual
    }
}
