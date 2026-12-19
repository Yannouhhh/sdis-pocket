import Foundation
import HealthKit

/// Diagnostic de l'accès Apple Santé : distingue les causes possibles d'un import vide
/// (droit HealthKit absent de la signature, autorisation non accordée, lecture refusée, aucune donnée).
/// Tout reste local : rien n'est envoyé hors de l'iPhone.
struct HealthDiagnostic: Equatable {
    enum Verdict: Equatable {
        case ok
        case unavailable          // appareil sans HealthKit
        case missingEntitlement   // la signature (ex. Sideloadly, compte gratuit) n'a pas accordé HealthKit
        case notRequested         // la fenêtre d'autorisation n'a jamais été validée
        case readDenied           // autorisation refusée catégorie par catégorie
        case error                // autre erreur HealthKit
    }
    var verdict: Verdict
    var title: String
    var advice: String
    var details: [String]
}

enum HealthDiagnostics {
    /// Droits contenus dans le profil de provisionnement embarqué (celui créé par l'outil de signature).
    /// `nil` si l'app n'en contient pas (build App Store / TestFlight : ce n'est pas une erreur).
    static func provisioningEntitlements() -> [String: Any]? {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex) else { return nil }
        let plistData = data.subdata(in: start.lowerBound..<end.upperBound)
        guard let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any] else { return nil }
        return plist["Entitlements"] as? [String: Any]
    }

    static func run(authorizationError: Error?) async -> HealthDiagnostic {
        var details: [String] = []
        guard HKHealthStore.isHealthDataAvailable() else {
            return HealthDiagnostic(verdict: .unavailable, title: "Apple Santé indisponible sur cet appareil",
                                    advice: "HealthKit n'est pas disponible ici.", details: [])
        }
        let hk = HealthKitService.shared
        let store = hk.store

        // 1. Droit HealthKit dans la signature
        let ent = provisioningEntitlements()
        let profileHasHealthKit = ent.map { ($0["com.apple.developer.healthkit"] as? Bool) == true }
        switch profileHasHealthKit {
        case .some(true): details.append("Signature : droit HealthKit présent.")
        case .some(false): details.append("Signature : droit HealthKit ABSENT du profil de provisionnement.")
        case .none: details.append("Signature : pas de profil embarqué (build distribué).")
        }
        if let groups = ent?["com.apple.security.application-groups"] as? [String] {
            details.append("App Groups : \(groups.isEmpty ? "aucun" : groups.joined(separator: ", ")).")
        }
        if let bg = ent?["com.apple.developer.healthkit.background-delivery"] as? Bool {
            details.append("Livraison en arrière-plan : \(bg ? "oui" : "non").")
        }
        details.append("Identifiant de l'app : \(Bundle.main.bundleIdentifier ?? "?").")

        if let e = authorizationError {
            details.append("Erreur d'autorisation : \(e.localizedDescription)")
        }

        // 2. État de la demande d'autorisation
        let request = try? await store.statusForAuthorizationRequest(toShare: hk.shareTypes, read: hk.readTypes)
        switch request {
        case .unnecessary: details.append("Demande d'autorisation : déjà présentée.")
        case .shouldRequest: details.append("Demande d'autorisation : jamais validée.")
        default: details.append("Demande d'autorisation : état inconnu.")
        }
        let write = store.authorizationStatus(for: HKObjectType.workoutType())
        details.append("Écriture des entraînements : \(write == .sharingAuthorized ? "autorisée" : write == .sharingDenied ? "refusée" : "non demandée").")

        // 3. Lecture réelle (les pas existent sur tout iPhone porté)
        var probeError: Error?
        var stepCount = 0
        do {
            let pred = HKQuery.predicateForSamples(withStart: Date().addingTimeInterval(-365 * 86400), end: Date())
            let d = HKSampleQueryDescriptor(predicates: [.quantitySample(type: HKQuantityType(.stepCount), predicate: pred)],
                                            sortDescriptors: [], limit: 50)
            stepCount = try await d.result(for: store).count
        } catch { probeError = error }
        var hrCount = 0
        if probeError == nil {
            let pred = HKQuery.predicateForSamples(withStart: Date().addingTimeInterval(-30 * 86400), end: Date())
            let d = HKSampleQueryDescriptor(predicates: [.quantitySample(type: HKQuantityType(.heartRate), predicate: pred)],
                                            sortDescriptors: [], limit: 50)
            hrCount = (try? await d.result(for: store).count) ?? 0
        }
        if let probeError { details.append("Erreur de lecture : \(probeError.localizedDescription)") }
        else { details.append("Lecture test : \(stepCount >= 50 ? "≥ 50" : "\(stepCount)") mesures de pas, \(hrCount >= 50 ? "≥ 50" : "\(hrCount)") de FC (30 j).") }

        let entitlementMessage = [authorizationError, probeError].compactMap { $0?.localizedDescription }.joined(separator: " ")
        let missing = profileHasHealthKit == false || entitlementMessage.localizedCaseInsensitiveContains("entitlement")

        if missing {
            return HealthDiagnostic(
                verdict: .missingEntitlement,
                title: "La signature n'a pas accordé l'accès à Apple Santé",
                advice: "L'outil d'installation (Sideloadly avec un identifiant Apple gratuit) a signé l'app sans le droit HealthKit : iOS bloque alors toute lecture, l'app n'y peut rien. Réinstallez avec Sideloadly en vérifiant les options de signature (voir guide, partie E), ou utilisez une méthode qui accorde HealthKit (Xcode ou TestFlight).",
                details: details)
        }
        if probeError != nil || authorizationError != nil {
            return HealthDiagnostic(verdict: .error, title: "Erreur Apple Santé",
                                    advice: "Redémarrez l'iPhone puis touchez « Réimporter ». Si l'erreur persiste, envoyez ce diagnostic.",
                                    details: details)
        }
        if request == .shouldRequest {
            return HealthDiagnostic(verdict: .notRequested, title: "Autorisation Apple Santé non accordée",
                                    advice: "Touchez « Autoriser Apple Santé », puis dans la fenêtre Santé : « Activer toutes les catégories » › Autoriser.",
                                    details: details)
        }
        if stepCount == 0 && hrCount == 0 {
            return HealthDiagnostic(verdict: .readDenied, title: "Lecture des données refusée",
                                    advice: "iOS ne dit pas aux apps si une lecture est refusée : elle paraît simplement vide. Ouvrez Réglages › Santé › Accès aux données et appareils › Adaptive Coach › « Tout activer », puis touchez « Réimporter ».",
                                    details: details)
        }
        return HealthDiagnostic(verdict: .ok, title: "Accès Apple Santé fonctionnel", advice: "", details: details)
    }
}
