import XCTest
@testable import AdaptiveCore

extension EngineTests {
    private func plan(profile: ProfileData = ProfileData(), shifts: [ShiftData] = [], forced: SessionKind? = nil,
                      equipmentToday: [Equipment]? = nil) -> SessionPlan {
        let r = report(history: history(), workouts: workouts(), profile: profile)
        return CoachEngine.recommend(CoachContext(now: now, report: r, profile: profile, programStart: cal.date(byAdding: .day, value: -8, to: today)!,
                                                  checkIn: nil, shifts: shifts, workouts: workouts(), setHistory: [], doneSlotsThisWeek: [],
                                                  forcedKind: forced, equipmentToday: equipmentToday), calendar: cal)
    }

    private func allAvailable(_ p: SessionPlan, with eq: Set<Equipment>) -> Bool {
        p.blocks.allSatisfy { ExerciseLibrary.byID[$0.exerciseID]?.isAvailable(with: eq) ?? false }
    }

    func testNoEquipmentTodayGivesBodyweightStrengthSession() {
        var profile = ProfileData()
        profile.equipment = [.bodyweight, .barbell, .rack, .dumbbells, .pullupBar, .bench]
        let p = plan(profile: profile, forced: .strengthFull, equipmentToday: EquipmentPresets.none)
        XCTAssertGreaterThanOrEqual(p.blocks.count, 4)
        XCTAssertTrue(allAvailable(p, with: [.bodyweight]), p.blocks.map(\.exerciseID).joined(separator: ","))
        XCTAssertTrue(p.reasons.contains { $0.hasPrefix("Matériel du jour : aucun") })
        let patterns = Set(p.blocks.compactMap { ExerciseLibrary.byID[$0.exerciseID]?.pattern })
        XCTAssertTrue(patterns.contains(.horizontalPull) || patterns.contains(.verticalPull), "un tirage doit rester possible sans matériel")
    }

    func testEveryStrengthPatternHasABodyweightOption() {
        for pattern in [MovementPattern.squat, .hinge, .lunge, .horizontalPush, .verticalPush, .horizontalPull, .verticalPull, .core] {
            XCTAssertFalse(ExerciseLibrary.candidates(pattern: pattern, equipment: [.bodyweight], pains: [], level: .beginner).isEmpty, pattern.rawValue)
        }
    }

    func testRestDayStillOffersOptionalSessions() {
        var profile = ProfileData()
        profile.availability.minutesByWeekday[3] = 0   // mardi
        let p = plan(profile: profile)
        XCTAssertEqual(p.kind, .rest)
        XCTAssertTrue(p.alternativeKinds.contains { [.strengthFull, .strengthUpper, .strengthLower, .firefighterCircuit].contains($0) },
                      "\(p.alternativeKinds)")
        let chosen = plan(profile: profile, forced: .strengthFull, equipmentToday: EquipmentPresets.none)
        XCTAssertFalse(chosen.blocks.isEmpty)
        XCTAssertTrue(allAvailable(chosen, with: [.bodyweight]))
    }

    func testDutyEquipmentAppliedOnlyOnShiftDays() {
        var profile = ProfileData()
        profile.equipment = [.bodyweight, .barbell, .rack]
        profile.dutyEquipment = [.kettlebell]
        let shift = ShiftData(start: today.addingTimeInterval(8 * 3600), type: .full24)
        let onDuty = plan(profile: profile, shifts: [shift])
        XCTAssertTrue(onDuty.reasons.contains { $0.hasPrefix("Matériel de garde") })
        XCTAssertTrue(allAvailable(onDuty, with: [.bodyweight, .kettlebell]))
        let home = plan(profile: profile)
        XCTAssertFalse(home.reasons.contains { $0.hasPrefix("Matériel de garde") })
        // Un choix explicite du jour l'emporte sur le matériel de garde.
        let explicit = plan(profile: profile, shifts: [shift], equipmentToday: EquipmentPresets.none)
        XCTAssertTrue(explicit.reasons.contains { $0.hasPrefix("Matériel du jour : aucun") })
    }
}
