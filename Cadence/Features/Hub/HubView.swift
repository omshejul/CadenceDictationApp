import SwiftUI

enum HubSection: String, CaseIterable, Identifiable {
    case home = "Dictate"
    case history = "History"
    case settings = "Settings"

    var id: Self { self }
    var shortcut: Int { Self.allCases.firstIndex(of: self)! + 1 }

    var icon: String {
        switch self {
        case .home: "waveform"
        case .history: "clock.arrow.circlepath"
        case .settings: "gearshape"
        }
    }
}

struct HubView: View {
    @State private var section = HubSection.home

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Divider()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(24)
        }
        .background(CadenceTheme.windowSurface.ignoresSafeArea())
        .onReceive(NotificationCenter.default.publisher(for: .cadenceSelectHubSection)) { note in
            guard let name = note.object as? String, let value = HubSection(rawValue: name) else { return }
            section = value
        }
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            Button {
                section = .home
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "waveform")
                        .foregroundStyle(.white)
                        .frame(width: 26, height: 26)
                        .background(CadenceTheme.accent, in: RoundedRectangle(cornerRadius: 7))
                    Text("Cadence").fontWeight(.semibold)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dictate, Command 1")

            Spacer()

            ForEach([HubSection.history, .settings]) { item in
                Button {
                    section = item
                } label: {
                    Image(systemName: item.icon)
                        .frame(width: 30, height: 30)
                        .background(
                            section == item ? CadenceTheme.controlSurface : Color.clear,
                            in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .help(item.rawValue)
                .accessibilityLabel("\(item.rawValue), Command \(item.shortcut)")
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
    }

    @ViewBuilder private var content: some View {
        switch section {
        case .home: HomeView()
        case .history: HistoryView()
        case .settings: SettingsView()
        }
    }
}

struct SectionHeader: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.title2.weight(.semibold))
            if let subtitle { Text(subtitle).font(.subheadline).foregroundStyle(.secondary) }
        }
        .padding(.bottom, 10)
    }
}
