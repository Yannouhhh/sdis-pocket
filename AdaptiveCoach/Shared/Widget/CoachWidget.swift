import SwiftUI
import WidgetKit

// Widget partagé : écran d'accueil / verrouillé (iPhone) et complications (Apple Watch).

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
                Image(systemName: "heart.fill")
            } currentValueLabel: {
                Text(score.map(String.init) ?? "—").monospacedDigit()
            }
            .gaugeStyle(.accessoryCircular)
            .tint(color)
        case .accessoryInline:
            Text("Récup. \(score.map(String.init) ?? "—") · \(plan?.title ?? "—")")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Image(systemName: "heart.fill").foregroundStyle(color)
                    Text("Récup. \(score.map(String.init) ?? "—")").font(.headline).monospacedDigit()
                }
                Text(plan?.title ?? "Séance à calculer").font(.caption).lineLimit(1)
                if let p = plan, !p.isRest {
                    Text("\(p.durationMinutes) min · \(p.intensity.label)").font(.caption2).foregroundStyle(.secondary)
                }
            }
            .widgetAccentable()
        #if os(watchOS)
        case .accessoryCorner:
            Text(score.map(String.init) ?? "—")
                .font(.title3.monospacedDigit())
                .widgetLabel {
                    Gauge(value: Double(score ?? 0), in: 0...100) { Text("Récup.") }
                        .tint(color)
                }
        #endif
        #if os(iOS)
        case .systemMedium:
            HStack(spacing: 14) {
                ScoreRing(value: score, color: color, lineWidth: 9, label: "Récup.")
                    .frame(width: 92, height: 92)
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.snapshot?.recoveryLabel ?? "Analyse en attente").font(.caption.weight(.semibold)).lineLimit(1)
                    if let p = plan {
                        Label(p.title, systemImage: p.kind.sport.symbol).font(.subheadline.bold()).lineLimit(2)
                        if !p.isRest {
                            Text("\(p.durationMinutes) min · \(p.intensity.label) · RPE \(p.targetRPE)").font(.caption).foregroundStyle(.secondary)
                        }
                        Text(p.headline).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                    }
                    HStack {
                        if let e = entry.snapshot?.energy { Text("Énergie \(e)").foregroundStyle(Theme.energy) }
                        if let f = entry.snapshot?.fatigue { Text("Fatigue \(f)").foregroundStyle(Theme.fatigue) }
                    }
                    .font(.caption2)
                }
                Spacer(minLength: 0)
            }
        #endif
        default:
            VStack(spacing: 6) {
                ScoreRing(value: score, color: color, lineWidth: 8)
                    .frame(width: 70, height: 70)
                Text(plan?.title ?? "—").font(.caption.weight(.semibold)).lineLimit(2).multilineTextAlignment(.center)
                if let p = plan, !p.isRest { Text("\(p.durationMinutes) min").font(.caption2).foregroundStyle(.secondary) }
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
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Récupération et séance")
        .description("Votre score de récupération et la séance du jour.")
        .supportedFamilies(families)
    }
}
