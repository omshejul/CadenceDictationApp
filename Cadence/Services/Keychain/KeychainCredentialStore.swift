import Foundation
import Security

actor KeychainCredentialStore: CredentialStoring {
    private let service = "com.omshejul.cadence.openai"
    private let account = "api-key"

    func loadAPIKey() async throws -> SensitiveValue? {
        #if DEBUG
            if let developmentKey = ProcessInfo.processInfo.environment["OPENAI_API_KEY"]?
                .trimmingCharacters(in: .whitespacesAndNewlines), !developmentKey.isEmpty
            {
                return SensitiveValue(developmentKey)
            }
        #endif
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data,
            let value = String(data: data, encoding: .utf8)
        else { throw CadenceError.persistenceFailed(code: "KEYCHAIN-READ") }
        return SensitiveValue(value)
    }

    func saveAPIKey(_ value: SensitiveValue) async throws {
        let trimmed = value.withValue { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard !trimmed.isEmpty else { throw CadenceError.invalidCredential }
        let data = Data(trimmed.utf8)
        var add = baseQuery
        add[kSecValueData as String] = data
        let status = SecItemAdd(add as CFDictionary, nil)
        if status == errSecDuplicateItem {
            let update = [kSecValueData as String: data]
            guard SecItemUpdate(baseQuery as CFDictionary, update as CFDictionary) == errSecSuccess else {
                throw CadenceError.persistenceFailed(code: "KEYCHAIN-UPDATE")
            }
        } else if status != errSecSuccess {
            throw CadenceError.persistenceFailed(code: "KEYCHAIN-WRITE")
        }
    }

    func removeAPIKey() async throws {
        let status = SecItemDelete(baseQuery as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw CadenceError.persistenceFailed(code: "KEYCHAIN-DELETE")
        }
    }

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }
}
