import Foundation
import HealthKit
import WorkoutKit

/// Conversion d'une séance cardio en `WorkoutPlan` WorkoutKit (partagée iPhone / montre).
enum WorkoutPlanBuilder {
    static func activity(for sport: SportKind) -> HKWorkoutActivityType? {
        switch sport {
        case .running: return .running
        case .cycling: return .cycling
        case .rowing: return .rowing
        case .walking: return .walking
        case .stairs: return .stairClimbing
        case .hiking: return .hiking
        default: return nil
        }
    }

    static func step(_ s: CardioStep) -> WorkoutStep {
        WorkoutStep(goal: .time(s.minutes, .minutes), alert: s.zone >= 2 ? HeartRateZoneAlert(zone: s.zone) : nil)
    }

    static func intervalStep(_ s: CardioStep) -> IntervalStep {
        IntervalStep(s.kind == .work ? .work : .recovery, goal: .time(s.minutes, .minutes),
                     alert: s.kind == .work ? HeartRateZoneAlert(zone: s.zone) : nil)
    }

    /// nil si l'activité n'est pas prise en charge par les entraînements personnalisés.
    static func workoutPlan(for plan: SessionPlan) -> WorkoutPlan? {
        guard let cardio = plan.cardio, let activity = activity(for: cardio.sport),
              CustomWorkout.supportsActivity(activity) else { return nil }
        let location: HKWorkoutSessionLocationType = [.rowing, .stairClimbing].contains(activity) ? .indoor : .outdoor
        let block = IntervalBlock(steps: cardio.intervals.map(intervalStep), iterations: max(1, cardio.repeats))
        let custom = CustomWorkout(activity: activity, location: location, displayName: plan.title,
                                   warmup: cardio.warmup.map(step), blocks: [block], cooldown: cardio.cooldown.map(step))
        return WorkoutPlan(.custom(custom), id: UUID(uuidString: plan.id) ?? UUID())
    }
}
