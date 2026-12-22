import Foundation

public enum MovementPattern: String, Codable, CaseIterable, Sendable {
    case squat, hinge, lunge, horizontalPush, verticalPush, horizontalPull, verticalPull, carry, core, grip, conditioning, mobility, calf

    public var label: String {
        switch self {
        case .squat: return "Squat"
        case .hinge: return "Charnière de hanche"
        case .lunge: return "Fente / unilatéral"
        case .horizontalPush: return "Poussée horizontale"
        case .verticalPush: return "Poussée verticale"
        case .horizontalPull: return "Tirage horizontal"
        case .verticalPull: return "Tirage vertical"
        case .carry: return "Porté"
        case .core: return "Gainage"
        case .grip: return "Préhension"
        case .conditioning: return "Conditionnement"
        case .mobility: return "Mobilité"
        case .calf: return "Mollets"
        }
    }
}

public struct Exercise: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var pattern: MovementPattern
    public var primaryMuscles: [MuscleGroup]
    /// L'exercice est faisable si l'UN de ces ensembles de matériel est disponible.
    public var requiresAny: [[Equipment]]
    /// Zones sollicitées : exclu si douleur ≥ 4/10 sur l'une d'elles.
    public var stressedRegions: [BodyRegion]
    public var isCompound: Bool
    public var usesExternalLoad: Bool
    public var isTimed: Bool
    public var loadIncrement: Double        // kg
    public var difficulty: Int              // 1 (simple) – 3 (technique)
    public var firefighter: Bool            // pertinent pour la préparation opérationnelle
    public var cue: String

    public func isAvailable(with owned: Set<Equipment>) -> Bool {
        let have = owned.union([.bodyweight])
        return requiresAny.contains { Set($0).isSubset(of: have) }
    }

    public func isSafe(with pains: [PainReport]) -> Bool {
        !pains.contains { $0.intensity >= 4 && stressedRegions.contains($0.region) }
    }
}

public enum ExerciseLibrary {
    private static func ex(_ id: String, _ name: String, _ pattern: MovementPattern, _ muscles: [MuscleGroup],
                           _ requires: [[Equipment]], _ regions: [BodyRegion], compound: Bool = true, loaded: Bool = true,
                           timed: Bool = false, inc: Double = 2.5, diff: Int = 1, ff: Bool = false, cue: String) -> Exercise {
        Exercise(id: id, name: name, pattern: pattern, primaryMuscles: muscles, requiresAny: requires, stressedRegions: regions,
                 isCompound: compound, usesExternalLoad: loaded, isTimed: timed, loadIncrement: inc, difficulty: diff,
                 firefighter: ff, cue: cue)
    }

    public static let all: [Exercise] = [
        // Squat
        ex("back_squat", "Squat barre", .squat, [.quads, .glutes], [[.barbell, .rack]], [.knee, .lowerBack, .hip], inc: 5, diff: 3, ff: true,
           cue: "Gainage avant la descente, genoux dans l'axe des pieds."),
        ex("front_squat", "Front squat", .squat, [.quads, .core], [[.barbell, .rack]], [.knee, .wrist], inc: 2.5, diff: 3,
           cue: "Coudes hauts, buste droit."),
        ex("goblet_squat", "Goblet squat", .squat, [.quads, .glutes], [[.kettlebell], [.dumbbells]], [.knee, .hip], inc: 2, diff: 1, ff: true,
           cue: "Charge contre la poitrine, descente contrôlée."),
        ex("sandbag_squat", "Squat sandbag (épaule)", .squat, [.quads, .glutes, .core], [[.sandbag]], [.knee, .lowerBack], inc: 5, diff: 2, ff: true,
           cue: "Alternez l'épaule à chaque série : simule le port d'un tuyau."),
        ex("air_squat", "Squat poids du corps", .squat, [.quads, .glutes], [[.bodyweight]], [.knee], loaded: false, diff: 1,
           cue: "Amplitude complète, rythme régulier."),
        // Charnière
        ex("deadlift", "Soulevé de terre", .hinge, [.hamstrings, .glutes, .back], [[.barbell]], [.lowerBack, .hip], inc: 5, diff: 3, ff: true,
           cue: "Dos neutre, barre au contact des jambes : la base du relevage de victime."),
        ex("trap_bar_dl", "Soulevé de terre haltères", .hinge, [.hamstrings, .glutes, .back], [[.dumbbells]], [.lowerBack, .hip], inc: 2, diff: 2, ff: true,
           cue: "Haltères le long du corps, poussée dans le sol."),
        ex("rdl", "Soulevé de terre jambes tendues (RDL)", .hinge, [.hamstrings, .glutes], [[.barbell], [.dumbbells]], [.lowerBack], inc: 2.5, diff: 2,
           cue: "Hanches vers l'arrière, légère flexion des genoux."),
        ex("kb_swing", "Kettlebell swing", .hinge, [.glutes, .hamstrings, .core], [[.kettlebell]], [.lowerBack], inc: 4, diff: 2, ff: true,
           cue: "Extension explosive des hanches, bras relâchés."),
        ex("hip_thrust", "Hip thrust", .hinge, [.glutes], [[.barbell, .bench], [.dumbbells, .bench]], [.hip], inc: 5, diff: 1,
           cue: "Menton rentré, bassin en rétroversion en haut."),
        ex("glute_bridge", "Pont fessier", .hinge, [.glutes, .hamstrings], [[.bodyweight]], [], loaded: false, diff: 1,
           cue: "Serrez les fessiers 2 s en haut."),
        // Fentes / unilatéral
        ex("bulgarian_split", "Squat bulgare", .lunge, [.quads, .glutes], [[.dumbbells, .bench], [.bench]], [.knee, .hip], inc: 2, diff: 2, ff: true,
           cue: "Pied arrière sur le banc, buste légèrement penché."),
        ex("walking_lunge", "Fentes marchées", .lunge, [.quads, .glutes], [[.dumbbells], [.kettlebell], [.bodyweight]], [.knee], inc: 2, diff: 1, ff: true,
           cue: "Grand pas, genou arrière proche du sol."),
        ex("step_up", "Step-up lesté", .lunge, [.quads, .glutes], [[.dumbbells, .bench], [.weightedVest, .bench], [.bench]], [.knee], inc: 2, diff: 1, ff: true,
           cue: "Poussez uniquement avec la jambe sur le banc : spécifique montée d'escaliers."),
        // Poussées
        ex("bench_press", "Développé couché", .horizontalPush, [.chest, .triceps, .shoulders], [[.barbell, .bench, .rack]], [.shoulder, .elbow], inc: 2.5, diff: 2,
           cue: "Omoplates serrées, pieds ancrés."),
        ex("db_bench", "Développé couché haltères", .horizontalPush, [.chest, .triceps], [[.dumbbells, .bench]], [.shoulder], inc: 2, diff: 1,
           cue: "Descente contrôlée, coudes à 45°."),
        ex("push_up", "Pompes", .horizontalPush, [.chest, .triceps, .core], [[.bodyweight]], [.shoulder, .wrist], loaded: false, diff: 1, ff: true,
           cue: "Corps gainé, poitrine au sol."),
        ex("ohp", "Développé militaire", .verticalPush, [.shoulders, .triceps], [[.barbell]], [.shoulder, .lowerBack], inc: 2.5, diff: 2,
           cue: "Fessiers serrés, barre au-dessus de la tête."),
        ex("db_ohp", "Développé épaules haltères", .verticalPush, [.shoulders, .triceps], [[.dumbbells]], [.shoulder], inc: 2, diff: 1,
           cue: "Gainage, pas de cambrure."),
        ex("dips", "Dips", .verticalPush, [.triceps, .chest], [[.bench], [.pullupBar]], [.shoulder, .elbow], loaded: false, diff: 2,
           cue: "Descente jusqu'à 90° au coude."),
        // Tirages
        ex("pull_up", "Tractions", .verticalPull, [.back, .biceps, .forearms], [[.pullupBar]], [.shoulder, .elbow], loaded: false, inc: 2.5, diff: 2, ff: true,
           cue: "Départ bras tendus, menton au-dessus de la barre."),
        ex("band_pulldown", "Tirage vertical élastique", .verticalPull, [.back, .biceps], [[.bands], [.cableMachine]], [.shoulder], loaded: false, diff: 1,
           cue: "Tirez les coudes vers les hanches."),
        ex("barbell_row", "Rowing barre", .horizontalPull, [.back, .biceps], [[.barbell]], [.lowerBack], inc: 2.5, diff: 2,
           cue: "Buste à 45°, barre vers le nombril."),
        ex("db_row", "Rowing haltère unilatéral", .horizontalPull, [.back, .biceps], [[.dumbbells, .bench], [.dumbbells]], [], inc: 2, diff: 1, ff: true,
           cue: "Dos plat, coude le long du corps : spécifique tirage de tuyau."),
        ex("inverted_row", "Rowing inversé (TRX / barre)", .horizontalPull, [.back, .biceps], [[.trx], [.barbell, .rack]], [], loaded: false, diff: 1,
           cue: "Corps aligné, poitrine vers les poignées."),
        // Mollets
        ex("calf_raise", "Extensions mollets", .calf, [.calves], [[.bodyweight], [.dumbbells]], [.ankle], compound: false, inc: 2, diff: 1,
           cue: "Pause 1 s en haut, descente lente."),
        // Gainage
        ex("plank", "Planche", .core, [.core], [[.bodyweight]], [.lowerBack], compound: false, loaded: false, timed: true, diff: 1, ff: true,
           cue: "Ligne épaules-bassin-chevilles."),
        ex("side_plank", "Planche latérale", .core, [.core], [[.bodyweight]], [.shoulder], compound: false, loaded: false, timed: true, diff: 1,
           cue: "Bassin haut, respiration calme."),
        ex("dead_bug", "Dead bug", .core, [.core], [[.bodyweight]], [], compound: false, loaded: false, diff: 1,
           cue: "Lombaires collées au sol."),
        ex("pallof", "Pallof press", .core, [.core], [[.bands], [.cableMachine]], [], compound: false, loaded: false, diff: 1,
           cue: "Résistez à la rotation."),
        ex("ab_rollout", "Roulette abdominale", .core, [.core], [[.barbell]], [.lowerBack, .shoulder], compound: false, loaded: false, diff: 2,
           cue: "Bassin en rétroversion, aller seulement jusqu'où le dos reste neutre."),
        // Préhension / portés (spécifique pompier)
        ex("farmer_carry", "Marche du fermier", .carry, [.forearms, .core, .shoulders], [[.dumbbells], [.kettlebell]], [.wrist], timed: true, inc: 2, diff: 1, ff: true,
           cue: "Charges lourdes, épaules basses, pas courts : port du matériel."),
        ex("suitcase_carry", "Porté valise unilatéral", .carry, [.core, .forearms], [[.dumbbells], [.kettlebell]], [.wrist, .lowerBack], timed: true, inc: 2, diff: 1, ff: true,
           cue: "Ne penchez pas : anti-flexion latérale."),
        ex("sandbag_carry", "Porté sandbag (bras / épaule)", .carry, [.fullBody, .core], [[.sandbag]], [.lowerBack], timed: true, inc: 5, diff: 2, ff: true,
           cue: "Simulation du port de victime ou de tuyaux."),
        ex("dead_hang", "Suspension à la barre", .grip, [.forearms, .back], [[.pullupBar]], [.shoulder, .wrist], compound: false, loaded: false, timed: true, diff: 1, ff: true,
           cue: "Prise ferme, épaules actives."),
        ex("plate_pinch", "Pince de disques", .grip, [.forearms], [[.barbell]], [.wrist], compound: false, timed: true, inc: 2.5, diff: 1, ff: true,
           cue: "Deux disques pincés, sans les décoller."),
        ex("towel_hang", "Suspension serviette", .grip, [.forearms], [[.pullupBar]], [.wrist, .elbow], compound: false, loaded: false, timed: true, diff: 2, ff: true,
           cue: "Simule la prise d'une lance ou d'un tuyau."),
        // Conditionnement / opérationnel
        ex("sled_drag", "Tirage traîneau à reculons", .conditioning, [.quads, .back, .forearms], [[.sled]], [.knee], timed: true, inc: 10, diff: 1, ff: true,
           cue: "Simulation de traction de victime."),
        ex("dummy_drag", "Traction sandbag au sol", .conditioning, [.back, .hamstrings, .forearms], [[.sandbag]], [.lowerBack], timed: true, inc: 5, diff: 1, ff: true,
           cue: "Recul en position basse, dos neutre."),
        ex("burpee", "Burpees", .conditioning, [.fullBody], [[.bodyweight]], [.wrist, .shoulder, .knee], loaded: false, diff: 1, ff: true,
           cue: "Rythme régulier plutôt qu'explosif en fin de série."),
        ex("stair_climb", "Montée d'escaliers lestée", .conditioning, [.quads, .glutes, .calves], [[.stairs, .weightedVest], [.stairs]], [.knee, .ankle], timed: true, inc: 5, diff: 1, ff: true,
           cue: "Gilet lesté si possible (ARI ≈ 15–20 kg) ; descente prudente."),
        ex("bear_crawl", "Marche de l'ours", .conditioning, [.fullBody, .core], [[.bodyweight]], [.wrist, .shoulder], loaded: false, timed: true, diff: 1, ff: true,
           cue: "Genoux à 5 cm du sol : progression en espace confiné."),
        ex("mb_slam", "Lancer médecine-ball au sol", .conditioning, [.fullBody], [[.medicineBall]], [.shoulder, .lowerBack], diff: 1, ff: true,
           cue: "Simule les gestes de forcement (outil de frappe)."),
        ex("kb_clean_press", "Épaulé-développé kettlebell", .conditioning, [.fullBody, .shoulders], [[.kettlebell]], [.shoulder, .wrist], inc: 4, diff: 2, ff: true,
           cue: "Lever du matériel au-dessus de la tête."),
        ex("tgu", "Turkish get-up", .core, [.core, .shoulders], [[.kettlebell], [.dumbbells]], [.shoulder], inc: 2, diff: 3, ff: true,
           cue: "Lent et contrôlé : stabilité de l'épaule."),
        ex("row_sprint", "Sprint rameur", .conditioning, [.fullBody], [[.rower]], [.lowerBack], loaded: false, timed: true, diff: 1, ff: true,
           cue: "Jambes-buste-bras, puis retour inverse."),
        // Sans matériel
        ex("sl_rdl", "Soulevé de terre unijambiste", .hinge, [.hamstrings, .glutes, .core], [[.bodyweight], [.dumbbells], [.kettlebell]], [.lowerBack, .ankle], loaded: false, diff: 2,
           cue: "Bassin horizontal, la jambe arrière et le buste basculent ensemble."),
        ex("pike_push_up", "Pompes piquées (épaules)", .verticalPush, [.shoulders, .triceps], [[.bodyweight]], [.shoulder, .wrist], loaded: false, diff: 2,
           cue: "Hanches hautes, la tête descend entre les mains."),
        ex("table_row", "Rowing sous une table", .horizontalPull, [.back, .biceps], [[.bodyweight]], [.shoulder], loaded: false, diff: 1,
           cue: "Table lourde et stable uniquement ; corps gainé, poitrine vers le bord."),
        ex("prone_w_pull", "Tirage dorsal allongé (Superman W)", .verticalPull, [.back, .shoulders], [[.bodyweight]], [.lowerBack], compound: false, loaded: false, diff: 1,
           cue: "Bras décollés, coudes tirés vers les côtes, omoplates serrées 2 s."),
        // Mobilité
        ex("mob_thoracic", "Rotations thoraciques", .mobility, [.back], [[.bodyweight]], [], compound: false, loaded: false, diff: 1,
           cue: "Respiration lente, amplitude progressive."),
        ex("mob_hip_9090", "Mobilité hanches 90/90", .mobility, [.glutes], [[.bodyweight]], [], compound: false, loaded: false, diff: 1,
           cue: "Buste droit, alternez les côtés."),
        ex("mob_couch", "Étirement fléchisseurs de hanche", .mobility, [.quads], [[.bodyweight]], [], compound: false, loaded: false, timed: true, diff: 1,
           cue: "Bassin en rétroversion."),
        ex("mob_ankle", "Mobilité cheville genou-mur", .mobility, [.calves], [[.bodyweight]], [], compound: false, loaded: false, diff: 1,
           cue: "Talon au sol."),
        ex("mob_shoulder", "Passe-épaules élastique", .mobility, [.shoulders], [[.bands], [.bodyweight]], [], compound: false, loaded: false, diff: 1,
           cue: "Bras tendus, sans forcer."),
        ex("mob_catcow", "Chat-vache", .mobility, [.back], [[.bodyweight]], [], compound: false, loaded: false, diff: 1,
           cue: "Mouvement segmentaire de la colonne."),
        ex("mob_hamstring", "Étirement ischios dynamique", .mobility, [.hamstrings], [[.bodyweight]], [], compound: false, loaded: false, diff: 1,
           cue: "Sans à-coups."),
    ]

    public static let byID: [String: Exercise] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    public static func candidates(pattern: MovementPattern, equipment: Set<Equipment>, pains: [PainReport], level: FitnessLevel) -> [Exercise] {
        let maxDifficulty = level == .beginner ? 2 : 3
        return all.filter { $0.pattern == pattern && $0.isAvailable(with: equipment) && $0.isSafe(with: pains) && $0.difficulty <= maxDifficulty }
    }

    public static func alternatives(for e: Exercise, equipment: Set<Equipment>, pains: [PainReport]) -> [Exercise] {
        all.filter { $0.id != e.id && $0.pattern == e.pattern && $0.isAvailable(with: equipment) && $0.isSafe(with: pains) }
    }
}

/// Choix rapide du matériel disponible pour la journée.
public enum EquipmentPresets {
    /// Sans matériel : poids du corps uniquement (un escalier et une table/chaise solides suffisent pour certains exercices).
    public static let none: [Equipment] = [.bodyweight]

    public static func note(for equipment: [Equipment]) -> String {
        let set = Set(equipment).subtracting([.bodyweight])
        if set.isEmpty { return "Matériel du jour : aucun — séance adaptée au poids du corps." }
        let names = Equipment.allCases.filter { set.contains($0) }.map { $0.label.lowercased() }
        return "Matériel du jour : " + names.joined(separator: ", ") + " — séance adaptée."
    }
}
