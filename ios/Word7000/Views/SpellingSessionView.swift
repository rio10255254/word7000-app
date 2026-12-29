import SwiftUI
import Word7000Core

/// Ten meanings to type the English word for (or, for learners of Chinese,
/// ten English words to write in Chinese: characters or pinyin). Return
/// checks the answer and return again moves on, so the keyboard stays up the
/// whole session.
struct SpellingSessionView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var studyMissed: ([String]) -> Void

    @State private var words: [WordEntry] = []
    @State private var index = 0
    /// Where the cat's lines come from this round (gathered once).
    @State private var catLines = CatLineSource.none
    @State private var input = ""
    @State private var hints = 0
    @State private var result: Spelling.Result?
    @State private var correctCount = 0
    /// How the cat takes the answer just given.
    @State private var moment = CatManner.Moment.teasing
    @State private var missedIds: [String] = []
    @State private var started = false
    /// Counts misses so the answer field shakes on each one.
    @State private var misses = 0
    @State private var shownScore = 0
    @FocusState private var focused: Bool

    private var chinese: Bool { model.studyMode == .chinese }
    /// The last word is answered and the results are up.
    private var roundOver: Bool { started && !words.isEmpty && index >= words.count }

    /// The sense a learner of Chinese writes, and its syllables.
    private func target(_ word: WordEntry) -> (text: String, syllables: [String]) {
        let text = ChineseSpelling.targets(word.meaningZh).first ?? ChineseDisplay.conciseMeaning(word.meaningZh)
        return (text, ChineseSpelling.syllables(text))
    }

    private func maxHints(_ word: WordEntry) -> Int {
        chinese ? ChineseSpelling.maxHints(target(word).syllables) : Spelling.maxHints(word.word)
    }

    var body: some View {
        NavigationStack {
            Group {
                if !started {
                    DelayedProgress()
                } else if words.isEmpty {
                    ContentUnavailableView { MascotLabel(mood: .encourage, title: L.noQuizWords) }
                        .popIn()
                } else if index >= words.count {
                    results
                } else {
                    question(words[index])
                }
            }
            .padding(.horizontal, Metrics.gutter)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background { AmbientBackground() }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel(L.close)
                        .accessibilityIdentifier("spelling-close")
                }
                ToolbarItem(placement: .principal) {
                    if started, index < words.count {
                        Text("\(index + 1) / \(words.count)")
                            .font(.display(.headline, weight: .semibold))
                            .monospacedDigit()
                            .contentTransition(.numericText(value: Double(index)))
                            .animation(reduceMotion ? nil : Motion.swap, value: index)
                            .accessibilityIdentifier("spelling-position")
                    }
                }
            }
        }
        .onAppear { if !started { start() }; catLines = model.catLines }
        .onDisappear { Speaker.shared.stop() }
        .sensoryFeedback(trigger: result) { _, new in
            guard let new, model.settings.hapticsEnabled ?? true else { return nil }
            // Nearly right is a nudge, not a miss.
            switch new {
            case .correct: return .success
            case .almost: return .warning
            case .wrong: return .error
            }
        }
        .soundEffect(trigger: result) { _, new -> SoundEffect? in
            guard let new else { return nil }
            return new == .correct ? SoundEffect.correct : SoundEffect.wrong
        }
        .sensoryFeedback(.selection, trigger: hints) { _, new in new > 0 && (model.settings.hapticsEnabled ?? true) }
        // A clean round ends on a success tap and a chime, as the quiz does.
        .sensoryFeedback(.success, trigger: roundOver) { _, new in
            new && missedIds.isEmpty && (model.settings.hapticsEnabled ?? true)
        }
        .soundEffect(trigger: roundOver) { (_: Bool, new: Bool) -> SoundEffect? in new && missedIds.isEmpty ? .complete : nil }
        .catTip(.spelling)
    }

    // MARK: Question

    private func question(_ word: WordEntry) -> some View {
        ScrollView {
            VStack(spacing: 18) {
                BuddyProgressBar(fraction: Double(index + (result == nil ? 0 : 1)) / Double(max(1, words.count)),
                                 mood: result.map { outcome -> Mascot.Mood in outcome == .correct ? .happy : .encourage } ?? .thinking,
                                 hop: correctCount + misses,
                                 remark: result.map {
                                     $0 == .correct
                                         ? CatQuips.right(index, combo: model.catManner.rightRun, word: word.word, moment: moment, source: catLines)
                                         : CatQuips.wrong(index, word: word.word, misses: model.progress(for: word.id).reviewCount, moment: moment, source: catLines)
                                 })

                VStack(spacing: 18) {
                    asked(word)
                    writingLine
                }
                .padding(20)
                .modifier(QuestionCardSurface())
                .padding(.top, 8)

                if let result {
                    feedback(result, word: word)
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 12)))
                }
            }
            .padding(.bottom, 16)
        }
        .scrollDismissesKeyboard(.never)
        .safeAreaInset(edge: .bottom) { actions(word) }
    }

    /// The word to write, with a place for each syllable or letter.
    private func asked(_ word: WordEntry) -> some View {
        VStack(spacing: 8) {
            if !PartOfSpeech.label(word.partOfSpeech).isEmpty {
                Text(PartOfSpeech.label(word.partOfSpeech))
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Palette.accentText)
            }
            Text(chinese ? word.word : ChineseDisplay.conciseMeaning(word.meaningZh))
                .font(.display(.largeTitle, weight: .bold))
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("spelling-meaning")
            if chinese, result == nil {
                // One blank per syllable; each hint fills in the next.
                let syllables = target(word).syllables
                Text(ChineseSpelling.pattern(syllables, revealed: hints))
                    .font(.system(.title2, design: .rounded).weight(.semibold))
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
                    .accessibilityLabel("\(syllables.count) syllables")
                    .accessibilityIdentifier("spelling-pattern")
            } else if result == nil {
                // Each hint flips the next letter into place.
                Text(Spelling.pattern(word.word, revealed: hints))
                    .font(.system(.title2, design: .monospaced).weight(.semibold))
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
                    .accessibilityLabel(L.t("\(word.word.count) 個字母", "\(word.word.count) letters"))
                    .accessibilityIdentifier("spelling-pattern")
            }
        }
        .frame(maxWidth: .infinity)
        .entrance(0, distance: 10)
        .id(index)
        .overlay(alignment: .topTrailing) { SpeakButton(text: word.word, language: "en-US") }
    }

    /// Written straight onto the page, on a line drawn by hand.
    private var writingLine: some View {
        TextField(L.t("輸入英文單字", "Characters or pinyin"), text: Binding(
            get: { input },
            set: { if result == nil { input = $0 } }
        ))
        .font(chinese ? Font.title.weight(.semibold) : Font.hand(32, relativeTo: .title))
        .foregroundStyle(result.map { color($0).forText } ?? Palette.ink)
        .multilineTextAlignment(.center)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        // Learners of Chinese may switch to a Chinese keyboard.
        .keyboardType(chinese ? .default : .asciiCapable)
        .submitLabel(result == nil ? .done : .next)
        .focused($focused)
        .onSubmit { result == nil ? check() : next() }
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) {
            InkLine(seed: index, wobble: 1.2)
                .stroke((result.map(color) ?? Palette.accent).opacity(focused || result != nil ? 0.8 : 0.4),
                        style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .frame(height: 6)
        }
        // Marked beside what was written.
        .overlay(alignment: .trailing) {
            if let result, result != .almost { PenMark(right: result == .correct, size: 34).id(index) }
        }
        .padding(.horizontal, 12)
        .animation(reduceMotion ? nil : Motion.reveal, value: focused)
        // A miss shakes the field; getting it right makes it swell.
        .shake(trigger: misses, enabled: !reduceMotion)
        .pulse(trigger: correctCount, scale: 1.03, enabled: !reduceMotion)
        .accessibilityIdentifier("spelling-input")
    }

    private func feedback(_ result: Spelling.Result, word: WordEntry) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Label {
                    Text(title(result))
                } icon: {
                    Image(systemName: symbol(result))
                        .popIn(delay: 0.1)
                }
                    .font(.headline)
                    .foregroundStyle(color(result).forText)
                    .accessibilityIdentifier("spelling-result")
                Spacer()
                SpeakButton(text: chinese ? target(word).text : word.word, language: chinese ? "zh-TW" : "en-US")
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(chinese ? target(word).text : word.word)
                    .font(.display(.largeTitle, weight: .bold))
                    .accessibilityIdentifier("spelling-answer")
                if chinese {
                    Text(target(word).syllables.joined(separator: " ")).foregroundStyle(.secondary)
                    let others = ChineseSpelling.targets(word.meaningZh).dropFirst()
                    if !others.isEmpty {
                        Text("Also accepted: \(others.joined(separator: "、"))").font(.callout).foregroundStyle(.secondary)
                    }
                } else if !WordFace.pronunciation(word).isEmpty {
                    Text(WordFace.pronunciation(word)).foregroundStyle(.secondary)
                }
                if result != .correct {
                    if !chinese, let note = WordNotes.note(for: word.word) {
                        Text(L.t(note.explanationZh, note.explanationEn))
                    }
                }
            }
            if chinese, !word.exampleZh.isEmpty {
                ExampleSentence(primary: word.exampleZh, pinyin: ChineseDisplay.sentencePinyin(word.exampleZh), translation: word.example)
                .padding(.top, 4)
            } else if !word.example.isEmpty {
                ExampleSentence(primary: word.example, translation: word.exampleZh)
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(radius: 18, padding: 16)
    }

    private func actions(_ word: WordEntry) -> some View {
        ButtonRow {
            if result == nil {
                Button {
                    withAnimation(reduceMotion ? nil : Motion.pop) { hints += 1 }
                } label: {
                    Label {
                        Text(L.t("提示", "Hint"))
                    } icon: {
                        Image(systemName: hints > 0 ? "lightbulb.fill" : "lightbulb")
                            .contentTransition(.symbolEffect(.replace))
                            .symbolEffect(.bounce, value: reduceMotion ? 0 : hints)
                    }
                    .font(.title3.weight(.bold)).frame(maxWidth: .infinity)
                }
                .secondaryAction()
                .disabled(hints >= maxHints(word))
                .accessibilityIdentifier("spelling-hint")
                Button(action: check) {
                    Text(L.t("檢查", "Check")).font(.title3.weight(.bold)).frame(maxWidth: .infinity)
                }
                .prominentAction()
                .disabled(input.trimmed.isEmpty)
                .accessibilityIdentifier("spelling-check")
            } else {
                Button(action: next) {
                    Text(index + 1 >= words.count ? L.seeResults : L.nextQuestion).font(.title3.weight(.bold)).frame(maxWidth: .infinity)
                }
                .prominentAction(tint: result == .correct ? Palette.known : Palette.accent)
                .accessibilityIdentifier("spelling-next")
            }
        }
        .padding(.vertical, 8)
        .background { PaperBarBackground() }
    }

    private func title(_ result: Spelling.Result) -> String {
        switch result {
        case .correct: hints >= 2 ? L.t("拼對了（用了提示）", "Correct, with hints") : L.t("拼對了！", "Correct!")
        case .almost: chinese && words.indices.contains(index) && ChineseSpelling.tonesOnlyWrong(input, meaning: words[index].meaningZh)
            ? "Right syllables, check the tones"
            : L.t("差一個字母", "Almost there")
        case .wrong: L.t("正確拼法", "It's written")
        }
    }

    private func symbol(_ result: Spelling.Result) -> String {
        switch result {
        case .correct: "checkmark.circle.fill"
        case .almost: "exclamationmark.circle.fill"
        case .wrong: "xmark.circle.fill"
        }
    }

    private func color(_ result: Spelling.Result) -> Color {
        switch result {
        case .correct: Palette.known
        case .almost: Palette.review
        case .wrong: Palette.miss
        }
    }

    // MARK: Flow

    private func start() {
        Speaker.shared.stop()
        model.beginCatManner()
        words = model.spellingQuestions(seed: SeededRandom.runtimeSeed())
        index = 0
        input = ""
        hints = 0
        result = nil
        correctCount = 0
        missedIds = []
        shownScore = 0
        started = true
        Task {
            // The cover must finish presenting before the keyboard can rise.
            try? await Task.sleep(for: .milliseconds(450))
            focused = true
        }
    }

    private func check() {
        guard result == nil, words.indices.contains(index), !input.trimmed.isEmpty else { return }
        let word = words[index]
        let outcome = chinese ? ChineseSpelling.check(input, meaning: word.meaningZh) : Spelling.check(input, word: word.word)
        moment = model.catTakes(right: outcome == .correct, wordId: word.id)
        withAnimation(reduceMotion ? nil : Motion.reveal) { result = outcome }
        model.recordSpellingAnswer(wordId: word.id, result: outcome, hints: hints)
        if outcome == .correct { correctCount += 1 } else { missedIds.append(word.id); misses += 1 }
    }

    private func next() {
        guard result != nil else { return }
        Speaker.shared.stop()
        // The answer card and the old word fade as the next one settles in.
        withAnimation(reduceMotion ? nil : Motion.swap) {
            input = ""
            hints = 0
            result = nil
            index += 1
        }
        if index >= words.count {
            focused = false
            model.notePractice(.spelling, right: correctCount, total: words.count)
        }
    }

    // MARK: Results

    private var results: some View {
        RoundEndPage {
            VStack(spacing: 18) {
                Spacer()
                ResultRing(fraction: Double(correctCount) / Double(max(1, words.count)), color: Palette.known, lineWidth: 14) {
                    Text("\(reduceMotion ? correctCount : shownScore)/\(words.count)")
                        .font(.displaySize(40, weight: .bold))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(shownScore)))
                        .accessibilityLabel("\(correctCount)/\(words.count)")
                }
                .frame(width: 164, height: 164)
                .overlay(alignment: .topTrailing) {
                    Mascot(mood: Mascot.Mood(score: Double(correctCount) / Double(max(1, words.count))), size: 64)
                        .offset(x: 44, y: -22)
                        .popIn(delay: 0.5)
                }
                .entrance(0)
                Text(L.t("拼字完成！", "Writing done!")).font(.display(.title, weight: .bold))
                    .entrance(1)
                Text(missedIds.isEmpty ? L.quizPerfect : L.quizMissedHint(missedIds.count))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .entrance(2)
                SessionVerdict(fallback: CatQuips.verdict(Double(correctCount) / Double(max(1, words.count)), gentle: model.catManner.isGentle, source: catLines),
                               mood: model.catManner.isGentle ? .happy : .smug, kind: "spelling", total: words.count, correct: correctCount, missedIds: missedIds,
                               gentle: model.catManner.isGentle)
                    .entrance(3)
                Spacer()
                RoundEndActions(missed: missedIds.count, reviewMissed: { studyMissed(missedIds) }, reviewId: "spelling-review-missed",
                                done: { dismiss() }, doneId: "spelling-done",
                                again: { start() }, againId: "spelling-again")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("spelling-results")
        .overlay(alignment: .top) {
            if missedIds.isEmpty, !reduceMotion { ConfettiBurst().allowsHitTesting(false) }
        }
        .task {
            try? await Task.sleep(for: .milliseconds(350))
            withAnimation(reduceMotion ? nil : Motion.fill) { shownScore = correctCount }
        }
    }
}
