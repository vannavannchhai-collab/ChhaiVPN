import Foundation

struct VLESSParser {
    static func buildSingBoxConfig(from uriString: String, localPort: Int = 10808) throws -> String {
        let trimmed = uriString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.lowercased().hasPrefix("vless://"),
              let components = URLComponents(string: trimmed),
              let uuid = components.user,
              let host = components.host else {
            throw NSError(domain: "VLESSParser", code: 1, userInfo: [NSLocalizedDescriptionKey: "Invalid VLESS Link"])
        }

        let port = components.port ?? 443
        var params: [String: String] = [:]
        components.queryItems?.forEach { item in
            params[item.name.lowercased()] = item.value ?? ""
        }

        let security = params["security"] ?? "none"
        let network = params["type"] ?? "tcp"
        let sni = params["sni"] ?? params["host"] ?? host
        let fp = params["fp"] ?? "chrome"
        let path = params["path"] ?? "/"
        let wsHost = params["host"] ?? sni
        let pbk = params["pbk"] ?? ""
        let sid = params["sid"] ?? ""
        let flow = params["flow"] ?? ""

        var outbound: [String: Any] = [
            "type": "vless",
            "tag": "proxy",
            "server": host,
            "server_port": port,
            "uuid": uuid
        ]

        if !flow.isEmpty { outbound["flow"] = flow }

        if security == "tls" || security == "reality" {
            var tlsDict: [String: Any] = [
                "enabled": true,
                "server_name": sni,
                "utls": ["enabled": true, "fingerprint": fp]
            ]
            if security == "reality" {
                tlsDict["reality"] = ["enabled": true, "public_key": pbk, "short_id": sid]
            }
            outbound["tls"] = tlsDict
        }

        if network == "ws" {
            outbound["transport"] = ["type": "ws", "path": path, "headers": ["Host": wsHost]]
        } else if network == "grpc" {
            outbound["transport"] = ["type": "grpc", "service_name": params["servicename"] ?? ""]
        }

        let config: [String: Any] = [
            "log": ["level": "info", "timestamp": true],
            "inbounds": [["type": "mixed", "tag": "mixed-in", "listen": "127.0.0.1", "listen_port": localPort]],
            "outbounds": [outbound, ["type": "direct", "tag": "direct"]]
        ]

        let jsonData = try JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted, .withoutEscapingSlashes])
        return String(data: jsonData, encoding: .utf8) ?? "{}"
    }
}
