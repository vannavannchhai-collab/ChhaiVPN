import Foundation

enum XrayConfigBuilder {
    static func buildJSON(profile: ServerProfile, settings: AppSettings) -> String {
        var outbound: [String: Any] = ["tag": "proxy"]

        switch profile.protocolType {
        case .vless:
            outbound["protocol"] = "vless"
            var user: [String: Any] = [
                "id": profile.uuidOrPassword,
                "encryption": "none"
            ]
            if !profile.flow.isEmpty { user["flow"] = profile.flow }
            outbound["settings"] = [
                "vnext": [[
                    "address": profile.address,
                    "port": profile.port,
                    "users": [user]
                ]]
            ]
        case .vmess:
            outbound["protocol"] = "vmess"
            outbound["settings"] = [
                "vnext": [[
                    "address": profile.address,
                    "port": profile.port,
                    "users": [[
                        "id": profile.uuidOrPassword,
                        "alterId": 0,
                        "security": "auto"
                    ]]
                ]]
            ]
        case .trojan:
            outbound["protocol"] = "trojan"
            outbound["settings"] = [
                "servers": [[
                    "address": profile.address,
                    "port": profile.port,
                    "password": profile.uuidOrPassword
                ]]
            ]
        case .shadowsocks:
            outbound["protocol"] = "shadowsocks"
            let parts = profile.uuidOrPassword.split(separator: ":", maxSplits: 1).map(String.init)
            let method = parts.first ?? "aes-256-gcm"
            let pass = parts.count > 1 ? parts[1] : ""
            outbound["settings"] = [
                "servers": [[
                    "address": profile.address,
                    "port": profile.port,
                    "method": method,
                    "password": pass
                ]]
            ]
        }

        var streamSettings: [String: Any] = [
            "network": profile.network,
            "security": profile.security
        ]
        if profile.security == "tls" {
            streamSettings["tlsSettings"] = [
                "serverName": profile.sni.isEmpty ? profile.address : profile.sni,
                "fingerprint": profile.fingerprint.isEmpty ? "chrome" : profile.fingerprint,
                "allowInsecure": false
            ]
        } else if profile.security == "reality" {
            streamSettings["realitySettings"] = [
                "serverName": profile.sni.isEmpty ? profile.address : profile.sni,
                "fingerprint": profile.fingerprint.isEmpty ? "chrome" : profile.fingerprint,
                "publicKey": profile.publicKey,
                "shortId": profile.shortId
            ]
        }

        if profile.network == "ws" {
            var ws: [String: Any] = ["path": profile.path.isEmpty ? "/" : profile.path]
            let hostHeader = profile.host.isEmpty ? profile.sni : profile.host
            if !hostHeader.isEmpty {
                ws["headers"] = ["Host": hostHeader]
            }
            streamSettings["wsSettings"] = ws
        } else if profile.network == "grpc" {
            streamSettings["grpcSettings"] = [
                "serviceName": profile.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            ]
        }
        outbound["streamSettings"] = streamSettings

        var rules: [[String: Any]] = []
        if settings.routingMode == .bypassLan {
            rules.append([
                "type": "field",
                "ip": ["10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "127.0.0.0/8", "fc00::/7"],
                "outboundTag": "direct"
            ])
        }
        rules.append([
            "type": "field",
            "network": "tcp,udp",
            "outboundTag": "proxy"
        ])

        let root: [String: Any] = [
            "log": ["loglevel": "warning"],
            "dns": ["servers": [settings.dnsServer, settings.fallbackDns]],
            "inbounds": [[
                "tag": "tun-in",
                "protocol": "tun",
                "settings": [
                    "name": "tun0",
                    "MTU": 1500
                ],
                "sniffing": [
                    "enabled": true,
                    "destOverride": ["http", "tls", "quic"]
                ]
            ]],
            "outbounds": [
                outbound,
                ["tag": "direct", "protocol": "freedom"],
                ["tag": "block", "protocol": "blackhole"]
            ],
            "routing": [
                "domainStrategy": "IPIfNonMatch",
                "rules": rules
            ]
        ]

        guard let data = try? JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted]),
              let json = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return json
    }
}
