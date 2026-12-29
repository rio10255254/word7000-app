import SwiftUI
import Word7000Core

/// WordCat Next: the card a question is written on, the same as the flip
/// cards before it: in the collage a ruled index card with its red margin,
/// taped on; in leather the raised ivory card. `wash` tints it (green once
/// solved).
struct QuestionCardSurface: ViewModifier {
    @Environment(\.appStyle) private var appStyle
    var wash: Color = .clear

    func body(content: Content) -> some View {
        content
            // Collage: the words clear of the red margin.
            .padding(.leading, appStyle == .collage ? 16 : 0)
            .background {
                if appStyle == .collage {
                    PaperSurface(kind: .ruled, quiet: true)
                        .overlay { wash }
                        .overlay { Rectangle().strokeBorder(Collage.ink.opacity(0.12), lineWidth: 1) }
                } else {
                    PremiumSurface(radius: Metrics.wordCardRadius)
                        .overlay { RoundedRectangle(cornerRadius: Metrics.wordCardRadius, style: .continuous).fill(wash) }
                }
            }
            .overlay(alignment: .top) {
                if appStyle == .collage {
                    TapeStrip(width: 64, angle: -2).offset(y: -10).accessibilityHidden(true)
                }
            }
    }
}

/// A fill-in-the-blank card: the Chinese sentence on top with the word's
/// part marked like a highlighter, the English sentence below with the
/// blank. The blank shows what is typed, the letters given or the answer to
/// copy; the card floods green once it is solved. Big type: this card is the
/// whole question, so nothing on it needs a caption.
struct ClozeCard: View {
    var word: WordEntry
    var sentence: Cloze.Sentence
    var attempt: ClozeAttempt
    var input: String
    /// When the word comes back, shown once solved ("See you tomorrow").
    var comeBack: String?
    /// The word was missed earlier in this round.
    var secondLook = false
    /// A learner of Chinese: the English sentence on top with the gloss
    /// marked, the Chinese sentence below with the blank.
    var chinese = false
    /// The learner is writing: a cursor stands in the gap.
    var writing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The learner's hand, a little larger than the print around it.
    @ScaledMetric(relativeTo: .title2) private var handSize: CGFloat = 26
    @Environment(\.appStyle) private var appStyle

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: appStyle == .collage ? 0 : Metrics.wordCardRadius, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                if secondLook {
                    Label(L.t("再考一次", "Once more"), systemImage: "arrow.counterclockwise")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Palette.reviewText)
                }
                (chinese ? englishPrompt : chineseSentence)
                    .font(.title2.weight(.medium))
                    .accessibilityIdentifier("cloze-chinese")
                if let wanted = wantedChip {
                    // No marked part: say which word is wanted.
                    Text(wanted)
                        .font(.headline)
                        .foregroundStyle(Palette.accentText)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Palette.accent.opacity(0.12), in: Capsule())
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(alignment: .top) {
                englishSentence
                    .font(.title2.weight(.medium))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("cloze-sentence")
                    // UI tests read the answer here to type it.
                    .accessibilityValue(AppRuntime.uiTesting ? sentence.answer : "")
                if attempt.solved {
                    SpeakButton(text: chinese ? word.exampleZh : word.example, language: chinese ? "zh-TW" : "en-US")
                }
            }
            .padding(20)
        }
        .modifier(QuestionCardSurface(wash: attempt.solved ? Palette.known.opacity(0.16) : .clear))
        // Its sentence is on the phone by the time it can be heard.
        .task(id: word.id) {
            VoiceLibrary.shared.prepare(chinese ? word.exampleZh : word.example, language: chinese ? "zh-TW" : "en-US")
        }
        .overlay(shape.stroke(border, lineWidth: 2))
        .overlay(alignment: .topLeading) {
            if attempt.solved {
                // Ticked in the margin, as a teacher marks a page.
                PenMark(right: true, size: 40)
                    .offset(x: 2, y: -12)
            }
        }
        // A tab on the card's edge: a line of its own made the card taller
        // just as it was solved, and pushed the cat under the bar above.
        .overlay(alignment: .topTrailing) {
            if attempt.solved, let comeBack {
                Text(comeBack)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Palette.keyInk)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Palette.known.forKey, in: RoundedRectangle(cornerRadius: appStyle == .collage ? 3 : 14, style: .continuous))
                    .rotationEffect(.degrees(appStyle == .collage ? 2 : 0))
                    .popIn(delay: 0.15)
                    .offset(x: -14, y: -13)
                    .accessibilityIdentifier("cloze-comes-back")
            }
        }
        .animation(reduceMotion ? nil : Motion.reveal, value: attempt.solved)
    }

    /// The translation with the word's part marked like a highlighter.
    private var chineseSentence: Text {
        guard let cue = Cloze.cue(for: word) else { return Text(word.exampleZh) }
        var marked = AttributedString(cue.cue)
        marked.backgroundColor = Palette.review.opacity(0.35)
        marked.foregroundColor = Palette.ink
        return Text(AttributedString(cue.before) + marked + AttributedString(cue.after))
    }

    /// The word wanted, when the sentence on top has no part marked for it.
    private var wantedChip: String? {
        if chinese { return Self.glossShows(in: word) ? nil : word.word }
        return Cloze.cue(for: word) == nil ? ChineseDisplay.conciseMeaning(word.meaningZh) : nil
    }

    /// For a learner of Chinese: the English example, the gloss marked.
    private var englishPrompt: Text {
        guard let range = Self.glossRange(in: word) else { return Text(word.example) }
        var marked = AttributedString(String(word.example[range]))
        marked.backgroundColor = Palette.review.opacity(0.35)
        marked.foregroundColor = Palette.ink
        return Text(AttributedString(String(word.example[..<range.lowerBound])) + marked
                    + AttributedString(String(word.example[range.upperBound...])))
    }

    /// Where one of the entry's English glosses stands in its example.
    static func glossRange(in word: WordEntry) -> Range<String.Index>? { glossMatch(in: word)?.range }

    /// The gloss found in the example, and where: longer glosses first.
    private static func glossMatch(in word: WordEntry) -> (gloss: String, range: Range<String.Index>)? {
        for gloss in word.word.split(separator: ";").map({ $0.trimmingCharacters(in: .whitespaces) })
            .filter({ !$0.isEmpty }).sorted(by: { $0.count > $1.count }) {
            let bare = gloss.hasPrefix("to ") ? String(gloss.dropFirst(3)) : gloss
            // A whole word (with an ending such as -s or -ed), never part of
            // a longer one: "influence" is not the start of "Influencers".
            let pattern = "\\b" + NSRegularExpression.escapedPattern(for: bare) + "(s|es|d|ed|ing)?\\b"
            if let range = word.example.range(of: pattern, options: [.regularExpression, .caseInsensitive]) { return (gloss, range) }
        }
        return nil
    }

    /// The gloss to ask for: the one the example marks, else the first.
    static func askedGloss(_ word: WordEntry) -> String {
        glossMatch(in: word)?.gloss
            ?? word.word.split(separator: ";").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? word.word
    }

    static func glossShows(in word: WordEntry) -> Bool { glossRange(in: word) != nil }

    @ViewBuilder private var englishSentence: some View {
        if writing, !attempt.solved, !reduceMotion, !AppRuntime.uiTesting {
            TimelineView(.periodic(from: .now, by: 0.55)) { context in
                sentenceText(cursor: Int(context.date.timeIntervalSinceReferenceDate / 0.55).isMultiple(of: 2))
            }
        } else {
            sentenceText(cursor: writing && !attempt.solved)
        }
    }

    private func sentenceText(cursor: Bool) -> Text {
        var text = AttributedString()
        for piece in sentence.pieces {
            switch piece {
            case .text(let part): text += AttributedString(part)
            case .blank: text += blank(cursor: cursor)
            }
        }
        return Text(text)
    }

    /// The gap in the sentence, written in by hand: the letters so far, the
    /// cursor, then the places still empty (or, once the answer is up, its
    /// faint letters to trace over).
    private func blank(cursor: Bool) -> AttributedString {
        let nbsp = "\u{00A0}"
        let typed = input.trimmed
        let fill = attempt.solved ? Palette.known.opacity(0.2) : Palette.accent.opacity(0.12)

        // Word joiners between every character: the gap never breaks across
        // lines, so its highlight is never left behind on its own.
        func run(_ text: String, _ tint: Color, hand: Bool = false, lined: Bool = false) -> AttributedString {
            guard !text.isEmpty else { return AttributedString() }
            var part = AttributedString(text.map { "\($0)\u{2060}" }.joined())
            part.foregroundColor = tint.forText
            part.backgroundColor = fill
            if hand { part.font = .hand(handSize) }
            if lined { part.underlineStyle = Text.LineStyle.single }
            return part
        }
        let bar = writing && !attempt.solved ? run("|", cursor ? Palette.accent : .clear) : AttributedString()
        let edge = run(nbsp, .clear)

        if attempt.solved {
            return edge + run(sentence.answer, Palette.known, hand: true, lined: true) + edge
        }
        if attempt.answerShown {
            let rest = String(sentence.answer.dropFirst(typed.count))
            return edge + run(typed, Palette.ink, hand: true, lined: true) + bar
                + run(rest, Palette.secondaryLabel, hand: true, lined: true) + edge
        }
        if typed.isEmpty {
            let slots = Spelling.pattern(sentence.answer, revealed: attempt.lettersShown).replacingOccurrences(of: " ", with: nbsp)
            return edge + bar + run(slots, Palette.secondaryLabel) + edge
        }
        let left = max(0, sentence.answer.count - typed.count)
        let slots = String(repeating: "\(nbsp)_", count: left)
        return edge + run(typed, Palette.ink, hand: true, lined: true) + bar + run(slots, Palette.secondaryLabel) + edge
    }

    private var border: Color {
        if attempt.solved { return Palette.known }
        if let verdict = attempt.lastVerdict, !verdict.isCorrect { return Palette.miss.opacity(0.6) }
        return .clear
    }

    /// What to say after a try that was not right, or when the answer is up.
    static func message(for word: WordEntry, attempt: ClozeAttempt, chinese: Bool = false) -> (text: String, tint: Color)? {
        guard !attempt.solved else { return nil }
        if attempt.answerShown {
            return (L.t("看一下答案，自己打一次。", "Look at the answer, then type it yourself."), Palette.review)
        }
        guard let verdict = attempt.lastVerdict else { return nil }
        let wanted = chinese ? word.word : Cloze.cue(for: word)?.cue ?? ChineseDisplay.conciseMeaning(word.meaningZh)
        switch verdict {
        case .correct:
            return nil
        case .otherForm:
            return (L.t("字對了！但這句要用另一個形式。", "Right word, but this sentence needs another form of it."), Palette.review)
        case .almost:
            return chinese ? (L.t("差一個字，再看一下。", "One character off. Look again."), Palette.review)
                           : (L.t("差一個字母，再看一下。", "One letter off. Look again."), Palette.review)
        case .otherWord(let other, let meaning):
            let gloss = ChineseDisplay.conciseMeaning(meaning)
            return (L.t("\(other) 是「\(gloss)」。「\(wanted)」是哪個字？",
                        "\(other) means \u{201C}\(gloss)\u{201D}. Which word is \u{201C}\(wanted)\u{201D}?"), Palette.miss)
        case .wrong:
            return (L.t("不是這個字。再想想「\(wanted)」。", "Not that one. Think of \u{201C}\(wanted)\u{201D} again."), Palette.miss)
        }
    }

    /// When a word comes back, in a few words.
    static func comeBackLabel(days: Int, inThisRound: Bool) -> String {
        if inThisRound { return L.t("等一下再考你", "Back in a few questions") }
        switch days {
        case 0: return L.t("今天稍後再複習", "Again later today")
        case 1: return L.t("明天見", "See you tomorrow")
        default: return L.t("\(days) 天後見", "Back in \(days) days")
        }
    }
}

/// WordCat Next: right after a wrong answer, when wanting to know why is
/// strongest, the cat offers to explain the word: its AI explanation with
/// Premium, the paywall (for that very feature) without.
struct AskCatChip: View {
    @Environment(PlusModel.self) private var plus
    var word: WordEntry
    @State private var explaining: WordEntry?

    var body: some View {
        let unlocked = plus.decide(.smartAI) == .allowed
        Button {
            Usage.log("ask_cat_chip", unlocked ? "open" : "paywall")
            plus.require(.smartAI) { explaining = word }
        } label: {
            HStack(spacing: 8) {
                Mascot(mood: .smug, size: 24)
                Text(L.t("為什麼錯？問傻貓", "Why? Ask Silly Cat"))
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Palette.ink)
                if !unlocked {
                    Text("Premium")
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(Palette.surface)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(PlusStyle.gradient, in: Capsule())
                }
                Spacer(minLength: 4)
                Image(systemName: "sparkles").font(.subheadline.weight(.bold)).foregroundStyle(Palette.reviewText)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Palette.review.opacity(0.12), in: Capsule())
            .overlay(Capsule().strokeBorder(Palette.review.opacity(0.4), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(SoftPressStyle())
        .sheet(item: $explaining) { word in AIWordSheet(word: word).compactSheet() }
        .accessibilityIdentifier("ask-cat-why")
    }
}

/// A line from the cat, big enough to read at a glance: the cat's face and
/// a bubble. Used in place of small captions to say what to do.
struct RoutineCatLine: View {
    var text: String
    var mood: Mascot.Mood = .happy

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Mascot(mood: mood, size: 48)
                .accessibilityHidden(true)
            Text(text)
                .font(.headline)
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(MascotBubble.cream, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .shadow(color: .black.opacity(0.08), radius: 6, y: 3)
                .environment(\.colorScheme, .light)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}
