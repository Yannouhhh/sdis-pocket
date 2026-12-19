import Foundation
import WatchConnectivity

/// Synchronisation iPhone ⇄ Apple Watch (aucun serveur : liaison directe Bluetooth / Wi-Fi gérée par watchOS).
/// - iPhone → montre : `updateApplicationContext` (instantané du coach) et `transferFile` (paquet de contexte complet
///   permettant à la montre de calculer seule la séance du matin, même iPhone éteint ou hors de portée).
/// - Montre → iPhone : `transferUserInfo` (file d'attente garantie : séances réalisées, bilan du matin, instantané calculé sur la montre).
final class ConnectivityService: NSObject, WCSessionDelegate {
    static let shared = ConnectivityService()

    var onSnapshot: ((CoachSnapshot) -> Void)?
    var onCompletedSession: ((CompletedSessionData) -> Void)?
    var onSnapshotRequest: (() -> Void)?
    var onBundle: ((Data) -> Void)?
    var onCheckIn: ((CheckInData) -> Void)?
    var onWatchSnapshot: ((CoachSnapshot) -> Void)?

    private var pendingSnapshot: CoachSnapshot?

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    #if os(iOS)
    /// Vrai si l'app Adaptive Coach est réellement installée sur une Apple Watch jumelée
    /// (faux, par exemple, quand l'outil d'installation a retiré l'app montre).
    var watchAppInstalled: Bool {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return false }
        return WCSession.default.isPaired && WCSession.default.isWatchAppInstalled
    }
    #endif

    private var canSendToCounterpart: Bool {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return false }
        #if os(iOS)
        return WCSession.default.isPaired && WCSession.default.isWatchAppInstalled
        #else
        return true
        #endif
    }

    // MARK: Envoi

    func send(snapshot: CoachSnapshot) {
        guard WCSession.isSupported() else { return }
        guard WCSession.default.activationState == .activated else { pendingSnapshot = snapshot; return }
        guard canSendToCounterpart, let data = try? JSONEncoder().encode(snapshot) else { return }
        do {
            try WCSession.default.updateApplicationContext(["snapshot": data, "sentAt": Date().timeIntervalSince1970])
        } catch {
            print("Connectivité : échec de l'envoi du contexte — \(error.localizedDescription)")
        }
    }

    /// Paquet complet (profil, historique 90 j, séances, gardes, adaptation) : transfert de fichier en arrière-plan,
    /// pas de limite de taille pratique contrairement au contexte d'application.
    func send(bundle: CoachBundle) {
        guard canSendToCounterpart else { return }
        let enc = JSONEncoder()
        guard let data = try? enc.encode(bundle) else { return }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("coach-bundle-\(Int(Date().timeIntervalSince1970)).json")
        do {
            try data.write(to: url, options: .atomic)
            // Les transferts précédents encore en attente sont obsolètes.
            for t in WCSession.default.outstandingFileTransfers where t.file.metadata?["kind"] as? String == "bundle" { t.cancel() }
            WCSession.default.transferFile(url, metadata: ["kind": "bundle"])
        } catch {
            print("Connectivité : paquet non envoyé — \(error.localizedDescription)")
        }
    }

    func send(completed: CompletedSessionData) {
        guard WCSession.isSupported(), let data = try? JSONEncoder().encode(completed) else { return }
        WCSession.default.transferUserInfo(["completedSession": data])
    }

    func send(checkIn: CheckInData) {
        guard WCSession.isSupported(), let data = try? JSONEncoder().encode(checkIn) else { return }
        WCSession.default.transferUserInfo(["checkIn": data])
    }

    /// Instantané calculé sur la montre (le matin) : l'iPhone l'affiche et n'envoie pas de seconde notification.
    func send(watchSnapshot: CoachSnapshot) {
        guard WCSession.isSupported(), let data = try? JSONEncoder().encode(watchSnapshot) else { return }
        WCSession.default.transferUserInfo(["watchSnapshot": data])
    }

    func requestSnapshot() {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated, WCSession.default.isReachable else { return }
        WCSession.default.sendMessage(["request": "snapshot"], replyHandler: nil, errorHandler: nil)
    }

    // MARK: Réception

    private func handle(_ payload: [String: Any]) {
        let dec = JSONDecoder()
        if let data = payload["snapshot"] as? Data, let snap = try? dec.decode(CoachSnapshot.self, from: data) {
            DispatchQueue.main.async { self.onSnapshot?(snap) }
        }
        if let data = payload["completedSession"] as? Data, let s = try? dec.decode(CompletedSessionData.self, from: data) {
            DispatchQueue.main.async { self.onCompletedSession?(s) }
        }
        if let data = payload["checkIn"] as? Data, let c = try? dec.decode(CheckInData.self, from: data) {
            DispatchQueue.main.async { self.onCheckIn?(c) }
        }
        if let data = payload["watchSnapshot"] as? Data, let s = try? dec.decode(CoachSnapshot.self, from: data) {
            DispatchQueue.main.async { self.onWatchSnapshot?(s) }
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

    /// Le fichier reçu est supprimé par le système au retour de cette méthode : lecture synchrone.
    func session(_ session: WCSession, didReceive file: WCSessionFile) {
        guard file.metadata?["kind"] as? String == "bundle", let data = try? Data(contentsOf: file.fileURL) else { return }
        DispatchQueue.main.async { self.onBundle?(data) }
    }

    func session(_ session: WCSession, didFinish fileTransfer: WCSessionFileTransfer, error: Error?) {
        try? FileManager.default.removeItem(at: fileTransfer.file.fileURL)
    }

    #if os(iOS)
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { WCSession.default.activate() }
    #endif
}
