import SwiftUI
import WidgetKit
#if os(watchOS)
import RelevanceKit
#endif

// Widget partagé : écran d'accueil / verrouillé (iPhone), complications et Smart Stack (Apple Watch).

struct CoachEntry: TimelineEntry {
    let date: Date
    let snapshot: CoachSnapshot?
}

struct CoachProvider: TimelineProvider {
    func placeholder(in context: Context) -> CoachEntry { CoachEntry(date: Date(), snapshot: .placeholder) }

    func getSnapshot(in context: Context, completion: @escaping (CoachEntry) -> Void) {
        completion(CoachEntry(date: Date(), snapshot: context.isPreview ? .placeholder : SnapshotStore.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CoachEntry>) -> Void) {
        let entry = CoachEntry(date: Date(), snapshot: SnapshotStore.load())
        // L'app recharge les widgets à chaque nouveau calcul ; actualisation de sécurité toutes les heures.
        completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(3600))))
    }

    #if os(watchOS)
    /// Smart Stack (watchOS 26, RelevanceKit) : le widget est mis en avant le matin, au moment du bilan de récupération.
    /// Le système reste seul juge de l'affichage : c'est une indication, pas une garantie.
    func relevance() async -> WidgetRelevance<Void> {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        var attributes: [WidgetRelevanceAttribute<Void>] = []
        for offset in 0..<2 {
            guard let day = cal.date(byAdding: .day, value: offset, to: today),
                  let start = cal.date(bySettingHour: 5, minute: 0, second: 0, of: day),
                  let end = cal.date(bySettingHour: 10, minute: 30, second: 0, of: day) else { continue }
            attributes.append(WidgetRelevanceAttribute(context: .date(interval: DateInterval(start: start, end: end), kind: .default)))
        }
        return WidgetRelevance(attributes)
    }
    #endif
}

struct CoachWidgetView: View {
    @Environment(\.widgetFamily) var family
    let entry: CoachEntry

    var score: Int? { entry.snapshot?.recoveryScore }
    var plan: SessionPlan? {
        guard let p = entry.snapshot?.plan, Calendar.current.isDateInToday(p.date) else { return nil }
        return p
    }
    var color: Color { Theme.recoveryColor(score) }

    var body: some View {
        content.widgetURL(URL(string: "adaptivecoach://today"))
    }

    @ViewBuilder var content: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: Double(score ?? 0), in: 0...100) {
                Image(systemName: "bolt.heart.fill")
            } currentValueLabel: {
                Text(score.map(String.init) ?? "—").monospacedDigit()
            }
            .gaugeStyle(.accessoryCircular)
            .tint(Gradient(colors: [Theme.recoveryVeryLow, Theme.recoveryMid, Theme.recoveryHigh]))
        case .accessoryInline:
            Text("Récup. \(score.map(String.init) ?? "—") · \(plan?.title ?? "—")")
        case .accessoryRectangular:
            HStack(spacing: 8) {
                Gauge(value: Double(score ?? 0), in: 0...100) {
                    EmptyView()
                } currentValueLabel: {
                    Text(score.map(String.init) ?? "—").monospacedDigit()
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .tint(color)
                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.snapshot?.recoveryLabel ?? "Récupération").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    Text(plan?.title ?? "Séance à calculer").font(.headline).lineLimit(1).widgetAccentable()
                    if let p = plan, !p.isRest {
                        Text("\(p.durationMinutes) min · \(p.intensity.label)").font(.caption2).foregroundStyle(Theme.accent)
                    }
                }
                Spacer(minLength: 0)
            }
        #if os(watchOS)
        case .accessoryCorner:
            Image(systemName: "bolt.heart.fill")
                .font(.title3)
                .foregroundStyle(color)
                .widgetLabel {
                    Gauge(value: Double(score ?? 0), in: 0...100) { Text("Récup.") } currentValueLabel: {
                        Text(score.map(String.init) ?? "—")
                    }
                    .tint(color)
                }
        #endif
        #if os(iOS)
        case .systemMedium:
            HStack(spacing: 14) {
                ScoreRing(value: score, color: color, lineWidth: 10, label: "Récup.")
                    .frame(width: 96, height: 96)
                VStack(alignment: .leading, spacing: 4) {
                    Text((entry.snapshot?.recoveryLabel ?? "Analyse en attente").uppercased())
                        .font(.caption2.weight(.bold)).foregroundStyle(color).lineLimit(1)
                    if let p = plan {
                        Text(p.title).font(.headline).foregroundStyle(.white).lineLimit(2)
                        if !p.isRest {
                            Text("\(p.durationMinutes) min · \(p.intensity.label) · RPE \(p.targetRPE)")
                                .font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
                        }
                        Text(p.headline).font(.caption2).foregroundStyle(Theme.textSecondary).lineLimit(2)
                    }
                    HStack(spacing: 10) {
                        if let e = entry.snapshot?.energy { Label("\(e)", systemImage: "bolt.fill").foregroundStyle(Theme.energy) }
                        if let f = entry.snapshot?.fatigue { Label("\(f)", systemImage: "flame.fill").foregroundStyle(Theme.fatigue) }
                    }
                    .font(.caption2.weight(.semibold))
                }
                Spacer(minLength: 0)
            }
        #endif
        default:
            VStack(spacing: 6) {
                ScoreRing(value: score, color: color, lineWidth: 9)
                    .frame(width: 74, height: 74)
                Text(plan?.title ?? "—").font(.caption.weight(.semibold)).foregroundStyle(.white)
                    .lineLimit(2).multilineTextAlignment(.center)
                if let p = plan, !p.isRest { Text("\(p.durationMinutes) min").font(.caption2).foregroundStyle(Theme.accent) }
            }
        }
    }
}

struct CoachWidget: Widget {
    let kind = "CoachWidget"

    var families: [WidgetFamily] {
        #if os(watchOS)
        return [.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner]
        #else
        return [.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline]
        #endif
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CoachProvider()) { entry in
            CoachWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    #if os(iOS)
                    LinearGradient(colors: [Color(white: 0.09), .black], startPoint: .top, endPoint: .bottom)
                    #else
                    Color.black
                    #endif
                }
        }
        .configurationDisplayName("Récupération et séance")
        .description("Votre score de récupération et la séance du jour.")
        .supportedFamilies(families)
    }
}

/// Contrôle « Séance du jour » : Centre de contrôle (iPhone et montre), Smart Stack,
/// et bouton Action de l'Apple Watch Ultra (watchOS 26).
struct StartSessionControl: ControlWidget {
    static let kind = "fr.yannouh.adaptivecoach.control.today"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: OpenTodaySessionIntent()) {
                Label("Séance du jour", systemImage: "bolt.heart.fill")
            }
        }
        .displayName("Séance du jour")
        .description("Ouvre la séance recommandée par Adaptive Coach.")
    }
}
