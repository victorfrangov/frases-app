import SwiftUI

/// The one main action on a screen.
struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.black)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(.highlighter, in: .capsule)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(.capsule)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { PrimaryButtonStyle() }
}

extension ShapeStyle where Self == Color {
    /// Supporting text. The system's .secondary is only 3.4:1 on white, too faint for something you have to read.
    static var quiet: Color { .primary.opacity(0.64) }
}

/// A name on the left and its value on the right.
struct Fact: View {
    let name: LocalizedStringKey
    let value: String

    var body: some View {
        LabeledContent(name) { Text(verbatim: value).monospacedDigit().foregroundStyle(.quiet) }
    }
}
