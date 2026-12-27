import FrasesCore
import SwiftUI

/// What every screen shares: the study engine, the audio player, and a place to report failures.
@Observable
final class AppModel {
    let engine: StudyEngine
    let player = Player()
    var isStudying = false
    var showsSettings = false
    fileprivate(set) var problem: String?

    init() throws {
        guard let deck = Bundle.main.url(forResource: "deck", withExtension: "sqlite") else { throw CocoaError(.fileNoSuchFile) }
        engine = try StudyEngine(
            deck: Deck(file: deck),
            progressFile: .applicationSupportDirectory.appending(path: "progress.sqlite"),
            now: Self.now)
    }

    /// Saving can fail, for example when the phone's storage is full. Say so rather than lose an answer silently.
    func attempt(_ work: () throws -> Void) {
        do { try work() } catch { problem = "\(error)" }
    }

    func play(_ card: Card) {
        attempt { try player.play(engine.deck.recording(of: card)) }
    }

    private static func now() -> Date {
        #if DEBUG
        // Lets a test launch pretend it's later: SIMCTL_CHILD_FRASES_DAYS_AHEAD=3 xcrun simctl launch …
        let days = ProcessInfo.processInfo.environment["FRASES_DAYS_AHEAD"].flatMap(Double.init) ?? 0
        return Date() + days * 86400
        #else
        return Date()
        #endif
    }
}

extension View {
    /// Shows any failure from `AppModel.attempt`. An alert can't appear behind another screen,
    /// so each full screen and sheet needs its own, active only while it's in front.
    func reportsProblems(when isInFront: Bool = true) -> some View { modifier(ProblemAlert(isInFront: isInFront)) }
}

private struct ProblemAlert: ViewModifier {
    let isInFront: Bool
    @Environment(AppModel.self) private var app

    func body(content: Content) -> some View {
        content.alert("Something went wrong", isPresented: Binding {
            isInFront && app.problem != nil
        } set: { isShown in
            if !isShown { app.problem = nil }
        }) {} message: {
            Text(verbatim: app.problem ?? "")
        }
    }
}
