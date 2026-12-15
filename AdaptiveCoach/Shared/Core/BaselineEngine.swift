import Foundation

/// Métriques suivies avec une référence individuelle.
public enum TrackedMetric: String, Codable, CaseIterable, Sendable {
    case lnHRV, restingHR, sleepAsleep, respiratoryRate, wristTemp, vo2max, activeEnergy

    public var label: String {
        switch self {
        case .lnHRV: return "VFC (ln SDNN)"
        case .restingHR: return "FC de repos"
        case .sleepAsleep: return "Durée de sommeil"
        case .respiratoryRate: return "Fréquence respiratoire"
        case .wristTemp: return "Température poignet"
        case .vo2max: return "VO2 max"
        case .activeEnergy: return "Énergie active"
        }
    }

    /// Écart-type plancher (unités de la métrique).
    var minSD: Double {
        switch self {
        case .lnHRV: return 0.06
        case .restingHR: return 1.5
        case .sleepAsleep: return 0.4
        case .respiratoryRate: return 0.4
        case .wristTemp: return 0.15
        case .vo2max: return 0.5
        case .activeEnergy: return 80
        }
    }

    public func value(in d: DailyMetrics) -> Double? {
        switch self {
        case .lnHRV: return d.hrvSDNN.flatMap { $0 > 0 ? log($0) : nil }
        case .restingHR: return d.restingHR
        case .sleepAsleep: return d.sleepAsleep
        case .respiratoryRate: return d.respiratoryRate
        case .wristTemp: return d.wristTempDelta
        case .vo2max: return d.vo2max
        case .activeEnergy: return d.activeEnergy
        }
    }
}

public struct BaselineSet: Codable, Equatable, Sendable {
    public var short: [TrackedMetric: Baseline]   // 7 jours
    public var medium: [TrackedMetric: Baseline]  // 28 jours
    public var long: [TrackedMetric: Baseline]    // 90 jours

    public init(short: [TrackedMetric: Baseline] = [:], medium: [TrackedMetric: Baseline] = [:], long: [TrackedMetric: Baseline] = [:]) {
        self.short = short; self.medium = medium; self.long = long
    }

    /// Référence à utiliser pour juger « aujourd'hui » : 28 j si assez fiable, sinon 90 j, sinon 7 j.
    public func reference(for m: TrackedMetric) -> Baseline? {
        if let b = medium[m], b.count >= 10 { return b }
        if let b = long[m], b.count >= 10 { return b }
        return medium[m] ?? long[m] ?? short[m]
    }
}

public enum BaselineEngine {
    /// Construit les références à partir de l'historique, en EXCLUANT le jour évalué.
    public static func compute(history: [DailyMetrics], asOf day: Date, calendar: Calendar = .current) -> BaselineSet {
        let today = calendar.startOfDay(for: day)
        func window(_ days: Int) -> [DailyMetrics] {
            guard let from = calendar.date(byAdding: .day, value: -days, to: today) else { return [] }
            return history.filter { $0.date >= from && $0.date < today }
        }
        var set = BaselineSet()
        for (days, path) in [(7, 0), (28, 1), (90, 2)] {
            let w = window(days)
            for m in TrackedMetric.allCases {
                let values = w.compactMap { m.value(in: $0) }
                guard let b = Baseline.make(values, windowDays: days, minSD: m.minSD) else { continue }
                switch path {
                case 0: set.short[m] = b
                case 1: set.medium[m] = b
                default: set.long[m] = b
                }
            }
        }
        return set
    }

    /// Moyenne glissante sur `days` jours se terminant le jour `day` inclus.
    public static func rollingMean(_ m: TrackedMetric, history: [DailyMetrics], endingOn day: Date, days: Int, calendar: Calendar = .current) -> (value: Double, count: Int)? {
        let end = calendar.startOfDay(for: day)
        guard let from = calendar.date(byAdding: .day, value: -(days - 1), to: end) else { return nil }
        let values = history.filter { $0.date >= from && $0.date <= end }.compactMap { m.value(in: $0) }
        guard let mean = Stats.mean(values) else { return nil }
        return (mean, values.count)
    }
}
