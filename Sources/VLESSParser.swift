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
}

struct VLESSParser {
    static func parseMetadata(from uri: String) throws -> ServerConfig {
        let trimmed = uri.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.lowercased().hasPrefix("vless://"),
              let url = URL(string: trimmed),
              let host = url.host else {
            throw NSError(domain: "ChhaiVPN", code: 1, userInfo: [NSLocalizedDescriptionKey: "Invalid VLESS URI format"])
        }
        let port = url.port ?? 443
        var queryDict: [String: String] = [:]
        if let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
           let items = components.queryItems {
            for item in items {
                queryDict[item.name] = item.value ?? ""
            }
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

    static func buildSingBoxConfig(from uri: String, localPort: Int = 10808) throws -> String {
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
            for item in items {
                queryDict[item.name] = item.value ?? ""
            }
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

        if !flow.isEmpty {
            outbound["flow"] = flow
        }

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
                tlsConfig["reality"] = [
                    "enabled": true,
                    "public_key": pbk,
                    "short_id": sid
                ]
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

        let config: [String: Any] = [
            "log": ["level": "info"],
            "inbounds": [
                [
                    "type": "mixed",
                    "tag": "mixed-in",
                    "listen": "127.0.0.1",
                    "listen_port": localPort
                ]
            ],
            "outbounds": [
                outbound,
                ["type": "direct", "tag": "direct"]
            ]
        ]

        let jsonData = try JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted])
        return String(data: jsonData, encoding: .utf8) ?? "{}"
    }
}
