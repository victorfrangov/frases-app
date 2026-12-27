import FrasesCore
import SwiftUI

/// Every sentence in the deck, easiest first.
struct BrowseView: View {
    enum Filter: String, CaseIterable {
        case all = "All", unseen = "Not seen yet", learning = "Learning", known = "Known", hidden = "Hidden"
    }

    @Environment(AppModel.self) private var app
    @State private var query = ""
    @State private var filter = Filter.all
    @State private var index: SearchIndex?
    @State private var found: [Card] = []

    var body: some View {
        let cards = filter == .all ? found : found.filter { filter.includes(app.engine.status(of: $0)) }
        NavigationStack {
            List(cards) { card in
                NavigationLink(value: card) { Row(card: card, status: status(of: card)) }
            }
            .listStyle(.plain)
            .overlay {
                if index != nil, cards.isEmpty {
                    if query.isEmpty {
                        ContentUnavailableView("No cards here", systemImage: "rectangle.stack", description: Text("Nothing in the deck is marked “\(filter.rawValue)”."))
                    } else {
                        ContentUnavailableView.search(text: query)
                    }
                }
            }
            .navigationTitle("Browse")
            .navigationDestination(for: Card.self) { CardView(card: $0) }
            .searchable(text: $query, prompt: "Spanish or English")
            .autocorrectionDisabled()
            .toolbar {
                Menu("Show", systemImage: filter == .all ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill") {
                    Picker("Show", selection: $filter) {
                        ForEach(Filter.allCases, id: \.self) { Text($0.rawValue) }
                    }
                }
            }
        }
        .task(id: query) {
            // Off the main thread, so typing stays smooth.
            let (cards, query, ready) = (app.engine.deck.cards, query, index)
            let (index, found) = await Task.detached {
                let index = ready ?? SearchIndex(cards)
                return (index, index.cards(matching: query))
            }.value
            guard !Task.isCancelled else { return }
            (self.index, self.found) = (index, found)
        }
    }

    private func status(of card: Card) -> String? {
        switch app.engine.status(of: card) {
        case .unseen: nil
        case .learning: "Learning"
        case .known: app.engine.progress[card.id].map { app.engine.wait(until: $0.due) }.map { $0 == "today" ? "Today" : "In \($0)" }
        case .suspended: "Hidden"
        }
    }

    private struct Row: View {
        let card: Card
        let status: String?

        var body: some View {
            VStack(alignment: .leading, spacing: 6) {
                SentenceText(sentence: card.spanish).font(.body)
                HStack(alignment: .firstTextBaseline) {
                    Text(card.english)
                    Spacer(minLength: 16)
                    if let status { Text(status).foregroundStyle(.primary) }
                }
                .font(.subheadline)
                .foregroundStyle(.quiet)
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
        }
    }
}

private extension BrowseView.Filter {
    func includes(_ status: StudyEngine.Status) -> Bool {
        switch self {
        case .all: true
        case .unseen: status == .unseen
        case .learning: status == .learning
        case .known: status == .known
        case .hidden: status == .suspended
        }
    }
}
