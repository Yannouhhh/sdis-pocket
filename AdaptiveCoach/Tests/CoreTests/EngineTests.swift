import XCTest
@testable import AdaptiveCore

final class EngineTests: XCTestCase {
    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Paris")!
        c.locale = Locale(identifier: "fr_FR")
        return c
    }()

    /// Mardi 15 décembre 2026, 7 h.
    lazy var now: Date = cal.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 7))!
    lazy var today: Date = cal.startOfDay(for: now)

    func history(days: Int = 60, todayHRV: Double = 52, todayRHR: Double = 54, todaySleep: Double = 7.6) -> [DailyMetrics] {
        var out: [DailyMetrics] = []
        for i in stride(from: days, through: 0, by: -1) {
            let d = cal.date(byAdding: .day, value: -i, to: today)!
            var m = DailyMetrics(date: d)
            let wobble = Double((i * 7) % 5) - 2   // −2…+2 déterministe
            m.hrvSDNN = i == 0 ? todayHRV : 50 + wobble * 2
            m.restingHR = i == 0 ? todayRHR : 55 + wobble * 0.5
            m.sleepAsleep = i == 0 ? todaySleep : 7.3 + wobble * 0.1
            m.sleepInBed = (m.sleepAsleep ?? 7) + 0.5
            m.sleepDeep = 1.0; m.sleepREM = 1.6; m.sleepCore = (m.sleepAsleep ?? 7) - 2.6
            m.sleepEnd = cal.date(byAdding: .hour, value: 6, to: d)
            m.respiratoryRate = 14.5 + wobble * 0.1
            m.wristTempDelta = 0.05 * wobble
            m.vo2max = 45 + Double(days - i) * 0.02
            m.activeEnergy = 600
            out.append(m)
        }
        return out
    }

    func workouts(days: Int = 60) -> [WorkoutRecord] {
        var w: [WorkoutRecord] = []
        for i in stride(from: days, through: 1, by: -1) where i % 2 == 0 {
            let d = cal.date(byAdding: .day, value: -i, to: today)!.addingTimeInterval(18 * 3600)
            w.append(WorkoutRecord(id: "w\(i)", start: d, end: d.addingTimeInterval(45 * 60), sport: .running, avgHR: 140,
                                   distance: 8000, energy: 500))
        }
        return w
    }

    func report(history h: [DailyMetrics], workouts w: [WorkoutRecord], checkIn: CheckInData? = nil, shifts: [ShiftData] = [],
                profile: ProfileData = ProfileData()) -> ReadinessReport {
        ReadinessEngine.evaluate(ReadinessInput(day: today, now: now, history: h, workouts: w, checkIn: checkIn, shifts: shifts, profile: profile), calendar: cal)
    }

    func coach(_ r: ReadinessReport, checkIn: CheckInData? = nil, shifts: [ShiftData] = [], workouts w: [WorkoutRecord] = [],
               sets: [SetLog] = [], profile: ProfileData = ProfileData(), done: [SlotCategory] = []) -> SessionPlan {
        CoachEngine.recommend(CoachContext(now: now, report: r, profile: profile, programStart: cal.date(byAdding: .day, value: -8, to: today)!,
                                           checkIn: checkIn, shifts: shifts, workouts: w, setHistory: sets, doneSlotsThisWeek: done), calendar: cal)
    }

    // MARK: Références et récupération

    func testBaselinesExcludeToday() {
        let h = history(todayHRV: 200)
        let b = BaselineEngine.compute(history: h, asOf: today, calendar: cal)
        let ref = try! XCTUnwrap(b.reference(for: .lnHRV))
        XCTAssertLessThan(exp(ref.mean), 60, "La valeur du jour ne doit pas contaminer la référence")
        XCTAssertEqual(b.medium[.restingHR]?.count, 28)
    }

    func testNormalDayGivesGoodRecovery() {
        let r = report(history: history(), workouts: workouts())
        let s = try! XCTUnwrap(r.recovery.score)
        XCTAssertGreaterThanOrEqual(s, 60)
        XCTAssertEqual(r.recovery.confidence, .high)
        XCTAssertTrue(r.recovery.missingData.isEmpty)
    }

    func testBadNightLowersScore() {
        let good = report(history: history(), workouts: workouts()).recovery.score!
        let bad = report(history: history(todayHRV: 32, todayRHR: 63, todaySleep: 4.5), workouts: workouts()).recovery.score!
        XCTAssertLessThan(bad, good - 20)
        XCTAssertLessThan(bad, 50)
    }

    func testMissingDataLowersConfidence() {
        var h = history(days: 4)
        h[h.count - 1].hrvSDNN = nil
        h[h.count - 1].restingHR = nil
        h[h.count - 1].sleepAsleep = nil
        let r = report(history: h, workouts: [])
        XCTAssertEqual(r.recovery.confidence, .low)
        XCTAssertFalse(r.recovery.missingData.isEmpty)
    }

    func testIllnessSignalsDetected() {
        var h = history()
        h[h.count - 1].wristTempDelta = 0.9
        h[h.count - 1].respiratoryRate = 18
        let r = report(history: h, workouts: workouts())
        XCTAssertEqual(r.recovery.illnessSignals.count, 2)
        let plan = coach(r)
        XCTAssertEqual(plan.kind, .rest)
        XCTAssertFalse(plan.cautions.isEmpty)
    }

    // MARK: Charge

    func testLoadAndACWR() {
        let r = report(history: history(), workouts: workouts())
        XCTAssertNotNil(r.load.acwr)
        XCTAssertEqual(r.load.acwr!, 1.0, accuracy: 0.35)
        XCTAssertGreaterThan(r.load.ctl, 0)
    }

    func testLoadSourcePriority() {
        var w = WorkoutRecord(id: "a", start: now, end: now.addingTimeInterval(3600), sport: .running, avgHR: 150, appleEffort: 6)
        XCTAssertEqual(LoadEngine.load(of: w, maxHR: 190, restingHR: 55).source, .appleEffort)
        w.userRPE = 8
        let l = LoadEngine.load(of: w, maxHR: 190, restingHR: 55)
        XCTAssertEqual(l.source, .userRPE)
        XCTAssertEqual(l.load, 480, accuracy: 0.01)
    }

    func testDeduplicateMergesAppAndHealth() {
        let a = WorkoutRecord(id: "hk", start: now, end: now.addingTimeInterval(3000), sport: .strength, avgHR: 120)
        let b = WorkoutRecord(id: "app", start: now.addingTimeInterval(60), end: now.addingTimeInterval(2900), sport: .strength, userRPE: 7,
                              sourceIsApp: true, sessionKind: .strengthLower, muscleGroups: [.quads])
        let d = LoadEngine.deduplicate([a, b])
        XCTAssertEqual(d.count, 1)
        XCTAssertEqual(d[0].userRPE, 7)
        XCTAssertEqual(d[0].avgHR, 120)
        XCTAssertEqual(d[0].sessionKind, .strengthLower)
    }

    // MARK: Coach

    func testDeclaredIllnessGivesRest() {
        let c = CheckInData(date: now, illness: true)
        let r = report(history: history(), workouts: workouts(), checkIn: c)
        XCTAssertLessThanOrEqual(r.recovery.score!, 25)
        XCTAssertEqual(coach(r, checkIn: c).kind, .rest)
    }

    func testSeverePainGivesMobility() {
        let c = CheckInData(date: now, pains: [PainReport(region: .knee, intensity: 8)])
        let r = report(history: history(), workouts: workouts(), checkIn: c)
        let plan = coach(r, checkIn: c)
        XCTAssertEqual(plan.kind, .mobility)
    }

    func testModeratePainExcludesExercises() {
        let c = CheckInData(date: now, pains: [PainReport(region: .knee, intensity: 5)])
        let r = report(history: history(), workouts: [], checkIn: c)
        var p = ProfileData()
        p.equipment = [.barbell, .rack, .bench, .dumbbells]
        let plan = coach(r, checkIn: c, profile: p)
        for b in plan.blocks {
            let ex = ExerciseLibrary.byID[b.exerciseID]!
            XCTAssertFalse(ex.stressedRegions.contains(.knee), "\(ex.name) sollicite le genou")
        }
    }

    func testFreshMondayChoosesLowerStrength() {
        let r = report(history: history(), workouts: [])
        var p = ProfileData()
        p.equipment = [.barbell, .rack, .bench, .dumbbells, .pullupBar]
        let plan = coach(r, profile: p)
        XCTAssertEqual(plan.kind, .strengthLower)
        XCTAssertFalse(plan.blocks.isEmpty)
        XCTAssertTrue(plan.blocks.contains { $0.exerciseID == "back_squat" || $0.exerciseID == "front_squat" || $0.exerciseID == "goblet_squat" })
    }

    func testRecentLegDayAvoidsLowerStrength() {
        let r = report(history: history(), workouts: [])
        let yesterday = now.addingTimeInterval(-20 * 3600)
        let sets = [SetLog(exerciseID: "back_squat", date: yesterday, setIndex: 0, load: 100, reps: 5, rir: 2)]
        var p = ProfileData()
        p.equipment = [.barbell, .rack, .bench, .dumbbells, .pullupBar]
        let plan = coach(r, sets: sets, profile: p)
        XCTAssertNotEqual(plan.kind, .strengthLower)
        XCTAssertNotEqual(plan.kind, .strengthFull)
    }

    func testOnDutyGivesShortSession() {
        let shift = ShiftData(start: today.addingTimeInterval(8 * 3600), type: .full24)
        let r = report(history: history(), workouts: workouts(), shifts: [shift])
        let plan = coach(r, shifts: [shift])
        XCTAssertLessThanOrEqual(plan.durationMinutes, 25)
        XCTAssertFalse(plan.kind.isHighIntensity)
    }

    func testPostNightShiftCapsRecovery() {
        let shift = ShiftData(start: today.addingTimeInterval(-16 * 3600), type: .full24, nightInterventions: 3)
        let r = report(history: history(), workouts: workouts(), shifts: [shift])
        XCTAssertLessThanOrEqual(r.recovery.score!, 45)
        let plan = coach(r, shifts: [shift])
        XCTAssertTrue([.mobility, .activeRecovery].contains(plan.kind))
    }

    func testSessionFitsAvailability() {
        var p = ProfileData()
        p.equipment = [.barbell, .rack, .bench, .dumbbells, .pullupBar, .kettlebell]
        let c = CheckInData(date: now, availableMinutes: 35)
        let r = report(history: history(), workouts: [], checkIn: c, profile: p)
        let plan = coach(r, checkIn: c, profile: p)
        XCTAssertLessThanOrEqual(plan.durationMinutes, 35)
    }

    func testEquipmentFilter() {
        var p = ProfileData()
        p.equipment = [.bodyweight]
        let r = report(history: history(), workouts: [], profile: p)
        let plan = coach(r, profile: p)
        for b in plan.blocks {
            XCTAssertTrue(ExerciseLibrary.byID[b.exerciseID]!.isAvailable(with: [.bodyweight]))
        }
    }

    func testIntervalsHaveHeartRateTargets() {
        let r = report(history: history(), workouts: [])
        var p = ProfileData()
        p.preferredCardio = [.running]
        let plan = coach(r, profile: p, done: [.strengthLower, .endurance, .strengthUpper])
        XCTAssertNotNil(plan.cardio, "\(plan.kind)")
        if let c = plan.cardio {
            XCTAssertTrue(c.flattened.allSatisfy { $0.hrLow != nil && $0.hrHigh! > $0.hrLow! })
        }
    }

    // MARK: Progression

    func testDoubleProgression() {
        let ex = ExerciseLibrary.byID["back_squat"]!
        let d = now.addingTimeInterval(-3 * 86400)
        let success = (0..<3).map { SetLog(exerciseID: ex.id, date: d, setIndex: $0, load: 100, reps: 8, rir: 2) }
        let up = ProgressionEngine.recommend(exercise: ex, repsMin: 6, repsMax: 8, targetRIR: 2, history: success, readinessFactor: 1, now: now, calendar: cal)
        XCTAssertEqual(up.load, 105)
        let fail = [SetLog(exerciseID: ex.id, date: d, setIndex: 0, load: 100, reps: 4, rir: 0)]
        let down = ProgressionEngine.recommend(exercise: ex, repsMin: 6, repsMax: 8, targetRIR: 2, history: fail, readinessFactor: 1, now: now, calendar: cal)
        XCTAssertEqual(down.load, 95)
        let none = ProgressionEngine.recommend(exercise: ex, repsMin: 6, repsMax: 8, targetRIR: 2, history: [], readinessFactor: 1, now: now, calendar: cal)
        XCTAssertNil(none.load)
    }

    func testE1RM() {
        XCTAssertEqual(ProgressionEngine.e1RM(load: 100, reps: 5, rir: 0), 116.67, accuracy: 0.01)
        let l = ProgressionEngine.loadFor(e1rm: 116.67, reps: 5, rir: 0)
        XCTAssertEqual(l, 100, accuracy: 0.01)
    }

    // MARK: Programme

    func testProgramPosition() {
        let start = cal.date(from: DateComponents(year: 2026, month: 1, day: 5))!   // lundi
        let p0 = ProgramEngine.position(start: start, on: start, calendar: cal)
        XCTAssertEqual(p0.block, .foundation); XCTAssertEqual(p0.weekInBlock, 1)
        let p3 = ProgramEngine.position(start: start, on: cal.date(byAdding: .day, value: 7 * 3 + 2, to: start)!, calendar: cal)
        XCTAssertTrue(p3.isDeload)
        let p12 = ProgramEngine.position(start: start, on: cal.date(byAdding: .day, value: 7 * 12, to: start)!, calendar: cal)
        XCTAssertEqual(p12.cycle, 1); XCTAssertEqual(p12.block, .foundation)
    }

    func testRemainingSlots() {
        let t: [SlotCategory] = [.strengthLower, .endurance, .strengthUpper, .operational]
        XCTAssertEqual(ProgramEngine.remainingSlots(template: t, doneThisWeek: [.endurance, .strengthFull]), [.strengthUpper, .operational])
    }

    func testWeekProjectionSkipsShiftDays() {
        let monday = ProgramEngine.mondayOfWeek(now, calendar: cal)
        let shift = ShiftData(start: cal.date(byAdding: .day, value: 2, to: monday)!.addingTimeInterval(8 * 3600), type: .full24)
        let proj = ProgramEngine.projectWeek(containing: now, profile: ProfileData(), doneByDay: [:], shifts: [shift], calendar: cal)
        XCTAssertEqual(proj.count, 7)
        XCTAssertNil(proj[2].slot)
        XCTAssertEqual(proj[2].shift, .full24)
    }

    func testSnapshotCodableRoundTrip() throws {
        let r = report(history: history(), workouts: workouts())
        let plan = coach(r)
        let snap = CoachSnapshot(generatedAt: now, recoveryScore: r.recovery.score, recoveryLabel: r.recovery.band?.label ?? "",
                                 energy: r.energy.current, fatigue: r.fatigue.score, confidence: r.recovery.confidence, plan: plan)
        let data = try JSONEncoder().encode(snap)
        let back = try JSONDecoder().decode(CoachSnapshot.self, from: data)
        XCTAssertEqual(back, snap)
        _ = try JSONEncoder().encode(r)
    }
}
