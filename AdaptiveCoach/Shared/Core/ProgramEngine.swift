import Foundation

/// Périodisation par blocs : 3 blocs de 4 semaines (3 semaines de charge progressive + 1 semaine allégée).
public enum TrainingBlock: Int, Codable, CaseIterable, Sendable {
    case foundation = 0, development = 1, intensification = 2

    public var label: String {
        switch self {
        case .foundation: return "Fondation"
        case .development: return "Développement"
        case .intensification: return "Intensification"
        }
    }

    public var focus: String {
        switch self {
        case .foundation: return "Volume, technique, endurance fondamentale, tolérance aux charges."
        case .development: return "Force (6–8 reps), fractionné au seuil et VO2, préparation opérationnelle."
        case .intensification: return "Force (4–6 reps), intervalles courts et circuits opérationnels spécifiques."
        }
    }
}

public struct ProgramPosition: Codable, Equatable, Sendable {
    public var cycle: Int          // 0, 1, 2… (un cycle = 12 semaines)
    public var block: TrainingBlock
    public var weekInBlock: Int    // 1…4
    public var weekIndex: Int      // semaines depuis le début

    public var isDeload: Bool { weekInBlock == 4 }

    public var label: String {
        "Bloc \(block.label) — semaine \(weekInBlock)/4" + (isDeload ? " (allégée)" : "") + (cycle > 0 ? " · cycle \(cycle + 1)" : "")
    }
}

public enum ProgramEngine {
    public static func mondayOfWeek(_ date: Date, calendar: Calendar = .current) -> Date {
        var cal = calendar
        cal.firstWeekday = 2
        return cal.dateInterval(of: .weekOfYear, for: date)?.start ?? cal.startOfDay(for: date)
    }

    public static func position(start: Date, on date: Date, calendar: Calendar = .current) -> ProgramPosition {
        let s = mondayOfWeek(start, calendar: calendar)
        let d = mondayOfWeek(date, calendar: calendar)
        let weeks = max(0, (calendar.dateComponents([.day], from: s, to: d).day ?? 0) / 7)
        let inCycle = weeks % 12
        return ProgramPosition(cycle: weeks / 12, block: TrainingBlock(rawValue: inCycle / 4) ?? .foundation,
                               weekInBlock: inCycle % 4 + 1, weekIndex: weeks)
    }

    /// Créneaux de la semaine, par ordre de priorité.
    public static func weeklyTemplate(profile: ProfileData) -> [SlotCategory] {
        let days = max(2, min(6, profile.availability.trainingDaysPerWeek))
        let ff = profile.firefighterMode || profile.goals.contains(.firefighterReadiness)
        let enduranceFocus = profile.goals.first == .endurance
        let strengthFocus = profile.goals.first == .strength
        var t: [SlotCategory]
        switch days {
        case 2: t = [.strengthFull, .endurance]
        case 3: t = [.strengthFull, .endurance, ff ? .operational : .intensity]
        case 4: t = [.strengthLower, .endurance, .strengthUpper, ff ? .operational : .intensity]
        case 5: t = [.strengthLower, .endurance, .strengthUpper, .intensity, ff ? .operational : .endurance]
        default: t = [.strengthLower, .endurance, .strengthUpper, .intensity, ff ? .operational : .strengthFull, .endurance]
        }
        if enduranceFocus, let i = t.firstIndex(of: .strengthFull) ?? t.firstIndex(of: .strengthUpper), t.count >= 3 { t[i] = .intensity }
        if strengthFocus, let i = t.lastIndex(of: .endurance), t.count >= 4 { t[i] = .strengthFull }
        return t
    }

    /// Associe une séance réalisée à un créneau du programme.
    public static func slot(for w: WorkoutRecord) -> SlotCategory? {
        if let k = w.sessionKind { return k.slot }
        switch w.sport {
        case .running, .cycling, .rowing, .swimming:
            let intense = (w.userRPE ?? w.appleEffort ?? 0) >= 7
            return intense ? .intensity : (w.durationMinutes >= 20 ? .endurance : nil)
        case .hiit: return .intensity
        case .strength:
            let lower = w.muscleGroups.contains { $0.isLower }
            let upper = w.muscleGroups.contains { !$0.isLower && $0 != .core }
            if lower && !upper { return .strengthLower }
            if upper && !lower { return .strengthUpper }
            return .strengthFull
        case .functional, .stairs: return .operational
        case .mobility, .walking: return nil
        default: return nil
        }
    }

    /// Créneaux restants cette semaine (un créneau full body peut être couvert par haut + bas, et inversement).
    public static func remainingSlots(template: [SlotCategory], doneThisWeek: [SlotCategory]) -> [SlotCategory] {
        var remaining = template
        for d in doneThisWeek {
            if let i = remaining.firstIndex(of: d) {
                remaining.remove(at: i)
            } else if d == .strengthFull, let i = remaining.firstIndex(where: { $0 == .strengthLower || $0 == .strengthUpper }) {
                remaining.remove(at: i)
            } else if (d == .strengthLower || d == .strengthUpper), let i = remaining.firstIndex(of: .strengthFull) {
                remaining.remove(at: i)
            } else if d == .intensity, let i = remaining.firstIndex(of: .operational) {
                remaining.remove(at: i)
            } else if d == .operational, let i = remaining.firstIndex(of: .intensity) {
                remaining.remove(at: i)
            }
        }
        return remaining
    }

    public struct DayProjection: Codable, Equatable, Identifiable, Sendable {
        public var id: Date { date }
        public var date: Date
        public var slot: SlotCategory?
        public var done: [SlotCategory]
        public var shift: ShiftType?
        public var availableMinutes: Int
    }

    /// Projection indicative de la semaine (le choix réel est refait chaque matin selon la récupération).
    public static func projectWeek(containing date: Date, profile: ProfileData, doneByDay: [Date: [SlotCategory]],
                                   shifts: [ShiftData], calendar: Calendar = .current) -> [DayProjection] {
        let monday = mondayOfWeek(date, calendar: calendar)
        let today = calendar.startOfDay(for: date)
        let template = weeklyTemplate(profile: profile)
        let done = doneByDay.filter { $0.key >= monday }.flatMap(\.value)
        var remaining = remainingSlots(template: template, doneThisWeek: done)
        var out: [DayProjection] = []
        var lastWasLower = false
        for i in 0..<7 {
            guard let day = calendar.date(byAdding: .day, value: i, to: monday) else { continue }
            let weekday = calendar.component(.weekday, from: day)
            let shift = shifts.first { calendar.isDate($0.start, inSameDayAs: day) }?.type
            let minutes = profile.availability.minutes(for: weekday)
            let doneToday = doneByDay[calendar.startOfDay(for: day)] ?? []
            var slot: SlotCategory?
            if day >= today, shift == nil, minutes >= 20, !remaining.isEmpty {
                var idx = 0
                if lastWasLower, let alt = remaining.firstIndex(where: { $0 != .strengthLower && $0 != .strengthFull }) { idx = alt }
                slot = remaining.remove(at: idx)
            }
            lastWasLower = slot == .strengthLower || slot == .strengthFull || doneToday.contains(.strengthLower)
            out.append(DayProjection(date: day, slot: slot, done: doneToday, shift: shift, availableMinutes: minutes))
        }
        return out
    }
}
