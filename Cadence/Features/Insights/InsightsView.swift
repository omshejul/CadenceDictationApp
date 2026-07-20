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
            Divider()
            Text(
                "Time saved assumes speech at 130 words per minute and typing at 40 words per minute. Only confirmed local history contributes."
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
                    let count = model.history.filter { $0.appCategory == category }.reduce(0) {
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

    private var allWords: Int { model.history.reduce(0) { $0 + $1.wordCount } }
    private var wordsToday: Int {
        model.history.filter { Calendar.current.isDateInToday($0.createdAt) }.reduce(0) { $0 + $1.wordCount }
    }
    private var wordsThisWeek: Int {
        let cutoff = Date().addingTimeInterval(-7 * 86_400)
        return model.history.filter { $0.createdAt >= cutoff }.reduce(0) { $0 + $1.wordCount }
    }
    private var estimatedMinutesSaved: Int { Int((Double(allWords) / 40 - Double(allWords) / 130).rounded()) }
    private func metric(_ title: String, _ value: Int, _ unit: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value.formatted()).font(.system(size: 30, weight: .semibold, design: .rounded))
            Text("\(title) · \(unit)").foregroundStyle(.secondary)
        }
    }
}
