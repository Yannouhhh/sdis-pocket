//
//  RootView.swift
//  SDIS Pocket
//
//  Barre d'onglets inférieure (5 onglets) + écran de verrouillage.
//

import SwiftUI
import SwiftData

struct RootView: View {
    @Environment(AppRouter.self) private var router
    @Environment(AppLockManager.self) private var lock
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(SettingsKeys.appearance) private var appearance = 0

    var body: some View {
        @Bindable var router = router

        ZStack {
            TabView(selection: $router.tab) {
                Tab("Accueil", systemImage: "house.fill", value: AppTab.home) {
                    HomeView()
                }
                Tab("Bibliothèque", systemImage: "books.vertical.fill", value: AppTab.library) {
                    LibraryView()
                }
                Tab("Révisions", systemImage: "rectangle.stack.fill", value: AppTab.revisions) {
                    RevisionsView()
                }
                Tab("Assistant", systemImage: "sparkle.magnifyingglass", value: AppTab.assistant) {
                    AssistantView()
                }
                Tab("Profil", systemImage: "person.crop.circle.fill", value: AppTab.profile) {
                    ProfileView()
                }
            }
            .tabBarMinimizeBehavior(.onScrollDown)
            .tint(Theme.red)

            // Masque le contenu dans le sélecteur d'apps quand le verrouillage est actif.
            if lock.isEnabled && scenePhase != .active && !lock.isLocked {
                PrivacyCover()
                    .transition(.opacity)
                    .zIndex(1)
            }

            if lock.isLocked {
                LockScreenView()
                    .transition(.opacity)
                    .zIndex(2)
            }
        }
        .overlay(alignment: .top) {
            if let toast = router.toast {
                ToastView(toast: toast)
                    .zIndex(3)
            }
        }
        .preferredColorScheme(appearance == 1 ? .light : (appearance == 2 ? .dark : nil))
        .onChange(of: router.tab) { _, _ in Haptics.selection() }
        .task {
            SeedData.seedIfNeeded(context: context)
            lock.unlockIfNeeded()
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                lock.didEnterBackground()
            case .active:
                lock.unlockIfNeeded()
            default:
                break
            }
        }
        .onChange(of: router.pendingImportURLs) { _, urls in
            guard !urls.isEmpty else { return }
            let report = DocumentImporter.importFiles(urls, into: nil, context: context)
            router.pendingImportURLs.removeAll()
            router.tab = .library
            router.show(report.message, symbol: report.failures.isEmpty ? "tray.and.arrow.down.fill" : "exclamationmark.triangle.fill")
            if report.failures.isEmpty { Haptics.success() } else { Haptics.warning() }
        }
    }
}

// MARK: - Écran de verrouillage

struct LockScreenView: View {
    @Environment(AppLockManager.self) private var lock

    var body: some View {
        ZStack {
            Theme.nightGradient.ignoresSafeArea()
            Circle()
                .fill(Theme.red.opacity(0.35))
                .frame(width: 320, height: 320)
                .blur(radius: 90)
                .offset(y: -200)

            VStack(spacing: 24) {
                Spacer()
                Image(systemName: "flame.fill")
                    .font(.system(size: 64, weight: .bold))
                    .foregroundStyle(Theme.redGradient)
                    .padding(28)
                    .glassEffect(.regular, in: Circle())
                Text("SDIS Pocket")
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(.white)
                Text("Vos documents sont protégés.")
                    .foregroundStyle(.white.opacity(0.7))
                Spacer()
                Button {
                    Task { await lock.authenticate() }
                } label: {
                    Label("Déverrouiller avec \(BiometricAuth.biometryName)", systemImage: BiometricAuth.biometrySymbol)
                }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.horizontal, 32)
                .padding(.bottom, 40)
                .disabled(lock.isAuthenticating)
            }
        }
    }
}

struct PrivacyCover: View {
    var body: some View {
        ZStack {
            Theme.nightGradient.ignoresSafeArea()
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 56))
                .foregroundStyle(.white.opacity(0.85))
        }
    }
}
