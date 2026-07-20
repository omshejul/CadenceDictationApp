import SwiftUI

enum HubSection: String, CaseIterable, Identifiable {
    case home = "Home"
    case history = "History"
    case scratchpad = "Scratchpad"
    case dictionary = "Dictionary"
    case snippets = "Snippets"
    case styles = "Styles"
    case transforms = "Transforms"
    case insights = "Insights"
    case settings = "Settings"

    var id: Self { self }
    var icon: String {
        switch self {
        case .home: "house"
        case .history: "clock.arrow.circlepath"
        case .scratchpad: "square.and.pencil"
        case .dictionary: "text.book.closed"
        case .snippets: "text.badge.plus"
        case .styles: "paintbrush"
        case .transforms: "wand.and.stars"
        case .insights: "chart.line.uptrend.xyaxis"
        case .settings: "gearshape"
        }
    }
}

struct HubView: View {
    @State private var selection = HubSection.home

    var body: some View {
        NavigationSplitView {
            List(HubSection.allCases, selection: $selection) { section in
                Label(section.rawValue, systemImage: section.icon).tag(section)
            }
            .navigationTitle("Cadence")
            .frame(minWidth: 190)
        } detail: {
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(28)
        }
        .onReceive(NotificationCenter.default.publisher(for: .cadenceOpenScratchpad)) { _ in
            selection = .scratchpad
        }
    }

    @ViewBuilder private var detail: some View {
        switch selection {
        case .home: HomeView()
        case .history: HistoryView()
        case .scratchpad: ScratchpadView()
        case .dictionary: DictionaryView()
        case .snippets: SnippetsView()
        case .styles: StylesView()
        case .transforms: TransformsView()
        case .insights: InsightsView()
        case .settings: SettingsView()
        }
    }
}

struct SectionHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.largeTitle.weight(.semibold))
            Text(subtitle).foregroundStyle(.secondary)
        }
        .padding(.bottom, 18)
    }
}
