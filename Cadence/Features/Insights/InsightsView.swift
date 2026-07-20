import SwiftUI

struct InsightsView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            SectionHeader(title: "Insights", subtitle: "Calculated locally from content-free session totals.")
            HStack(spacing: 36) {
                metric("Today", wordsToday, "words")
                metric("This week", wordsThisWeek, "words")
                metric("All time", allWords, "words")
                metric("Time saved", estimatedMinutesSaved, "minutes")
            }
            HStack(spacing: 36) {
                metric("Average speed", averageWPM, "WPM")
                metric("Active days", activeDays, "days")
                metric("Current streak", currentStreak, "days")
                metric("Average insert", averageInsertionLatency, "ms")
            }
            Divider()
            Text("Cleanup actions").font(.headline)
            HStack(spacing: 30) {
                ForEach(CleanupActionCategory.allCases, id: \.self) { category in
                    metric(category.title, cleanupActions[category, default: 0], "actions")
                }
            }
            Divider()
            Text(
                "Time saved assumes speech at 130 words per minute and typing at 40 words per minute. Cleanup actions compare raw and final text locally. Only confirmed local history contributes."
            )
            .foregroundStyle(.secondary)
            if model.history.isEmpty {
                ContentUnavailableView(
                    "No usage yet", systemImage: "chart.line.uptrend.xyaxis",
                    description: Text("Insights appear after confirmed dictations.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(AppCategory.allCases, id: \.self) { category in
                    let count = confirmedHistory.filter { $0.appCategory == category }.reduce(0) {
                        $0 + $1.wordCount
                    }
                    HStack {
                        Text(category.title)
                        Spacer()
                        Text("\(count) words").foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var confirmedHistory: [DictationSession] { model.history.filter { $0.status == "inserted" } }
    private var allWords: Int { confirmedHistory.reduce(0) { $0 + $1.wordCount } }
    private var wordsToday: Int {
        confirmedHistory.filter { Calendar.current.isDateInToday($0.createdAt) }.reduce(0) {
            $0 + $1.wordCount
        }
    }
    private var wordsThisWeek: Int {
        let cutoff = Date().addingTimeInterval(-7 * 86_400)
        return confirmedHistory.filter { $0.createdAt >= cutoff }.reduce(0) { $0 + $1.wordCount }
    }
    private var estimatedMinutesSaved: Int { Int((Double(allWords) / 40 - Double(allWords) / 130).rounded()) }
    private var averageWPM: Int {
        let timed = confirmedHistory.filter { $0.durationSeconds > 0 }
        let seconds = timed.reduce(0) { $0 + $1.durationSeconds }
        guard seconds > 0 else { return 0 }
        return Int((Double(timed.reduce(0) { $0 + $1.wordCount }) / seconds * 60).rounded())
    }
    private var activeDays: Int {
        Set(confirmedHistory.map { Calendar.current.startOfDay(for: $0.createdAt) }).count
    }
    private var currentStreak: Int {
        let days = Set(confirmedHistory.map { Calendar.current.startOfDay(for: $0.createdAt) })
        var day = Calendar.current.startOfDay(for: Date())
        if !days.contains(day), let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: day),
            days.contains(yesterday)
        {
            day = yesterday
        }
        var count = 0
        while days.contains(day) {
            count += 1
            guard let previous = Calendar.current.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return count
    }
    private var averageInsertionLatency: Int {
        let values = confirmedHistory.compactMap(\.endToInsertMilliseconds)
        return values.isEmpty ? 0 : values.reduce(0, +) / values.count
    }
    private var cleanupActions: [CleanupActionCategory: Int] {
        CleanupActionAttribution.counts(
            sessions: confirmedHistory, personalization: model.personalization)
    }
    private func metric(_ title: String, _ value: Int, _ unit: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value.formatted()).font(.system(size: 30, weight: .semibold, design: .rounded))
            Text("\(title) · \(unit)").foregroundStyle(.secondary)
        }
    }
}
