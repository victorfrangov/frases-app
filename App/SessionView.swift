import FrasesCore
import SwiftUI

/// Goes through today's cards one at a time.
struct SessionView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isRevealed = false
    @State private var stroke = 0.0
    @State private var shownAt = Date()
    /// Goes up with every change of card, for the tap you feel.
    @State private var moves = 0

    var body: some View {
        let engine = app.engine
        NavigationStack {
            Group {
                if let card = engine.current {
                    face(of: card)
                } else {
                    ScrollView {
                        DoneForToday().frame(maxWidth: .infinity, alignment: .leading).padding(24)
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                controls.padding(.horizontal, 16).padding(.bottom, 8)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .principal) {
                    if engine.current != nil {
                        Text("\(engine.remaining.total) left").font(.subheadline).monospacedDigit().foregroundStyle(.quiet)
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Undo", systemImage: "arrow.uturn.backward") { change { try engine.undo() } }
                        .disabled(!engine.canUndo)
                }
                if engine.current != nil {
                    ToolbarItem(placement: .primaryAction) {
                        Menu("More", systemImage: "ellipsis") {
                            Button("Hide from study", systemImage: "eye.slash") { change { try engine.suspendCurrent() } }
                        }
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        .onAppear {
            app.player.begin()
            shownAt = Date()
        }
        .onDisappear { app.player.end() }
        .sensoryFeedback(.impact(weight: .light), trigger: moves)
        .reportsProblems()
    }

    // MARK: The card

    private func face(of card: Card) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                SentenceText(sentence: card.spanish, isRevealed: isRevealed, stroke: stroke)
                    .font(card.spanish.sentence.count > 70 ? .title : .largeTitle)
                Text(card.english)
                    .font(.title3)
                    .foregroundStyle(.quiet)
                PlayButton(card: card)
                    .opacity(isRevealed ? 1 : 0)
                    .disabled(!isRevealed)
                    .accessibilityHidden(!isRevealed)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.top, 72)
            .contentShape(.rect)
        }
        .scrollBounceBehavior(.basedOnSize)
        .onTapGesture { isRevealed ? app.play(card) : reveal() }
        .id(Showing(card: card.id, answers: app.engine.today.answers))
        .transition(.opacity)
    }

    private struct Showing: Hashable {
        let card: Int64
        let answers: Int
    }

    // MARK: The buttons

    @ViewBuilder private var controls: some View {
        let engine = app.engine
        if let card = engine.current {
            if isRevealed {
                RatingButtons(waits: engine.outcomes(for: card).mapValues { engine.wait(until: $0.due) }) { rating in
                    let seconds = min(Date().timeIntervalSince(shownAt), 60)
                    change { try engine.answer(rating, seconds: seconds) }
                }
            } else {
                Button("Show answer", action: reveal)
                    .buttonStyle(.primary)
                    .keyboardShortcut(.space, modifiers: [])
            }
        } else {
            Button("Close") { dismiss() }.buttonStyle(.primary)
        }
    }

    private func reveal() {
        isRevealed = true
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.35)) { stroke = 1 }
        if app.engine.settings.playsAutomatically, let card = app.engine.current { app.play(card) }
    }

    /// Moves to another card. The answer is hidden in the same step, so the next one never flashes up.
    private func change(_ work: () throws -> Void) {
        app.player.stop()
        moves += 1
        stroke = 0
        withAnimation(.easeOut(duration: 0.2)) {
            isRevealed = false
            app.attempt(work)
        }
        shownAt = Date()
    }
}

private struct RatingButtons: View {
    let waits: [Rating: String]
    let choose: (Rating) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Four across, or two by two when the text is very large.
        let columns = typeSize.isAccessibilitySize ? 2 : 4
        LazyVGrid(columns: Array(repeating: GridItem(spacing: 8), count: columns), spacing: 8) {
            ForEach(Rating.allCases, id: \.self) { rating in
                Button { choose(rating) } label: {
                    VStack(spacing: 2) {
                        Text(rating.name).font(.headline)
                        Text(waits[rating] ?? "").font(.footnote).monospacedDigit()
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, minHeight: 60)
                }
                .buttonStyle(RatingButtonStyle(color: rating.color))
                .keyboardShortcut(KeyEquivalent(Character("\(rating.rawValue)")), modifiers: [])
                .accessibilityLabel(rating.name)
                .accessibilityValue("comes back in \(waits[rating] ?? "")")
            }
        }
    }
}

private struct RatingButtonStyle: ButtonStyle {
    let color: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.primary)
            .background(color.opacity(configuration.isPressed ? 0.4 : 0.2), in: .rect(cornerRadius: 18))
            .contentShape(.rect(cornerRadius: 18))
    }
}

extension Rating {
    var name: String {
        switch self {
        case .again: "Again"
        case .hard: "Hard"
        case .good: "Good"
        case .easy: "Easy"
        }
    }

    var color: Color {
        switch self {
        case .again: .red
        case .hard: .orange
        case .good: .green
        case .easy: .blue
        }
    }
}
