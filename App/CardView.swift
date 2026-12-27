import FrasesCore
import SwiftUI

/// One sentence, with everything the app knows about how you're doing on it.
struct CardView: View {
    let card: Card
    @Environment(AppModel.self) private var app
    @State private var reviews: [Review] = []

    var body: some View {
        let engine = app.engine
        let progress = engine.progress[card.id]
        Form {
            Section {
                VStack(alignment: .leading, spacing: 16) {
                    SentenceText(sentence: card.spanish).font(.title)
                    Text(card.english).font(.title3).foregroundStyle(.quiet)
                    PlayButton(card: card)
                }
                .padding(.vertical, 8)
            }
            Section {
                Fact(name: "Place in the deck", value: "\((card.position + 1).formatted()) of \(engine.deck.cards.count.formatted())")
                if let progress {
                    Fact(name: "Comes back", value: comesBack(progress.due))
                    Fact(name: "Answers", value: progress.reviews.formatted())
                    Fact(name: "Times forgotten", value: progress.lapses.formatted())
                } else {
                    Fact(name: "Comes back", value: "Not seen yet")
                }
            }
            Section {
                Toggle("Hide from study", isOn: Binding {
                    engine.suspended.contains(card.id)
                } set: { hidden in
                    app.attempt { try engine.setSuspended(hidden, card) }
                })
            }
            if !reviews.isEmpty {
                Section("Your answers") {
                    ForEach(reviews) { review in
                        LabeledContent {
                            Text(review.rating.name).foregroundStyle(.quiet)
                        } label: {
                            Text(review.date, format: .dateTime.day().month().year().hour().minute())
                        }
                    }
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            app.player.begin()
            app.attempt { reviews = try engine.reviews(of: card) }
        }
        .onDisappear { app.player.end() }
    }

    private func comesBack(_ due: Due) -> String {
        switch due {
        case .time: app.engine.wait(until: due) == "now" ? "Now" : "In \(app.engine.wait(until: due))"
        case .day(let day) where day <= app.engine.today.day: "Today"
        case .day(let day): app.engine.date(of: day).formatted(.dateTime.day().month(.wide).year())
        }
    }
}

struct PlayButton: View {
    let card: Card
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .title3) private var size = 52

    var body: some View {
        Button("Play recording", systemImage: "speaker.wave.2.fill") { app.play(card) }
            .labelStyle(.iconOnly)
            .font(.title3)
            .symbolEffect(.variableColor.iterative, isActive: app.player.isPlaying && !reduceMotion)
            .frame(width: size, height: size)
            .background(.fill.tertiary, in: .circle)
            .contentShape(.circle)
            .buttonStyle(.plain)
    }
}
