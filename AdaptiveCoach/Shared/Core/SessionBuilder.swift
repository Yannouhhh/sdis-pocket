import Foundation

/// Paramètres de modulation de la séance selon l'état du jour.
public struct Modulation: Sendable {
    public var volumeFactor: Double      // multiplie le nombre de séries / la durée
    public var rirBonus: Int             // RIR ajouté (séance plus « facile »)
    public var loadFactor: Double        // multiplie la charge recommandée
    public var maxZone: Int              // zone cardio maximale autorisée
    public var note: String?

    public static let normal = Modulation(volumeFactor: 1, rirBonus: 0, loadFactor: 1, maxZone: 5, note: nil)
}

public struct HeartRateZones: Sendable {
    public var rest: Double
    public var max: Double

    public init(rest: Double, max: Double) { self.rest = rest; self.max = max }

    /// Zones de Karvonen (% de FC de réserve) : Z1 50–60, Z2 60–70, Z3 70–80, Z4 80–90, Z5 90–100.
    public func range(zone: Int) -> (Int, Int) {
        let bounds: [(Double, Double)] = [(0.5, 0.6), (0.6, 0.7), (0.7, 0.8), (0.8, 0.9), (0.9, 1.0)]
        let b = bounds[Swift.max(0, Swift.min(4, zone - 1))]
        let reserve = max - rest
        return (Int((rest + b.0 * reserve).rounded()), Int((rest + b.1 * reserve).rounded()))
    }
}

public struct SessionBuilder {
    public var profile: ProfileData
    public var position: ProgramPosition
    public var setHistory: [SetLog]
    public var pains: [PainReport]
    public var zones: HeartRateZones
    public var now: Date
    public var calendar: Calendar
    /// Accent du mois (AdaptationEngine) ; à défaut, objectif principal du profil.
    public var emphasis: Goal?
    /// Exercices en stagnation : une variante est proposée pour relancer la progression.
    public var stalledExerciseIDs: Set<String>

    public init(profile: ProfileData, position: ProgramPosition, setHistory: [SetLog], pains: [PainReport], zones: HeartRateZones,
                now: Date, calendar: Calendar = .current, emphasis: Goal? = nil, stalledExerciseIDs: Set<String> = []) {
        self.profile = profile; self.position = position; self.setHistory = setHistory; self.pains = pains
        self.zones = zones; self.now = now; self.calendar = calendar
        self.emphasis = emphasis; self.stalledExerciseIDs = stalledExerciseIDs
    }

    /// Les prescriptions de musculation suivent l'objectif principal (ou l'accent s'il concerne la musculation).
    var focus: Goal {
        if let e = emphasis, e == .strength || e == .hypertrophy { return e }
        return profile.primaryGoal
    }
    var vo2Focus: Bool { emphasis == .vo2max || profile.primaryGoal == .vo2max }

    var equipment: Set<Equipment> { Set(profile.equipment) }

    /// Numéro du jour : fait varier les exercices accessoires, les circuits et les formats cardio d'une séance à l'autre
    /// (même résultat toute la journée, donc proposition stable si l'app recalcule).
    var variationSeed: Int { Int((calendar.startOfDay(for: now).timeIntervalSince1970 / 86400).rounded()) }

    // MARK: Musculation et préparation physique

    struct Prescription { var sets: Int; var repsMin: Int; var repsMax: Int; var rir: Int; var rest: Int }

    func prescription(compound: Bool, mod: Modulation) -> Prescription {
        var p: Prescription
        switch (focus, position.block, compound) {
        // Hypertrophie : 6–15 reps proches de l'échec (RIR 1–3), volume élevé, repos 1–2,5 min.
        case (.hypertrophy, .foundation, true): p = Prescription(sets: 3, repsMin: 10, repsMax: 15, rir: 3, rest: 90)
        case (.hypertrophy, .foundation, false): p = Prescription(sets: 3, repsMin: 12, repsMax: 15, rir: 2, rest: 60)
        case (.hypertrophy, .development, true): p = Prescription(sets: 4, repsMin: 8, repsMax: 12, rir: 2, rest: 120)
        case (.hypertrophy, .development, false): p = Prescription(sets: 3, repsMin: 10, repsMax: 15, rir: 1, rest: 75)
        case (.hypertrophy, .intensification, true): p = Prescription(sets: 4, repsMin: 6, repsMax: 10, rir: 1, rest: 150)
        case (.hypertrophy, .intensification, false): p = Prescription(sets: 4, repsMin: 8, repsMax: 12, rir: 1, rest: 75)
        // Force maximale : charges lourdes, peu de répétitions, repos longs.
        case (.strength, .foundation, true): p = Prescription(sets: 4, repsMin: 5, repsMax: 8, rir: 3, rest: 150)
        case (.strength, .development, true): p = Prescription(sets: 5, repsMin: 4, repsMax: 6, rir: 2, rest: 180)
        case (.strength, .intensification, true): p = Prescription(sets: 5, repsMin: 2, repsMax: 4, rir: 2, rest: 210)
        // Profil général / opérationnel
        case (_, .foundation, true): p = Prescription(sets: 3, repsMin: 8, repsMax: 12, rir: 3, rest: 120)
        case (_, .foundation, false): p = Prescription(sets: 2, repsMin: 10, repsMax: 15, rir: 3, rest: 75)
        case (_, .development, true): p = Prescription(sets: 4, repsMin: 6, repsMax: 8, rir: 2, rest: 150)
        case (_, .development, false): p = Prescription(sets: 3, repsMin: 8, repsMax: 12, rir: 2, rest: 90)
        case (_, .intensification, true): p = Prescription(sets: 4, repsMin: 4, repsMax: 6, rir: 2, rest: 180)
        case (_, .intensification, false): p = Prescription(sets: 3, repsMin: 8, repsMax: 10, rir: 2, rest: 90)
        }
        // Progression intra-bloc : RIR qui diminue, +1 série en semaine 3, semaine 4 allégée.
        switch position.weekInBlock {
        case 1: break
        case 2: if position.block == .foundation { p.rir = max(2, p.rir - 1) }
        case 3: if compound { p.sets += 1 }; p.rir = max(1, p.rir - 1)
        default: p.sets = max(2, p.sets - 2); p.rir += 2
        }
        if profile.level == .beginner { p.sets = max(2, p.sets - 1); p.rir += 1 }
        if profile.level == .advanced && compound && !position.isDeload { p.sets += 1 }
        p.sets = max(1, Int((Double(p.sets) * mod.volumeFactor).rounded()))
        p.rir = min(5, p.rir + mod.rirBonus)
        return p
    }

    /// Rôle d'un exercice dans la séance, qui fixe sa règle de variation.
    enum Role { case main, accessory }

    /// Choix d'un exercice :
    /// - exercice principal : alterne entre 2 variantes d'une semaine à l'autre (A/B), assez stable pour suivre la progression
    ///   (les charges sont suivies exercice par exercice) ;
    /// - exercice accessoire : change à chaque séance parmi les 4 meilleures options disponibles.
    func pick(_ pattern: MovementPattern, avoid: Set<String>, preferFirefighter: Bool = false, role: Role = .accessory, slot: Int = 0) -> Exercise? {
        var c = ExerciseLibrary.candidates(pattern: pattern, equipment: equipment, pains: pains, level: profile.level)
            .filter { !avoid.contains($0.id) }
        guard !c.isEmpty else { return nil }
        // Les exercices composés et chargés en premier ; en mode pompier, les exercices opérationnels passent devant.
        c.sort { ($0.usesExternalLoad ? 0 : 1, -$0.difficulty, $0.id) < ($1.usesExternalLoad ? 0 : 1, -$1.difficulty, $1.id) }
        if preferFirefighter && profile.firefighterMode {
            c = c.filter(\.firefighter) + c.filter { !$0.firefighter }
        }
        var index: Int
        let pool: [Exercise]
        switch role {
        case .main:
            pool = Array(c.prefix(2))
            index = (position.block.rawValue + position.cycle + position.weekIndex) % pool.count
        case .accessory:
            pool = Array(c.prefix(4))
            index = (variationSeed + slot * 7 + pattern.rawValue.count) % pool.count
        }
        // Stagnation sur 3 séances : on change de variante pour relancer la progression.
        if stalledExerciseIDs.contains(pool[index].id), pool.count > 1 { index = (index + 1) % pool.count }
        return pool[index]
    }

    func block(_ e: Exercise, order: Int, compound: Bool, mod: Modulation) -> StrengthBlock {
        let p = prescription(compound: compound, mod: mod)
        let readinessFactor = mod.loadFactor * (position.isDeload ? 0.9 : 1)
        let rec = ProgressionEngine.recommend(exercise: e, repsMin: p.repsMin, repsMax: p.repsMax, targetRIR: p.rir,
                                              history: setHistory, readinessFactor: readinessFactor, now: now, calendar: calendar,
                                              knownE1RM: profile.knownMaxes[e.id])
        var duration: Int? = nil
        var repsMin = p.repsMin, repsMax = p.repsMax
        var rest = p.rest
        if e.isTimed {
            let base: Int
            switch e.pattern {
            case .core: base = profile.level == .beginner ? 30 : (profile.level == .intermediate ? 45 : 60)
            case .grip: base = profile.level == .beginner ? 20 : 30
            case .carry: base = 40
            default: base = 45
            }
            duration = Int(Double(base) * (position.isDeload ? 0.75 : 1))
            repsMin = 1; repsMax = 1
            rest = min(rest, 75)
        } else if e.pattern == .core || e.pattern == .mobility {
            repsMin = 8; repsMax = 12; rest = 45
        }
        let alts = ExerciseLibrary.alternatives(for: e, equipment: equipment, pains: pains).prefix(3).map(\.name)
        return StrengthBlock(order: order, exerciseID: e.id, name: e.name, sets: p.sets, repsMin: repsMin, repsMax: repsMax,
                             targetRIR: p.rir, load: rec.load, loadNote: rec.note, restSeconds: rest, durationSeconds: duration,
                             alternatives: Array(alts), cue: e.cue)
    }

    public func strengthBlocks(for kind: SessionKind, mod: Modulation, availableMinutes: Int) -> [StrengthBlock] {
        var patterns: [(MovementPattern, Bool, Bool)] // (pattern, compound, preferFF)
        let ff = profile.firefighterMode
        switch kind {
        case .strengthLower:
            patterns = [(.squat, true, false), (.hinge, true, false), (.lunge, false, ff), (.calf, false, false), (.core, false, false)]
            if ff { patterns.append((.carry, false, true)) }
        case .strengthUpper:
            patterns = [(.horizontalPush, true, false), (.verticalPull, true, ff), (.verticalPush, false, false), (.horizontalPull, false, ff), (.core, false, false)]
            if ff { patterns.append((.grip, false, true)) }
        case .strengthFull:
            let squatFirst = variationSeed % 2 == 0
            patterns = [(squatFirst ? .squat : .hinge, true, false), (.horizontalPush, true, false), (.verticalPull, true, ff),
                        (squatFirst ? .hinge : .lunge, false, ff), (.horizontalPull, false, false), (ff ? .carry : .core, false, ff)]
        case .gripCore:
            patterns = variationSeed % 2 == 0
                ? [(.grip, false, true), (.carry, false, true), (.core, false, false), (.grip, false, true), (.core, false, false)]
                : [(.carry, false, true), (.core, false, false), (.grip, false, true), (.core, false, false), (.carry, false, true)]
        case .mobility, .activeRecovery:
            return mobilityBlocks(minutes: min(availableMinutes, 25))
        default:
            patterns = []
        }
        var used = Set<String>()
        var blocks: [StrengthBlock] = []
        for (i, p) in patterns.enumerated() {
            guard let e = pick(p.0, avoid: used, preferFirefighter: p.2, role: p.1 ? .main : .accessory, slot: i) else { continue }
            used.insert(e.id)
            blocks.append(block(e, order: i, compound: p.1, mod: mod))
        }
        return fit(blocks, minutes: availableMinutes)
    }

    /// Circuit opérationnel : travail au temps, enchaîné, plusieurs tours.
    public func firefighterCircuit(mod: Modulation, availableMinutes: Int) -> [StrengthBlock] {
        // Trois circuits qui tournent d'une séance à l'autre (mêmes qualités, ordre et exercices différents).
        let circuits: [[MovementPattern]] = [
            [.conditioning, .carry, .lunge, .conditioning, .hinge, .core],
            [.hinge, .conditioning, .squat, .carry, .horizontalPush, .core],
            [.carry, .lunge, .conditioning, .horizontalPull, .conditioning, .grip],
        ]
        let patterns = circuits[variationSeed % circuits.count]
        var used = Set<String>()
        var blocks: [StrengthBlock] = []
        let work: Int
        let rest: Int
        switch position.block {
        case .foundation: work = 30; rest = 30
        case .development: work = 40; rest = 20
        case .intensification: work = 45; rest = 15
        }
        var rounds = position.isDeload ? 2 : (position.weekInBlock == 3 ? 4 : 3)
        if profile.level == .beginner { rounds = max(2, rounds - 1) }
        rounds = max(1, Int((Double(rounds) * mod.volumeFactor).rounded()))
        for (i, p) in patterns.enumerated() {
            guard let e = pick(p, avoid: used, preferFirefighter: true, role: .accessory, slot: i) else { continue }
            used.insert(e.id)
            let rec = ProgressionEngine.recommend(exercise: e, repsMin: 8, repsMax: 12, targetRIR: 3, history: setHistory,
                                                  readinessFactor: mod.loadFactor, now: now, calendar: calendar)
            blocks.append(StrengthBlock(order: i, exerciseID: e.id, name: e.name, sets: rounds, repsMin: 1, repsMax: 1,
                                        targetRIR: 3 + mod.rirBonus, load: e.usesExternalLoad ? rec.load : nil,
                                        loadNote: e.usesExternalLoad ? "Charge modérée, qualité d'exécution prioritaire. " + rec.note : "Poids du corps.",
                                        restSeconds: rest, durationSeconds: work,
                                        alternatives: ExerciseLibrary.alternatives(for: e, equipment: equipment, pains: pains).prefix(3).map(\.name),
                                        cue: e.cue))
        }
        return blocks
    }

    func mobilityBlocks(minutes: Int) -> [StrengthBlock] {
        let base = ["mob_catcow", "mob_thoracic", "mob_hip_9090", "mob_couch", "mob_hamstring", "mob_ankle", "mob_shoulder", "glute_bridge", "dead_bug"]
        let count = max(4, min(base.count, minutes / 3))
        // Le chat-vache ouvre toujours la séance ; le reste tourne d'une séance à l'autre.
        let rest = Array(base.dropFirst())
        let shift = variationSeed % rest.count
        let ids = [base[0]] + Array(rest[shift...] + rest[..<shift])
        return ids.prefix(count).enumerated().compactMap { i, id in
            guard let e = ExerciseLibrary.byID[id], e.isSafe(with: pains) else { return nil }
            return StrengthBlock(order: i, exerciseID: e.id, name: e.name, sets: 2, repsMin: e.isTimed ? 1 : 8, repsMax: e.isTimed ? 1 : 10,
                                 targetRIR: 5, load: nil, loadNote: "Sans charge, amplitude confortable.", restSeconds: 20,
                                 durationSeconds: e.isTimed ? 40 : nil, alternatives: [], cue: e.cue)
        }
    }

    /// Estimation de la durée (min) d'une liste d'exercices.
    public static func estimatedMinutes(_ blocks: [StrengthBlock]) -> Int {
        let seconds = blocks.reduce(0) { acc, b in
            let work = b.durationSeconds ?? max(25, b.repsMax * 4)
            return acc + b.sets * (work + b.restSeconds) + 45 // installation
        }
        return Int((Double(seconds) / 60).rounded()) + 10 // échauffement + retour au calme
    }

    func fit(_ blocks: [StrengthBlock], minutes: Int) -> [StrengthBlock] {
        var b = blocks
        while SessionBuilder.estimatedMinutes(b) > minutes, b.count > 2 {
            // On retire d'abord les exercices accessoires de fin de séance, puis on réduit les séries.
            if b.count > 3 { b.removeLast() } else if let i = b.indices.max(by: { b[$0].sets < b[$1].sets }), b[i].sets > 2 { b[i].sets -= 1 } else { break }
        }
        return b
    }

    // MARK: Cardio

    func step(_ index: Int, _ kind: CardioStepKind, _ minutes: Double, zone: Int, _ label: String) -> CardioStep {
        let r = zones.range(zone: zone)
        return CardioStep(index: index, kind: kind, minutes: minutes, zone: zone, hrLow: r.0, hrHigh: r.1, label: label)
    }

    public func cardio(kind: SessionKind, sport: SportKind, mod: Modulation, availableMinutes: Int) -> CardioPlan {
        let deload = position.isDeload
        switch kind {
        case .intervalRun, .intervalBike, .intervalRow:
            var reps: Int
            var work: Double
            var rec: Double
            var zone: Int
            // Trois formats par bloc, en rotation : même intensité visée, temps d'effort total proche.
            let formats: [(Int, Double, Double, Int)]
            switch position.block {
            case .foundation: formats = [(4, 6, 2, 3), (3, 8, 2, 3), (6, 4, 1.5, 3)]
            case .development: formats = [(5, 3, 2, 4), (8, 2, 1, 4), (4, 4, 2.5, 4)]
            case .intensification: formats = [(10, 1, 1, 5), (6, 2, 2, 5), (12, 0.75, 1.25, 5)]
            }
            let f = formats[variationSeed % formats.count]
            reps = f.0; work = f.1; rec = f.2; zone = f.3
            var label = "Effort zone \(zone)"
            if vo2Focus && position.block != .foundation {
                // Intervalles longs à 90–95 % FCmax (protocole « 4 × 4 » de Helgerud et al., 2007) puis 3 min.
                if position.block == .development { reps = 4; work = 4; rec = 3; zone = 4; label = "4 min à 90–95 % FCmax (méthode 4 × 4)" }
                else { reps = 5; work = 3; rec = 2; zone = 5; label = "3 min très dur (VO2 max)" }
            }
            if position.weekInBlock == 2 { reps += 1 }
            if position.weekInBlock == 3 { reps += vo2Focus ? 1 : 2 }
            let plannedZone = zone
            if deload { reps = max(2, reps / 2); zone = max(3, zone - 1); label = "Effort zone \(zone) (semaine allégée)" }
            if profile.level == .beginner { reps = max(2, reps - 1) }
            reps = max(2, Int((Double(reps) * mod.volumeFactor).rounded()))
            zone = min(zone, mod.maxZone)
            if zone != plannedZone && !deload { label = "Effort zone \(zone) (intensité plafonnée aujourd'hui)" }
            let wu = step(0, .warmup, 12, zone: 1, "Échauffement progressif + 3 accélérations")
            let cd = step(3, .cooldown, 8, zone: 1, "Retour au calme")
            var plan = CardioPlan(sport: sport, warmup: wu, intervals: [step(1, .work, work, zone: zone, label),
                                                                        step(2, .recovery, rec, zone: 1, "Récupération active")],
                                  repeats: reps, cooldown: cd)
            while plan.totalMinutes > Double(availableMinutes), plan.repeats > 2 { plan.repeats -= 1 }
            return plan
        case .tempoRun:
            let blockMin: Double = position.block == .foundation ? 8 : (position.block == .development ? 12 : 15)
            let plan = CardioPlan(sport: sport, warmup: step(0, .warmup, 12, zone: 1, "Échauffement"),
                                  intervals: [step(1, .work, blockMin, zone: min(3, mod.maxZone), "Allure seuil (zone 3)"),
                                              step(2, .recovery, 3, zone: 1, "Récupération")],
                                  repeats: deload ? 1 : 2, cooldown: step(3, .cooldown, 8, zone: 1, "Retour au calme"))
            return plan
        default:
            // Endurance fondamentale / sortie longue / récupération
            var main = Double(30 + 5 * position.weekInBlock + 5 * position.block.rawValue)
            if kind == .longRun { main *= 1.6 }
            if deload { main *= 0.7 }
            if kind == .activeRecovery { main = 20 }
            main = min(main * mod.volumeFactor, Double(availableMinutes - 10))
            main = max(10, main)
            let z = kind == .activeRecovery ? 1 : min(2, mod.maxZone)
            let wu = step(0, .warmup, 5, zone: 1, "Mise en route")
            let cd = step(3, .cooldown, 5, zone: 1, "Retour au calme")
            if z == 2 && kind != .longRun && main >= 25 {
                switch variationSeed % 3 {
                case 1:
                    // Progressif : on finit en haut de zone 2.
                    let a = (main * 0.6).rounded(), b = main.rounded() - a
                    return CardioPlan(sport: sport, warmup: wu,
                                      intervals: [step(1, .work, a, zone: 2, "Endurance fondamentale, allure facile"),
                                                  step(2, .work, b, zone: 2, "Progressif : haut de zone 2, toujours en aisance respiratoire")],
                                      repeats: 1, cooldown: cd)
                case 2:
                    // Endurance + lignes droites (accélérations courtes et relâchées, sans essoufflement).
                    let block = (main / 6).rounded()
                    return CardioPlan(sport: sport, warmup: step(0, .warmup, max(3, main.rounded() - block * 6 + 5), zone: 1, "Mise en route puis endurance facile"),
                                      intervals: [step(1, .work, block - 0.5, zone: 2, "Endurance fondamentale"),
                                                  step(2, .work, 0.5, zone: 3, "Accélération relâchée 20–30 s (technique, pas d'essoufflement)")],
                                      repeats: 6, cooldown: cd)
                default: break
                }
            }
            return CardioPlan(sport: sport, warmup: wu,
                              intervals: [step(1, .work, main.rounded(), zone: z, z == 1 ? "Très facile, respiration nasale" : "Endurance fondamentale : conversation possible")],
                              repeats: 1, cooldown: cd)
        }
    }

    public func stairsPlan(mod: Modulation, availableMinutes: Int) -> CardioPlan {
        var reps = position.block == .foundation ? 5 : (position.block == .development ? 6 : 8)
        if position.isDeload { reps = 3 }
        reps = max(2, Int((Double(reps) * mod.volumeFactor).rounded()))
        let vest = profile.equipment.contains(.weightedVest) ? " avec gilet lesté" : ""
        var plan = CardioPlan(sport: .stairs, warmup: step(0, .warmup, 8, zone: 1, "Échauffement : montée lente sans charge"),
                              intervals: [step(1, .work, 3, zone: min(4, mod.maxZone), "Montée régulière\(vest)"),
                                          step(2, .recovery, 2, zone: 1, "Descente prudente / récupération")],
                              repeats: reps, cooldown: step(3, .cooldown, 5, zone: 1, "Retour au calme"))
        while plan.totalMinutes > Double(availableMinutes), plan.repeats > 2 { plan.repeats -= 1 }
        return plan
    }
}
