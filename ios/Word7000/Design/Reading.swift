import SwiftUI
import Word7000Core

// What the learner came to read, at the size it deserves: the word itself, its
// meaning and its sentence. Everything else on the screen stays smaller.

/// The word being asked or shown, as large as its longest part lets it be on
/// one line of the narrowest iPhone.
struct HeadWord: View {
    var text: String
    /// The size of a short word.
    var size: CGFloat = 56
    var lineLimit = 4
    /// The room for a line, narrower on a card with margins of its own.
    var width: CGFloat = 270
    @ScaledMetric(relativeTo: .largeTitle) private var scale = 1.0

    var body: some View {
        Text(text)
            .font(.displaySize(fitted, weight: .bold))
            .minimumScaleFactor(0.4)
            // One English word shrinks to fit; it never breaks in the middle.
            .lineLimit(oneWord ? 1 : lineLimit)
            .multilineTextAlignment(.center)
    }

    private var oneWord: Bool {
        !text.contains(where: \.isWhitespace) && !text.unicodeScalars.contains { $0.value > 0x2E80 }
    }

    private var fitted: CGFloat {
        // Characters are about as wide as they are high; Latin letters half that.
        let longest = text.split(whereSeparator: \.isWhitespace).map { part in
            part.unicodeScalars.reduce(0.0) { $0 + ($1.value > 0x2E80 ? 1.0 : 0.56) }
        }.max() ?? 1
        return min(size, max(30, width / max(longest, 1))) * min(scale, 1.5)
    }
}

/// An example sentence with its pinyin and translation.
struct ExampleSentence: View {
    var primary: String
    var pinyin = ""
    var translation: String
    /// Read aloud from a key beside it, in this language.
    var speaks: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(primary)
                    // A sentence of a line or three is set large; a long one a size down.
                    .font(primary.count > 90 ? .title3 : .title2)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                if let speaks {
                    Spacer(minLength: 4)
                    SpeakButton(text: primary, language: speaks)
                }
            }
            if !pinyin.isEmpty {
                Text(pinyin).font(.body).foregroundStyle(.secondary)
            }
            if !translation.isEmpty {
                Text(translation).font(.title3).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// How well a word sits, as a ribbon marking the card instead of a caption:
/// a new page, one to come back to, one that is known. The same signs stand
/// beside the words in the list.
struct StatusRibbon: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var status: WordStatus
    /// It hung there already, on the other side of the card.
    var settled = false
    @State private var hangs = false

    var body: some View {
        let down = hangs || settled || reduceMotion
        Image(systemName: Self.symbol(status))
            .font(.system(size: 13, weight: .heavy))
            .foregroundStyle(.white)
            .frame(width: 30, height: 34)
            .padding(.bottom, 12)
            .background(alignment: .top) {
                Ribbon()
                    .fill(Self.tint(status))
                    .overlay { PaperGrain(opacity: 0.35).blendMode(.multiply).clipShape(Ribbon()) }
            }
            .shadow(color: .black.opacity(0.14), radius: 2, y: 1)
            .scaleEffect(y: down ? 1 : 0.2, anchor: .top)
            .animation(reduceMotion ? nil : .smooth(duration: 0.5), value: hangs)
            .onAppear { hangs = true }
            .accessibilityElement()
            .accessibilityLabel(Self.name(status))
            .accessibilityAddTraits(.isStaticText)
    }

    static func name(_ status: WordStatus) -> String {
        switch status {
        case .new: L.t("新字", "New")
        case .review: L.t("還不熟", "Still learning")
        case .mastered: L.t("已會", "Known")
        }
    }

    static func tint(_ status: WordStatus) -> Color {
        switch status {
        case .new: Palette.accent
        case .review: Palette.review
        case .mastered: Palette.known
        }
    }

    static func symbol(_ status: WordStatus) -> String {
        switch status {
        case .new: "sparkle"
        case .review: "arrow.counterclockwise"
        case .mastered: "checkmark"
        }
    }

    private struct Ribbon: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY - 9))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
            return path
        }
    }
}

/// A word's meaning: what it is, large, then its other senses.
struct WordMeaning: View {
    var face: WordFace

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(face.answer)
                    .font(.display(face.answer.count > 12 ? .title : .largeTitle, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
                if !face.answerLabel.isEmpty {
                    Text(face.answerLabel)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Palette.accentText)
                }
            }
            if !face.answerDetail.isEmpty {
                Text(face.answerDetail).font(.title3).foregroundStyle(.secondary)
            }
            if !face.supplemental.isEmpty {
                Text(face.supplemental).font(.title3).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
