import Foundation

struct DiagnosticsReport: Codable, Sendable {
    let generatedAt: Date
    let appVersion: String
    let macOSVersion: String
    let architecture: String
    let historyCount: Int
    let recoveryCount: Int
    let dictionaryCount: Int
    let snippetCount: Int
    let sessionStatusCounts: [String: Int]
    let insertionStrategyCounts: [String: Int]
    let appCategoryCounts: [String: Int]
    let errorCodeCounts: [String: Int]
    let retentionPolicy: String
    let contextEnabled: Bool
    let telemetryEnabled: Bool
    let note: String
}

enum DiagnosticsService {
    static func makeReport(
        sessions: [DictationSession],
        recoveryCount: Int,
        dictionaryCount: Int,
        snippetCount: Int,
        retentionPolicy: RetentionPolicy,
        contextEnabled: Bool
    ) throws -> Data {
        let report = DiagnosticsReport(
            generatedAt: Date(),
            appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
                ?? "unknown",
            macOSVersion: ProcessInfo.processInfo.operatingSystemVersionString,
            architecture: ProcessInfo.processInfo.environment["PROCESSOR_ARCHITECTURE"] ?? "arm64",
            historyCount: sessions.count,
            recoveryCount: recoveryCount,
            dictionaryCount: dictionaryCount,
            snippetCount: snippetCount,
            sessionStatusCounts: counts(sessions.map(\.status)),
            insertionStrategyCounts: counts(sessions.compactMap { $0.insertionStrategy?.rawValue }),
            appCategoryCounts: counts(sessions.map { $0.appCategory.rawValue }),
            errorCodeCounts: counts(sessions.compactMap(\.errorCode)),
            retentionPolicy: retentionPolicy.rawValue,
            contextEnabled: contextEnabled,
            telemetryEnabled: false,
            note:
                "This report intentionally excludes audio, transcripts, context, clipboard data, API keys, dictionary values, snippet values, URLs, filenames, and window titles."
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(report)
    }

    private static func counts(_ values: [String]) -> [String: Int] {
        values.reduce(into: [:]) { $0[$1, default: 0] += 1 }
    }
}
