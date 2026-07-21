import SwiftUI

@MainActor
final class HubNavigation: ObservableObject {
    @Published var section = HubSection.home
}

enum HubSection: String, CaseIterable, Identifiable {
    case home = "Dictate"
    case settings = "Settings"

    var id: Self { self }
    var shortcut: Int { Self.allCases.firstIndex(of: self)! + 1 }

    var icon: String {
        switch self {
        case .home: "waveform"
        case .settings: "gearshape"
        }
    }
}

struct HubView: View {
    @EnvironmentObject private var navigation: HubNavigation

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Divider()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(24)
        }
        .background(CadenceTheme.windowSurface.ignoresSafeArea())
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            Button {
                navigation.section = .home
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

            ForEach([HubSection.settings]) { item in
                Button {
                    navigation.section = item
                } label: {
                    Image(systemName: item.icon)
                        .frame(width: 30, height: 30)
                        .background(
                            navigation.section == item ? CadenceTheme.controlSurface : Color.clear,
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
        switch navigation.section {
        case .home: HomeView()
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
