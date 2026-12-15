import Foundation

/// Synthèse de l'historique Apple Santé importé à la première ouverture (jusqu'à 365 jours) :
/// sert à pré-remplir le questionnaire et à personnaliser les recommandations dès le premier jour.
public struct HistorySummary: Codable, Equatable, Sendable {
    public var daysCovered: Int
    public var firstDate: Date?
    public var workoutCount: Int
    public var workoutsPerWeek: Double          // 12 dernières semaines
    public var strengthPerWeek: Double
    public var cardioMinutesPerWeek: Double
    public var longestRunKm: Double?
    public var best5kPaceSecondsPerKm: Double?  // meilleure allure sur une course ≥ 5 km
    public var vo2max: Double?
    public var vo2Category: String?
    public var restingHR: Double?
    public var hrv: Double?
    public var sleepHours: Double?
    public var nightsWithSleep: Int
    public var suggestedLevel: FitnessLevel
    public var suggestedCardio: [SportKind]
    public var suggestedTrainingDays: Int
    public var lines: [String]
}

public enum HistoryInsights {

    /// Catégorie indicative de VO2 max (repères de type ACSM / Cooper Institute, arrondis). Ce n'est pas une évaluation médicale.
    public static func vo2Category(_ v: Double, age: Int, isMale: Bool) -> String {
        let row: [Double]
        switch age {
        case ..<30: row = [38, 42, 46, 52]
        case 30..<40: row = [36, 40, 44, 49]
        case 40..<50: row = [34, 38, 42, 47]
        case 50..<60: row = [31, 35, 39, 44]
        default: row = [28, 32, 36, 41]
        }
        let t = row.map { isMale ? $0 : $0 - 6 }
        if v < t[0] { return "à développer" }
        if v < t[1] { return "moyenne" }
        if v < t[2] { return "bonne" }
        if v < t[3] { return "très bonne" }
        return "excellente"
    }

    public static func analyze(metrics: [DailyMetrics], workouts: [WorkoutRecord], profile: ProfileData, now: Date,
                               calendar: Calendar = .current) -> HistorySummary {
        let ws = LoadEngine.deduplicate(workouts).sorted { $0.start < $1.start }
        let withData = metrics.filter { $0.restingHR != nil || $0.sleepAsleep != nil || $0.activeEnergy != nil || $0.hrvSDNN != nil }
        let first = (withData.map(\.date) + ws.map(\.start)).min()
        let days = first.map { max(1, (calendar.dateComponents([.day], from: $0, to: now).day ?? 0)) } ?? 0

        let from12 = now.addingTimeInterval(-84 * 86400)
        let recent = ws.filter { $0.start >= from12 }
        let weeks = max(1, min(12, Double(days) / 7))
        let perWeek = Double(recent.count) / weeks
        let strength = Double(recent.filter { $0.sport == .strength || $0.sport == .functional || $0.sport == .hiit }.count) / weeks
        let cardioMin = recent.filter { $0.sport.isCardio }.reduce(0) { $0 + $1.durationMinutes } / weeks

        let runs = ws.filter { $0.sport == .running }
        let longest = runs.compactMap(\.distance).max().map { $0 / 1000 }
        let best5k = runs.filter { ($0.distance ?? 0) >= 4900 }.compactMap(\.paceSecondsPerKm).min()

        let last30 = metrics.filter { $0.date >= now.addingTimeInterval(-30 * 86400) }
        let vo2 = metrics.sorted { $0.date < $1.date }.last { $0.vo2max != nil }?.vo2max
        let rhr = Stats.mean(last30.compactMap(\.restingHR))
        let hrv = Stats.median(last30.compactMap(\.hrvSDNN))
        let sleepNights = metrics.compactMap(\.sleepAsleep)
        let sleep = Stats.mean(last30.compactMap(\.sleepAsleep))
        let category = vo2.map { vo2Category($0, age: profile.age(at: now), isMale: profile.isMale) }

        // Niveau suggéré : régularité + capacité aérobie (simple et explicable).
        var level: FitnessLevel = .beginner
        if perWeek >= 2 { level = .intermediate }
        let goodVO2 = category.map { ["très bonne", "excellente"].contains($0) } ?? false
        if perWeek >= 4 && (goodVO2 || strength >= 2) { level = .advanced }
        if let y = profile.trainingYears { if y >= 3 && perWeek >= 3 { level = .advanced } else if y < 0.5 { level = .beginner } }

        var counts: [SportKind: Int] = [:]
        for w in ws where [.running, .cycling, .rowing].contains(w.sport) { counts[w.sport, default: 0] += 1 }
        var cardio = counts.sorted { $0.value > $1.value }.map(\.key)
        if cardio.isEmpty { cardio = profile.preferredCardio }
        let suggestedDays = max(2, min(6, Int(perWeek.rounded()) + (level == .beginner ? 0 : 1)))

        var lines: [String] = []
        if days == 0 {
            lines.append("Aucune donnée Apple Santé exploitable : l'app démarrera prudemment et apprendra au fil des nuits.")
        } else {
            lines.append("\(days) jours d'historique, \(ws.count) entraînements importés.")
            lines.append("Rythme récent : \(Formatting.number(perWeek, decimals: 1)) séance(s)/semaine dont \(Formatting.number(strength, decimals: 1)) de renforcement, \(Int(cardioMin)) min de cardio/semaine.")
        }
        if let v = vo2, let c = category { lines.append("VO2 max estimée par Apple : \(Formatting.number(v, decimals: 1)) ml/kg/min (\(c) pour votre âge, repère indicatif).") }
        if let r = rhr { lines.append("FC de repos moyenne (30 j) : \(Int(r.rounded())) bpm.") }
        if let h = hrv { lines.append("VFC médiane (30 j) : \(Int(h.rounded())) ms (SDNN Apple).") }
        if let s = sleep { lines.append("Sommeil moyen (30 j) : \(Formatting.hours(s)) sur \(sleepNights.count) nuits enregistrées.") }
        if let l = longest { lines.append("Plus longue course : \(Formatting.number(l, decimals: 1)) km" + (best5k.map { ", meilleure allure ≥ 5 km : \(Formatting.pace($0))." } ?? ".")) }
        lines.append("Niveau suggéré : \(level.label.lowercased()) (modifiable).")
        if sleepNights.count < 14 {
            lines.append("Moins de 14 nuits de sommeil : portez la montre la nuit pour fiabiliser le score de récupération (références 7/28/90 j).")
        }

        return HistorySummary(daysCovered: days, firstDate: first, workoutCount: ws.count, workoutsPerWeek: perWeek,
                              strengthPerWeek: strength, cardioMinutesPerWeek: cardioMin, longestRunKm: longest,
                              best5kPaceSecondsPerKm: best5k, vo2max: vo2, vo2Category: category, restingHR: rhr, hrv: hrv,
                              sleepHours: sleep, nightsWithSleep: sleepNights.count, suggestedLevel: level,
                              suggestedCardio: cardio, suggestedTrainingDays: suggestedDays, lines: lines)
    }
}
