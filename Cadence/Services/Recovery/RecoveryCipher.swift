import CryptoKit
import Foundation
import Security

struct RecoveryCipher: Sendable {
    private static let service = "com.omshejul.cadence.recovery"
    private static let account = "content-key-v1"
    private let key: SymmetricKey

    init(keyData: Data) throws {
        guard keyData.count == 32 else { throw CadenceError.persistenceFailed(code: "RECOVERY-KEY-SIZE") }
        key = SymmetricKey(data: keyData)
    }

    static func ephemeral() -> RecoveryCipher {
        RecoveryCipher(key: SymmetricKey(size: .bits256))
    }

    static func persistent() throws -> RecoveryCipher {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data { return try RecoveryCipher(keyData: data) }
        guard status == errSecItemNotFound else {
            throw CadenceError.persistenceFailed(code: "RECOVERY-KEY-READ")
        }
        let key = SymmetricKey(size: .bits256)
        let data = key.withUnsafeBytes { Data($0) }
        var add = baseQuery
        add[kSecValueData as String] = data
        let addStatus = SecItemAdd(add as CFDictionary, nil)
        if addStatus == errSecDuplicateItem { return try persistent() }
        guard addStatus == errSecSuccess else {
            throw CadenceError.persistenceFailed(code: "RECOVERY-KEY-WRITE")
        }
        return RecoveryCipher(key: key)
    }

    func encrypt(_ plaintext: String) throws -> String {
        let box = try ChaChaPoly.seal(Data(plaintext.utf8), using: key)
        return "enc:v1:" + box.combined.base64EncodedString()
    }

    func decrypt(_ payload: String) throws -> String {
        guard payload.hasPrefix("enc:v1:") else { return payload }
        guard let combined = Data(base64Encoded: String(payload.dropFirst(7))) else {
            throw CadenceError.persistenceFailed(code: "RECOVERY-DECODE")
        }
        let box = try ChaChaPoly.SealedBox(combined: combined)
        let data = try ChaChaPoly.open(box, using: key)
        guard let plaintext = String(data: data, encoding: .utf8) else {
            throw CadenceError.persistenceFailed(code: "RECOVERY-UTF8")
        }
        return plaintext
    }

    private init(key: SymmetricKey) { self.key = key }

    private static var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
    }
}
