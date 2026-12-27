import FrasesCore
import SwiftUI

@main
struct FrasesApp: App {
    @State private var app = Result { try AppModel() }

    var body: some Scene {
        WindowGroup {
            switch app {
            case .success(let model):
                RootView().environment(model)
            case .failure(let error):
                ContentUnavailableView {
                    Label("Frases can't open your cards", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(verbatim: "\(error)")
                } actions: {
                    Button("Try again") { app = Result { try AppModel() } }
                }
            }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView {
            Tab("Study", systemImage: "highlighter") { StudyView() }
            Tab("Browse", systemImage: "text.magnifyingglass") { BrowseView() }
            Tab("Stats", systemImage: "chart.bar") { StatsView() }
        }
        .onChange(of: scenePhase) {
            // It may be a new day. Mid-session, only recount: the card on screen has to stay put.
            guard scenePhase == .active else { return }
            let isMidCard = app.isStudying && app.engine.current != nil
            app.attempt { isMidCard ? try app.engine.refresh() : try app.engine.advance() }
        }
        .reportsProblems(when: !app.isStudying && !app.showsSettings)
    }
}
