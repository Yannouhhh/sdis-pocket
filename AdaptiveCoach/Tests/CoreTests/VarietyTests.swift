import XCTest
@testable import AdaptiveCore

extension EngineTests {
    private func plan(at date: Date, forced: SessionKind? = nil, recent: [SessionKind] = [], profile: ProfileData = ProfileData()) -> SessionPlan {
        let r = report(history: history(), workouts: workouts(), profile: profile)
        return CoachEngine.recommend(CoachContext(now: date, report: r, profile: profile, programStart: cal.date(byAdding: .day, value: -8, to: today)!,
                                                  checkIn: nil, shifts: [], workouts: workouts(), setHistory: [], doneSlotsThisWeek: [],
                                                  forcedKind: forced, recentPlanKinds: recent), calendar: cal)
    }

    func testAccessoryExercisesChangeFromOneSessionToTheNext() {
        var profile = ProfileData()
        profile.equipment = [.bodyweight, .dumbbells, .kettlebell, .barbell, .rack, .bench, .pullupBar, .bands, .sandbag]
        let days = (0..<3).map { cal.date(byAdding: .day, value: $0, to: now)! }
        let sessions = days.map { plan(at: $0, forced: .strengthLower, profile: profile).blocks.map(\.exerciseID) }
        XCTAssertGreaterThan(Set(sessions.map { $0.joined(separator: ",") }).count, 1, "\(sessions)")
        // L'exercice principal reste le même dans la semaine (suivi de progression).
        XCTAssertEqual(Set(sessions.map { $0.first }).count, 1, "\(sessions)")
    }

    func testIntervalFormatsRotate() {
        let days = (0..<3).map { cal.date(byAdding: .day, value: $0, to: now)! }
        let formats = days.map { d -> String in
            let c = plan(at: d, forced: .intervalRun).cardio!
            return "\(c.repeats)x\(c.intervals.first!.minutes)"
        }
        XCTAssertEqual(Set(formats).count, 3, "\(formats)")
    }

    func testYesterdaysProposalIsNotRepeated() {
        let first = plan(at: now)
        XCTAssertFalse(first.isRest)
        let next = plan(at: now, recent: [first.kind])
        XCTAssertNotEqual(next.kind, first.kind)
    }
}
