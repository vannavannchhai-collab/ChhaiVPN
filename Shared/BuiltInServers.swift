import Foundation

enum BuiltInServers {
    static let remoteConfigURL = "https://raw.githubusercontent.com/vannavannchhai-collab/servers/main/servers.txt"

    private static let defaultLinks = """
vless://00000000-0000-0000-0000-000000000000@your-domain.us.kg:443?encryption=none&security=tls&type=ws&host=your-domain.us.kg&sni=your-domain.us.kg&path=%2Fvless-ws#%F0%9F%87%B8%F0%9F%87%AC%20%E1%9E%9F%E1%9E%B7%E1%9E%84%E1%9F%92%E1%9E%A0%E1%9E%94%E1%9E%BB%E1%9E%9A%E1%9E%B8%20CF-CDN
"""

    static func getDefaultServers() -> [ServerProfile] {
        ConfigParser.parseMultiple(defaultLinks, markBuiltIn: true, subscriptionId: "official_default")
    }
}

enum ConfigParser {
    static func parseMultiple(_ rawText: String, markBuiltIn: Bool = false, subscriptionId: String? = nil) -> [ServerProfile] {
        var text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.contains("://"),
           let decoded = decodeBase64(text),
           decoded.contains("://") {
            text = decoded
        }

        let lines = text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") }

        var results: [ServerProfile] = []
        for line in lines {
            if let profile = parseSingle(line, markBuiltIn: markBuiltIn, subscriptionId: subscriptionId) {
                results.append(profile)
            }
        }
        return results
    }

    static func parseSingle(_ uri: String, markBuiltIn: Bool = false, subscriptionId: String? = nil) -> ServerProfile? {
        let trimmed = uri.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("vless://") {
            return parseVless(trimmed, markBuiltIn: markBuiltIn, subscriptionId: subscriptionId)
        } else if trimmed.hasPrefix("trojan://") {
            return parseTrojan(trimmed, markBuiltIn: markBuiltIn, subscriptionId: subscriptionId)
        } else if trimmed.hasPrefix("vmess://") {
            return parseVmess(trimmed, markBuiltIn: markBuiltIn, subscriptionId: subscriptionId)
        } else if trimmed.hasPrefix("ss://") {
            return parseShadowsocks(trimmed, markBuiltIn: markBuiltIn, subscriptionId: subscriptionId)
        }
        return nil
    }

    static func buildUri(from profile: ServerProfile) -> String {
        let encodedName = profile.name.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed) ?? profile.name
        switch profile.protocolType {
        case .vless:
            var comps = URLComponents()
            comps.scheme = "vless"
            comps.user = profile.uuidOrPassword
            comps.host = profile.address
            comps.port = profile.port
            var items: [URLQueryItem] = [
                URLQueryItem(name: "encryption", value: "none"),
                URLQueryItem(name: "security", value: profile.security),
                URLQueryItem(name: "type", value: profile.network)
            ]
            if !profile.sni.isEmpty { items.append(URLQueryItem(name: "sni", value: profile.sni)) }
            if !profile.host.isEmpty { items.append(URLQueryItem(name: "host", value: profile.host)) }
            if !profile.path.isEmpty { items.append(URLQueryItem(name: "path", value: profile.path)) }
            if !profile.flow.isEmpty { items.append(URLQueryItem(name: "flow", value: profile.flow)) }
            if !profile.publicKey.isEmpty { items.append(URLQueryItem(name: "pbk", value: profile.publicKey)) }
            if !profile.shortId.isEmpty { items.append(URLQueryItem(name: "sid", value: profile.shortId)) }
            if !profile.fingerprint.isEmpty { items.append(URLQueryItem(name: "fp", value: profile.fingerprint)) }
            if profile.allowInsecure { items.append(URLQueryItem(name: "allowInsecure", value: "1")) }
            comps.queryItems = items
            let base = comps.string ?? profile.rawUri
            return "\(base)#\(encodedName)"

        case .trojan:
            var comps = URLComponents()
            comps.scheme = "trojan"
            comps.user = profile.uuidOrPassword
            comps.host = profile.address
            comps.port = profile.port
            var items: [URLQueryItem] = [
                URLQueryItem(name: "security", value: profile.security),
                URLQueryItem(name: "type", value: profile.network)
            ]
            if !profile.sni.isEmpty { items.append(URLQueryItem(name: "sni", value: profile.sni)) }
            if !profile.host.isEmpty { items.append(URLQueryItem(name: "host", value: profile.host)) }
            if !profile.path.isEmpty { items.append(URLQueryItem(name: "path", value: profile.path)) }
            if !profile.fingerprint.isEmpty { items.append(URLQueryItem(name: "fp", value: profile.fingerprint)) }
            if profile.allowInsecure { items.append(URLQueryItem(name: "allowInsecure", value: "1")) }
            comps.queryItems = items
            let base = comps.string ?? profile.rawUri
            return "\(base)#\(encodedName)"

        case .vmess:
            let obj: [String: Any] = [
                "v": "2",
                "ps": profile.name,
                "add": profile.address,
                "port": String(profile.port),
                "id": profile.uuidOrPassword,
                "aid": "0",
                "net": profile.network,
                "type": "none",
                "host": profile.host,
                "path": profile.path,
                "tls": profile.security == "tls" ? "tls" : "",
                "sni": profile.sni,
                "fp": profile.fingerprint
            ]
            if let data = try? JSONSerialization.data(withJSONObject: obj) {
                return "vmess://\(data.base64EncodedString())"
            }
            return profile.rawUri

        case .shadowsocks:
            let cred = Data(profile.uuidOrPassword.utf8).base64EncodedString()
            return "ss://\(cred)@\(profile.address):\(profile.port)#\(encodedName)"
        }
    }

    private static func parseVless(_ uri: String, markBuiltIn: Bool, subscriptionId: String?) -> ServerProfile? {
        guard let url = URLComponents(string: uri),
              let uuid = url.user, !uuid.isEmpty,
              let host = url.host, !host.isEmpty else { return nil }
        let port = url.port ?? 443
        let query = Dictionary(uniqueKeysWithValues: (url.queryItems ?? []).map { ($0.name.lowercased(), $0.value ?? "") })
        let name = (url.fragment ?? "").removingPercentEncoding ?? "\(host):\(port)"
        let insecure = (query["allowinsecure"] == "1" || query["allowinsecure"]?.lowercased() == "true")

        return ServerProfile(
            id: stableId(from: uri),
            name: name.isEmpty ? "\(host):\(port)" : name,
            protocolType: .vless,
            address: host,
            port: port,
            uuidOrPassword: uuid,
            network: query["type"] ?? "tcp",
            security: query["security"] ?? "none",
            sni: query["sni"] ?? query["host"] ?? host,
            host: query["host"] ?? "",
            path: query["path"] ?? "/",
            flow: query["flow"] ?? "",
            publicKey: query["pbk"] ?? "",
            shortId: query["sid"] ?? "",
            fingerprint: query["fp"] ?? "chrome",
            rawUri: uri,
            latencyMs: nil,
            isBuiltIn: markBuiltIn,
            subscriptionId: subscriptionId,
            allowInsecure: insecure
        )
    }

    private static func parseTrojan(_ uri: String, markBuiltIn: Bool, subscriptionId: String?) -> ServerProfile? {
        guard let url = URLComponents(string: uri),
              let password = url.user, !password.isEmpty,
              let host = url.host, !host.isEmpty else { return nil }
        let port = url.port ?? 443
        let query = Dictionary(uniqueKeysWithValues: (url.queryItems ?? []).map { ($0.name.lowercased(), $0.value ?? "") })
        let name = (url.fragment ?? "").removingPercentEncoding ?? "\(host):\(port)"
        let insecure = (query["allowinsecure"] == "1" || query["allowinsecure"]?.lowercased() == "true")

        return ServerProfile(
            id: stableId(from: uri),
            name: name.isEmpty ? "\(host):\(port)" : name,
            protocolType: .trojan,
            address: host,
            port: port,
            uuidOrPassword: password,
            network: query["type"] ?? "tcp",
            security: query["security"] ?? "tls",
            sni: query["sni"] ?? host,
            host: query["host"] ?? "",
            path: query["path"] ?? "/",
            flow: "",
            publicKey: "",
            shortId: "",
            fingerprint: query["fp"] ?? "chrome",
            rawUri: uri,
            latencyMs: nil,
            isBuiltIn: markBuiltIn,
            subscriptionId: subscriptionId,
            allowInsecure: insecure
        )
    }

    private static func parseVmess(_ uri: String, markBuiltIn: Bool, subscriptionId: String?) -> ServerProfile? {
        let encoded = String(uri.dropFirst("vmess://".count))
        guard let jsonStr = decodeBase64(encoded),
              let data = jsonStr.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let add = obj["add"] as? String ?? ""
        let id = obj["id"] as? String ?? ""
        guard !add.isEmpty, !id.isEmpty else { return nil }
        let port: Int
        if let p = obj["port"] as? Int { port = p }
        else if let ps = obj["port"] as? String, let p = Int(ps) { port = p }
        else { port = 443 }

        let ps = (obj["ps"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "\(add):\(port)"
        let tlsRaw = obj["tls"] as? String ?? ""
        return ServerProfile(
            id: stableId(from: uri),
            name: ps,
            protocolType: .vmess,
            address: add,
            port: port,
            uuidOrPassword: id,
            network: obj["net"] as? String ?? "tcp",
            security: tlsRaw.isEmpty ? "none" : tlsRaw,
            sni: obj["sni"] as? String ?? (obj["host"] as? String ?? add),
            host: obj["host"] as? String ?? "",
            path: obj["path"] as? String ?? "/",
            flow: "",
            publicKey: "",
            shortId: "",
            fingerprint: obj["fp"] as? String ?? "chrome",
            rawUri: uri,
            latencyMs: nil,
            isBuiltIn: markBuiltIn,
            subscriptionId: subscriptionId,
            allowInsecure: false
        )
    }

    private static func parseShadowsocks(_ uri: String, markBuiltIn: Bool, subscriptionId: String?) -> ServerProfile? {
        guard let url = URLComponents(string: uri),
              let host = url.host, !host.isEmpty else { return nil }
        let port = url.port ?? 8388
        var method = "aes-256-gcm"
        var password = url.password ?? ""
        if let user = url.user, !user.isEmpty {
            if let decoded = decodeBase64(user), decoded.contains(":") {
                let parts = decoded.split(separator: ":", maxSplits: 1).map(String.init)
                method = parts[0]
                password = parts.count > 1 ? parts[1] : ""
            } else {
                method = user
            }
        }
        let name = (url.fragment ?? "").removingPercentEncoding ?? "\(host):\(port)"
        return ServerProfile(
            id: stableId(from: uri),
            name: name.isEmpty ? "\(host):\(port)" : name,
            protocolType: .shadowsocks,
            address: host,
            port: port,
            uuidOrPassword: "\(method):\(password)",
            network: "tcp",
            security: "none",
            sni: "",
            host: "",
            path: "/",
            flow: "",
            publicKey: "",
            shortId: "",
            fingerprint: "",
            rawUri: uri,
            latencyMs: nil,
            isBuiltIn: markBuiltIn,
            subscriptionId: subscriptionId,
            allowInsecure: false
        )
    }

    private static func decodeBase64(_ str: String) -> String? {
        var b64 = str.replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let rem = b64.count % 4
        if rem > 0 { b64 += String(repeating: "=", count: 4 - rem) }
        guard let data = Data(base64Encoded: b64) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func stableId(from uri: String) -> String {
        var hash: UInt64 = 5381
        for byte in uri.utf8 {
            hash = ((hash << 5) &+ hash) &+ UInt64(byte)
        }
        return String(hash, radix: 16)
    }
}
