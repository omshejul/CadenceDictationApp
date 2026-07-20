import Foundation

enum SecretLikeDetector {
    private static let patterns = [
        #"(?i)-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----"#,
        #"(?i)\b(?:api[_ -]?key|password|passwd|secret|token)\s*[:=]\s*\S{6,}"#,
        #"\bsk-[A-Za-z0-9_-]{16,}\b"#,
        #"(?i)\bBearer\s+[A-Za-z0-9._~+/-]{16,}=*"#,
        #"\b(?:\d[ -]*?){13,19}\b"#,
    ]

    static func containsSecretLikeValue(_ text: String) -> Bool {
        patterns.contains { text.range(of: $0, options: .regularExpression) != nil }
    }
}
