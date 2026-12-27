import FrasesCore
import SwiftUI

/// The first screen: the next sentence, and how much there is to do today.
struct StudyView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        @Bindable var app = app
        let engine = app.engine
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 40) {
                    if let card = engine.current {
                        Button { app.isStudying = true } label: { NextCard(card: card) }.buttonStyle(.plain)
                        TodaysCards(remaining: engine.remaining)
                    } else {
                        DoneForToday()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 24)
            }
            .scrollBounceBehavior(.basedOnSize)
            .navigationTitle("Frases")
            .toolbar {
                Button("Settings", systemImage: "gearshape") { app.showsSettings = true }
            }
            .safeAreaInset(edge: .bottom) {
                Group {
                    if engine.current != nil {
                        Button("Study ^[\(engine.remaining.total) card](inflect: true)") { app.isStudying = true }
                    } else if engine.nextUnseen != nil {
                        Button("Learn 10 more") {
                            app.attempt { try engine.learnMore(10) }
                            app.isStudying = engine.current != nil
                        }
                    }
                }
                .buttonStyle(.primary)
                .padding([.horizontal, .bottom], 16)
            }
        }
        .onAppear { app.attempt { try engine.advance() } }
        .fullScreenCover(isPresented: $app.isStudying) { SessionView() }
        .sheet(isPresented: $app.showsSettings, onDismiss: { app.attempt { try engine.advance() } }) { SettingsView() }
    }
}

private struct NextCard: View {
    let card: Card

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SentenceText(sentence: card.spanish, isRevealed: false)
                .font(card.spanish.sentence.count > 70 ? .title2 : .largeTitle)
            Text(card.english)
                .font(.title3)
                .foregroundStyle(.quiet)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }
}

private struct TodaysCards: View {
    let remaining: StudyEngine.Remaining

    var body: some View {
        VStack(spacing: 12) {
            row("New", remaining.new)
            Divider()
            row("Coming back", remaining.due)
            if remaining.learning > 0 {
                Divider()
                row("Still learning", remaining.learning)
            }
        }
    }

    private func row(_ name: LocalizedStringKey, _ count: Int) -> some View {
        LabeledContent(name) { Text(count, format: .number).monospacedDigit().foregroundStyle(.primary) }
    }
}

/// Shown on the first screen and at the end of a session.
struct DoneForToday: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        let engine = app.engine
        let tomorrow = engine.forecast(days: 2)[1]
        VStack(alignment: .leading, spacing: 12) {
            Text(engine.today.answers == 0 ? "Nothing to study today" : "Done for today")
                .font(.largeTitle.weight(.semibold))
            Group {
                if engine.today.answers > 0 {
                    let minutes = max(1, Int((engine.today.seconds / 60).rounded()))
                    Text("You gave ^[\(engine.today.answers) answer](inflect: true) in ^[\(minutes) minute](inflect: true).")
                }
                if tomorrow > 0 { Text("^[\(tomorrow) card](inflect: true) will come back tomorrow.") }
            }
            .font(.title3)
            .foregroundStyle(.quiet)
        }
    }
}
