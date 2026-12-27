import Charts
import FrasesCore
import SwiftUI

struct StatsView: View {
    @Environment(AppModel.self) private var app
    @State private var history: [DayTotal] = []

    var body: some View {
        let engine = app.engine
        NavigationStack {
            Group {
                if engine.progress.isEmpty {
                    ContentUnavailableView("Nothing to show yet", systemImage: "chart.bar", description: Text("Study a few cards and your progress appears here."))
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 48) {
                            SentencesSeen(stages: engine.stages, deckSize: engine.deck.cards.count)
                            DayChart(
                                title: "Coming back", period: "Next 14 days",
                                days: engine.forecast(days: 14).enumerated().map { .init(date: engine.date(of: engine.today.day + $0), count: $1) },
                                describe: { "^[\($0) card](inflect: true)" })
                            DayChart(
                                title: "Answers", period: "Last 30 days",
                                days: history.map { .init(date: engine.date(of: $0.day), count: $0.answers) },
                                todayIsLast: true,
                                describe: { "^[\($0) answer](inflect: true)" })
                            Remembered(history: history, target: engine.settings.retention)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 24)
                    }
                }
            }
            .navigationTitle("Stats")
        }
        .task(id: engine.today) { app.attempt { history = try engine.totals(lastDays: 30) } }
    }
}

private struct SentencesSeen: View {
    let stages: StudyEngine.Stages
    let deckSize: Int

    var body: some View {
        let parts: [(name: LocalizedStringKey, count: Int, color: Color)] = [
            ("Learning", stages.learning, .stageLearning),
            ("Known", stages.known, .stageKnown),
            ("Known well", stages.knownWell, .stageKnownWell),
        ]
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                Text(stages.seen, format: .number).font(.system(size: 56, weight: .semibold))
                Text("of \(deckSize) sentences seen").foregroundStyle(.quiet)
            }
            .accessibilityElement(children: .combine)

            GeometryReader { bar in
                let shown = parts.filter { $0.count > 0 }
                let room = bar.size.width - 2 * CGFloat(shown.count - 1)
                HStack(spacing: 2) {
                    ForEach(shown, id: \.color) { part in
                        Rectangle().fill(part.color).frame(width: max(2, room * CGFloat(part.count) / CGFloat(stages.seen)))
                    }
                }
            }
            .frame(height: 8)
            .clipShape(.capsule)
            .accessibilityHidden(true)

            VStack(spacing: 12) {
                ForEach(parts, id: \.color) { part in
                    LabeledContent {
                        Text(part.count, format: .number).monospacedDigit().foregroundStyle(.primary)
                    } label: {
                        Label { Text(part.name) } icon: { Circle().fill(part.color).frame(width: 10, height: 10) }
                    }
                }
            }
        }
    }
}

/// One column per day. Touch and drag across it to read a day's number.
private struct DayChart: View {
    struct Day: Identifiable {
        let date: Date
        let count: Int
        var id: Date { date }
    }

    let title: LocalizedStringKey
    let period: LocalizedStringKey
    let days: [Day]
    var todayIsLast = false
    let describe: (Int) -> LocalizedStringKey

    @State private var touched: Date?

    /// Every few days, counting from today so that today always has a label.
    private func isLabeled(_ date: Date) -> Bool {
        guard let index = days.firstIndex(where: { Calendar.current.isDate($0.date, inSameDayAs: date) }) else { return false }
        return (index - (todayIsLast ? days.count - 1 : 0)) % (days.count > 20 ? 7 : 3) == 0
    }

    var body: some View {
        let selected = touched.flatMap { touched in days.first { Calendar.current.isDate($0.date, inSameDayAs: touched) } }
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.title2.weight(.semibold))
                Group {
                    if let selected {
                        Text("\(Text(selected.date, format: .dateTime.weekday().day().month())): \(Text(describe(selected.count)))")
                    } else {
                        Text(period)
                    }
                }
                .foregroundStyle(.quiet)
            }
            Chart(days) { day in
                BarMark(x: .value("Day", day.date, unit: .day), y: .value("Count", day.count), width: .ratio(0.64))
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3))
                    .foregroundStyle(.chartBar.opacity(selected == nil || selected?.id == day.id ? 1 : 0.35))
                    .accessibilityLabel(Text(day.date, format: .dateTime.weekday(.wide).day().month(.wide)))
                    .accessibilityValue(Text(describe(day.count)))
            }
            .chartXSelection(value: $touched)
            .chartYScale(domain: .automatic(includesZero: true))
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 3)) {
                    AxisGridLine().foregroundStyle(.primary.opacity(0.12))
                    AxisValueLabel().foregroundStyle(.quiet)
                }
            }
            .chartXScale(range: .plotDimension(padding: 10))
            .chartXAxis {
                // Every day gets a label, most of them empty: a label is centred between its neighbours,
                // so leaving days out would push the rest away from their bars.
                AxisMarks(values: .stride(by: .day)) { value in
                    AxisValueLabel(centered: true, collisionResolution: .disabled) {
                        if let date = value.as(Date.self), isLabeled(date) {
                            Text(date, format: .dateTime.day().month(.abbreviated)).foregroundStyle(.quiet).fixedSize()
                        }
                    }
                }
            }
            .frame(height: 170)
        }
    }
}

private struct Remembered: View {
    let history: [DayTotal]
    let target: Double

    var body: some View {
        let due = history.map(\.due).reduce(0, +)
        if due > 0 {
            let share = Double(history.map(\.remembered).reduce(0, +)) / Double(due)
            VStack(alignment: .leading, spacing: 2) {
                Text("Remembered").font(.title2.weight(.semibold))
                Text("Last 30 days").foregroundStyle(.quiet)
                Text(share, format: .percent.precision(.fractionLength(0))).font(.system(size: 56, weight: .semibold)).padding(.top, 8)
                Text("of ^[\(due) card](inflect: true) that came back. You're aiming for \(target.formatted(.percent)).").foregroundStyle(.quiet)
            }
            .accessibilityElement(children: .combine)
        }
    }
}
