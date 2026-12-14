//
//  StudySessionViews.swift
//  SDIS Pocket
//
//  Séances : flashcards recto/verso interactives et QCM / vrai-faux,
//  avec correction, explication et référence du document source.
//

import SwiftUI
import SwiftData

// MARK: - Flashcards

struct FlashcardSessionView: View {
    @State private var model: FlashcardSessionModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var dragOffset: CGSize = .zero

    init(model: FlashcardSessionModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                if model.isFinished {
                    SessionSummaryView(title: "Séance terminée",
                                       total: model.reviewed,
                                       correct: model.successes,
                                       detail: "Les cartes sont reprogrammées selon vos réponses.") {
                        dismiss()
                    }
                    .onAppear {
                        model.record(in: context)
                        Haptics.success()
                    }
                } else if let card = model.current {
                    VStack(spacing: 20) {
                        ProgressView(value: model.progress)
                            .tint(Theme.red)
                            .padding(.horizontal)
                        Text("\(model.remaining) carte(s) restante(s)")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)

                        FlipCard(card: card, isFlipped: model.isFlipped)
                            .offset(x: dragOffset.width)
                            .rotationEffect(.degrees(Double(dragOffset.width) / 25))
                            .gesture(
                                DragGesture()
                                    .onChanged { value in
                                        if model.isFlipped { dragOffset = value.translation }
                                    }
                                    .onEnded { value in
                                        guard model.isFlipped else { return }
                                        if value.translation.width > 120 {
                                            model.grade(.good)
                                        } else if value.translation.width < -120 {
                                            model.grade(.again)
                                        }
                                        withAnimation(.spring(duration: 0.3)) { dragOffset = .zero }
                                    }
                            )
                            .onTapGesture { model.flip() }
                            .padding(.horizontal, 20)
                            .id(card.id)
                            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                                    removal: .move(edge: .leading).combined(with: .opacity)))

                        Spacer(minLength: 0)

                        if model.isFlipped {
                            gradeButtons(for: card)
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                        } else {
                            Button {
                                model.flip()
                            } label: {
                                Label("Afficher la réponse", systemImage: "arrow.trianglehead.2.clockwise.rotate.90")
                            }
                            .buttonStyle(PrimaryButtonStyle(color: Theme.night))
                            .padding(.horizontal, 20)
                        }
                    }
                    .padding(.bottom, 20)
                    .padding(.top, 8)
                }
            }
            .navigationTitle(model.deck?.title ?? "Révision du jour")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        model.record(in: context)
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                    }
                }
            }
        }
    }

    private func gradeButtons(for card: Flashcard) -> some View {
        HStack(spacing: 8) {
            ForEach(ReviewGrade.allCases) { grade in
                Button {
                    model.grade(grade)
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: grade.symbol)
                            .font(.headline)
                        Text(grade.label)
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Text(SpacedRepetition.preview(grade, for: card))
                            .font(.caption2)
                            .opacity(0.8)
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(color(for: grade).gradient))
                }
                .buttonStyle(PressableStyle())
            }
        }
        .padding(.horizontal, 16)
    }

    private func color(for grade: ReviewGrade) -> Color {
        switch grade {
        case .again: return Theme.red
        case .hard: return .orange
        case .good: return Color(hex: "2A9D8F")
        case .easy: return Color(hex: "1982C4")
        }
    }
}

struct FlipCard: View {
    let card: Flashcard
    let isFlipped: Bool

    var body: some View {
        ZStack {
            face(title: "Question", text: card.front, footer: nil, color: Theme.night)
                .opacity(isFlipped ? 0 : 1)
            face(title: "Réponse", text: card.back, footer: card.sourceRef.isEmpty ? nil : card.sourceRef, color: Theme.red)
                .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                .opacity(isFlipped ? 1 : 0)
        }
        .rotation3DEffect(.degrees(isFlipped ? 180 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
        .frame(maxWidth: .infinity)
        .frame(height: 420)
    }

    private func face(title: String, text: String, footer: String?, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(title.uppercased())
                    .font(.caption.weight(.heavy))
                    .tracking(1.2)
                    .foregroundStyle(color)
                Spacer()
                if card.status == .generated {
                    Label("À vérifier", systemImage: "exclamationmark.circle")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.orange)
                }
            }
            Spacer(minLength: 0)
            ScrollView {
                Text(text)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.primaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            Spacer(minLength: 0)
            if let footer {
                Label(footer, systemImage: "doc.text.magnifyingglass")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            } else {
                Text("Touchez la carte pour la retourner")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(Theme.surface)
                .shadow(color: color.opacity(0.18), radius: 24, y: 12)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(color.opacity(0.25), lineWidth: 1)
        )
    }
}

// MARK: - QCM

struct QuizSessionView: View {
    @State private var model: QuizSessionModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var confirmQuit = false

    init(model: QuizSessionModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                if model.isFinished {
                    ScrollView {
                        VStack(spacing: 16) {
                            SessionSummaryView(title: model.configuration.title,
                                               total: model.questions.count,
                                               correct: model.correctCount,
                                               detail: "Les questions ratées sont disponibles dans « Mes erreurs ».") {
                                dismiss()
                            }
                            QuizReviewList(answers: model.answers)
                        }
                        .padding(.bottom, 40)
                    }
                    .onAppear { model.record(in: context) }
                } else if let question = model.current {
                    questionView(question)
                }
            }
            .navigationTitle(model.configuration.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        if model.isFinished || model.answers.isEmpty {
                            model.stop()
                            dismiss()
                        } else {
                            confirmQuit = true
                        }
                    } label: {
                        Image(systemName: "xmark")
                    }
                }
                if let timer = model.timerLabel, !model.isFinished {
                    ToolbarItem(placement: .topBarTrailing) {
                        Label(timer, systemImage: "timer")
                            .font(.subheadline.monospacedDigit().weight(.semibold))
                            .foregroundStyle((model.remainingSeconds ?? 99) < 30 ? Theme.red : Theme.primaryText)
                            .contentTransition(.numericText())
                    }
                }
            }
            .confirmationDialog("Abandonner le quiz ?", isPresented: $confirmQuit, titleVisibility: .visible) {
                Button("Terminer maintenant", role: .destructive) { model.finish() }
                Button("Quitter sans enregistrer", role: .destructive) {
                    model.stop()
                    dismiss()
                }
            }
            .onAppear { model.start() }
            .onDisappear { model.stop() }
        }
    }

    private func questionView(_ question: QuizQuestion) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ProgressView(value: model.progress)
                        .tint(Theme.red)
                    HStack {
                        Text("Question \(model.index + 1) / \(model.questions.count)")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        if question.isTrueFalse {
                            Text("VRAI / FAUX").font(.caption2.weight(.heavy)).foregroundStyle(Theme.red)
                        }
                        if question.status == .generated {
                            Label("À vérifier", systemImage: "exclamationmark.circle")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.orange)
                        }
                    }
                    Text(question.prompt)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Theme.primaryText)
                        .fixedSize(horizontal: false, vertical: true)

                    VStack(spacing: 10) {
                        ForEach(model.displayedChoices, id: \.original) { choice in
                            ChoiceButton(text: choice.text,
                                         state: state(for: choice.original, question: question)) {
                                model.select(originalIndex: choice.original)
                            }
                        }
                    }

                    if model.isAnswered {
                        CorrectionCard(question: question,
                                       isCorrect: model.answers.last?.isCorrect == true)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .padding(20)
                .animation(.spring(duration: 0.35), value: model.isAnswered)
            }

            if model.isAnswered {
                Button {
                    model.next()
                } label: {
                    Label(model.index + 1 < model.questions.count ? "Question suivante" : "Voir le résultat",
                          systemImage: "arrow.right")
                }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
            }
        }
    }

    private func state(for original: Int, question: QuizQuestion) -> ChoiceButton.ChoiceState {
        guard let selected = model.selectedOriginalIndex else { return .idle }
        if original == question.correctIndex { return .correct }
        if original == selected { return .wrong }
        return .dimmed
    }
}

struct ChoiceButton: View {
    enum ChoiceState { case idle, correct, wrong, dimmed }

    let text: String
    let state: ChoiceState
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: symbol)
                    .font(.title3)
                    .foregroundStyle(iconColor)
                Text(text)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Theme.primaryText)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(background)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(border, lineWidth: state == .idle ? 1 : 2)
            )
            .opacity(state == .dimmed ? 0.55 : 1)
        }
        .buttonStyle(PressableStyle())
        .disabled(state != .idle)
    }

    private var symbol: String {
        switch state {
        case .idle, .dimmed: return "circle"
        case .correct: return "checkmark.circle.fill"
        case .wrong: return "xmark.circle.fill"
        }
    }

    private var iconColor: Color {
        switch state {
        case .idle, .dimmed: return .secondary
        case .correct: return Color(hex: "2A9D8F")
        case .wrong: return Theme.red
        }
    }

    private var background: Color {
        switch state {
        case .correct: return Color(hex: "2A9D8F").opacity(0.14)
        case .wrong: return Theme.red.opacity(0.12)
        default: return Theme.surface
        }
    }

    private var border: Color {
        switch state {
        case .correct: return Color(hex: "2A9D8F")
        case .wrong: return Theme.red
        default: return Color.primary.opacity(0.08)
        }
    }
}

struct CorrectionCard: View {
    let question: QuizQuestion
    let isCorrect: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(isCorrect ? "Bonne réponse" : "Réponse incorrecte",
                  systemImage: isCorrect ? "checkmark.seal.fill" : "xmark.seal.fill")
                .font(.headline)
                .foregroundStyle(isCorrect ? Color(hex: "2A9D8F") : Theme.red)
            if !question.explanation.isEmpty {
                Text(question.explanation)
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !question.sourceRef.isEmpty {
                Label("Source : \(question.sourceRef)", systemImage: "doc.text.magnifyingglass")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            if !question.sourceExcerpt.isEmpty {
                Text("« \(question.sourceExcerpt) »")
                    .font(.caption)
                    .italic()
                    .foregroundStyle(.secondary)
                    .lineLimit(6)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCardBackground(cornerRadius: 18, tint: isCorrect ? Color(hex: "2A9D8F") : Theme.red)
    }
}

struct QuizReviewList: View {
    let answers: [QuizAnswer]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Correction détaillée", symbol: "list.bullet.clipboard")
            ForEach(answers) { answer in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .top) {
                        Image(systemName: answer.isCorrect ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundStyle(answer.isCorrect ? Color(hex: "2A9D8F") : Theme.red)
                        Text(answer.question.prompt)
                            .font(.subheadline.weight(.semibold))
                    }
                    if !answer.isCorrect, answer.question.choices.indices.contains(answer.question.correctIndex) {
                        Text("Bonne réponse : \(answer.question.choices[answer.question.correctIndex])")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if !answer.question.sourceRef.isEmpty {
                        Text(answer.question.sourceRef)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassCardBackground(cornerRadius: 16)
            }
        }
        .padding(.horizontal, 16)
    }
}

// MARK: - Résumé de fin de séance

struct SessionSummaryView: View {
    let title: String
    let total: Int
    let correct: Int
    let detail: String
    let onClose: () -> Void

    private var ratio: Double { total == 0 ? 0 : Double(correct) / Double(total) }

    var body: some View {
        VStack(spacing: 18) {
            ZStack {
                ProgressRing(progress: ratio, lineWidth: 14, color: ratio >= 0.7 ? Color(hex: "2A9D8F") : Theme.red)
                VStack(spacing: 2) {
                    Text("\(Int((ratio * 100).rounded())) %")
                        .font(.system(size: 40, weight: .bold, design: .rounded))
                    Text("\(correct) / \(total)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 170, height: 170)
            .padding(.top, 24)

            Text(title).font(.title2.weight(.bold))
            Text(message)
                .font(.headline)
                .foregroundStyle(ratio >= 0.7 ? Color(hex: "2A9D8F") : Theme.red)
            Text(detail)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 30)

            Button("Terminer", action: onClose)
                .buttonStyle(PrimaryButtonStyle())
                .padding(.horizontal, 30)
                .padding(.top, 8)
        }
    }

    private var message: String {
        switch ratio {
        case 0.9...: return "Excellent !"
        case 0.7..<0.9: return "Très bien"
        case 0.5..<0.7: return "Peut mieux faire"
        default: return "À retravailler"
        }
    }
}

// MARK: - Configuration d'un QCM / examen blanc

struct QuizSetupTarget: Identifiable {
    enum Mode { case deck, exam, errors }
    let id = UUID()
    let deck: RevisionDeck?
    let questions: [QuizQuestion]
    let mode: Mode
}

struct QuizSetupView: View {
    let target: QuizSetupTarget
    let onStart: ([QuizQuestion], QuizConfiguration) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var count = 10
    @State private var timed = false
    @State private var minutes = 10
    @State private var trueFalseOnly = false

    private var pool: [QuizQuestion] {
        trueFalseOnly ? target.questions.filter { $0.isTrueFalse } : target.questions
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Questions disponibles", value: "\(pool.count)")
                    Stepper("Nombre de questions : \(min(count, max(pool.count, 1)))", value: $count, in: 1...max(1, pool.count))
                    Toggle("Uniquement vrai / faux", isOn: $trueFalseOnly)
                }
                Section {
                    Toggle(isOn: $timed) {
                        Label("Quiz chronométré", systemImage: "timer")
                    }
                    if timed {
                        Stepper("Durée : \(minutes) min", value: $minutes, in: 1...120)
                    }
                } footer: {
                    Text("À la fin du temps, les questions sans réponse sont comptées comme fausses.")
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Commencer") {
                        var config = QuizConfiguration()
                        config.questionCount = min(count, pool.count)
                        config.timeLimitMinutes = timed ? minutes : nil
                        config.errorsOnly = target.mode == .errors
                        config.title = title
                        let questions = pool
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                            onStart(questions, config)
                        }
                    }
                    .disabled(pool.isEmpty)
                }
            }
            .onAppear {
                count = min(target.mode == .exam ? 20 : 10, max(target.questions.count, 1))
                timed = target.mode == .exam
                minutes = 20
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var title: String {
        switch target.mode {
        case .deck: return target.deck?.title ?? "QCM"
        case .exam: return "Examen blanc"
        case .errors: return "Mes erreurs"
        }
    }
}
