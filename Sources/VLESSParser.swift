import Foundation

struct ServerConfig: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var rawURI: String
    var address: String
    var port: Int
    var protocolType: String = "VLESS"
    var network: String = "tcp"
    var security: String = "none"
    var pingMs: Int? = nil
    var groupName: String = "Default"
}

struct VLESSParser {
    static func parseMultiple(from text: String, groupName: String = "Default") -> [ServerConfig] {
        var rawText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !rawText.lowercased().contains("vless://"),
           let data = Data(base64Encoded: padBase64(rawText)),
           let decoded = String(data: data, encoding: .utf8) {
            rawText = decoded
        }
        let lines = rawText.components(separatedBy: .newlines)
        var results: [ServerConfig] = []
        for line in lines {
            let clean = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if clean.lowercased().hasPrefix("vless://"),
               var cfg = try? parseMetadata(from: clean) {
                cfg.groupName = groupName
                results.append(cfg)
            }
        }
        return results
    }

    private static func padBase64(_ str: String) -> String {
        let cleaned = str.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        let rem = cleaned.count % 4
        return rem > 0 ? cleaned + String(repeating: "=", count: 4 - rem) : cleaned
    }

    static func parseMetadata(from uri: String) throws -> ServerConfig {
        let trimmed = uri.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.lowercased().hasPrefix("vless://"),
              let url = URL(string: trimmed),
              let host = url.host else {
            throw NSError(domain: "ChhaiVPN", code: 1, userInfo: [NSLocalizedDescriptionKey: "Invalid VLESS URI"])
        }
        let port = url.port ?? 443
        var queryDict: [String: String] = [:]
        if let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
           let items = components.queryItems {
            for item in items { queryDict[item.name] = item.value ?? "" }
        }
        let remark = url.fragment?.removingPercentEncoding ?? "\(host):\(port)"
        let network = queryDict["type"] ?? "tcp"
        let security = queryDict["security"] ?? "none"
        return ServerConfig(
            name: remark.isEmpty ? "\(host):\(port)" : remark,
            rawURI: trimmed,
            address: host,
            port: port,
            network: network.uppercased(),
            security: security.uppercased()
        )
    }

    static func buildSingBoxConfig(from uri: String, routingMode: String = "Global", useTun: Bool = true) throws -> String {
        let trimmed = uri.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.lowercased().hasPrefix("vless://"),
              let url = URL(string: trimmed),
              let uuid = url.user,
              let host = url.host else {
            throw NSError(domain: "ChhaiVPN", code: 1, userInfo: [NSLocalizedDescriptionKey: "Invalid VLESS URI"])
        }

        let port = url.port ?? 443
        var queryDict: [String: String] = [:]
        if let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
           let items = components.queryItems {
            for item in items { queryDict[item.name] = item.value ?? "" }
        }

        let security = queryDict["security"] ?? "none"
        let network = queryDict["type"] ?? "tcp"
        let sni = queryDict["sni"] ?? queryDict["host"] ?? host
        let path = queryDict["path"] ?? "/"
        let wsHost = queryDict["host"] ?? sni
        let flow = queryDict["flow"] ?? ""
        let fp = queryDict["fp"] ?? "chrome"
        let pbk = queryDict["pbk"] ?? ""
        let sid = queryDict["sid"] ?? ""

        var outbound: [String: Any] = [
            "type": "vless",
            "tag": "proxy",
            "server": host,
            "server_port": port,
            "uuid": uuid
        ]
        if !flow.isEmpty { outbound["flow"] = flow }

        if security == "tls" || security == "reality" {
            var tlsConfig: [String: Any] = [
                "enabled": true,
                "server_name": sni,
                "insecure": true
            ]
            if !fp.isEmpty {
                tlsConfig["utls"] = ["enabled": true, "fingerprint": fp]
            }
            if security == "reality" {
                tlsConfig["reality"] = ["enabled": true, "public_key": pbk, "short_id": sid]
            }
            outbound["tls"] = tlsConfig
        }

        if network == "ws" {
            outbound["transport"] = [
                "type": "ws",
                "path": path,
                "headers": ["Host": wsHost]
            ]
        } else if network == "grpc" {
            outbound["transport"] = [
                "type": "grpc",
                "service_name": queryDict["serviceName"] ?? ""
            ]
        }

        var inbounds: [[String: Any]] = [
            [
                "type": "mixed",
                "tag": "mixed-in",
                "listen": "127.0.0.1",
                "listen_port": 10808
            ]
        ]

        if useTun {
            inbounds.insert([
                "type": "tun",
                "tag": "tun-in",
                "inet4_address": "172.19.0.1/30",
                "mtu": 4096,
                "auto_route": true,
                "strict_route": true,
                "stack": "gvisor",
                "sniff": true
            ], at: 0)
        }

        var rules: [[String: Any]] = [
            ["protocol": "dns", "outbound": "dns-out"],
            ["ip_is_private": true, "outbound": "direct"]
        ]
        if routingMode == "Rule" {
            rules.append(["domain_suffix": [".kh"], "outbound": "direct"])
        }

        let config: [String: Any] = [
            "log": ["level": "info"],
            "dns": [
                "servers": [
                    ["tag": "remote-dns", "address": "https://1.1.1.1/dns-query", "detour": "proxy"],
                    ["tag": "local-dns", "address": "1.1.1.1", "detour": "direct"]
                ],
                "rules": [
                    ["outbound": "any", "server": "local-dns"]
                ],
                "final": "remote-dns"
            ],
            "inbounds": inbounds,
            "outbounds": [
                outbound,
                ["type": "direct", "tag": "direct"],
                ["type": "dns", "tag": "dns-out"]
            ],
            "route": [
                "auto_detect_interface": true,
                "rules": rules,
                "final": "proxy"
            ]
        ]

        let jsonData = try JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted])
        return String(data: jsonData, encoding: .utf8) ?? "{}"
    }
}
