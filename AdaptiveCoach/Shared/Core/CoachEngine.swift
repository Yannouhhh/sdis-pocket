import Foundation

public struct CoachContext: Sendable {
    public var now: Date
    public var report: ReadinessReport
    public var profile: ProfileData
    public var programStart: Date
    public var checkIn: CheckInData?
    public var shifts: [ShiftData]
    public var workouts: [WorkoutRecord]       // dédoublonnés, 90 j
    public var setHistory: [SetLog]
    public var doneSlotsThisWeek: [SlotCategory]
    public var forcedKind: SessionKind?        // choix manuel de l'utilisateur (alternative)
    public var adaptation: AdaptationState?    // bilan hebdomadaire / mensuel
    /// Matériel disponible aujourd'hui (remplace celui du profil pour la journée ; nil = matériel habituel).
    public var equipmentToday: [Equipment]?
    /// Séances proposées les jours précédents (la plus récente en premier) : sert à varier les propositions.
    public var recentPlanKinds: [SessionKind]

    public init(now: Date, report: ReadinessReport, profile: ProfileData, programStart: Date, checkIn: CheckInData?,
                shifts: [ShiftData], workouts: [WorkoutRecord], setHistory: [SetLog], doneSlotsThisWeek: [SlotCategory],
                forcedKind: SessionKind? = nil, adaptation: AdaptationState? = nil, equipmentToday: [Equipment]? = nil,
                recentPlanKinds: [SessionKind] = []) {
        self.now = now; self.report = report; self.profile = profile; self.programStart = programStart; self.checkIn = checkIn
        self.shifts = shifts; self.workouts = workouts; self.setHistory = setHistory; self.doneSlotsThisWeek = doneSlotsThisWeek
        self.forcedKind = forcedKind; self.adaptation = adaptation; self.equipmentToday = equipmentToday
        self.recentPlanKinds = recentPlanKinds
    }
}

/// Coach adaptatif : règles explicites, ordonnées, toutes justifiées dans `reasons`.
/// Aucun appel réseau, aucune IA externe : tout est calculé sur l'appareil.
public enum CoachEngine {
    public static func recommend(_ input: CoachContext, calendar: Calendar = .current) -> SessionPlan {
        var ctx = input
        var equipmentNote: String?
        let today0 = calendar.startOfDay(for: input.now)
        let today1 = calendar.date(byAdding: .day, value: 1, to: today0) ?? today0
        let dutyToday = input.shifts.contains { $0.start >= today0 && $0.start < today1 }
        if let today = input.equipmentToday {
            ctx.profile.equipment = Array(Set(today).union([.bodyweight]))
            equipmentNote = EquipmentPresets.note(for: ctx.profile.equipment)
        } else if dutyToday, let duty = input.profile.dutyEquipment {
            ctx.profile.equipment = Array(Set(duty).union([.bodyweight]))
            equipmentNote = EquipmentPresets.note(for: ctx.profile.equipment).replacingOccurrences(of: "Matériel du jour", with: "Matériel de garde")
        }
        let day = calendar.startOfDay(for: ctx.now)
        let rec = ctx.report.recovery
        let score = rec.score
        let band = rec.band
        var position = ProgramEngine.position(start: ctx.programStart, on: day, calendar: calendar)
        let adapt = ctx.adaptation
        if adapt?.forceDeload == true && !position.isDeload { position.deloadOverride = true }
        let pains = ctx.checkIn?.pains ?? []
        let zones = HeartRateZones(rest: ctx.report.restingHRUsed, max: ctx.report.maxHRUsed)
        let builder = SessionBuilder(profile: ctx.profile, position: position, setHistory: ctx.setHistory, pains: pains,
                                     zones: zones, now: ctx.now, calendar: calendar, emphasis: adapt?.emphasis,
                                     stalledExerciseIDs: Set(adapt?.stalledExerciseIDs ?? []))
        let weekday = calendar.component(.weekday, from: day)
        let available = ctx.checkIn?.availableMinutes ?? ctx.profile.availability.minutes(for: weekday)

        var reasons: [String] = []
        var cautions: [String] = []
        if let s = score, let b = band {
            reasons.append("Récupération \(s)/100 — \(b.label.lowercased()). \(b.advice)")
        } else {
            reasons.append("Score de récupération indisponible : recommandation prudente.")
        }
        if let sleep = rec.sleep.duration { reasons.append("Sommeil : \(Formatting.hours(sleep)).") }
        if let t = rec.hrvTrendText { reasons.append(t) }
        reasons.append(position.label + ".")
        if let n = equipmentNote { reasons.append(n) }
        if let a = adapt, a.verdict != .maintain || a.emphasis != nil || a.overtraining.level > 0 {
            reasons.append(a.summary)
            reasons.append(contentsOf: a.reasons.prefix(2))
        }
        if let a = adapt, a.overtraining.level >= 2 {
            cautions.append("Signaux de fatigue accumulée : " + a.overtraining.signals.joined(separator: " ") + " Si la fatigue persiste malgré l'allègement, parlez-en à un médecin.")
        }
        if rec.confidence == .low {
            cautions.append("Données insuffisantes ou incomplètes : la recommandation est volontairement prudente. Portez la montre la nuit et remplissez le bilan du matin.")
        }

        // Contexte des gardes
        let dayStart = day
        let dayEnd = calendar.date(byAdding: .day, value: 1, to: day) ?? day
        // Garde qui commence aujourd'hui (jour, nuit ce soir ou 24 h).
        let onDuty = ctx.shifts.first { $0.start >= dayStart && $0.start < dayEnd }
        let postNight = ctx.shifts.first { $0.type.includesNight && $0.end > dayStart.addingTimeInterval(-6 * 3600) && $0.end <= dayStart.addingTimeInterval(14 * 3600) && $0.start < dayStart }
        let shiftTomorrow = ctx.shifts.first { $0.start >= dayEnd && $0.start < dayEnd.addingTimeInterval(24 * 3600) }

        func make(_ kind: SessionKind, mod baseMod: Modulation, title: String? = nil, extraReasons: [String] = [], minutesCap: Int? = nil) -> SessionPlan {
            let minutes = max(15, min(available > 0 ? available : 30, minutesCap ?? 999))
            var mod = baseMod
            if let a = adapt {
                // Le bilan ne gonfle jamais une semaine allégée ; il peut toujours alléger.
                if a.volumeFactor < 1 || !position.isDeload { mod.volumeFactor *= a.volumeFactor }
                if let cap = a.maxZoneCap { mod.maxZone = min(mod.maxZone, cap) }
            }
            var plan = build(kind: kind, builder: builder, mod: mod, minutes: minutes, profile: ctx.profile, day: day)
            plan.reasons = reasons + extraReasons + (mod.note.map { [$0] } ?? [])
            plan.cautions = cautions
            plan.confidence = rec.confidence
            plan.programLabel = position.label
            if let t = title { plan.title = t }
            return plan
        }

        // 0. Choix manuel
        if let forced = ctx.forcedKind {
            let mod = modulation(for: band, acwr: ctx.report.load.acwr)
            return make(forced, mod: mod, extraReasons: ["Séance choisie manuellement."])
        }

        // 1. Sécurité : maladie
        let declaredIll = ctx.checkIn?.illness ?? false
        if declaredIll || rec.illnessSignals.count >= 2 {
            cautions.append("En cas de fièvre, de symptômes thoraciques ou généraux : repos complet. Règle du « cou » : symptômes au-dessus du cou seulement → activité très légère possible ; en dessous → repos.")
            cautions.append("Si les symptômes persistent ou s'aggravent, consultez un médecin. Ce score n'est pas un diagnostic.")
            let reason = declaredIll ? "Vous avez signalé être malade." : "Plusieurs signaux inhabituels : " + rec.illnessSignals.joined(separator: " ; ") + "."
            return make(.rest, mod: .normal, extraReasons: [reason])
        }

        // 2. Sécurité : douleur
        let maxPain = ctx.checkIn?.maxPain ?? 0
        if maxPain >= 7 {
            cautions.append("Douleur importante : pas d'entraînement sur la zone. Si elle persiste plus de quelques jours, s'aggrave, ou s'accompagne de gonflement, consultez un professionnel de santé.")
            return make(.mobility, mod: Modulation(volumeFactor: 0.6, rirBonus: 3, loadFactor: 0, maxZone: 1, note: nil),
                        title: "Mobilité douce (hors zone douloureuse)", extraReasons: ["Douleur déclarée \(maxPain)/10."], minutesCap: 20)
        }
        if maxPain >= 4 {
            let regions = pains.filter { $0.intensity >= 4 }.map { $0.region.label.lowercased() }.joined(separator: ", ")
            cautions.append("Douleur modérée (\(regions)) : les exercices sollicitant cette zone sont exclus. Arrêtez si la douleur augmente pendant l'effort.")
        }

        // 3. Récupération très faible
        if let s = score, s < 35 {
            return make(.activeRecovery, mod: Modulation(volumeFactor: 0.7, rirBonus: 3, loadFactor: 0, maxZone: 1, note: nil),
                        extraReasons: ["Récupération trop basse pour une séance productive : l'objectif est de favoriser la récupération."], minutesCap: 30)
        }
        if score == nil && rec.confidence == .low && ctx.checkIn == nil {
            return make(.enduranceRun.withSport(preferredCardio(ctx, pains: pains, day: day)), mod: Modulation(volumeFactor: 0.8, rirBonus: 1, loadFactor: 0.9, maxZone: 2, note: nil),
                        title: "Endurance facile (données insuffisantes)",
                        extraReasons: ["Sans données de nuit ni bilan, une séance facile est le choix le plus sûr."], minutesCap: 45)
        }

        // 4. Disponibilité
        if available < 15 {
            // Le conseil lié au score (« séance prévue… ») n'a pas de sens un jour sans séance prévue.
            if let s = score, let b = band, let i = reasons.firstIndex(where: { $0.hasPrefix("Récupération \(s)/100") }) {
                reasons[i] = "Récupération \(s)/100 — \(b.label.lowercased())."
            }
            var restPlan = make(.rest, mod: .normal, title: "Repos (jour non disponible)",
                                extraReasons: ["Pas de disponibilité aujourd'hui selon vos réglages (Profil › Disponibilités). Envie de vous entraîner quand même ? Touchez « M’entraîner quand même » et, si besoin, « Matériel aujourd’hui »."])
            let tpl = ProgramEngine.weeklyTemplate(profile: ctx.profile, emphasis: adapt?.emphasis)
            let left = ProgramEngine.remainingSlots(template: tpl, doneThisWeek: ctx.doneSlotsThisWeek)
            restPlan.alternativeKinds = alternatives(excluding: .rest, remaining: left.isEmpty ? [.strengthFull, .endurance] : left,
                                                     ctx: ctx, pains: pains, day: day, position: position, band: band)
            return restPlan
        }

        // 5. Gardes
        if let d = onDuty {
            return make(ctx.profile.firefighterMode ? .gripCore : .mobility,
                        mod: Modulation(volumeFactor: 0.6, rirBonus: 2, loadFactor: 0.85, maxZone: 2, note: nil),
                        title: "Séance de garde (courte, interruptible)",
                        extraReasons: ["\(d.type.label) aujourd'hui : séance courte qui ne compromet pas votre disponibilité opérationnelle."],
                        minutesCap: 25)
        }
        if let p = postNight {
            let n = p.nightInterventions ?? 0
            cautions.append("Sortie de garde : évitez la conduite et les efforts intenses en cas de somnolence. Une sieste de 20–30 min est bénéfique.")
            if n >= 2 || (score ?? 50) < 55 {
                return make(.mobility, mod: Modulation(volumeFactor: 0.8, rirBonus: 3, loadFactor: 0, maxZone: 1, note: nil),
                            extraReasons: ["Sortie de garde de nuit\(n > 0 ? " avec \(n) intervention(s)" : "") : priorité à la récupération."], minutesCap: 25)
            }
            return make(.enduranceRun.withSport(preferredCardio(ctx, pains: pains, day: day)),
                        mod: Modulation(volumeFactor: 0.7, rirBonus: 2, loadFactor: 0.8, maxZone: 2, note: nil),
                        title: "Endurance facile post-garde",
                        extraReasons: ["Sortie de garde de nuit : endurance facile uniquement."], minutesCap: 40)
        }

        // 6. Choix du créneau du programme
        let template = ProgramEngine.weeklyTemplate(profile: ctx.profile, emphasis: adapt?.emphasis)
        let remaining = ProgramEngine.remainingSlots(template: template, doneThisWeek: ctx.doneSlotsThisWeek)
        let mod = modulation(for: band, acwr: ctx.report.load.acwr)
        let lastUse = LoadEngine.lastHardUse(workouts: ctx.workouts, sets: ctx.setHistory, library: ExerciseLibrary.byID)
        func hoursSince(_ groups: [MuscleGroup]) -> Double {
            let dates = groups.compactMap { lastUse[$0] }
            guard let last = dates.max() else { return 999 }
            return ctx.now.timeIntervalSince(last) / 3600
        }
        let lowerRest = hoursSince([.quads, .hamstrings, .glutes])
        let upperRest = hoursSince([.chest, .back, .shoulders])

        // Jours d'entraînement restants dans la semaine (aujourd'hui inclus)
        let monday = ProgramEngine.mondayOfWeek(day, calendar: calendar)
        let sunday = calendar.date(byAdding: .day, value: 6, to: monday) ?? day
        var daysLeft = 0
        var cursor = day
        while cursor <= sunday {
            let wd = calendar.component(.weekday, from: cursor)
            let hasShift = ctx.shifts.contains { calendar.isDate($0.start, inSameDayAs: cursor) }
            if ctx.profile.availability.minutes(for: wd) >= 20 && !hasShift { daysLeft += 1 }
            cursor = calendar.date(byAdding: .day, value: 1, to: cursor) ?? sunday.addingTimeInterval(86400)
        }
        if remaining.count > daysLeft && daysLeft > 0 {
            reasons.append("\(remaining.count) séances restantes pour \(daysLeft) jour(s) disponible(s) : certaines seront regroupées ou reportées.")
        }

        // 3 jours consécutifs chargés → repos conseillé si de la marge existe
        let recentLoads = ctx.report.load.dailyLoads.dropLast().suffix(3)
        let consecutiveHard = recentLoads.count == 3 && recentLoads.allSatisfy { $0 > 150 }
        let slack = daysLeft - remaining.count
        if remaining.isEmpty {
            if let b = band, b == .excellent || b == .good, available >= 30 {
                return make(.enduranceRun.withSport(preferredCardio(ctx, pains: pains, day: day)), mod: Modulation(volumeFactor: 0.7, rirBonus: 2, loadFactor: 1, maxZone: 2, note: nil),
                            title: "Séance bonus : endurance facile",
                            extraReasons: ["Toutes les séances de la semaine sont faites. Optionnel : endurance facile ou repos."], minutesCap: 45)
            }
            return make(.mobility, mod: .normal, title: "Mobilité / repos", extraReasons: ["Programme de la semaine terminé : récupération."], minutesCap: 25)
        }
        if (consecutiveHard && slack > 0) || (band == .low && slack > 0) {
            return make(.mobility, mod: .normal, title: "Récupération : mobilité",
                        extraReasons: [consecutiveHard ? "Trois jours chargés d'affilée : une journée de récupération est programmée (il reste de la marge cette semaine)."
                                                       : "Récupération limitée et marge disponible dans la semaine : la séance prévue est décalée."],
                        minutesCap: 25)
        }

        var chosen: SlotCategory?
        var why: [String] = []
        // Variété : la séance proposée hier (et non faite) passe en dernier, puis on privilégie le type de séance
        // réalisé il y a le plus longtemps. L'ordre du programme ne sert plus qu'à départager.
        let yesterdaySlot = ctx.recentPlanKinds.first.map(\.slot)
        var lastDone: [SlotCategory: Date] = [:]
        for w in ctx.workouts { if let s = ProgramEngine.slot(for: w) { lastDone[s] = max(lastDone[s] ?? .distantPast, w.start) } }
        let ordered = remaining.enumerated().sorted { a, b in
            let ka = (a.element == yesterdaySlot ? 1 : 0, lastDone[a.element] ?? .distantPast, a.offset)
            let kb = (b.element == yesterdaySlot ? 1 : 0, lastDone[b.element] ?? .distantPast, b.offset)
            return ka < kb
        }.map(\.element)
        if let y = yesterdaySlot, remaining.contains(y), ordered.first != y, remaining.first == y {
            why.append("Pour varier, la séance proposée hier passe après les autres.")
        }
        for slot in ordered {
            switch slot {
            case .intensity, .operational:
                if band == .low || band == .moderate { why.append("\(slot.label) reportée : récupération insuffisante pour de l'intensité."); continue }
                if let r = ctx.report.load.acwr, r > 1.5 { why.append("\(slot.label) reportée : pic de charge (ratio \(Formatting.number(r, decimals: 2)))."); continue }
                if shiftTomorrow != nil { why.append("\(slot.label) évitée : garde demain, on préserve la fraîcheur."); continue }
                if available < 25 { continue }
                if slot == .operational && lowerRest < 36 { why.append("Circuit opérationnel reporté : jambes sollicitées il y a \(Int(lowerRest)) h."); continue }
            case .strengthLower:
                if lowerRest < 48 { why.append("Bas du corps sollicité il y a \(Int(lowerRest)) h (< 48 h) : autre séance choisie."); continue }
                if shiftTomorrow?.type == .full24 && band != .excellent { why.append("Jambes lourdes évitées la veille d'une garde de 24 h."); continue }
                if available < 30 { continue }
            case .strengthUpper:
                if upperRest < 48 { why.append("Haut du corps sollicité il y a \(Int(upperRest)) h (< 48 h)."); continue }
                if available < 30 { continue }
            case .strengthFull:
                if lowerRest < 48 || upperRest < 48 { why.append("Full body reporté : groupes musculaires encore en récupération."); continue }
                if available < 35 { continue }
            case .endurance, .recovery:
                break
            }
            chosen = slot
            break
        }
        // Repli : endurance facile, toujours compatible
        let slot = chosen ?? .endurance
        if chosen == nil { why.append("Aucun créneau prioritaire compatible aujourd'hui : endurance fondamentale.") }

        let kind = sessionKind(for: slot, ctx: ctx, position: position, pains: pains, day: day, band: band)
        var extra = why
        if let t = shiftTomorrow { extra.append("\(t.type.label) demain : charge maîtrisée pour arriver frais.") }
        if let r = ctx.report.load.acwr { extra.append("Charge : \(ctx.report.load.acwrZone.lowercased()) (ratio \(Formatting.number(r, decimals: 2))).") }
        var finalMod = mod
        if shiftTomorrow != nil { finalMod.volumeFactor = min(finalMod.volumeFactor, 0.85); finalMod.rirBonus = max(finalMod.rirBonus, 1) }
        var plan = make(kind, mod: finalMod, extraReasons: extra)
        plan.alternativeKinds = alternatives(excluding: kind, remaining: remaining, ctx: ctx, pains: pains, day: day, position: position, band: band)
        return plan
    }

    // MARK: Aides

    static func modulation(for band: RecoveryBand?, acwr: Double?) -> Modulation {
        var m: Modulation
        switch band {
        case .excellent?, .good?: m = .normal
        case .moderate?: m = Modulation(volumeFactor: 0.8, rirBonus: 1, loadFactor: 0.95, maxZone: 4,
                                       note: "Récupération correcte : volume −20 %, 1 répétition de plus en réserve.")
        case .low?: m = Modulation(volumeFactor: 0.65, rirBonus: 2, loadFactor: 0.9, maxZone: 2,
                                  note: "Récupération limitée : volume −35 %, intensité basse.")
        case .veryLow?: m = Modulation(volumeFactor: 0.5, rirBonus: 3, loadFactor: 0.8, maxZone: 1, note: nil)
        case nil: m = Modulation(volumeFactor: 0.8, rirBonus: 1, loadFactor: 0.95, maxZone: 3, note: "Récupération inconnue : séance un peu allégée par prudence.")
        }
        if let r = acwr, r > 1.5 {
            m.volumeFactor = min(m.volumeFactor, 0.75)
            m.maxZone = min(m.maxZone, 3)
            m.note = (m.note.map { $0 + " " } ?? "") + "Pic de charge récent : volume réduit."
        }
        return m
    }

    static func preferredCardio(_ ctx: CoachContext, pains: [PainReport], day: Date) -> SportKind {
        var options = ctx.profile.preferredCardio.filter { [.running, .cycling, .rowing].contains($0) }
        if options.isEmpty { options = [.running] }
        let lowerPain = pains.contains { $0.intensity >= 4 && [.knee, .ankle, .foot, .hip].contains($0.region) }
        if lowerPain { options = options.filter { $0 != .running } }
        let backPain = pains.contains { $0.intensity >= 4 && $0.region == .lowerBack }
        if backPain { options = options.filter { $0 != .rowing } }
        if !ctx.profile.equipment.contains(.rower) { options = options.filter { $0 != .rowing } }
        if options.isEmpty { options = lowerPain ? [.cycling] : [.running] }
        let ordinal = Calendar.current.ordinality(of: .day, in: .year, for: day) ?? 0
        return options[ordinal % options.count]
    }

    static func sessionKind(for slot: SlotCategory, ctx: CoachContext, position: ProgramPosition, pains: [PainReport], day: Date, band: RecoveryBand?) -> SessionKind {
        let sport = preferredCardio(ctx, pains: pains, day: day)
        switch slot {
        case .endurance:
            let weekday = Calendar.current.component(.weekday, from: day)
            let isWeekend = weekday == 1 || weekday == 7
            if isWeekend && sport == .running && ctx.profile.availability.minutes(for: weekday) >= 60 && (band == .good || band == .excellent) && !position.isDeload {
                return .longRun
            }
            return SessionKind.enduranceRun.withSport(sport)
        case .intensity:
            if position.block == .foundation && sport == .running && position.weekInBlock >= 2 { return .tempoRun }
            return SessionKind.intervalRun.withSport(sport)
        case .strengthFull: return .strengthFull
        case .strengthUpper: return .strengthUpper
        case .strengthLower: return .strengthLower
        case .operational:
            // Rotation séance après séance : circuit, préhension/gainage, escaliers lestés (si disponibles).
            let ordinal = Int((Calendar.current.startOfDay(for: day).timeIntervalSince1970 / 86400).rounded())
            let options: [SessionKind] = ctx.profile.equipment.contains(.stairs) ? [.firefighterCircuit, .stairsLoaded, .gripCore] : [.firefighterCircuit, .gripCore]
            return options[ordinal % options.count]
        case .recovery: return .mobility
        }
    }

    static func alternatives(excluding kind: SessionKind, remaining: [SlotCategory], ctx: CoachContext, pains: [PainReport], day: Date,
                             position: ProgramPosition, band: RecoveryBand?) -> [SessionKind] {
        var out: [SessionKind] = []
        for s in remaining {
            let k = sessionKind(for: s, ctx: ctx, position: position, pains: pains, day: day, band: band)
            if k != kind && !out.contains(k) { out.append(k) }
        }
        for k in [SessionKind.mobility, .activeRecovery, .rest] where k != kind && !out.contains(k) { out.append(k) }
        return Array(out.prefix(5))
    }

    static func build(kind: SessionKind, builder: SessionBuilder, mod: Modulation, minutes: Int, profile: ProfileData, day: Date) -> SessionPlan {
        var plan = SessionPlan(date: day, kind: kind, title: kind.label, durationMinutes: minutes, intensity: .moderate, targetRPE: 6,
                               headline: "", reasons: [], cautions: [], confidence: .medium)
        let warmupStrength = ["5 min cardio léger (rameur, vélo ou corde)", "Mobilité hanches, chevilles, épaules", "2 séries d'approche progressives sur le premier exercice"]
        let cooldown = ["5 min de marche ou vélo très facile", "Respiration lente 2 min", "Étirements doux des muscles sollicités"]
        switch kind {
        case .rest:
            plan.durationMinutes = 0
            plan.intensity = .rest
            plan.targetRPE = 0
            plan.warmup = []
            plan.cooldown = ["Hydratation, alimentation suffisante, sommeil", "Marche légère possible si vous vous sentez bien"]
            plan.headline = "Repos aujourd'hui"
        case .mobility, .activeRecovery:
            plan.blocks = builder.strengthBlocks(for: .mobility, mod: mod, availableMinutes: min(minutes, 30))
            if kind == .activeRecovery {
                plan.cardio = builder.cardio(kind: .activeRecovery, sport: .walking, mod: mod, availableMinutes: min(minutes, 40))
            }
            plan.durationMinutes = min(minutes, kind == .activeRecovery ? 40 : 25)
            plan.intensity = .recovery
            plan.targetRPE = 2
            plan.headline = kind == .activeRecovery ? "Marche ou vélo très facile + mobilité" : "Mobilité et récupération"
        case .strengthFull, .strengthUpper, .strengthLower, .gripCore:
            plan.warmup = warmupStrength
            plan.blocks = builder.strengthBlocks(for: kind, mod: mod, availableMinutes: minutes)
            plan.cooldown = cooldown
            plan.durationMinutes = min(minutes, SessionBuilder.estimatedMinutes(plan.blocks))
            let rir = plan.blocks.first?.targetRIR ?? 2
            plan.targetRPE = max(5, 10 - rir)
            plan.intensity = rir >= 4 ? .easy : (rir >= 2 ? .moderate : .hard)
            plan.headline = "\(plan.blocks.count) exercices · RIR \(rir) · \(plan.durationMinutes) min"
        case .firefighterCircuit:
            plan.warmup = ["8 min : cardio progressif + mobilité dynamique", "1 tour d'essai à 50 %"]
            plan.blocks = builder.firefighterCircuit(mod: mod, availableMinutes: minutes)
            plan.cooldown = cooldown
            let rounds = plan.blocks.first?.sets ?? 3
            plan.durationMinutes = min(minutes, 15 + rounds * plan.blocks.count)
            plan.intensity = mod.maxZone >= 4 ? .hard : .moderate
            plan.targetRPE = mod.maxZone >= 4 ? 8 : 6
            plan.headline = "Circuit \(plan.blocks.count) ateliers × \(rounds) tours"
        case .stairsLoaded:
            plan.cardio = builder.stairsPlan(mod: mod, availableMinutes: minutes)
            plan.durationMinutes = Int(plan.cardio?.totalMinutes ?? Double(minutes))
            plan.intensity = .hard
            plan.targetRPE = 7
            plan.headline = "\(plan.cardio?.repeats ?? 0) montées de 3 min"
        default:
            let sport = kind.sport
            let c = builder.cardio(kind: kind, sport: sport, mod: mod, availableMinutes: minutes)
            plan.cardio = c
            plan.durationMinutes = Int(c.totalMinutes.rounded())
            let maxZone = c.flattened.map(\.zone).max() ?? 2
            plan.intensity = maxZone >= 4 ? .hard : (maxZone == 3 ? .moderate : .easy)
            plan.targetRPE = [1: 2, 2: 3, 3: 5, 4: 7, 5: 9][maxZone] ?? 4
            if c.repeats > 1, let work = c.intervals.first {
                plan.headline = "\(c.repeats) × \(Formatting.number(work.minutes)) min zone \(work.zone)"
            } else if let main = c.intervals.first {
                plan.headline = "\(Formatting.number(main.minutes)) min en zone \(main.zone) (\(main.hrLow ?? 0)–\(main.hrHigh ?? 0) bpm)"
            }
            plan.warmup = []
            plan.cooldown = ["Étirements doux 5 min"]
        }
        if kind != .rest, !profile.firefighterMode, kind == .gripCore { plan.title = "Préhension & gainage" }
        return plan
    }
}

extension SessionKind {
    /// Décline une séance de course vers le sport cardio choisi.
    public func withSport(_ sport: SportKind) -> SessionKind {
        switch (self, sport) {
        case (.enduranceRun, .cycling): return .enduranceBike
        case (.enduranceRun, .rowing): return .enduranceRow
        case (.intervalRun, .cycling): return .intervalBike
        case (.intervalRun, .rowing): return .intervalRow
        default: return self
        }
    }
}
