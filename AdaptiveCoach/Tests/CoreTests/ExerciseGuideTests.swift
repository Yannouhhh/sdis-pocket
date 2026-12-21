import XCTest
@testable import AdaptiveCore

final class ExerciseGuideTests: XCTestCase {
    func testEveryExerciseHasADetailedGuide() {
        for e in ExerciseLibrary.all {
            let g = ExerciseGuides.guide(for: e.id)
            XCTAssertNotNil(g, "fiche manquante : \(e.id)")
            XCTAssertGreaterThanOrEqual(g?.steps.count ?? 0, 3, e.id)
            XCTAssertFalse(g?.mistakes.isEmpty ?? true, e.id)
        }
        XCTAssertTrue(Set(ExerciseGuides.all.keys).isSubset(of: Set(ExerciseLibrary.all.map(\.id))))
    }

    func testEffortScaleLabels() {
        XCTAssertEqual(EffortScale.shortLabel(rir: 4), "garder 4 rép. en réserve")
        XCTAssertEqual(EffortScale.shortLabel(rir: 0), "jusqu'à l'échec")
    }
}
