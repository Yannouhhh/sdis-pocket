import XCTest
@testable import AdaptiveCore

/// Tests des fonctions ajoutées pour l'Apple Watch Ultra : adaptation hebdo/mensuelle, objectifs, amorçage des charges,
/// fusion des mesures de la montre, analyse de l'historique, pipeline commun.
final class AdaptationTests: XCTestCase {
    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Paris")!
        c.locale = Locale(identifier: "fr_FR")
        return c
    }()
    lazy var now: Date = cal.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 7))!
    lazy var today: Date = cal.startOfDay(for: now)

    func day(_ offset: Int, hour: Int = 18) -> Date { cal.date(byAdding: .day, value: offset, to: today)!.addingTimeInterval(Double(hour) * 3600) }

    func metrics(days: Int = 60, lastWeekHRV: Double = 50, lastWeekRHR: Double = 55, sleep: Double = 7.4) -> [DailyMetrics] {
        (0...days).reversed().map { i in
            var m = DailyMetrics(date: cal.date(byAdding: .day, value: -i, to: today)!)
            let wobble = Double((i * 7) % 5) - 2
            m.hrvSDNN = (i < 7 ? lastWeekHRV : 50) + wobble
            m.restingHR = (i < 7 ? lastWeekRHR : 55) + wobble * 0.3
            m.sleepAsleep = sleep
            m.sleepEnd = cal.date(byAdding: .hour, value: 6, to: m.date)
            m.vo2max = 44
            return m
        }
    }

    /// Programme suivi : 4 séances par semaine (2 muscu, 2 cardio) sur 6 semaines.
    func regularWorkouts(weeks: Int = 6) -> [WorkoutRecord] {
        var out: [WorkoutRecord] = []
        let monday = ProgramEngine.mondayOfWeek(today, calendar: cal)
        for w in 1...weeks {
            let base = cal.date(byAdding: .day, value: -7 * w, to: monday)!
            for (d, kind) in [(0, SessionKind.strengthLower), (1, .enduranceRun), (3, .strengthUpper), (5, .firefighterCircuit)] {
                let s = base.addingTimeInterval(Double(d) * 86400 + 18 * 3600)
                out.append(WorkoutRecord(id: "w\(w)-\(d)", start: s, end: s.addingTimeInterval(50 * 60), sport: kind.sport,
                                         userRPE: 6, sourceIsApp: true, sessionKind: kind))
            }
        }
        return out
    }

    func input(metrics m: [DailyMetrics], workouts w: [WorkoutRecord], sets: [SetLog] = [], scores: [Date: Int] = [:],
               profile: ProfileData = ProfileData()) -> AdaptationInput {
        AdaptationInput(now: now, profile: profile, workouts: w, sets: sets, metrics: m, recoveryScores: scores, maxHR: 185, restingHR: 55)
    }

    func scores(_ value: Int, days: Int = 30) -> [Date: Int] {
        Dictionary(uniqueKeysWithValues: (0..<days).map { (cal.date(byAdding: .day, value: -$0, to: today)!, value) })
    }

    // MARK: Surentraînement et adaptation

    func testNoSignalsWhenStable() {
        let ot = AdaptationEngine.overtraining(input(metrics: metrics(), workouts: regularWorkouts(), scores: scores(70)), calendar: cal)
        XCTAssertEqual(ot.level, 0, "\(ot.signals)")
    }

    func testOvertrainingTriggersEarlyDeload() {
        let m = metrics(lastWeekHRV: 38, lastWeekRHR: 62, sleep: 5.8)
        let inp = input(metrics: m, workouts: regularWorkouts(), scores: scores(40))
        let s = AdaptationEngine.state(inp, calendar: cal)
        XCTAssertGreaterThanOrEqual(s.overtraining.level, 3)
        XCTAssertTrue(s.forceDeload)
        XCTAssertEqual(s.verdict, .deload)
        XCTAssertLessThan(s.volumeFactor, 0.7)
        XCTAssertEqual(s.maxZoneCap, 2)
    }

    func testGoodWeekProgressesVolume() {
        var p = ProfileData()
        p.availability = WeeklyAvailability(minutesByWeekday: [2: 60, 3: 60, 5: 60, 7: 60, 1: 0, 4: 0, 6: 0])
        let s = AdaptationEngine.state(input(metrics: metrics(), workouts: regularWorkouts(), scores: scores(72), profile: p), calendar: cal)
        XCTAssertEqual(s.verdict, .progress, s.reasons.joined(separator: " | "))
        XCTAssertGreaterThan(s.volumeFactor, 1)
    }

    func testLowAdherenceShortensSessions() {
        var p = ProfileData()
        p.availability = WeeklyAvailability(minutesByWeekday: [2: 60, 3: 60, 4: 60, 5: 60, 6: 60, 7: 60, 1: 0])
        let sparse = regularWorkouts().filter { $0.sessionKind == .enduranceRun }   // 1 séance sur 6 prévues
        let s = AdaptationEngine.state(input(metrics: metrics(), workouts: sparse, scores: scores(70), profile: p), calendar: cal)
        XCTAssertEqual(s.verdict, .consolidate)
        XCTAssertLessThan(s.volumeFactor, 1)
    }

    func testImportedHistoryIsNotJudgedBeforeProgramStart() {
        var p = ProfileData()
        p.availability = WeeklyAvailability(minutesByWeekday: [2: 60, 3: 60, 4: 60, 5: 60, 6: 60, 7: 60, 1: 0])
        let sparse = regularWorkouts().filter { $0.sessionKind == .enduranceRun }   // historique Apple Santé
        var inp = input(metrics: metrics(), workouts: sparse, scores: scores(70), profile: p)
        inp.programStart = ProgramEngine.mondayOfWeek(today, calendar: cal)          // programme commencé cette semaine
        let s = AdaptationEngine.state(inp, calendar: cal)
        XCTAssertNotEqual(s.verdict, .consolidate)
        XCTAssertEqual(s.volumeFactor, 1)
    }

    func testForcedDeloadReachesSessionPlan() {
        let m = metrics()
        let r = ReadinessEngine.evaluate(ReadinessInput(day: today, now: now, history: m, workouts: [], checkIn: nil, shifts: [],
                                                        profile: ProfileData()), calendar: cal)
        var adapt = AdaptationState(computedAt: now)
        adapt.forceDeload = true; adapt.volumeFactor = 0.6; adapt.maxZoneCap = 2; adapt.verdict = .deload
        adapt.overtraining = OvertrainingCheck(level: 3, signals: ["a", "b", "c"])
        let ctx = CoachContext(now: now, report: r, profile: ProfileData(), programStart: cal.date(byAdding: .day, value: -8, to: today)!,
                               checkIn: nil, shifts: [], workouts: [], setHistory: [], doneSlotsThisWeek: [], adaptation: adapt)
        let plan = CoachEngine.recommend(ctx, calendar: cal)
        XCTAssertTrue(plan.programLabel.contains("anticipé"), plan.programLabel)
        let maxZone = plan.cardio?.flattened.map(\.zone).max() ?? 0
        XCTAssertLessThanOrEqual(maxZone, 2)
        XCTAssertFalse(plan.cautions.isEmpty)
    }

    // MARK: Stagnation

    func testStalledExerciseDetectedAndRotated() {
        var sets: [SetLog] = []
        for (i, off) in [-35, -28, -21, -14, -7].enumerated() {
            for k in 0..<3 { sets.append(SetLog(exerciseID: "goblet_squat", date: day(off), setIndex: k, load: 24, reps: 10, rir: 2)) }
            _ = i
        }
        let stalled = AdaptationEngine.stalledExercises(sets: sets, now: now, calendar: cal)
        XCTAssertEqual(stalled, ["goblet_squat"])

        var progressing: [SetLog] = []
        for (i, off) in [-35, -28, -21, -14, -7].enumerated() {
            progressing.append(SetLog(exerciseID: "goblet_squat", date: day(off), setIndex: 0, load: 20 + Double(i) * 2, reps: 10, rir: 2))
        }
        XCTAssertTrue(AdaptationEngine.stalledExercises(sets: progressing, now: now, calendar: cal).isEmpty)
    }

    // MARK: Objectifs

    func testGoalTemplates() {
        var p = ProfileData()
        p.firefighterMode = false
        p.availability = WeeklyAvailability(minutesByWeekday: [2: 60, 3: 60, 4: 60, 5: 60, 6: 60, 7: 0, 1: 0])
        p.goals = [.hypertrophy]
        let hyp = ProgramEngine.weeklyTemplate(profile: p)
        XCTAssertGreaterThanOrEqual(hyp.filter { [.strengthFull, .strengthLower, .strengthUpper].contains($0) }.count, 3)
        XCTAssertTrue(hyp.contains(.endurance), "Toujours au moins une séance d'endurance")

        p.goals = [.vo2max]
        let vo2 = ProgramEngine.weeklyTemplate(profile: p)
        XCTAssertEqual(vo2.filter { $0 == .intensity }.count, 2)
        XCTAssertEqual(vo2[1], .intensity)
    }

    func testHypertrophyPrescriptionUsesHigherReps() {
        var p = ProfileData()
        p.goals = [.hypertrophy]
        p.equipment = [.barbell, .rack, .bench, .dumbbells, .pullupBar]
        let pos = ProgramEngine.position(start: cal.date(byAdding: .day, value: -30, to: today)!, on: today, calendar: cal) // bloc 2
        let b = SessionBuilder(profile: p, position: pos, setHistory: [], pains: [], zones: HeartRateZones(rest: 55, max: 185), now: now, calendar: cal)
        let blocks = b.strengthBlocks(for: .strengthLower, mod: .normal, availableMinutes: 90)
        let first = try! XCTUnwrap(blocks.first)
        XCTAssertGreaterThanOrEqual(first.repsMin, 8)
        XCTAssertGreaterThanOrEqual(first.repsMax, 12)

        p.goals = [.strength]
        let s = SessionBuilder(profile: p, position: pos, setHistory: [], pains: [], zones: HeartRateZones(rest: 55, max: 185), now: now, calendar: cal)
        let sf = try! XCTUnwrap(s.strengthBlocks(for: .strengthLower, mod: .normal, availableMinutes: 90).first)
        XCTAssertLessThanOrEqual(sf.repsMax, 6)
    }

    func testVO2FocusUsesFourByFour() {
        var p = ProfileData()
        p.goals = [.vo2max]
        let pos = ProgramPosition(cycle: 0, block: .development, weekInBlock: 1, weekIndex: 4)
        let b = SessionBuilder(profile: p, position: pos, setHistory: [], pains: [], zones: HeartRateZones(rest: 55, max: 185), now: now, calendar: cal)
        let c = b.cardio(kind: .intervalRun, sport: .running, mod: .normal, availableMinutes: 60)
        XCTAssertEqual(c.repeats, 4)
        XCTAssertEqual(c.intervals.first?.minutes, 4)
        XCTAssertEqual(c.intervals.first?.zone, 4)
    }

    // MARK: Questionnaire

    func testKnownMaxSeedsFirstLoad() {
        let ex = ExerciseLibrary.byID["back_squat"]!
        let r = ProgressionEngine.recommend(exercise: ex, repsMin: 6, repsMax: 8, targetRIR: 2, history: [], readinessFactor: 1,
                                            now: now, calendar: cal, knownE1RM: 120)
        let load = try! XCTUnwrap(r.load)
        // 120 × 0,9 / (1 + 10/30) = 81 → arrondi au multiple de 5 kg
        XCTAssertEqual(load, 80, accuracy: 0.01)
        XCTAssertTrue(r.note.contains("1RM"))
    }

    func testLegacyProfileDecodes() throws {
        let legacy = #"{"firstName":"Alex","birthYear":1988,"isMale":true,"bodyMassKg":80,"heightCm":180,"level":"intermediate","goals":["strength"],"equipment":["barbell"],"sleepNeedHours":7.5,"firefighterMode":true,"preferredCardio":["running"],"availability":{"minutesByWeekday":{"2":60},"preferredHour":18},"notificationHour":6,"notificationMinute":30}"#
        let p = try JSONDecoder().decode(ProfileData.self, from: Data(legacy.utf8))
        XCTAssertEqual(p.firstName, "Alex")
        XCTAssertEqual(p.notificationHour, 6)
        XCTAssertTrue(p.knownMaxes.isEmpty)
        XCTAssertTrue(p.watchFirstMorning)
        let round = try JSONDecoder().decode(ProfileData.self, from: JSONEncoder().encode(p))
        XCTAssertEqual(round, p)
    }

    // MARK: Montre autonome

    func testMergeKeepsFreshValuesWithoutErasing() {
        var base = DailyMetrics(date: today)
        base.restingHR = 55; base.vo2max = 45
        var fresh = DailyMetrics(date: today.addingTimeInterval(3600))
        fresh.restingHR = 52; fresh.sleepAsleep = 7.1; fresh.sleepEnd = now
        let merged = CoachPipeline.merge([base], with: [fresh], calendar: cal)
        XCTAssertEqual(merged.count, 1)
        XCTAssertEqual(merged[0].restingHR, 52)
        XCTAssertEqual(merged[0].vo2max, 45)
        XCTAssertEqual(merged[0].sleepAsleep, 7.1)
        XCTAssertTrue(CoachPipeline.hasCompletedNight(merged, now: now, calendar: cal))
    }

    func testPipelineMatchesDirectComputation() {
        let m = metrics()
        let w = regularWorkouts()
        let bundle = CoachBundle(generatedAt: now, profile: ProfileData(), programStart: cal.date(byAdding: .day, value: -8, to: today)!,
                                 shifts: [], metrics: m, workouts: w, sets: [], checkIns: [], recoveryScores: [:], adaptation: nil, lockedPlan: nil)
        let out = CoachPipeline.run(bundle: bundle, now: now, onWatch: true, calendar: cal)
        XCTAssertNotNil(out.report.recovery.score)
        XCTAssertEqual(out.snapshot.recoveryScore, out.report.recovery.score)
        XCTAssertEqual(out.snapshot.computedOnWatch, true)
        XCTAssertEqual(out.snapshot.plan?.kind, out.plan.kind)

        // Une séance réalisée sur la montre (non encore vue par l'iPhone) compte dans la charge.
        let session = CompletedSessionData(planID: nil, kind: .strengthLower, start: day(-1), end: day(-1).addingTimeInterval(3600), sessionRPE: 8)
        let out2 = CoachPipeline.run(bundle: bundle, extraSessions: [session], now: now, onWatch: true, calendar: cal)
        XCTAssertGreaterThan(out2.report.load.yesterdayLoad, out.report.load.yesterdayLoad)
    }

    func testHistoryInsightsSuggestsLevel() {
        let s = HistoryInsights.analyze(metrics: metrics(days: 120), workouts: regularWorkouts(weeks: 12), profile: ProfileData(), now: now, calendar: cal)
        XCTAssertGreaterThan(s.workoutsPerWeek, 3)
        XCTAssertNotEqual(s.suggestedLevel, .beginner)
        XCTAssertEqual(s.vo2Category, "très bonne")   // 44 ml/kg/min, homme de 36 ans (seuil 44)
        XCTAssertFalse(s.lines.isEmpty)

        let empty = HistoryInsights.analyze(metrics: [], workouts: [], profile: ProfileData(), now: now, calendar: cal)
        XCTAssertEqual(empty.suggestedLevel, .beginner)
        XCTAssertTrue(empty.lines.first?.contains("Aucune donnée") ?? false)
    }

    func testMonthlyReviewSummarises() {
        let r = AdaptationEngine.monthlyReview(monthContaining: cal.date(byAdding: .month, value: -1, to: now)!,
                                              input: input(metrics: metrics(days: 70), workouts: regularWorkouts(weeks: 9), scores: scores(70, days: 70)),
                                              calendar: cal)
        XCTAssertGreaterThan(r.sessions, 10)
        XCTAssertNotNil(r.adherence)
        XCTAssertFalse(r.highlights.isEmpty)
    }
}
