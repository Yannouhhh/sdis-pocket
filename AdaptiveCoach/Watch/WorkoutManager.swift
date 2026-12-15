import Foundation
import HealthKit
import WatchKit

/// Session d'entraînement watchOS : maintient l'app active poignet baissé, mesure la FC et l'énergie,
/// et enregistre l'entraînement dans Apple Santé (anneaux Activité inclus).
final class WorkoutManager: NSObject, ObservableObject, HKWorkoutSessionDelegate, HKLiveWorkoutBuilderDelegate {
    private let store = HealthKitService.shared.store
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private var hrSamples: [Double] = []

    @Published var heartRate: Double = 0
    @Published var activeEnergy: Double = 0
    @Published var startDate: Date?
    @Published var isRunning = false
    @Published var errorMessage: String?

    var averageHeartRate: Double? { hrSamples.isEmpty ? nil : hrSamples.reduce(0, +) / Double(hrSamples.count) }

    func start(kind: SessionKind) async {
        guard session == nil else { return }
        do {
            try await HealthKitService.shared.requestAuthorization()
            let config = HKWorkoutConfiguration()
            config.activityType = HealthKitService.activityType(for: kind)
            config.locationType = kind.sport == .running || kind.sport == .cycling ? .outdoor : .indoor
            let session = try HKWorkoutSession(healthStore: store, configuration: config)
            let builder = session.associatedWorkoutBuilder()
            builder.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: config)
            session.delegate = self
            builder.delegate = self
            self.session = session
            self.builder = builder
            let start = Date()
            session.startActivity(with: start)
            try await builder.beginCollection(at: start)
            await MainActor.run {
                self.startDate = start
                self.isRunning = true
                self.hrSamples = []
            }
            WKInterfaceDevice.current().play(.start)
        } catch {
            await MainActor.run { self.errorMessage = "Impossible de démarrer la session : \(error.localizedDescription)" }
        }
    }

    /// Termine et enregistre l'entraînement. Renvoie la FC moyenne et l'énergie active.
    func end() async -> (avgHR: Double?, energy: Double?) {
        guard let session, let builder else { return (nil, nil) }
        session.end()
        do {
            try await builder.endCollection(at: Date())
            _ = try await builder.finishWorkout()
        } catch {
            print("Fin de session : \(error)")
        }
        let result = (averageHeartRate, activeEnergy > 0 ? activeEnergy : nil)
        self.session = nil
        self.builder = nil
        await MainActor.run {
            self.isRunning = false
            self.startDate = nil
        }
        WKInterfaceDevice.current().play(.stop)
        return result
    }

    func discard() {
        session?.end()
        builder?.discardWorkout()
        session = nil
        builder = nil
        DispatchQueue.main.async { self.isRunning = false; self.startDate = nil }
    }

    // MARK: Délégués

    func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState, from fromState: HKWorkoutSessionState, date: Date) {}

    func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        DispatchQueue.main.async { self.errorMessage = error.localizedDescription }
    }

    func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}

    func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        let hrType = HKQuantityType(.heartRate)
        let energyType = HKQuantityType(.activeEnergyBurned)
        let hr = collectedTypes.contains(hrType) ? workoutBuilder.statistics(for: hrType)?.mostRecentQuantity()?.doubleValue(for: HealthKitService.bpm) : nil
        let energy = collectedTypes.contains(energyType) ? workoutBuilder.statistics(for: energyType)?.sumQuantity()?.doubleValue(for: .kilocalorie()) : nil
        DispatchQueue.main.async {
            if let hr { self.heartRate = hr; self.hrSamples.append(hr) }
            if let energy { self.activeEnergy = energy }
        }
    }
}
