import SwiftUI
import Word7000Core

/// Ten multiple-choice questions, started straight away.
struct QuizSessionView: View {
    @Environment(AppModel.self) private var model
    @Environment(PlusModel.self) private var plus
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appStyle) private var appStyle
    var studyMissed: ([String]) -> Void

    static let length = 10

    @State private var questions: [WordEntry] = []
    @State private var options: [QuizOption] = []
    @State private var index = 0
    @State private var chosen: QuizOption?
    /// Where the cat's lines come from this quiz (gathered once).
    @State private var catLines = CatLineSource.none
    @State private var correctCount = 0
    @State private var missedIds: [String] = []
    /// Right answers in a row; from three on the quiz cheers the run on.
    @State private var combo = 0
    /// How the cat takes the answer just given.
    @State private var moment = CatManner.Moment.teasing
    /// The score on the results screen, counted up once it is shown.
    @State private var shownScore = 0
    @State private var finished = false
    /// A right answer (not the last) moves on by itself, as in today's words.
    @State private var advancing = false
    @State private var seed = SeededRandom.runtimeSeed()
    @State private var configured = false
    /// Set up already (in the sheet on Today): skip straight to the questions.
    var skipSetup = false
    /// A missed word opened for its AI explanation from the results.
    @State private var aiWord: WordEntry?
    /// The room for a question, to size the answers to the phone.
    @State private var pageHeight: CGFloat = 0

    var body: some View {
        NavigationStack {
            Group {
                if !configured {
                    if skipSetup {
                        Color.clear.onAppear { start(); configured = true; catLines = model.catLines }
                    } else {
                        QuizConfiguration(start: { start(); withAnimation(reduceMotion ? nil : Motion.card) { configured = true } })
                    }
                } else if questions.isEmpty {
                    ContentUnavailableView { MascotLabel(mood: .encourage, title: L.noQuizWords) }
                        .popIn()
                } else if finished {
                    results
                } else if questions.indices.contains(index) {
                    question(questions[index])
                }
            }
            .padding(.horizontal, Metrics.gutter)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .onGeometryChange(for: CGFloat.self) { proxy in proxy.size.height.rounded() } action: { pageHeight = $0 }
            .background { AmbientBackground() }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel(L.close)
                        .accessibilityIdentifier("quiz-close")
                }
                ToolbarItem(placement: .principal) {
                    if !finished, !questions.isEmpty {
                        Text("\(min(index + 1, questions.count)) / \(questions.count)")
                            .font(.display(.headline, weight: .semibold))
                            .monospacedDigit()
                            .contentTransition(.numericText(value: Double(index)))
                    }
                }
            }
        }
        .onDisappear {
            Speaker.shared.stop()
            model.cancelQuizOnTodaysWords()
        }
        .sensoryFeedback(trigger: chosen) { _, new in
            guard let new, model.settings.hapticsEnabled ?? true else { return nil }
            return new.correct ? .success : .error
        }
        .sensoryFeedback(.success, trigger: finished) { _, new in
            new && missedIds.isEmpty && (model.settings.hapticsEnabled ?? true)
        }
        .soundEffect(trigger: chosen) { _, new -> SoundEffect? in
            guard let new else { return nil }
            return new.correct ? SoundEffect.correct : SoundEffect.wrong
        }
        .soundEffect(trigger: finished) { (_: Bool, new: Bool) -> SoundEffect? in new && missedIds.isEmpty ? .complete : nil }
        .task(id: advancing) {
            guard advancing else { return }
            do { try await Task.sleep(for: AutoAdvance.delay) } catch { return }
            guard advancing else { return }
            next()
        }
        .catTip(.quiz)
    }

    private func start() {
        seed = SeededRandom.runtimeSeed()
        model.beginCatManner()
        questions = model.quizQuestions(count: model.settings.quizQuestionCount, seed: seed)
        index = 0
        correctCount = 0
        missedIds = []
        combo = 0
        shownScore = 0
        finished = false
        loadOptions()
    }

    private func loadOptions() {
        chosen = nil
        guard questions.indices.contains(index) else { return }
        options = QuizBuilder.options(vocabulary: model.bank, wordId: questions[index].id, seed: seed, mode: model.quizMode, concise: true)
    }

    // MARK: Question

    private func question(_ word: WordEntry) -> some View {
        let face = model.face(word)
        return ScrollView {
          VStack(spacing: 16) {
            BuddyProgressBar(fraction: Double(index + (chosen == nil ? 0 : 1)) / Double(max(1, questions.count)),
                             tint: combo >= 3 ? Palette.review : Palette.accent,
                             mood: chosen.map { option -> Mascot.Mood in option.correct ? (combo >= 3 ? .cheer : .happy) : .encourage } ?? .thinking,
                             hop: correctCount + missedIds.count,
                             remark: chosen.map {
                                 $0.correct
                                     ? CatQuips.right(index, combo: combo, word: face.prompt, moment: moment, source: catLines)
                                     : CatQuips.wrong(index, word: face.prompt, misses: model.progress(for: word.id).reviewCount, moment: moment, source: catLines)
                             })
                // The run's badge sits at the bar's far end, beside it rather
                // than over the start of a long word below.
                .overlay(alignment: .topTrailing) {
                    if combo >= 3 {
                        comboBadge
                            .offset(y: -10)
                            .transition(reduceMotion ? .opacity : .scale(scale: 0.5, anchor: .trailing).combined(with: .opacity))
                    }
                }
                .padding(.top, 4)

            let prompt = model.studyMode == .chinese ? (ChineseDisplay.meaningParts(word.meaningZh).first ?? face.prompt) : face.prompt
            VStack(spacing: 6) {
                HeadWord(text: prompt, lineLimit: 3)
                // Learners of Chinese read the pinyin under the characters.
                if model.studyMode == .chinese {
                    let pinyin = ChineseDisplay.pronunciationWithTones(prompt)
                    if !pinyin.isEmpty {
                        Text(pinyin)
                            .font(.title2)
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("quiz-pinyin")
                    }
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 28)
            .background {
                // Collage: the question written on a torn scrap of graph paper.
                if appStyle == .collage {
                    PaperSurface(kind: .graph)
                        .clipShape(TornEdgeShape(edges: [.bottom], depth: 5, seed: index))
                        .rotationEffect(.degrees(-0.6))
                }
            }
            .entrance(0, distance: 10)
            .overlay(alignment: .topTrailing) { SpeakButton(text: model.studyMode == .chinese ? prompt : face.speakText, language: face.speakLanguage) }

            VStack(spacing: 10) {
                ForEach(Array(options.enumerated()), id: \.element) { offset, option in
                    // Once answered only the pick and the right one stay, which
                    // leaves room for the sentence.
                    if chosen == nil || option.correct || option == chosen {
                        optionButton(option)
                            // Collage: the strips lie a little askew, each its own way.
                            .rotationEffect(.degrees(appStyle == .collage ? [-0.7, 0.5, -0.4, 0.8][offset % 4] : 0))
                            .entrance(offset + 1, distance: 14)
                            .accessibilityIdentifier("quiz-option-\(offset)")
                            .transition(.opacity)
                    }
                }
            }

            if let chosen {
                if !chosen.correct, let correct = options.first(where: \.correct) {
                    QuizContrast(word: word, chosen: chosen.text, correct: correct.text, gentle: moment != .teasing)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("quiz-contrast")
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 12)))
                    QuizWhyView(word: word,
                                question: model.studyMode == .chinese ? (ChineseDisplay.meaningParts(word.meaningZh).first ?? face.prompt) : face.prompt,
                                correctAnswer: correct.text, chosenAnswer: chosen.text)
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 12)))
                }
                if !face.examplePrimary.isEmpty {
                    ExampleSentence(primary: face.examplePrimary, pinyin: face.examplePinyin, translation: face.exampleSecondary)
                    .padding(.horizontal, 6)
                    .padding(.top, 8)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 12)))
                }
            }
          }
          .padding(.bottom, 16)
        }
        .id(index)
        .safeAreaInset(edge: .bottom) {
            if let chosen {
                Button(action: next) {
                    Text(index + 1 >= questions.count ? L.seeResults : L.nextQuestion)
                        .font(.title3.weight(.bold))
                        .frame(maxWidth: .infinity)
                }
                .prominentAction(tint: chosen.correct ? Palette.known : Palette.accent)
                .overlay { CountdownFillOverlay(active: advancing) }
                .accessibilityIdentifier("quiz-next")
                .padding(.vertical, 8)
                .background { PaperBarBackground() }
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    /// "3 in a row", growing with each right answer while the run lasts.
    @ViewBuilder
    private var comboBadge: some View {
        if appStyle == .collage {
            // Collage: a rubber stamp that grows a number with the run.
            StampMark(size: 46, angle: -12) {
                VStack(spacing: 0) {
                    Text(L.t("連對", "Streak")).font(.caption2.weight(.heavy))
                    Text("\(combo)").font(.display(.headline, weight: .heavy)).contentTransition(.numericText(value: Double(combo)))
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L.t("連對 \(combo) 題", "\(combo) in a row"))
            .accessibilityIdentifier("quiz-combo")
        } else {
            leatherComboBadge
        }
    }

    private var leatherComboBadge: some View {
        Label {
            Text(L.t("連對 \(combo) 題", "\(combo) in a row"))
                .contentTransition(.numericText(value: Double(combo)))
        } icon: {
            Image(systemName: "flame.fill")
                .symbolEffect(.bounce, value: reduceMotion ? 0 : combo)
        }
        .font(.display(.caption, weight: .bold))
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(LinearGradient(colors: [Palette.review, Palette.miss], startPoint: .leading, endPoint: .trailing), in: Capsule())
        .shadow(color: Palette.review.opacity(0.4), radius: 6, y: 2)
        .fixedSize()
        .accessibilityIdentifier("quiz-combo")
    }

    private func optionButton(_ option: QuizOption) -> some View {
        let answered = chosen != nil
        let isChosen = chosen == option
        let highlight: Color? = !answered ? nil : option.correct ? Palette.known : isChosen ? Palette.miss : nil
        return Button { answer(option) } label: {
            HStack {
                Text(option.text)
                    .font(.title2.weight(.semibold))
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                if highlight != nil {
                    PenMark(right: option.correct, size: 30)
                        // A right pick throws a little burst of light.
                        .overlay {
                            if isChosen, option.correct, !reduceMotion { SparkleBurst(color: Palette.known) }
                        }
                }
            }
            .foregroundStyle(answered && highlight == nil ? Color.secondary : Color.primary)
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            // On a tall phone the strips take some of the empty half under them.
            .frame(maxWidth: .infinity, minHeight: pageHeight > 700 && !answered ? 80 : 64, alignment: .leading)
            .background {
                if appStyle == .collage {
                    // Collage: a strip of paper with an ink edge, tinted once answered.
                    Rectangle()
                        .fill(highlight.map { $0.opacity(0.18) } ?? Palette.surface)
                        .overlay { PaperGrain(opacity: 0.5) }
                        .overlay { Rectangle().strokeBorder(Collage.ink.opacity(highlight == nil ? 0.32 : 0.7), lineWidth: 1.3) }
                } else if let highlight {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(highlight.opacity(0.16))
                        .overlay {
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(highlight.opacity(0.45), lineWidth: 1.5)
                        }
                } else {
                    PremiumSurface(radius: 18)
                }
            }
        }
        .buttonStyle(SoftPressStyle())
        // A wrong pick gives a small shake; the right answer swells a little either way.
        .shake(trigger: isChosen && !option.correct, enabled: !reduceMotion)
        .pulse(trigger: answered && option.correct, scale: 1.03, enabled: !reduceMotion)
        .allowsHitTesting(!answered)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private func answer(_ option: QuizOption) {
        guard chosen == nil, questions.indices.contains(index) else { return }
        moment = model.catTakes(right: option.correct, wordId: questions[index].id)
        withAnimation(reduceMotion ? nil : Motion.reveal) {
            chosen = option
            combo = option.correct ? combo + 1 : 0
        }
        let wordId = questions[index].id
        model.recordQuizAnswer(wordId: wordId, correct: option.correct)
        if option.correct { correctCount += 1 } else { missedIds.append(wordId) }
        advancing = AutoAdvance.enabled && option.correct && index + 1 < questions.count
    }

    private func next() {
        advancing = false
        guard chosen != nil else { return }
        Speaker.shared.stop()
        if index + 1 >= questions.count {
            withAnimation(reduceMotion ? nil : Motion.card) { finished = true }
        } else {
            // The old question fades as the new one's parts settle in, and
            // the Next key slides away instead of vanishing.
            withAnimation(reduceMotion ? nil : Motion.swap) {
                index += 1
                loadOptions()
            }
        }
    }

    // MARK: Results

    private var results: some View {
        let fraction = Double(correctCount) / Double(max(1, questions.count))
        return RoundEndPage {
            VStack(spacing: 18) {
                Spacer()
                ResultRing(fraction: fraction, color: Palette.known, lineWidth: 14) {
                    Text("\(reduceMotion ? correctCount : shownScore)/\(questions.count)")
                        .font(.displaySize(40, weight: .bold))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(shownScore)))
                        .accessibilityLabel("\(correctCount)/\(questions.count)")
                }
                .frame(width: 164, height: 164)
                .overlay(alignment: .topTrailing) {
                    Mascot(mood: Mascot.Mood(score: fraction), size: 64)
                        .offset(x: 44, y: -22)
                        .popIn(delay: 0.5)
                }
                .entrance(0)
                Text(L.quizFinished).font(.display(.title, weight: .bold))
                    .entrance(1)
                Text(missedIds.isEmpty ? L.quizPerfect : L.quizMissedHint(missedIds.count))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .entrance(2)
                // Only when the missed words' AI list is not taking the room.
                if !(CloudAssistant.shared.offered && !missedIds.isEmpty) {
                    SessionVerdict(fallback: CatQuips.verdict(fraction, gentle: model.catManner.isGentle, source: catLines),
                                   mood: Mascot.Mood(score: fraction) == .encourage && !model.catManner.isGentle ? .smug : .happy, kind: "quiz",
                                   total: correctCount + missedIds.count, correct: correctCount, missedIds: missedIds,
                                   gentle: model.catManner.isGentle)
                        .entrance(3)
                }
                // The offer stays while its paywall (and the welcome after buying) is open.
                if CloudAssistant.shared.offered, !plus.holdsOffers, !missedIds.isEmpty {
                    missedWordsForAI
                        .entrance(3)
                } else if !missedIds.isEmpty, !AppRuntime.uiTesting {
                    PlusUpsellCard(feature: .smartAI,
                                   title: L.t("為什麼會選錯？", "Why the wrong answer?"),
                                   detail: L.t("讓傻貓解釋每個錯的選項", "Silly Cat explains each wrong choice"))
                        .entrance(3)
                }
                Spacer()
                RoundEndActions(missed: missedIds.count, reviewMissed: { studyMissed(missedIds) }, reviewId: "quiz-review-missed",
                                done: { dismiss() }, doneId: "quiz-done",
                                again: { start() }, againTitle: L.anotherQuiz, againId: "quiz-again")
            }
        }
        .accessibilityIdentifier("quiz-results")
        .overlay(alignment: .top) {
            // A clean sheet earns a shower of paper.
            if missedIds.isEmpty, !reduceMotion { ConfettiBurst().allowsHitTesting(false) }
        }
        .task {
            try? await Task.sleep(for: .milliseconds(350))
            withAnimation(reduceMotion ? nil : Motion.fill) { shownScore = correctCount }
        }
        .sheet(item: $aiWord) { word in AIWordSheet(word: word).compactSheet() }
    }

    /// The words missed in this quiz, each opening its AI explanation.
    private var missedWordsForAI: some View {
        VStack(spacing: 8) {
            Label(L.t("點錯的字看 AI 解說", "Tap a missed word for its AI explanation"), systemImage: "sparkles")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Palette.accentText)
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(missedIds.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }, id: \.self) { id in
                        if let word = model.word(id: id) {
                            Button { aiWord = word } label: {
                                Text(model.face(word).prompt)
                                    .font(.subheadline.weight(.medium))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(Palette.surface, in: Capsule())
                            }
                            .buttonStyle(SoftPressStyle())
                            .accessibilityHint(L.t("開啟 AI 解說", "Opens the AI explanation"))
                        }
                    }
                }
                .padding(.horizontal, 2)
            }
            .scrollIndicators(.hidden)
        }
        .accessibilityIdentifier("quiz-missed-ai")
    }
}
