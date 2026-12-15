import Foundation
import WatchConnectivity

/// Synchronisation iPhone ⇄ Apple Watch (aucun serveur : liaison directe Bluetooth / Wi-Fi gérée par watchOS).
/// - iPhone → montre : `updateApplicationContext` (dernier état seulement : instantané du coach et séance du jour).
/// - Montre → iPhone : `transferUserInfo` (file d'attente garantie : séances réalisées, même si l'iPhone est hors de portée).
final class ConnectivityService: NSObject, WCSessionDelegate {
    static let shared = ConnectivityService()

    var onSnapshot: ((CoachSnapshot) -> Void)?
    var onCompletedSession: ((CompletedSessionData) -> Void)?
    var onSnapshotRequest: (() -> Void)?

    private var pendingSnapshot: CoachSnapshot?

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    // MARK: Envoi

    func send(snapshot: CoachSnapshot) {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated else { pendingSnapshot = snapshot; return }
        #if os(iOS)
        guard session.isPaired, session.isWatchAppInstalled else { return }
        #endif
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        do {
            try session.updateApplicationContext(["snapshot": data, "sentAt": Date().timeIntervalSince1970])
        } catch {
            print("Connectivité : échec de l'envoi du contexte — \(error.localizedDescription)")
        }
    }

    func send(completed: CompletedSessionData) {
        guard WCSession.isSupported(), let data = try? JSONEncoder().encode(completed) else { return }
        WCSession.default.transferUserInfo(["completedSession": data])
    }

    func requestSnapshot() {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated, WCSession.default.isReachable else { return }
        WCSession.default.sendMessage(["request": "snapshot"], replyHandler: nil, errorHandler: nil)
    }

    // MARK: Réception

    private func handle(_ payload: [String: Any]) {
        if let data = payload["snapshot"] as? Data, let snap = try? JSONDecoder().decode(CoachSnapshot.self, from: data) {
            DispatchQueue.main.async { self.onSnapshot?(snap) }
        }
        if let data = payload["completedSession"] as? Data, let s = try? JSONDecoder().decode(CompletedSessionData.self, from: data) {
            DispatchQueue.main.async { self.onCompletedSession?(s) }
        }
        if payload["request"] as? String == "snapshot" {
            DispatchQueue.main.async { self.onSnapshotRequest?() }
        }
    }

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        if activationState == .activated {
            if let p = pendingSnapshot { pendingSnapshot = nil; DispatchQueue.main.async { self.send(snapshot: p) } }
            if !session.receivedApplicationContext.isEmpty { handle(session.receivedApplicationContext) }
        }
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) { handle(applicationContext) }
    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) { handle(userInfo) }
    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) { handle(message) }

    #if os(iOS)
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { WCSession.default.activate() }
    #endif
}
