import FrasesCore
import SwiftUI

/// A Spanish sentence, with the word to recall either left blank or highlighted.
struct SentenceText: View {
    let sentence: Cloze
    var isRevealed = true
    /// How far across the word the highlighter has got, from 0 to 1.
    var stroke = 1.0

    /// Always the same width, so the gap doesn't give away how long the word is.
    private static let blank = String(repeating: "\u{00A0}", count: 9)

    var body: some View {
        text
            .textRenderer(HighlighterRenderer(isRevealed: isRevealed, stroke: stroke))
            .fontDesign(.serif)
            .fontWeight(.medium)
            .lineSpacing(6)
            .accessibilityLabel(Text(spoken))
    }

    private var text: Text {
        sentence.parts.reduce(Text(verbatim: "")) { text, part in
            switch part {
            case .shown(let words):
                Text("\(text)\(Text(verbatim: words))")
            case .hidden(let word):
                // Black in dark mode too, because it sits on yellow.
                Text("\(text)\(Text(verbatim: isRevealed ? word : Self.blank).foregroundStyle(.black).customAttribute(HiddenWord()))")
            }
        }
    }

    /// Tells VoiceOver to read the sentence with a Spanish voice, and not to read out a hidden answer.
    private var spoken: AttributedString {
        sentence.parts.reduce(into: AttributedString()) { spoken, part in
            var next: AttributedString
            switch part {
            case .shown(let words): next = AttributedString(words)
            case .hidden(let word) where isRevealed: next = AttributedString(word)
            case .hidden:
                next = AttributedString("blank")
                next.languageIdentifier = "en"
                spoken += next
                return
            }
            next.languageIdentifier = "es-ES"
            spoken += next
        }
    }
}

private struct HiddenWord: TextAttribute {}

/// Draws the hidden word as an empty slot, then uncovers it with a stroke of highlighter.
private struct HighlighterRenderer: TextRenderer {
    var isRevealed: Bool
    var stroke: Double

    var animatableData: Double {
        get { stroke }
        set { stroke = newValue }
    }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        let runs = layout.flatMap { line in line.map { $0 } }
        // Every slot and stroke goes down first, so none of them covers the punctuation next to it.
        for run in runs where run[HiddenWord.self] != nil {
            let box = box(of: run)
            let shape = Path(roundedRect: box, cornerRadius: box.height * 0.12)
            if isRevealed {
                var stroked = context
                stroked.clip(to: uncovered(box))
                stroked.fill(shape, with: .color(.highlighter))
            } else {
                context.fill(shape, with: .color(.primary.opacity(0.1)))
                // The tint alone is hard to see, above all in dark mode.
                let line = CGRect(x: box.minX, y: box.maxY - 2, width: box.width, height: 2)
                context.fill(Path(line), with: .color(.primary.opacity(0.6)))
            }
        }
        for run in runs {
            if run[HiddenWord.self] == nil {
                context.draw(run)
            } else if isRevealed {
                var stroked = context
                stroked.clip(to: uncovered(box(of: run)))
                stroked.draw(run)
            }
        }
    }

    private func box(of run: Text.Layout.Run) -> CGRect {
        let word = run.typographicBounds.rect
        return word.insetBy(dx: -word.height * 0.07, dy: 1)
    }

    private func uncovered(_ box: CGRect) -> Path {
        Path(CGRect(x: box.minX, y: box.minY, width: box.width * stroke, height: box.height))
    }
}
