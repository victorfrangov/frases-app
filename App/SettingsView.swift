import FrasesCore
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    private static let startingPoints = [0, 500, 1000, 2000, 3000, 5000, 10_000]

    var body: some View {
        let engine = app.engine
        NavigationStack {
            Form {
                Section {
                    Stepper(value: binding(\.newPerDay), in: 0...200, step: 5) {
                        LabeledContent("New cards a day") { Text(engine.settings.newPerDay, format: .number) }
                    }
                    Picker("Skip common words", selection: binding(\.startingDifficulty)) {
                        ForEach(Self.startingPoints, id: \.self) { rank in
                            if rank == 0 { Text("None") } else { Text("First \(rank)") }
                        }
                    }
                } header: {
                    Text("New cards")
                } footer: {
                    if let next = engine.nextUnseen {
                        Text("Sentences are ordered by how rare their rarest word is. Next up: “\(next.spanish.sentence(blank: "…"))”")
                    } else {
                        Text("You've seen every sentence.")
                    }
                }
                Section {
                    Picker("Aim to remember", selection: binding(\.retention)) {
                        ForEach([0.8, 0.85, 0.9, 0.95], id: \.self) { Text($0, format: .percent) }
                    }
                } header: {
                    Text("Reviews")
                } footer: {
                    Text("A higher target brings cards back sooner, so there are more to do each day.")
                }
                Section("Sound") {
                    Toggle("Play recording with the answer", isOn: binding(\.playsAutomatically))
                }
                Section("Credits") {
                    credit("Deck", "9000 Spanish sentences, shared on AnkiWeb", "https://ankiweb.net/shared/info/1713698257")
                    credit("Sentences", "Tatoeba, CC BY 2.0 FR", "https://tatoeba.org")
                    credit("Recordings", "arh on Tatoeba, CC BY-NC-ND 3.0", "https://tatoeba.org/en/user/profile/arh")
                    credit("Three of the recordings", "marcelostockle on Tatoeba, CC BY-NC 4.0", "https://tatoeba.org/en/user/profile/marcelostockle")
                    NavigationLink("Licenses") { LicensesView() }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .reportsProblems()
    }

    private func binding<Value>(_ setting: WritableKeyPath<StudySettings, Value>) -> Binding<Value> {
        Binding {
            app.engine.settings[keyPath: setting]
        } set: { value in
            var settings = app.engine.settings
            settings[keyPath: setting] = value
            app.attempt { try app.engine.change(settings) }
        }
    }

    private func credit(_ title: String, _ detail: String, _ link: String) -> some View {
        Link(destination: URL(string: link)!) {
            VStack(alignment: .leading) {
                Text(title)
                Text(detail).font(.footnote).foregroundStyle(.quiet)
            }
        }
    }
}

/// The terms for the deck and the code Frases borrows. Every copy of the app has to include them.
private struct LicensesView: View {
    @State private var text = AttributedString()

    var body: some View {
        ScrollView {
            Text(text)
                .font(.subheadline)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
        }
        .navigationTitle("Licenses")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard let file = Bundle.main.url(forResource: "Licenses", withExtension: "md"),
                  var licenses = try? AttributedString(contentsOf: file, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))
            else { return }
            // The app's accent color is black, so links need a line to stand out from the text.
            for run in licenses.runs where run.link != nil { licenses[run.range].underlineStyle = .single }
            text = licenses
        }
    }
}
