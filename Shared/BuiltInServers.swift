import Foundation

enum BuiltInServers {
    static let remoteConfigURL = "https://raw.githubusercontent.com/vannavannchhai-collab/servers/main/servers.txt"

    private static let defaultLinks = """
vless://00000000-0000-0000-0000-000000000000@your-domain.us.kg:443?encryption=none&security=tls&type=ws&host=your-domain.us.kg&sni=your-domain.us.kg&path=%2Fvless-ws#%F0%9F%87%B8%F0%9F%87%AC%20%E1%9E%9F%E1%9E%B7%E1%9E%84%E1%9F%92%E1%9E%A0%E1%9E%94%E1%9E%BB%E1%9E%9A%E1%9E%B8%20CF-CDN
"""

    static func getDefaultServers() -> [ServerProfile] {
        ConfigParser.parseMultiple(defaultLinks, markBuiltIn: true)
    }
}

enum ConfigParser {
    static func parseMultiple(_ rawText: String, markBuiltIn: Bool = false) -> [ServerProfile] {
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
            if let profile = parseSingle(line, markBuiltIn: markBuiltIn) {
                results.append(profile)
            }
        }
        return results
    }

    static func parseSingle(_ uri: String, markBuiltIn: Bool = false) -> ServerProfile? {
        let trimmed = uri.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix(LockedConfigCrypto.prefix) {
            return parseLocked(trimmed, markBuiltIn: markBuiltIn)
        } else if trimmed.hasPrefix("vless://") {
            return parseVless(trimmed, markBuiltIn: markBuiltIn)
        } else if trimmed.hasPrefix("trojan://") {
            return parseTrojan(trimmed, markBuiltIn: markBuiltIn)
        } else if trimmed.hasPrefix("vmess://") {
            return parseVmess(trimmed, markBuiltIn: markBuiltIn)
        } else if trimmed.hasPrefix("ss://") {
            return parseShadowsocks(trimmed, markBuiltIn: markBuiltIn)
        }
        return nil
    }

    private static func parseLocked(_ lockedUri: String, markBuiltIn: Bool) -> ServerProfile? {
        guard let payload = LockedConfigCrypto.decrypt(lockedUri),
              !payload.uri.hasPrefix(LockedConfigCrypto.prefix),
              var profile = parseSingle(payload.uri, markBuiltIn: markBuiltIn) else {
            return nil
        }
        profile.isLocked = true
        profile.expiresAt = payload.expiresAt
        profile.lockNote = payload.note
        profile.rawUri = lockedUri
        if let customName = payload.name?.trimmingCharacters(in: .whitespacesAndNewlines), !customName.isEmpty {
            profile.name = customName
        }
        return profile
    }

    private static func parseVless(_ uri: String, markBuiltIn: Bool) -> ServerProfile? {
        guard let url = URLComponents(string: uri),
              let uuid = url.user, !uuid.isEmpty,
              let host = url.host, !host.isEmpty else { return nil }
        let port = url.port ?? 443
        let query = Dictionary(uniqueKeysWithValues: (url.queryItems ?? []).map { ($0.name.lowercased(), $0.value ?? "") })
        let name = (url.fragment ?? "").removingPercentEncoding ?? "\(host):\(port)"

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
            isBuiltIn: markBuiltIn
        )
    }

    private static func parseTrojan(_ uri: String, markBuiltIn: Bool) -> ServerProfile? {
        guard let url = URLComponents(string: uri),
              let password = url.user, !password.isEmpty,
              let host = url.host, !host.isEmpty else { return nil }
        let port = url.port ?? 443
        let query = Dictionary(uniqueKeysWithValues: (url.queryItems ?? []).map { ($0.name.lowercased(), $0.value ?? "") })
        let name = (url.fragment ?? "").removingPercentEncoding ?? "\(host):\(port)"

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
            isBuiltIn: markBuiltIn
        )
    }

    private static func parseVmess(_ uri: String, markBuiltIn: Bool) -> ServerProfile? {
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
        return ServerProfile(
            id: stableId(from: uri),
            name: ps,
            protocolType: .vmess,
            address: add,
            port: port,
            uuidOrPassword: id,
            network: obj["net"] as? String ?? "tcp",
            security: obj["tls"] as? String ?? "none",
            sni: obj["sni"] as? String ?? (obj["host"] as? String ?? add),
            host: obj["host"] as? String ?? "",
            path: obj["path"] as? String ?? "/",
            flow: "",
            publicKey: "",
            shortId: "",
            fingerprint: obj["fp"] as? String ?? "chrome",
            rawUri: uri,
            latencyMs: nil,
            isBuiltIn: markBuiltIn
        )
    }

    private static func parseShadowsocks(_ uri: String, markBuiltIn: Bool) -> ServerProfile? {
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
            isBuiltIn: markBuiltIn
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
