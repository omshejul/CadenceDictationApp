import XCTest

@testable import Cadence

final class DiagnosticsServiceTests: XCTestCase {
    func testFR020DiagnosticsAreContentFreeAndTelemetryIsOff() throws {
        let secret = "do not include this private transcript"
        let sessions = [
            DictationSession(
                id: UUID(), createdAt: Date(), completedAt: Date(), durationSeconds: 2,
                language: "en", appCategory: .email, bundleID: "private.bundle",
                rawText: secret, finalText: secret, insertionStrategy: .paste,
                status: "inserted", errorCode: "CAD-TEST-001", endToInsertMilliseconds: 50)
        ]
        let data = try DiagnosticsService.makeReport(
            sessions: sessions,
            recoveryCount: 2,
            dictionaryCount: 3,
            snippetCount: 4,
            retentionPolicy: .twentyFourHours,
            contextEnabled: true
        )
        let text = try XCTUnwrap(String(data: data, encoding: .utf8))
        let report = try JSONDecoder.iso8601.decode(DiagnosticsReport.self, from: data)

        XCTAssertEqual(report.historyCount, 1)
        XCTAssertEqual(report.recoveryCount, 2)
        XCTAssertEqual(report.retentionPolicy, RetentionPolicy.twentyFourHours.rawValue)
        XCTAssertFalse(report.telemetryEnabled)
        XCTAssertEqual(report.sessionStatusCounts, ["inserted": 1])
        XCTAssertEqual(report.insertionStrategyCounts, ["paste": 1])
        XCTAssertEqual(report.appCategoryCounts, ["email": 1])
        XCTAssertEqual(report.errorCodeCounts, ["CAD-TEST-001": 1])
        XCTAssertFalse(text.contains(secret))
        XCTAssertFalse(text.contains("private.bundle"))
        for forbiddenKey in ["transcript", "rawText", "finalText", "apiKey", "clipboard", "windowTitle"] {
            XCTAssertFalse(text.contains("\"\(forbiddenKey)\""))
        }
    }
}

extension JSONDecoder {
    fileprivate static var iso8601: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
