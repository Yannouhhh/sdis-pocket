//
//  AssistantView.swift
//  SDIS Pocket
//
//  Onglet Assistant : questions sur vos documents, réponses sourcées.
//

import SwiftUI
import SwiftData

struct AssistantView: View {
    @Query(sort: \LibraryDocument.title) private var documents: [LibraryDocument]
    @AppStorage(SettingsKeys.aiEnabled) private var aiEnabled = false
    @Environment(AppRouter.self) private var router

    @State private var vm = AssistantViewModel()
    @State private var showSummaryPicker = false
    @FocusState private var inputFocused: Bool

    private var aiReady: Bool { aiEnabled && OnDeviceAI.isAvailable }
    private var indexedCount: Int { documents.filter { $0.indexing == .indexed }.count }

    var body: some View {
        @Bindable var vm = vm

        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        modeBanner
                        if vm.exchanges.isEmpty {
                            introduction
                        }
                        ForEach(vm.exchanges) { exchange in
                            ExchangeView(exchange: exchange, documents: documents)
                                .id(exchange.id)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 20)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: vm.exchanges.count) { _, _ in
                    if let last = vm.exchanges.last {
                        withAnimation { proxy.scrollTo(last.id, anchor: .top) }
                    }
                }
            }
            .background(AppBackground())
            .safeAreaInset(edge: .bottom) {
                inputBar
            }
            .navigationTitle("Assistant")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            showSummaryPicker = true
                        } label: {
                            Label("Résumer un document", systemImage: "text.redaction")
                        }
                        .disabled(!aiReady)
                        Button(role: .destructive) {
                            vm.clear()
                        } label: {
                            Label("Effacer la conversation", systemImage: "trash")
                        }
                        .disabled(vm.exchanges.isEmpty)
                    } label: {
                        Image(systemName: "ellipsis")
                    }
                }
            }
            .navigationDestination(for: ReaderRoute.self) { route in
                DocumentReaderView(document: route.document, initialPage: route.page)
            }
            .sheet(isPresented: $showSummaryPicker) {
                DocumentPickerSheet(documents: documents.filter { $0.indexing == .indexed }) { doc in
                    Task { await vm.summarize(doc) }
                }
            }
        }
    }

    private var modeBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: aiReady ? "apple.intelligence" : "doc.text.magnifyingglass")
                .font(.title3)
                .foregroundStyle(aiReady ? Color.purple : Theme.red)
            VStack(alignment: .leading, spacing: 2) {
                Text(aiReady ? "Mode IA embarquée" : "Mode recherche documentaire")
                    .font(.subheadline.weight(.semibold))
                Text(aiReady
                     ? "Réponses rédigées sur l'iPhone, uniquement à partir de vos documents."
                     : (aiEnabled ? (OnDeviceAI.unavailabilityReason ?? "") : "Extraits exacts de vos documents. IA désactivée (Profil › Assistant IA)."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .glassCardBackground(cornerRadius: 18)
        .padding(.top, 8)
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Posez une question sur vos documents")
                .font(.title3.weight(.bold))
            Text("\(indexedCount) document(s) indexé(s). Chaque réponse cite le document, sa version et la page. Si l'information est absente de vos documents, l'assistant vous le dit.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(["Quelles sont les missions du chef d'agrès ?", "Contrôles avant engagement sous ARI", "Définition du périmètre de sécurité"], id: \.self) { example in
                    Button {
                        vm.input = example
                        inputFocused = true
                    } label: {
                        Label(example, systemImage: "text.bubble")
                            .font(.subheadline)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(Theme.red.opacity(0.1)))
                    }
                    .buttonStyle(.plain)
                }
            }
            DisclaimerBanner()
        }
    }

    private var inputBar: some View {
        HStack(spacing: 10) {
            TextField("Votre question…", text: $vm.input, axis: .vertical)
                .lineLimit(1...4)
                .focused($inputFocused)
                .submitLabel(.send)
                .onSubmit(send)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            Button(action: send) {
                Group {
                    if vm.isBusy {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: "arrow.up")
                            .font(.headline.weight(.bold))
                    }
                }
                .foregroundStyle(.white)
                .frame(width: 46, height: 46)
                .background(Circle().fill(Theme.redGradient))
            }
            .disabled(vm.isBusy || vm.input.trimmingCharacters(in: .whitespaces).count < 3)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func send() {
        inputFocused = false
        Task { await vm.ask(documents: documents, useAI: aiReady) }
    }
}

// MARK: - Échange question / réponse

struct ExchangeView: View {
    let exchange: AssistantExchange
    let documents: [LibraryDocument]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Spacer(minLength: 40)
                Text(exchange.question)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.redGradient))
            }

            if exchange.isLoading {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Recherche dans vos documents…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.leading, 4)
            } else {
                if let answer = exchange.aiAnswer {
                    VStack(alignment: .leading, spacing: 8) {
                        Label(exchange.isSummary ? "Résumé (IA sur l'iPhone)" : "Réponse rédigée par l'IA sur l'iPhone",
                              systemImage: "apple.intelligence")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.purple)
                        Text(answer)
                            .font(.subheadline)
                            .textSelection(.enabled)
                        Text("Contenu généré par IA : à vérifier dans les sources.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassCardBackground(cornerRadius: 18, tint: .purple)
                }
                if let error = exchange.aiError {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }

                if exchange.passages.isEmpty && !exchange.isSummary {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Information introuvable dans vos documents", systemImage: "questionmark.folder")
                            .font(.subheadline.weight(.semibold))
                        Text("Aucun passage de vos documents ne correspond. Je ne peux pas répondre sans source : reformulez la question ou importez le document concerné.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassCardBackground(cornerRadius: 18)
                } else if !exchange.isSummary {
                    Text(exchange.aiAnswer == nil ? "Extraits les plus pertinents" : "Sources")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                        .padding(.leading, 4)
                    ForEach(Array(exchange.passages.enumerated()), id: \.element.id) { index, passage in
                        PassageCard(index: index + 1, passage: passage,
                                    document: documents.first { $0.id == passage.documentID })
                    }
                }
                DisclaimerBanner()
            }
        }
    }
}

struct PassageCard: View {
    let index: Int
    let passage: Passage
    let document: LibraryDocument?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                Text("[\(index)]")
                    .font(.caption.weight(.heavy).monospacedDigit())
                    .foregroundStyle(Theme.red)
                Text(passage.citation)
                    .font(.caption.weight(.semibold))
                    .lineLimit(2)
                Spacer()
            }
            Text(passage.text)
                .font(.footnote)
                .foregroundStyle(Theme.primaryText)
                .lineLimit(8)
                .textSelection(.enabled)
            if let document {
                NavigationLink(value: ReaderRoute(document: document, page: passage.page)) {
                    Label("Ouvrir à la page \(passage.page)", systemImage: "arrow.up.right.square")
                        .font(.caption.weight(.semibold))
                }
                .tint(Theme.red)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCardBackground(cornerRadius: 18)
    }
}

// MARK: - Sélection d'un document

struct DocumentPickerSheet: View {
    let documents: [LibraryDocument]
    let onPick: (LibraryDocument) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(documents) { doc in
                Button {
                    dismiss()
                    onPick(doc)
                } label: {
                    DocumentRow(document: doc)
                }
            }
            .navigationTitle("Choisir un document")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
            }
        }
    }
}
