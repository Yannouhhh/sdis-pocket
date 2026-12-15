import SwiftUI

struct RootView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Group {
            if model.profileEntity.onboarded {
                TabView {
                    DashboardView()
                        .tabItem { Label("Aujourd'hui", systemImage: "heart.text.square.fill") }
                    ProgramView()
                        .tabItem { Label("Programme", systemImage: "calendar") }
                    ProgressTabView()
                        .tabItem { Label("Progrès", systemImage: "chart.line.uptrend.xyaxis") }
                    ShiftsView()
                        .tabItem { Label("Gardes", systemImage: "flame.fill") }
                    SettingsView()
                        .tabItem { Label("Profil", systemImage: "person.crop.circle") }
                }
                .fullScreenCover(item: $model.activeSession) { plan in
                    SessionRunnerView(plan: plan)
                }
            } else {
                OnboardingView()
            }
        }
    }
}

// MARK: - Composants communs

struct Card<Content: View>: View {
    var title: String?
    var systemImage: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                Label(title, systemImage: systemImage ?? "circle")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.stroke.opacity(0.5), lineWidth: 0.5))
    }
}

struct MetricPill: View {
    var title: String
    var value: String
    var color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.headline.monospacedDigit()).foregroundStyle(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ConfidenceBadge: View {
    var level: ConfidenceLevel

    var body: some View {
        let color: Color = level == .high ? Theme.recoveryHigh : (level == .medium ? Theme.recoveryMid : Theme.recoveryLow)
        Label(level.label, systemImage: level == .high ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
            .font(.caption.weight(.medium))
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(color.opacity(0.15), in: Capsule())
            .foregroundStyle(color)
    }
}

struct DisclaimerFooter: View {
    var body: some View {
        Text("Indicateurs estimés à partir de vos données, à visée d'entraînement uniquement. Ce ne sont pas des diagnostics médicaux. En cas de douleur thoracique, malaise, essoufflement inhabituel ou doute : arrêtez l'effort et consultez.")
            .font(.caption2)
            .foregroundStyle(.secondary)
            .padding(.top, 8)
    }
}
