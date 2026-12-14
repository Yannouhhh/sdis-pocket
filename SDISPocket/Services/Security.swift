//
//  Security.swift
//  SDIS Pocket
//
//  Verrouillage de l'application par Face ID / Touch ID / code de l'iPhone.
//

import Foundation
import LocalAuthentication
import SwiftUI

enum BiometricAuth {

    /// Nom de la biométrie disponible sur l'appareil.
    static var biometryName: String {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch context.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        default: return "Code de l'iPhone"
        }
    }

    static var biometrySymbol: String {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch context.biometryType {
        case .faceID: return "faceid"
        case .touchID: return "touchid"
        case .opticID: return "opticid"
        default: return "lock.fill"
        }
    }

    /// Vrai si l'iPhone possède au moins un code (condition nécessaire au verrouillage).
    static var canProtect: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    /// Face ID, avec repli automatique sur le code de l'iPhone.
    static func authenticate(reason: String) async -> Bool {
        let context = LAContext()
        context.localizedFallbackTitle = "Saisir le code"
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else {
            // Aucun code configuré : impossible de protéger, on ne bloque pas l'utilisateur.
            return true
        }
        do {
            return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
        } catch {
            return false
        }
    }
}

@MainActor
@Observable
final class AppLockManager {
    var isLocked: Bool
    var isAuthenticating = false

    init() {
        isLocked = UserDefaults.standard.bool(forKey: SettingsKeys.faceIDEnabled)
    }

    var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: SettingsKeys.faceIDEnabled)
    }

    func didEnterBackground() {
        if isEnabled { isLocked = true }
    }

    func unlockIfNeeded() {
        guard isEnabled, isLocked, !isAuthenticating else { return }
        Task { await authenticate() }
    }

    func authenticate() async {
        guard !isAuthenticating else { return }
        isAuthenticating = true
        let success = await BiometricAuth.authenticate(reason: "Déverrouiller SDIS Pocket pour accéder à vos documents.")
        isAuthenticating = false
        if success {
            withAnimation(.smooth) { isLocked = false }
            Haptics.success()
        } else {
            Haptics.error()
        }
    }

    /// Active / désactive le verrouillage après confirmation biométrique.
    func setEnabled(_ enabled: Bool) async -> Bool {
        let ok = await BiometricAuth.authenticate(reason: enabled
            ? "Activer le verrouillage de SDIS Pocket."
            : "Désactiver le verrouillage de SDIS Pocket.")
        if ok {
            UserDefaults.standard.set(enabled, forKey: SettingsKeys.faceIDEnabled)
        }
        return ok
    }
}
