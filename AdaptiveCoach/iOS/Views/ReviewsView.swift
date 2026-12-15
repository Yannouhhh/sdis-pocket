import SwiftUI
import Charts

/// Bilans hebdomadaires et mensuels : ce qui a été fait, ce que cela a produit, et ce que l'app ajuste.
struct ReviewsView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let weeks = model.weeklyReviews(count: 8)
        let months = model.monthlyReviews(count: 3)
        ScrollView {
            VStack(spacing: 16) {
                if let a = model.adaptation { AdaptationCard(state: a) }
                Card(title: "Assiduité et charge (8 semaines)", systemImage: "chart.bar.xaxis") {
                    if weeks.allSatisfy({ $0.completed == 0 }) {
                        Text("Les bilans apparaîtront après vos premières séances.").font(.footnote).foregroundStyle(.secondary)
                    } else {
                        Chart(Array(weeks.reversed())) { w in
                            BarMark(x: .value("Semaine", w.weekStart, unit: .weekOfYear), y: .value("Charge", w.load))
                                .foregroundStyle(Theme.accent.gradient)
                            if let r = w.avgRecovery {
                                LineMark(x: .value("Semaine", w.weekStart, unit: .weekOfYear), y: .value("Récupération × 10", r * 10))
                                    .foregroundStyle(Theme.recoveryHigh)
                                    .symbol(.circle)
                            }
                        }
                        .frame(height: 170)
                        Text("Barres : charge (UA). Ligne verte : récupération moyenne (×10).").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                ForEach(weeks.prefix(4)) { w in WeekCard(review: w) }
                ForEach(months) { m in MonthCard(review: m) }
                DisclaimerFooter()
            }
            .padding()
        }
    }
}

struct AdaptationCard: View {
    let state: AdaptationState

    var body: some View {
        Card(title: "Ajustements automatiques", systemImage: state.verdict.symbol) {
            HStack {
                Text(state.verdict.label).font(.title3.bold()).foregroundStyle(color)
                Spacer()
                Text("Volume \(Formatting.signed((state.volumeFactor - 1) * 100)) %").font(.subheadline.monospacedDigit())
            }
            if let z = state.maxZoneCap { Label("Intensité plafonnée en zone \(z)", systemImage: "gauge.with.dots.needle.33percent").font(.subheadline) }
            if let e = state.emphasis { Label("Accent du mois : \(e.label)", systemImage: e.symbol).font(.subheadline) }
            ForEach(state.reasons, id: \.self) { Text("• " + $0).font(.footnote) }
            Divider()
            Label(state.overtraining.label, systemImage: state.overtraining.level >= 2 ? "exclamationmark.triangle.fill" : "checkmark.shield.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(state.overtraining.level >= 2 ? Theme.recoveryLow : Theme.recoveryHigh)
            ForEach(state.overtraining.signals, id: \.self) { Text("• " + $0).font(.footnote).foregroundStyle(.secondary) }
        }
    }

    var color: Color {
        switch state.verdict {
        case .progress: return Theme.recoveryHigh
        case .maintain: return Theme.energy
        case .consolidate: return Theme.recoveryMid
        case .deload: return Theme.recoveryLow
        }
    }
}

struct WeekCard: View {
    let review: WeeklyReview

    var body: some View {
        Card(title: "Semaine du \(Formatting.shortDay(review.weekStart))", systemImage: "calendar") {
            HStack(spacing: 16) {
                ScoreRing(value: Int((review.adherence * 100).rounded()), color: Theme.accent, lineWidth: 6, label: "assiduité")
                    .frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(review.completed)/\(review.planned) séances · \(Int(review.cardioMinutes)) min cardio").font(.subheadline)
                    Label(review.verdict.label, systemImage: review.verdict.symbol).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent)
                }
            }
            ForEach(review.highlights, id: \.self) { Text("• " + $0).font(.footnote) }
        }
    }
}

struct MonthCard: View {
    let review: MonthlyReview

    var body: some View {
        Card(title: "Bilan de " + monthName, systemImage: "calendar.badge.checkmark") {
            ForEach(review.highlights, id: \.self) { Text("• " + $0).font(.footnote) }
        }
    }

    var monthName: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "fr_FR")
        f.dateFormat = "LLLL yyyy"
        return f.string(from: review.monthStart)
    }
}
