import Foundation
import HealthKit
import CoreLocation
import WatchKit

/// Session d'entraînement watchOS : maintient l'app active poignet baissé, mesure FC, énergie, distance,
/// et pour la course : allure, puissance, longueur de foulée, temps de contact au sol, oscillation verticale
/// (capteurs de l'Apple Watch Ultra). En extérieur, le tracé GPS est enregistré dans Apple Santé.
final class WorkoutManager: NSObject, ObservableObject, HKWorkoutSessionDelegate, HKLiveWorkoutBuilderDelegate, CLLocationManagerDelegate {
    private let store = HealthKitService.shared.store
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private var routeBuilder: HKWorkoutRouteBuilder?
    private let location = CLLocationManager()
    private var hrSamples: [Double] = []
    private var lapStartDistance: Double = 0
    private var lapStartDate: Date?

    @Published var heartRate: Double = 0
    @Published var activeEnergy: Double = 0
    @Published var distance: Double = 0            // m
    @Published var speed: Double?                  // m/s (dernière mesure)
    @Published var power: Double?                  // W
    @Published var strideLength: Double?           // m
    @Published var groundContact: Double?          // ms
    @Published var verticalOscillation: Double?    // cm
    @Published var cadence: Double?                // pas/min (dérivée des pas)
    @Published var laps: [Lap] = []
    @Published var startDate: Date?
    @Published var isRunning = false
    @Published var isPaused = false
    @Published var usesGPS = false
    @Published var gpsAccuracy: Double?
    @Published var errorMessage: String?

    struct Lap: Identifiable, Equatable {
        let id: Int
        let seconds: Double
        let meters: Double
        var paceSecondsPerKm: Double { meters > 0 ? seconds / (meters / 1000) : 0 }
    }

    var averageHeartRate: Double? { hrSamples.isEmpty ? nil : hrSamples.reduce(0, +) / Double(hrSamples.count) }

    /// Allure courante (s/km) à partir de la vitesse mesurée.
    var paceSecondsPerKm: Double? {
        guard let v = speed, v > 0.5 else { return nil }
        return 1000 / v
    }

    var elapsed: TimeInterval { builder?.elapsedTime ?? 0 }

    // MARK: Démarrage

    func start(kind: SessionKind, outdoor: Bool? = nil) async {
        guard session == nil else { return }
        do {
            try await HealthKitService.shared.requestAuthorization()
            let config = HKWorkoutConfiguration()
            config.activityType = HealthKitService.activityType(for: kind)
            let isOutdoorSport = [.running, .cycling, .walking, .hiking].contains(kind.sport)
            let outside = outdoor ?? isOutdoorSport
            config.locationType = outside ? .outdoor : .indoor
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
            if outside && isOutdoorSport { startGPS() }
            await MainActor.run {
                self.startDate = start
                self.isRunning = true
                self.isPaused = false
                self.hrSamples = []
                self.distance = 0
                self.laps = []
                self.lapStartDistance = 0
                self.lapStartDate = start
            }
            WKInterfaceDevice.current().play(.start)
        } catch {
            await MainActor.run { self.errorMessage = "Impossible de démarrer la session : \(error.localizedDescription)" }
        }
    }

    private func startGPS() {
        location.delegate = self
        location.activityType = .fitness
        location.desiredAccuracy = kCLLocationAccuracyBest
        location.distanceFilter = 5
        if location.authorizationStatus == .notDetermined { location.requestWhenInUseAuthorization() }
        routeBuilder = HKWorkoutRouteBuilder(healthStore: store, device: nil)
        location.startUpdatingLocation()
        DispatchQueue.main.async { self.usesGPS = true }
    }

    // MARK: Pause / reprise (bouton Action : appui sur Action + latéral)

    func pause() {
        guard let session, session.state == .running else { return }
        session.pause()
        WKInterfaceDevice.current().play(.stop)
    }

    func resume() {
        guard let session, session.state == .paused else { return }
        session.resume()
        WKInterfaceDevice.current().play(.start)
    }

    func togglePause() { isPaused ? resume() : pause() }

    /// Tour manuel (ou automatique au kilomètre).
    func markLap(auto: Bool = false) {
        let now = Date()
        let secs = now.timeIntervalSince(lapStartDate ?? now)
        let meters = distance - lapStartDistance
        guard secs > 5 else { return }
        DispatchQueue.main.async {
            self.laps.append(Lap(id: self.laps.count + 1, seconds: secs, meters: meters))
            self.lapStartDate = now
            self.lapStartDistance = self.distance
        }
        WKInterfaceDevice.current().play(auto ? .notification : .click)
    }

    // MARK: Fin

    /// Termine et enregistre l'entraînement (et son tracé GPS). Renvoie la FC moyenne et l'énergie active.
    func end() async -> (avgHR: Double?, energy: Double?) {
        guard let session, let builder else { return (nil, nil) }
        session.end()
        location.stopUpdatingLocation()
        do {
            try await builder.endCollection(at: Date())
            if let workout = try await builder.finishWorkout(), let rb = routeBuilder {
                _ = try? await rb.finishRoute(with: workout, metadata: nil)
            }
        } catch {
            print("Fin de session : \(error)")
        }
        let result = (averageHeartRate, activeEnergy > 0 ? activeEnergy : nil)
        self.session = nil
        self.builder = nil
        self.routeBuilder = nil
        await MainActor.run {
            self.isRunning = false
            self.isPaused = false
            self.startDate = nil
            self.usesGPS = false
        }
        WKInterfaceDevice.current().play(.stop)
        return result
    }

    func discard() {
        session?.end()
        builder?.discardWorkout()
        routeBuilder?.discard()
        location.stopUpdatingLocation()
        session = nil
        builder = nil
        routeBuilder = nil
        DispatchQueue.main.async { self.isRunning = false; self.isPaused = false; self.startDate = nil; self.usesGPS = false }
    }

    // MARK: Délégués session

    func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState, from fromState: HKWorkoutSessionState, date: Date) {
        DispatchQueue.main.async { self.isPaused = toState == .paused }
    }

    func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        DispatchQueue.main.async { self.errorMessage = error.localizedDescription }
    }

    func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}

    func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        func latest(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit) -> Double? {
            let t = HKQuantityType(id)
            guard collectedTypes.contains(t) else { return nil }
            return workoutBuilder.statistics(for: t)?.mostRecentQuantity()?.doubleValue(for: unit)
        }
        func sum(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit) -> Double? {
            let t = HKQuantityType(id)
            guard collectedTypes.contains(t) else { return nil }
            return workoutBuilder.statistics(for: t)?.sumQuantity()?.doubleValue(for: unit)
        }
        let hr = latest(.heartRate, HealthKitService.bpm)
        let energy = sum(.activeEnergyBurned, .kilocalorie())
        let dist = sum(.distanceWalkingRunning, .meter()) ?? sum(.distanceCycling, .meter())
        let spd = latest(.runningSpeed, HKUnit.meter().unitDivided(by: .second()))
        let pwr = latest(.runningPower, .watt()) ?? latest(.cyclingPower, .watt())
        let stride = latest(.runningStrideLength, .meter())
        let gct = latest(.runningGroundContactTime, HealthKitService.ms)
        let vo = latest(.runningVerticalOscillation, .meterUnit(with: .centi))
        DispatchQueue.main.async {
            if let hr { self.heartRate = hr; self.hrSamples.append(hr) }
            if let energy { self.activeEnergy = energy }
            if let spd { self.speed = spd }
            if let pwr { self.power = pwr }
            if let stride { self.strideLength = stride; if let v = self.speed, stride > 0 { self.cadence = v / stride * 60 } }
            if let gct { self.groundContact = gct }
            if let vo { self.verticalOscillation = vo }
            if let dist {
                self.distance = dist
                // Tour automatique au kilomètre (course / marche / vélo extérieur)
                if dist - self.lapStartDistance >= 1000 { self.markLap(auto: true) }
            }
        }
    }

    // MARK: GPS

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let good = locations.filter { $0.horizontalAccuracy >= 0 && $0.horizontalAccuracy <= 50 }
        DispatchQueue.main.async { self.gpsAccuracy = locations.last?.horizontalAccuracy }
        guard !good.isEmpty, let rb = routeBuilder else { return }
        rb.insertRouteData(good) { _, error in
            if let error { print("Tracé GPS : \(error.localizedDescription)") }
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        DispatchQueue.main.async { self.gpsAccuracy = nil }
    }
}
