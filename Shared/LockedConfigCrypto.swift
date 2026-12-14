import CryptoKit
import Foundation

struct LockedConfigPayload: Codable {
    let uri: String
    let name: String?
    let expiresAt: TimeInterval?
    let note: String?
}

enum LockedConfigCrypto {
    static let prefix = "chhaivpn://locked/"

    private static let key: SymmetricKey = {
        let seed = "ChhaiVPN-Lock-v1-Key-2026-Vannchhai".data(using: .utf8)!
        let digest = SHA256.hash(data: seed)
        return SymmetricKey(data: digest)
    }()

    static func encrypt(_ payload: LockedConfigPayload) -> String? {
        guard let jsonData = try? JSONEncoder().encode(payload),
              let sealed = try? AES.GCM.seal(jsonData, using: key),
              let combined = sealed.combined else {
            return nil
        }
        let b64 = combined.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return "\(prefix)\(b64)"
    }

    static func decrypt(_ lockedUri: String) -> LockedConfigPayload? {
        let trimmed = lockedUri.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix(prefix) else { return nil }
        var b64 = String(trimmed.dropFirst(prefix.count))
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let rem = b64.count % 4
        if rem > 0 { b64 += String(repeating: "=", count: 4 - rem) }
        guard let data = Data(base64Encoded: b64),
              let box = try? AES.GCM.SealedBox(combined: data),
              let plain = try? AES.GCM.open(box, using: key),
              let payload = try? JSONDecoder().decode(LockedConfigPayload.self, from: plain) else {
            return nil
        }
        return payload
    }
}
