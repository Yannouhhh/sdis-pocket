//
//  ProfileView.swift
//  SDIS Pocket
//
//  Onglet Profil : identité et SDIS, progression (graphiques, historique,
//  thèmes à approfondir), réglages, sécurité, IA, sauvegarde.
//

import SwiftUI
import SwiftData
import Charts
import PhotosUI
import UniformTypeIdentifiers

struct ProfileView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @Environment(AppLockManager.self) private var lock

    @Query(sort: \StudySession.date, order: .reverse) private var sessions: [StudySession]
    @Query private var documents: [LibraryDocument]
    @Query private var decks: [RevisionDeck]
    @Query private var cards: [Flashcard]
    @Query private var questions: [QuizQuestion]

    @AppStorage(SettingsKeys.userName) private var userName = ""
    @AppStorage(SettingsKeys.userGrade) private var userGrade = ""
    @AppStorage(SettingsKeys.sdisName) private var sdisName = ""
    @AppStorage(SettingsKeys.appearance) private var appearance = 0
    @AppStorage(SettingsKeys.hapticsEnabled) private var hapticsEnabled = true
    @AppStorage(SettingsKeys.faceIDEnabled) private var faceIDEnabled = false
    @AppStorage(SettingsKeys.remindersEnabled) private var remindersEnabled = false
    @AppStorage(SettingsKeys.reminderHour) private var reminderHour = 19
    @AppStorage(SettingsKeys.reminderMinute) private var reminderMinute = 0
    @AppStorage(SettingsKeys.aiEnabled) private var aiEnabled = false
    @AppStorage(SettingsKeys.dailyGoal) private var dailyGoal = 20

    @State private var showCategories = false
    @State private var exportDocument: BackupFolderDocument?
    @State private var showExporter = false
    @State private var showRestorePicker = false
    @State private var isWorking = false
    @State private var confirmErase = false
    @State private var showAIConsent = false
    @State private var logoItem: PhotosPickerItem?
    @State private var librarySize: Int64 = 0

    var body: some View {
        NavigationStack {
            Form {
                identitySection
                progressSection
                goalsSection
                appearanceSection
                securitySection
                remindersSection
                aiSection
                dataSection
                aboutSection
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle("Profil")
            .sheet(isPresented: $showCategories) { CategoryManagerView() }
            .fileExporter(isPresented: $showExporter, document: exportDocument,
                          contentType: .folder,
                          defaultFilename: "SDIS Pocket - Sauvegarde") { result in
                switch result {
                case .success: router.show("Sauvegarde exportée", symbol: "externaldrive.fill.badge.checkmark"); Haptics.success()
                case .failure(let error): router.show(error.localizedDescription, symbol: "xmark.octagon.fill"); Haptics.error()
                }
                if let url = exportDocument?.directoryURL { try? FileManager.default.removeItem(at: url) }
                exportDocument = nil
            }
            .fileImporter(isPresented: $showRestorePicker, allowedContentTypes: [.folder]) { result in
                guard case .success(let url) = result else { return }
                do {
                    let message = try BackupService.restore(from: url, context: context)
                    router.show(message, symbol: "arrow.counterclockwise.circle.fill")
                    Haptics.success()
                } catch {
                    router.show("Dossier de sauvegarde invalide", symbol: "xmark.octagon.fill")
                    Haptics.error()
                }
            }
            .confirmationDialog("Effacer toutes les données ?", isPresented: $confirmErase, titleVisibility: .visible) {
                Button("Tout effacer définitivement", role: .destructive) {
                    do {
                        try BackupService.eraseAll(context: context)
                        SeedData.seedIfNeeded(context: context)
                        ThumbnailCache.shared.clear()
                        router.show("Données effacées", symbol: "trash.fill")
                    } catch {
                        router.show("Échec de l'effacement", symbol: "xmark.octagon.fill")
                    }
                }
            } message: {
                Text("Documents, annotations, révisions, fiches et progression seront supprimés de cet iPhone. Pensez à exporter une sauvegarde avant.")
            }
            .alert("Activer l'IA embarquée ?", isPresented: $showAIConsent) {
                Button("Activer") { aiEnabled = true }
                Button("Annuler", role: .cancel) {}
            } message: {
                Text("L'IA Apple Intelligence fonctionne entièrement sur cet iPhone : aucun document n'est transmis à un service externe. Ses réponses et contenus générés restent à vérifier : elle ne remplace pas les documents officiels.")
            }
            .onChange(of: logoItem) { _, item in
                guard let item else { return }
                Task {
                    let data = try? await item.loadTransferable(type: Data.self)
                    LogoStore.save(data)
                    router.show("Logo mis à jour", symbol: "photo.fill")
                }
            }
            .task { librarySize = FileStorage.librarySize() }
        }
    }

    // MARK: Identité

    private var identitySection: some View {
        Section {
            HStack(spacing: 14) {
                SDISLogoView(size: 60)
                VStack(alignment: .leading, spacing: 6) {
                    TextField("Prénom", text: $userName)
                        .font(.title3.weight(.semibold))
                    TextField("Grade / fonction", text: $userGrade)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
            TextField("Nom du SDIS (ex. SDIS 78)", text: $sdisName)
            PhotosPicker(selection: $logoItem, matching: .images) {
                Label("Choisir le logo du SDIS", systemImage: "photo.badge.plus")
            }
            if LogoStore.load() != nil {
                Button("Retirer le logo", role: .destructive) { LogoStore.save(nil) }
            }
        } header: {
            Text("Mon profil")
        }
    }

    // MARK: Progression

    private var dailyStats: [(day: Date, count: Int)] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        return (0..<14).reversed().map { offset in
            let day = calendar.date(byAdding: .day, value: -offset, to: today) ?? today
            let count = sessions.filter { calendar.isDate($0.date, inSameDayAs: day) }.reduce(0) { $0 + $1.total }
            return (day, count)
        }
    }

    private var quizRate: Int {
        let quiz = sessions.filter { $0.kind == .quiz }
        let total = quiz.reduce(0) { $0 + $1.total }
        guard total > 0 else { return 0 }
        return Int((Double(quiz.reduce(0) { $0 + $1.correct }) / Double(total) * 100).rounded())
    }

    /// Thèmes (paquets) dont le taux de réussite est le plus faible.
    private var weakDecks: [(deck: RevisionDeck, rate: Double)] {
        decks.compactMap { deck in
            let answered = (deck.questions ?? []).filter { $0.timesAnswered > 0 }
            let total = answered.reduce(0) { $0 + $1.timesAnswered }
            guard total >= 3 else { return nil }
            let rate = Double(answered.reduce(0) { $0 + $1.timesCorrect }) / Double(total)
            return (deck, rate)
        }
        .sorted { $0.rate < $1.rate }
    }

    private var masteredCards: Int { cards.filter { $0.intervalDays >= 21 && $0.status != .archived }.count }

    private var progressSection: some View {
        Section {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                StatTile(value: "\(documents.filter { $0.openCount > 0 }.count)", label: "documents consultés", symbol: "eye.fill", color: Theme.night)
                StatTile(value: "\(sessions.filter { $0.kind == .quiz }.count)", label: "quiz réalisés", symbol: "checklist", color: Theme.red)
                StatTile(value: "\(quizRate) %", label: "bonnes réponses", symbol: "target", color: Color(hex: "2A9D8F"))
                StatTile(value: "\(masteredCards)", label: "cartes maîtrisées", symbol: "checkmark.seal.fill", color: Color(hex: "1982C4"))
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())

            VStack(alignment: .leading, spacing: 8) {
                Text("Activité sur 14 jours")
                    .font(.subheadline.weight(.semibold))
                Chart(dailyStats, id: \.day) { item in
                    BarMark(x: .value("Jour", item.day, unit: .day),
                            y: .value("Éléments révisés", item.count))
                        .foregroundStyle(Theme.redGradient)
                        .cornerRadius(4)
                    RuleMark(y: .value("Objectif", dailyGoal))
                        .foregroundStyle(Theme.night.opacity(0.4))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day, count: 3)) { _ in
                        AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                    }
                }
                .frame(height: 160)
            }
            .padding(.vertical, 6)

            if !weakDecks.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Thèmes à approfondir")
                        .font(.subheadline.weight(.semibold))
                    ForEach(weakDecks.prefix(3), id: \.deck.id) { item in
                        HStack {
                            Image(systemName: item.deck.symbol).foregroundStyle(Color(hex: item.deck.colorHex))
                            Text(item.deck.title).font(.subheadline).lineLimit(1)
                            Spacer()
                            Text("\(Int(item.rate * 100)) %")
                                .font(.subheadline.weight(.bold).monospacedDigit())
                                .foregroundStyle(item.rate < 0.6 ? Theme.red : .orange)
                        }
                    }
                }
                .padding(.vertical, 4)
            }

            NavigationLink {
                SessionHistoryView(sessions: sessions)
            } label: {
                Label("Historique des résultats (\(sessions.count))", systemImage: "clock.arrow.circlepath")
            }
        } header: {
            Text("Ma progression")
        }
    }

    private var goalsSection: some View {
        Section {
            Stepper("Objectif quotidien : \(dailyGoal) éléments", value: $dailyGoal, in: 5...200, step: 5)
            let today = dailyStats.last?.count ?? 0
            ProgressView(value: Double(min(today, dailyGoal)), total: Double(max(dailyGoal, 1))) {
                Text("Aujourd'hui : \(today) / \(dailyGoal)")
                    .font(.caption)
            }
            .tint(Theme.red)
        } header: {
            Text("Objectif de révision")
        }
    }

    // MARK: Réglages

    private var appearanceSection: some View {
        Section("Apparence") {
            Picker("Thème", selection: $appearance) {
                Text("Automatique").tag(0)
                Text("Clair").tag(1)
                Text("Sombre").tag(2)
            }
            .pickerStyle(.segmented)
            Toggle(isOn: $hapticsEnabled) {
                Label("Retours haptiques", systemImage: "hand.tap.fill")
            }
            Button {
                showCategories = true
            } label: {
                Label("Gérer les catégories", systemImage: "tag.fill")
            }
        }
    }

    private var securitySection: some View {
        Section {
            Toggle(isOn: Binding(
                get: { faceIDEnabled },
                set: { newValue in
                    Task {
                        if newValue && !BiometricAuth.canProtect {
                            router.show("Configurez d'abord un code sur l'iPhone", symbol: "lock.slash")
                            return
                        }
                        if await lock.setEnabled(newValue) {
                            faceIDEnabled = newValue
                        }
                    }
                })) {
                Label("Verrouiller avec \(BiometricAuth.biometryName)", systemImage: BiometricAuth.biometrySymbol)
            }
        } header: {
            Text("Sécurité")
        } footer: {
            Text("L'application se verrouille dès qu'elle passe en arrière-plan. Les documents sont chiffrés par iOS et illisibles tant que l'iPhone est verrouillé.")
        }
    }

    private var reminderDate: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(bySettingHour: reminderHour, minute: reminderMinute, second: 0, of: Date()) ?? Date()
            },
            set: { date in
                let components = Calendar.current.dateComponents([.hour, .minute], from: date)
                reminderHour = components.hour ?? 19
                reminderMinute = components.minute ?? 0
                Task { await rescheduleReminder() }
            })
    }

    private var remindersSection: some View {
        Section {
            Toggle(isOn: Binding(
                get: { remindersEnabled },
                set: { newValue in
                    Task {
                        if newValue {
                            let granted = await NotificationService.requestAuthorization()
                            remindersEnabled = granted
                            if granted { await rescheduleReminder() }
                            else { router.show("Notifications refusées dans Réglages iOS", symbol: "bell.slash") }
                        } else {
                            remindersEnabled = false
                            NotificationService.cancelDailyReminder()
                        }
                    }
                })) {
                Label("Rappel de révision quotidien", systemImage: "bell.badge.fill")
            }
            if remindersEnabled {
                DatePicker("Heure du rappel", selection: reminderDate, displayedComponents: .hourAndMinute)
            }
        } header: {
            Text("Rappels")
        } footer: {
            Text("Notifications locales générées par l'iPhone, sans serveur.")
        }
    }

    private func rescheduleReminder() async {
        let due = cards.filter { $0.status != .archived && $0.dueDate <= Date().addingTimeInterval(86_400) }.count
        await NotificationService.scheduleDailyReminder(hour: reminderHour, minute: reminderMinute, dueCount: due)
    }

    private var aiSection: some View {
        Section {
            Toggle(isOn: Binding(
                get: { aiEnabled },
                set: { newValue in
                    if newValue { showAIConsent = true } else { aiEnabled = false }
                })) {
                Label("IA embarquée (Apple Intelligence)", systemImage: "apple.intelligence")
            }
            LabeledContent("Disponibilité", value: OnDeviceAI.unavailabilityReason == nil ? "Disponible" : "Indisponible")
            if let reason = OnDeviceAI.unavailabilityReason {
                Text(reason).font(.caption).foregroundStyle(.secondary)
            }
            Toggle(isOn: .constant(false)) {
                Label("IA externe (cloud)", systemImage: "cloud")
            }
            .disabled(true)
        } header: {
            Text("Assistant IA (facultatif)")
        } footer: {
            Text("Désactivée par défaut. Sans IA, l'assistant affiche les extraits exacts de vos documents. L'IA externe n'est pas disponible dans cette version : aucun document ne quitte l'iPhone.")
        }
    }

    private var dataSection: some View {
        Section {
            LabeledContent("Documents", value: "\(documents.count)")
            LabeledContent("Espace utilisé", value: ByteCountFormatter.string(fromByteCount: librarySize, countStyle: .file))
            Button {
                isWorking = true
                do {
                    let url = try BackupService.prepareExport(context: context)
                    exportDocument = BackupFolderDocument(directoryURL: url)
                    showExporter = true
                } catch {
                    router.show("Échec de la préparation de la sauvegarde", symbol: "xmark.octagon.fill")
                }
                isWorking = false
            } label: {
                Label("Exporter une sauvegarde complète", systemImage: "externaldrive.fill.badge.plus")
            }
            .disabled(isWorking)
            Button {
                showRestorePicker = true
            } label: {
                Label("Restaurer une sauvegarde", systemImage: "arrow.counterclockwise.circle")
            }
            Toggle(isOn: .constant(false)) {
                Label("Synchronisation iCloud", systemImage: "icloud")
            }
            .disabled(true)
            Button(role: .destructive) {
                confirmErase = true
            } label: {
                Label("Effacer toutes les données", systemImage: "trash")
            }
        } header: {
            Text("Données et sauvegarde")
        } footer: {
            Text("Tout est stocké localement sur cet iPhone. La sauvegarde est un dossier (documents + fichier de données) à enregistrer où vous voulez via l'app Fichiers. iCloud : non disponible dans cette version (nécessite un compte développeur Apple payant) ; il restera désactivé par défaut.")
        }
    }

    private var aboutSection: some View {
        Section {
            LabeledContent("Version", value: BackupService.appVersion)
            Text("SDIS Pocket est un outil documentaire et pédagogique personnel. Il ne remplace ni les référentiels officiels ni les outils opérationnels du SDIS. Aucune procédure n'est fournie par l'application : seuls vos documents font foi.")
                .font(.caption)
                .foregroundStyle(.secondary)
        } header: {
            Text("À propos")
        }
    }
}

// MARK: - Historique

struct SessionHistoryView: View {
    let sessions: [StudySession]

    var body: some View {
        List {
            if sessions.isEmpty {
                Text("Aucune séance pour le moment.").foregroundStyle(.secondary)
            }
            ForEach(sessions) { session in
                HStack(spacing: 12) {
                    Image(systemName: session.kind == .quiz ? "checklist" : "rectangle.on.rectangle")
                        .foregroundStyle(Theme.red)
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(session.deck?.title ?? (session.kind == .quiz ? "Quiz" : "Révision du jour"))
                            .font(.subheadline.weight(.semibold))
                        Text("\(session.date.formatted(date: .abbreviated, time: .shortened)) · \(session.durationSeconds / 60) min \(session.durationSeconds % 60) s")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("\(session.correct)/\(session.total)")
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(session.scoreRatio >= 0.7 ? Color(hex: "2A9D8F") : Theme.red)
                }
            }
        }
        .navigationTitle("Historique")
    }
}
