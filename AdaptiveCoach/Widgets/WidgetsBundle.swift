import SwiftUI
import WidgetKit
import ActivityKit

@main
struct AdaptiveCoachWidgets: WidgetBundle {
    var body: some Widget {
        CoachWidget()
        WorkoutLiveActivity()
        StartSessionControl()
    }
}

/// Activité en direct : écran verrouillé, Dynamic Island et Smart Stack de l'Apple Watch (watchOS 11+).
struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            HStack(spacing: 12) {
                Image(systemName: "dumbbell.fill").font(.title2).foregroundStyle(Theme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.state.exerciseName).font(.headline).lineLimit(1)
                    Text(context.state.setLabel).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    ProgressView(value: context.state.progress).tint(Theme.accent)
                }
                Spacer()
                if let end = context.state.restEndsAt, end > Date() {
                    VStack {
                        Text("Récup.").font(.caption2)
                        Text(timerInterval: Date()...end, countsDown: true).font(.title3.monospacedDigit()).frame(width: 64)
                    }
                    .foregroundStyle(Theme.energy)
                }
            }
            .padding()
            .activityBackgroundTint(Color.black.opacity(0.6))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "dumbbell.fill").foregroundStyle(Theme.accent)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if let end = context.state.restEndsAt, end > Date() {
                        Text(timerInterval: Date()...end, countsDown: true).monospacedDigit().frame(width: 56)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading) {
                        Text(context.state.exerciseName).font(.headline)
                        Text(context.state.setLabel).font(.caption)
                    }
                }
            } compactLeading: {
                Image(systemName: "dumbbell.fill").foregroundStyle(Theme.accent)
            } compactTrailing: {
                if let end = context.state.restEndsAt, end > Date() {
                    Text(timerInterval: Date()...end, countsDown: true).monospacedDigit().frame(width: 44)
                } else {
                    Text("\(Int(context.state.progress * 100)) %")
                }
            } minimal: {
                Image(systemName: "dumbbell.fill").foregroundStyle(Theme.accent)
            }
        }
        .supplementalActivityFamilies([.small])
    }
}
