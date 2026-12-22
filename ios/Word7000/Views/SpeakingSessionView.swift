import SwiftUI
import Word7000Core

/// One stage of the speaking path: a rehearsal of a short conversation in an
/// everyday scenario (a restaurant, a shop, the clinic…). Listen to it, say
/// every reply after its model, then act the whole conversation out once
/// without the script, answering in one's own words (say it or type it, see
/// it as text, have it checked). The words of a word list can be practised
/// too, as open questions. A stage left halfway is picked up where it was. A
/// cleared stage earns up to three stars, and the first of the day keeps the
/// streak going.
struct SpeakingSessionView: View {
    @Environment(AppModel.self) private var model
    @Environment(PlusModel.self) private var plus
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// What a stage is made of: a scenario's role-play, or words from a list.
    enum Source: Equatable {
        case scenario(SpeakingScenarios.StageRef)
        case words
    }

    @State private var source: Source = .words
    @State private var words: [WordEntry] = []
    @State private var turns: [SpeakingScenarios.Turn] = []
    @State private var index = 0
    @State private var revealed = false
    /// Turns answered in the learner's own words (or with the sample's).
    @State private var answeredTurns: Set<Int> = []
    @State private var started = false
    @State private var availableCount = 0
    @State private var finishedBounce = 0
    /// The stage's stars have all landed: three of them shower paper, and
    /// the streak's flame jumps.
    @State private var starsLanded = false
    @State private var filtersOpen = false
    @State private var scenariosOpen = false
    @State private var previousFilter = FilterSelection()
    @State private var historyOwnerKey = ""
    /// Something was said or written for this question: Next counts it.
    @State private var attempted = false
    /// The question was tapped for its translation in this practice, so the
    /// hint showing how is put away until the next practice.
    @State private var translationTried = false
    /// The keyboard is up: the bar at the bottom makes way for the chat.
    @State private var keyboardUp = false
    /// The stage's first round, saying every reply after its model; then the
    /// conversation is acted out without it.
    @State private var shadowing = true
    /// Turns whose model reply was said well enough in this stage.
    @State private var said: Set<Int> = []
    /// How each model reply went, for the review at the end.
    @State private var takes: [Int: ShadowStepView.Take] = [:]
    /// A line of a finished stage being said again.
    @State private var redo: RedoLine?
    /// How the stage went, once it is over.
    @State private var stageResult: SpeakingPath.Result?
    /// WordCat Next: the whole conversation has been heard (or there was
    /// nothing to hear first).
    @State private var listened = true
    /// WordCat Next: today's words offered once the turns are over; empty
    /// when there are none or the step is done.
    @State private var wordChoices: [String] = []
    /// WordCat Next: a stage's curtain is up (StageCurtain); nothing is read until it goes.
    @State private var curtain = false
    /// A new start of a stage, so the listening chat starts afresh even on the same stage.
    @State private var runID = UUID()
    /// A stage picked on the map, started once the map has slid away.
    @State private var pickedStage: SpeakingScenarios.StageRef?
    /// WordCat Next: what this practice is, docked at the top as it starts
    /// (a stage without its curtain, or word practice).
    @State private var notice: NoticeContent?
    /// The recording of an answer, shared with the bar's record key.
    @State private var composer = AnswerComposer()
    /// While acting: the other person is typing their next line.
    @State private var partnerTyping = false
    @State private var typingTask: Task<Void, Never>?
    /// What the other person said to the learner's own answer (Premium), by
    /// the turn it comes before.
    @State private var reactions: [Int: CloudAI.Reaction] = [:]
    /// The server does not know this task yet: the script goes on without it.
    @State private var reactionsUnsupported = false
    /// The stage will end with one of today's words, so its steps say so.
    @State private var endsWithWord = false
    @State private var coachAnswer = ""
    @State private var coachTranscriptNeedsReview = false
    @State private var coachContextID = UUID()
    @State private var coachSession = SpeakingCoachSession { request in
        try await AppleSpeakingCoach.shared.generate(request)
    }

    /// Which kind of prompt each word of this practice gets: a reviewed
    /// conversation question, or building on its example sentence.
    @State private var kinds: [String: SpeakingPractice.Activity] = [:]
    /// WordCat Next: in a role-play, what the learner answered on each turn,
    /// shown in the chat above the next turns in place of the model reply.
    @State private var replies: [Int: String] = [:]

    private struct RedoLine: Identifiable { let id: Int }

    private var answered: Int { answeredTurns.count }

    private func isExample(_ word: WordEntry) -> Bool {
        kinds[word.id] == .examples || SpeakingPractice.entry(for: word) == nil
    }

    private var mode: ConversationPromptMode { model.studyMode == .english ? .english : .chinese }
    private var speakLanguage: String { model.studyMode == .english ? "en-US" : "zh-TW" }
    private var scenarioRef: SpeakingScenarios.StageRef? {
        if case .scenario(let ref) = source { ref } else { nil }
    }
    private var count: Int { scenarioRef == nil ? words.count : turns.count }

    /// "Stage 3 · Restaurant", or word practice.
    private var stageTitle: String {
        guard let ref = scenarioRef, let scenario = SpeakingScenarios.scenario(ref) else { return L.t("開放式問答", "Open questions") }
        let number = SpeakingScenarios.number(ref)
        return L.t("第 \(number) 關 · \(scenario.title.zh)", "Stage \(number) · \(scenario.title.en)")
    }

    /// The stage's own name: "Getting a table and ordering".
    private var stageSubtitle: String {
        guard let ref = scenarioRef, let stage = SpeakingScenarios.stage(ref) else {
            return L.t("聽問題，用自己的話回答", "Hear the question, answer in your own words")
        }
        return L.t(stage.title.zh, stage.title.en)
    }

    /// "Restaurant · Getting a table and ordering".
    private var stageCaption: String {
        guard let ref = scenarioRef, let scenario = SpeakingScenarios.scenario(ref) else { return stageSubtitle }
        return "\(L.t(scenario.title.zh, scenario.title.en)) · \(stageSubtitle)"
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                // Hidden on a finished stage, where it would only compete with the result.
                // WordCat Next: scenarios and word practice are chosen in the
                // Practice tab, and the stage's place shows in the title, so the
                // top stays clear.
                if started, index < count || count == 0, !AppRuntime.speakingRoutine { trackPicker }
                // The stage's steps, its one progress indicator.
                if let step = routineStep, step != .done {
                    SpeakingStepStrip(step: step, turn: min(index, count), turns: count, endsWithWord: endsWithWord)
                        .padding(.top, 4)
                }
                // While the iPhone still reads with its flat standard voice.
                Group {
                    if !started {
                        ProgressView()
                    } else if count == 0 {
                        emptyScope
                    } else if !listened, scenarioRef != nil {
                        SpeakingListenView(title: stageTitle, lines: listenLines, language: speakLanguage,
                                           paused: curtain || scenariosOpen) {
                            Usage.log("speaking_step", "listen")
                            withAnimation(reduceMotion ? nil : Motion.reveal) { listened = true }
                        }
                        .id(runID)
                    } else if index >= count, !wordChoices.isEmpty {
                        UseTodaysWordView(place: scenarioPlace, wordIds: wordChoices) { wordId, used in
                            model.recordTodaysWordUse(wordId: wordId, used: used)
                            withAnimation(reduceMotion ? nil : Motion.reveal) { wordChoices = [] }
                        }
                    } else if index >= count {
                        finished
                    } else {
                        prompt(at: index)
                    }
                }
            }
            .padding(.horizontal, Metrics.gutter)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .notice($notice)
            .overlay {
                if curtain, let ref = scenarioRef {
                    StageCurtain(ref: ref) {
                        withAnimation(reduceMotion ? nil : Motion.reveal) { curtain = false }
                    }
                    .id(runID)
                    .transition(.opacity)
                }
            }
            .background { AmbientBackground(tint: Palette.known) }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel(L.close)
                        .accessibilityIdentifier("speaking-close")
                }
                ToolbarItem(placement: .principal) {
                    if index < count {
                        VStack(spacing: 0) {
                            Text(stageTitle)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Palette.accent)
                                .lineLimit(1)
                                .accessibilityIdentifier("speaking-stage")
                            // A stage's steps already say which line it is on.
                            if routineStep == nil {
                                Text("\(index + 1) / \(count)")
                                    .font(.display(.subheadline, weight: .semibold))
                                    .monospacedDigit()
                                    .accessibilityIdentifier("speaking-position")
                                    .accessibilityValue(L.t("已完成 \(answered) 題", "Completed: \(answered)"))
                            }
                        }
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if scenarioRef == nil {
                        Button {
                            previousFilter = model.settings.speakingFilter ?? FilterSelection()
                            filtersOpen = true
                        } label: {
                            // A dot shows the practice is narrowed to a word list or a filter.
                            Image(systemName: "slider.horizontal.3")
                                .overlay(alignment: .topTrailing) {
                                    if scopeNarrowed {
                                        Circle().fill(Palette.accent).frame(width: 8, height: 8).offset(x: 4, y: -3)
                                    }
                                }
                        }
                        .accessibilityLabel(L.filters)
                        .accessibilityValue(scopeNarrowed ? model.bankName : "")
                        .accessibilityIdentifier("speaking-filters")
                    }
                    if scenarioRef != nil {
                        Button { scenariosOpen = true } label: { Image(systemName: "map") }
                            .accessibilityLabel(L.t("所有情境", "All scenarios"))
                            .accessibilityIdentifier("speaking-scenarios")
                    }
                }
            }
        }
        .onAppear {
            AppleSpeakingCoach.shared.refreshAvailability()
            if !started { start() }
        }
        .onChange(of: model.settings.activeBankId) { _, _ in if scenarioRef == nil { start(.words) } }
        .onChange(of: model.studyMode) { _, _ in start(source) }
        .onChange(of: model.settings.speakingFilter) { _, _ in clearCoach() }
        // Another learner starts afresh. The same learner signing in (a guest
        // linking Apple to subscribe, which keeps its history) carries on with
        // the answer they were writing.
        .onChange(of: model.speakingHistoryOwnerKey) { old, new in
            if Self.sameLearner(old, new) { historyOwnerKey = new } else { start() }
        }
        .onDisappear {
            noteExit()
            typingTask?.cancel()
            coachSession.cancel()
            composer.listener.clear()
            Speaker.shared.stop()
        }
        .sensoryFeedback(.success, trigger: attempted) { _, new in new && (model.settings.hapticsEnabled ?? true) }
        // Each new item is read aloud once (Settings → Reading voice): when
        // repeating, what the other person says, then the reply to say after
        // it; when acting, only the other person's line, as it comes in.
        .task(id: "\(started)-\(listened)-\(index)-\(count)-\(shadowing)-\(partnerTyping)-\(String(describing: source))-\(curtain)-\(scenariosOpen)") {
            guard started, listened, index < count, !curtain, !scenariosOpen, !partnerTyping, !AppRuntime.uiTesting,
                  model.settings.speech?.autoReadQuestions ?? true else { return }
            let card = card(at: index)
            let sentence = shadowSentence(card)
            let repeating = scenarioRef != nil && shadowing
            // A round's opening notice goes first. When repeating, the other
            // person's line is read once it has come in after typing; after a
            // remark to the learner's answer, there is a moment to read that.
            let wait: Duration = scenarioRef == nil ? .milliseconds(450)
                : index == 0 ? .milliseconds(1500)
                : repeating ? ShadowStepView.typingPause + .milliseconds(300)
                : reactions[index] != nil ? .milliseconds(1400) : .milliseconds(300)
            do { try await Task.sleep(for: wait) } catch { return }
            let preferences = model.settings.speech ?? SpeechPreferences()
            Speaker.shared.speak(card.question, language: speakLanguage, preferences: preferences)
            guard repeating, !sentence.isEmpty else { return }
            // Wait for the line to finish (or be stopped) before the reply.
            for _ in 0..<60 {
                do { try await Task.sleep(for: .milliseconds(200)) } catch { return }
                if Speaker.shared.activeText != card.question { break }
            }
            do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
            Speaker.shared.speak(sentence, language: speakLanguage, preferences: preferences)
        }
        .sheet(item: $redo) { line in redoSheet(line.id) }
        .sheet(isPresented: $filtersOpen, onDismiss: {
            if previousFilter != (model.settings.speakingFilter ?? FilterSelection()) { start(.words) }
        }) {
            NavigationStack {
                Form {
                    Group {
                        // Which word list, kept here rather than above every question.
                        Section {
                            scopePicker
                        } footer: {
                            Text(L.t("可練習 \(availableCount) 個單字", "\(availableCount) \(availableCount == 1 ? "word" : "words") to practise"))
                                .monospacedDigit()
                                .accessibilityIdentifier("speaking-available-count")
                        }
                        Section {
                            FilterControls(selection: Binding(get: { model.settings.speakingFilter ?? FilterSelection() }, set: { model.settings.speakingFilter = $0 }))
                        }
                    }
                    .listRowBackground(StyledRowBackground())
                }
                .warmList()
                .navigationTitle(L.t("練習範圍", "Practice scope"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L.done) { filtersOpen = false }.accessibilityIdentifier("speaking-filters-done") } }
                .compactSheet()
            }
        }
        // WordCat Next: the map pauses the stage; whatever was being read stops at once.
        .onChange(of: scenariosOpen) { _, open in if open { Speaker.shared.stop() } }
        .sheet(isPresented: $scenariosOpen, onDismiss: {
            // The new stage starts once the map is out of the way, so its curtain is seen.
            if let picked = pickedStage {
                pickedStage = nil
                start(.scenario(picked))
            }
        }) {
            ScenarioPickerView(progress: model.speakingPath, current: scenarioRef) { picked in
                Speaker.shared.stop()
                pickedStage = picked
                scenariosOpen = false
            }
        }
        .catTip(.speaking)
    }

    private var scopeNarrowed: Bool {
        model.usesOtherBank || (model.settings.speakingFilter ?? FilterSelection()).isActive
    }

    /// Which word list: the core bank, the official ones open to this
    /// learner, and their own; laid out as chips rather than a menu.
    private var scopePicker: some View {
        var options: [ChoiceOption<String>] = [
            ChoiceOption(value: WordBanks.coreBankId, title: L.coreBankName, icon: "character.book.closed"),
        ]
        for bank in model.officialBanks where !bank.premium || plus.subscribed {
            options.append(ChoiceOption(value: bank.selectionId, title: bank.localizedName, icon: "books.vertical"))
        }
        for set in model.customSets.sets {
            options.append(ChoiceOption(value: set.id, title: set.name, icon: "folder"))
        }
        let selection: String = model.usesOtherBank ? model.settings.activeBankId : WordBanks.coreBankId
        return Group {
            // One bank only: nothing to choose, so its name, not a lone chip.
            if options.count == 1 {
                SettingsLabel(L.t("字庫", "Word bank"), icon: "books.vertical", tint: Palette.accent, value: model.bankName)
                    .accessibilityIdentifier("speaking-bank")
            } else {
                ChoiceRow(title: L.t("字庫", "Word bank"), icon: "books.vertical", tint: Palette.accent,
                          options: options, selection: selection, equalWidths: false,
                          identifier: "speaking-bank") { id in
                    model.selectBank(id)
                }
            }
        }
    }

    private var emptyScope: some View {
        ContentUnavailableView {
            MascotLabel(mood: .encourage, title: L.noQuizWords)
        } description: {
            Text(model.bankName)
        } actions: {
            if model.usesOtherBank {
                Button(L.coreBankName) {
                    model.selectBank(WordBanks.coreBankId)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("speaking-use-core")
            }
            if (model.settings.speakingFilter ?? FilterSelection()).isActive {
                Button(L.t("清除篩選", "Clear filters")) { model.settings.speakingFilter = FilterSelection(); start(.words) }
                    .accessibilityIdentifier("speaking-clear-filters")
            }
        }
    }

    /// Everyday scenarios or word practice, side by side at the top.
    private var trackPicker: some View {
        ChoiceChips(options: [
            ChoiceOption(value: false, title: L.t("情境對話", "Role-play"), icon: "bubble.left.and.bubble.right.fill"),
            ChoiceOption(value: true, title: L.t("開放式問答", "Open questions"), icon: "textformat.abc"),
        ], selection: scenarioRef == nil, identifier: "speaking-track") { words in
            guard words != (scenarioRef == nil) else { return }
            model.settings.speakingWordsTab = words
            start(words ? .words : nil)
        }
    }

    /// Starts a stage: the one given, or the next on the tab last used (the
    /// scenario path's next stage, or a set of words).
    /// The history moved with the learner (Persistence.setLocalOwner): a local
    /// guest given an id, or a guest linked to an account with the same id.
    static func sameLearner(_ old: String, _ new: String) -> Bool {
        if old == "guest" { return new.hasPrefix("guest:") }
        guard old.hasPrefix("guest:"), new.hasPrefix("account:") else { return false }
        return old.dropFirst("guest:".count) == new.dropFirst("account:".count)
    }

    private func start(_ requested: Source? = nil) {
        clearCoach()
        Speaker.shared.stop()
        historyOwnerKey = model.speakingHistoryOwnerKey
        let wordsTab = model.settings.speakingWordsTab ?? false
        var next = requested ?? (wordsTab ? nil : SpeakingScenarios.next(after: model.speakingPath).map(Source.scenario)) ?? .words
        if case .scenario(let ref) = next, let stage = SpeakingScenarios.stage(ref) {
            turns = stage.turns
        } else {
            next = .words
            turns = []
            let candidates = model.speakingCandidates
            // Open questions to answer in one's own words; example sentences
            // only when too few words have a question.
            availableCount = candidates.count
            var mixed = SpeakingPractice.openSession(from: candidates, recent: model.recentSpeakingIds, count: SpeakingPath.wordsPerStage,
                                                      familiar: model.studiedWordIds, chapter: model.speakingChapter)
            #if DEBUG
            // Promotional screenshots ask about one chosen word first, so a sample
            // answer fits the question.
            let arguments = ProcessInfo.processInfo.arguments
            if let flag = arguments.firstIndex(of: "-uiTestingSpeakingWord"), arguments.indices.contains(flag + 1),
               let word = candidates.first(where: { SpeakingPractice.entry(for: $0)?.keywordZh == arguments[flag + 1] }) {
                mixed.removeAll { $0.word.id == word.id }
                mixed.insert((word: word, activity: .questions), at: 0)
            }
            #endif
            words = mixed.map(\.word)
            kinds = Dictionary(mixed.map { ($0.word.id, $0.activity) }, uniquingKeysWith: { first, _ in first })
        }
        typingTask?.cancel()
        source = next
        index = 0
        answeredTurns = []
        said = []
        takes = [:]
        reactions = [:]
        partnerTyping = false
        redo = nil
        revealed = false
        attempted = false
        translationTried = false
        shadowing = scenarioRef != nil && !AppRuntime.speakingActsFirst
        stageResult = nil
        starsLanded = false
        listened = !(AppRuntime.speakingRoutine && scenarioRef != nil)
        runID = UUID()
        curtain = scenarioRef != nil && AppRuntime.speakingRoutine && !AppRuntime.uiTesting
        endsWithWord = AppRuntime.speakingRoutine && scenarioRef != nil && model.studiedTodayForSpeaking
        wordChoices = []
        replies = [:]
        // The path's next stage, left halfway before: on from there. A stage
        // picked on the map always starts from the top.
        if requested == nil, let key = stageKey, let place = model.speakingResume, place.fits(stage: key, turns: count) {
            pickUp(place)
        } else if !curtain {
            // Without a curtain, the notice says what this practice is; nothing waits on it.
            notice = NoticeContent(
                title: scenarioRef.map { L.t("第 \(SpeakingScenarios.number($0)) 關", "Stage \(SpeakingScenarios.number($0))") } ?? stageTitle,
                detail: stageCaption,
                icon: scenarioRef.flatMap { SpeakingScenarios.scenario($0)?.icon } ?? "mic.fill",
                tint: TodayView.speakingTint,
                identifier: "speaking-stage-banner")
            Usage.log("speaking_step", scenarioRef == nil ? "questions" : "start")
        } else {
            Usage.log("speaking_step", "start")
        }
        started = true
    }

    private var stageKey: String? { scenarioRef.map(SpeakingScenarios.key) }

    /// Goes on with a stage left halfway: straight to the line it was on.
    private func pickUp(_ place: SpeakingPath.Resume) {
        listened = true
        curtain = false
        shadowing = !place.performing
        index = place.index
        said = place.said
        answeredTurns = place.answered
        replies = place.replies
        notice = NoticeContent(
            title: L.t("接著上次繼續", "Picking up where you left off"),
            detail: place.performing ? L.t("換你演，第 \(place.index + 1) 句", "Your turn to act, line \(place.index + 1)")
                : L.t("跟讀，第 \(place.index + 1) 句", "Repeating, line \(place.index + 1)"),
            icon: "bookmark.fill", tint: TodayView.speakingTint, identifier: "speaking-resume-banner")
        Usage.log("speaking_step", "resume")
    }

    /// Remembers the line the path's next stage is on, for the next visit.
    private func savePlace() {
        guard let ref = scenarioRef, let key = stageKey, index < count,
              SpeakingScenarios.next(after: model.speakingPath) == ref else { return }
        model.speakingResume = SpeakingPath.Resume(stage: key, performing: !shadowing, index: index, said: said,
                                                   answered: answeredTurns, replies: replies)
    }

    /// For the usage numbers: where a practice was left before its end.
    private func noteExit() {
        guard started, count > 0, index < count else { return }
        let step = scenarioRef == nil ? "questions" : !listened ? SpeakingStep.listen.name : shadowing ? SpeakingStep.shadow.name : SpeakingStep.answer.name
        Usage.log("speaking_exit", "\(step).\(index + 1)")
    }

    /// Whether the answer has the practice word in it: the English word (or
    /// a form of it) for a learner of English, the Chinese for a learner of Chinese.
    private func usedPracticeWord(_ word: WordEntry) -> Bool {
        if model.learnsChinese { return coachAnswer.contains(ExamQuestions.chineseForm(word)) }
        return TodaysWordUse.check(heard: coachAnswer, word: word.word).counts
    }

    private func clearCoach() {
        coachContextID = UUID()
        coachSession.reset()
        coachAnswer = ""
        coachTranscriptNeedsReview = false
        composer.listener.clear()
        Speaker.shared.stop()
    }

    private func practiceCard(_ word: WordEntry) -> ConversationPromptCard {
        isExample(word) ? SpeakingPractice.exampleExercise(for: word, mode: mode)
            : (SpeakingPractice.card(for: word, mode: mode) ?? SpeakingPractice.exampleExercise(for: word, mode: mode))
    }

    private func card(at index: Int) -> ConversationPromptCard {
        scenarioRef == nil ? practiceCard(words[index]) : SpeakingScenarios.card(turns[index], mode: mode)
    }

    /// What was said before turn `index` of a role-play: each earlier turn's
    /// line from the other person and the reply the learner said back.
    private func earlierLines(before index: Int) -> [ShadowStepView.ChatLine] {
        guard index > 0 else { return [] }
        // Open questions: the questions asked so far and what the learner said.
        guard scenarioRef != nil else {
            return words.prefix(index).enumerated().flatMap { item -> [ShadowStepView.ChatLine] in
                let card = card(at: item.offset)
                let said = replies[item.offset]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                var lines = [ShadowStepView.ChatLine(id: "\(item.offset)-question", text: card.question, mine: false)]
                if !said.isEmpty { lines.append(ShadowStepView.ChatLine(id: "\(item.offset)-reply", text: said, mine: true)) }
                return lines
            }
        }
        return turns.prefix(index).enumerated().flatMap { item -> [ShadowStepView.ChatLine] in
            let card = SpeakingScenarios.card(item.element, mode: mode)
            let said = replies[item.offset]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let role = roleName(item.element)
            var lines: [ShadowStepView.ChatLine] = []
            if !shadowing, let reaction = reactions[item.offset] {
                lines.append(ShadowStepView.ChatLine(id: "\(item.offset)-reaction", text: reaction.reaction, mine: false, role: role))
            }
            lines.append(ShadowStepView.ChatLine(id: "\(item.offset)-partner", text: card.question, mine: false, role: role))
            lines.append(ShadowStepView.ChatLine(id: "\(item.offset)-reply", text: said.isEmpty || shadowing ? shadowSentence(card) : said, mine: true))
            return lines
        }
    }

    /// Who the other person is, in the learner's own language, in every step.
    private func roleName(_ turn: SpeakingScenarios.Turn) -> String { turn.role.own(mode) }

    /// The model sentence of a turn: its reply, or the opening of a long one.
    private func shadowSentence(_ card: ConversationPromptCard) -> String {
        ShadowingCheck.sentence(from: card.referenceAnswer, chinese: model.studyMode == .chinese)
    }

    @ViewBuilder
    private func prompt(at index: Int) -> some View {
        let card = card(at: index)
        // A role-play first says every reply after its model. Open questions
        // are answered in one's own words straight away, and the sample
        // answer stays behind its key.
        if shadowing, scenarioRef != nil {
            VStack(spacing: 16) {
                progressBar
                ShadowStepView(
                    sentence: shadowSentence(card),
                    translation: ShadowingCheck.sentence(from: card.referenceTranslation, chinese: model.studyMode != .chinese),
                    chinese: model.studyMode == .chinese,
                    partner: partner(at: index),
                    earlier: earlierLines(before: index),
                    nextTitle: index + 1 < count ? L.t("下一句", "Next") : L.t("換你演", "Act it"),
                    onDone: repeated
                )
                .id("shadow-\(index)")
            }
        } else {
            chatAnswerPage(at: index, card: card)
        }
    }

    private func partner(at index: Int) -> ShadowStepView.Partner {
        let card = SpeakingScenarios.card(turns[index], mode: mode)
        return ShadowStepView.Partner(role: roleName(turns[index]), line: card.question, gloss: card.questionGloss ?? "")
    }

    /// A line of a finished stage once more.
    @ViewBuilder
    private func redoSheet(_ index: Int) -> some View {
        if turns.indices.contains(index) {
            let card = SpeakingScenarios.card(turns[index], mode: mode)
            SpeakingAgainSheet(
                sentence: shadowSentence(card),
                translation: ShadowingCheck.sentence(from: card.referenceTranslation, chinese: model.studyMode != .chinese),
                chinese: model.studyMode == .chinese,
                partner: partner(at: index)
            ) { take in saidAgain(index, take: take) }
        }
    }

    /// UI tests of the turns alone, which have no step strip, keep the older bar.
    @ViewBuilder
    private var progressBar: some View {
        if !AppRuntime.speakingRoutine {
            let rounds = scenarioRef == nil ? 1 : 2
            let done = Double((shadowing || rounds == 1 ? 0 : count) + index) + (attempted ? 0.5 : 0)
            BuddyProgressBar(fraction: done / Double(max(1, count * rounds)),
                             tint: Palette.known, mood: attempted ? .happy : .thinking, hop: index)
        }
    }

    /// What the item is about, above the question: the word with its meaning,
    /// or who is speaking in a role-play and the chunk the turn teaches.
    @ViewBuilder
    private func header(at index: Int, card: ConversationPromptCard) -> some View {
        if scenarioRef == nil {
            let word = words[index]
            let face = model.face(word)
            VStack(alignment: .leading, spacing: 2) {
                Text(card.keyword).font(.display(.title3, weight: .bold)).foregroundStyle(Palette.accent)
                if !card.keywordPronunciation.isEmpty {
                    Text(card.keywordPronunciation).foregroundStyle(.secondary)
                }
                // Part of speech and meaning, so the word can be used right.
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    // The word's own part of speech (the face's label names the
                    // answer's language when learning Chinese).
                    if !word.partOfSpeech.isEmpty {
                        Text(word.partOfSpeech).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.accent.opacity(0.85))
                    }
                    Text(face.answer).font(.subheadline).foregroundStyle(.secondary)
                }
                .padding(.top, 2)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("speaking-keyword-meaning")
            }
        }
    }

    /// Something has been said or written for this item: the hint gives way.
    private var answeredHere: Bool { attempted || hasAnswer }
    private var hasAnswer: Bool { !coachAnswer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// Answering, as the chat itself, for role-plays and open questions alike.
    /// The conversation so far scrolls above, the other person's line comes in
    /// as the newest message with what to say under it, and the answer lands
    /// in the learner's own bubble; the keys stay in the bar at the bottom.
    /// Moving on adds the next lines below instead of turning a page.
    private func chatAnswerPage(at index: Int, card: ConversationPromptCard) -> some View {
        let examplesOnly = scenarioRef == nil && isExample(words[index])
        return VStack(spacing: 12) {
            progressBar
            // Open questions: the word to use stays in view above the chat,
            // clear of the fade at the chat's top edge.
            if scenarioRef == nil { wordChip(at: index, card: card) }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 14) {
                        ChatHistory(lines: earlierLines(before: index))
                        if partnerTyping {
                            ChatTypingBubble(role: scenarioRef == nil ? "" : roleName(turns[index]))
                                .transition(.opacity)
                                .accessibilityIdentifier("speaking-typing")
                        } else {
                        if let reaction = reactions[index] {
                            ReactionBubble(role: roleName(turns[index]), reaction: reaction)
                                .modifier(ChatRise(step: 0, from: 20))
                        }
                        TranslatableQuestion(
                            // Open questions show the cat's face beside the message instead of a name.
                            role: scenarioRef == nil ? nil : roleName(turns[index]),
                            question: card.question,
                            pinyin: model.studyMode == .chinese ? ChineseDisplay.readablePinyin(ChineseDisplay.sentencePinyin(card.question)) : "",
                            translation: card.questionGloss,
                            language: speakLanguage,
                            showsHint: !translationTried,
                            onTranslate: { translationTried = true }
                        )
                        .id("question-\(index)")
                        // What to answer, from the cat: in a word, and a word to use.
                        // Once there is an answer it goes, and the chat is just
                        // the question and the reply.
                        if !answeredHere {
                        HStack(alignment: .top, spacing: 8) {
                            if scenarioRef == nil {
                                // Open questions: the cat asked just above, so its face is not repeated.
                                Color.clear.frame(width: 40, height: 1)
                            } else {
                                Mascot(mood: .happy, size: 40)
                                    .accessibilityHidden(true)
                            }
                            VStack(alignment: .leading, spacing: 6) {
                                // A word with no question builds on its example: shown first, with its translation.
                                if examplesOnly, !card.referenceAnswer.isEmpty {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(card.referenceAnswer)
                                            .font(.body)
                                            .foregroundStyle(Palette.ink)
                                            .accessibilityIdentifier("speaking-reference-answer")
                                        if !card.referenceTranslation.isEmpty {
                                            Text(card.referenceTranslation)
                                                .font(.subheadline)
                                                .foregroundStyle(Palette.secondaryLabel)
                                                .accessibilityIdentifier("speaking-example-translation")
                                        }
                                    }
                                    .fixedSize(horizontal: false, vertical: true)
                                }
                                Text(card.questionSupport)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(Palette.ink)
                                    .fixedSize(horizontal: false, vertical: true)
                                // The hardest part of an open answer is its first words.
                                if scenarioRef == nil, !examplesOnly,
                                   let opener = SpeakingPractice.opener(of: card.referenceAnswer, chinese: model.studyMode == .chinese) {
                                    Text(L.t("可以這樣開頭：\(opener)", "You could start with: \(opener)"))
                                        .font(.subheadline)
                                        .foregroundStyle(Palette.accent)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .accessibilityIdentifier("speaking-opener")
                                }
                                if !card.keyword.isEmpty, !card.questionSupport.localizedCaseInsensitiveContains(card.keyword) {
                                    Label(L.t("試著用「\(card.keyword)」", "Try using \u{201C}\(card.keyword)\u{201D}"), systemImage: "lightbulb.fill")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(Palette.accent)
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            // A lighter note than the question itself, in either theme.
                            .background(Palette.accent.opacity(0.1), in: BubbleShape(tail: .leading))
                            .overlay { BubbleShape(tail: .leading).stroke(Palette.accent.opacity(0.25), lineWidth: 1) }
                            Spacer(minLength: 24)
                        }
                        .modifier(ChatRise(step: 1, from: 20))
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("speaking-support")
                        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .topLeading)))
                        }
                        if revealed, !examplesOnly, !card.referenceAnswer.isEmpty {
                            sampleBubble(card)
                                .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 12)))
                        }
                        answerPanel(at: index, card: card, examplesOnly: examplesOnly, proxy: proxy)
                            .modifier(ChatRise(step: 2, from: 28))
                            .id(coachContextID)
                        }
                    }
                    .padding(.top, 4)
                    .padding(.bottom, 12)
                }
                .defaultScrollAnchor(.bottom)
                .scrollDismissesKeyboard(.interactively)
                // A deep fade: earlier lines melt away under the steps
                // rather than being cut through mid-line.
                .softTopScrollEdge(48)
                .animation(reduceMotion ? nil : Motion.reveal, value: answeredHere)
                // A new question comes into view at the top, the chat so far
                // above it, rather than being pushed under the top edge by the
                // record key below it.
                .task(id: "\(index)-\(partnerTyping)") {
                    try? await Task.sleep(for: .milliseconds(350))
                    guard !Task.isCancelled else { return }
                    withAnimation(reduceMotion ? nil : Motion.reveal) { proxy.scrollTo("question-\(index)", anchor: .top) }
                }
                .onChange(of: revealed) { _, shown in
                    guard shown else { return }
                    withAnimation(reduceMotion ? nil : Motion.reveal) { proxy.scrollTo("sample", anchor: .center) }
                }
            }
            // Put away while typing, so the chat keeps the room above the
            // keyboard; it slides back when the keyboard goes.
            if !keyboardUp {
                answerDock(at: index, card: card, hasSample: !card.referenceAnswer.isEmpty && !examplesOnly)
                    .opacity(partnerTyping ? 0.35 : 1)
                    .allowsHitTesting(!partnerTyping)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? nil : Motion.reveal, value: keyboardUp)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboardUp = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardUp = false }
    }

    /// The bar under the chat: the record key with typing instead on its
    /// shoulder, a peek at the script (the sample answer) above it, Skip and Next.
    private func answerDock(at index: Int, card: ConversationPromptCard, hasSample: Bool) -> some View {
        let listener = composer.listener
        let live = listener.listening
        let again = hasAnswer || listener.hasRecording
        let owner = coachContextID
        let moveOn: () -> Void = {
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            withAnimation(reduceMotion ? nil : Motion.swap) { next() }
        }
        return SpeakingDock(
            listener: listener, again: again, micID: again && !live ? "coach-retake" : "coach-record",
            micDisabled: coachSession.isBusy,
            skip: DockKey(title: L.t("跳過", "Skip"), id: "speaking-skip", enabled: !attempted, action: moveOn),
            next: DockKey(title: index + 1 >= count ? L.seeResults : scenarioRef == nil ? L.nextQuestion : L.t("下一句", "Next"),
                          id: "speaking-next", icon: index + 1 < count ? "arrow.down" : nil, tint: Palette.known,
                          enabled: attempted && !listener.busy, action: moveOn),
            onMic: { if live { listener.stop() } else { composer.request(.record, for: owner) } },
            extra: {
                if hasSample {
                    Button {
                        withAnimation(reduceMotion ? nil : Motion.reveal) { revealed.toggle() }
                    } label: {
                        Label(revealed ? L.t("收起參考", "Hide sample") : scenarioRef != nil ? L.t("偷看台詞", "Peek at the line")
                              : attempted ? L.t("跟參考回答比一比", "Compare with a sample") : L.showSample,
                              systemImage: revealed ? "eye.slash" : "eye")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Palette.accent)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 34)
                            .background(Palette.accent.opacity(0.1), in: Capsule())
                            .contentTransition(.opacity)
                    }
                    .buttonStyle(SoftPressStyle())
                    .opacity(live ? 0 : 1)
                    .disabled(live)
                    .accessibilityIdentifier("speaking-show-reference")
                }
            },
            hint: {
                if live {
                    RecordingClock(listener: listener)
                } else if listener.state == .requesting {
                    HStack(spacing: 6) { ProgressView(); Text(L.t("準備中…", "Getting ready…")) }
                } else if listener.state == .finishing {
                    HStack(spacing: 6) { ProgressView(); Text(L.t("轉成文字中…", "Turning it into text…")) }
                } else if again {
                    Text(L.t("按一下再說一次", "Tap to say it again"))
                } else {
                    Text(L.t("按一下開始說，或點鍵盤打字", "Tap to speak, or the keyboard to type"))
                }
            },
            corner: {
                if !live {
                    DockCornerKey(icon: "keyboard", label: L.t("改用打字", "Type instead"), id: "coach-type-instead") {
                        composer.request(.type, for: owner)
                    }
                }
            }
        )
    }

    /// The sample reply, on the learner's side of the chat with a dashed edge:
    /// one way to say it, not something said.
    private func sampleBubble(_ card: ConversationPromptCard) -> some View {
        HStack(alignment: .bottom, spacing: 8) {
            Spacer(minLength: 40)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(L.sampleAnswer).font(.caption.weight(.semibold)).foregroundStyle(Palette.accent)
                    Spacer(minLength: 8)
                    SpeakButton(text: card.referenceAnswer, language: speakLanguage)
                        .accessibilityIdentifier("speaking-sample-listen")
                    SlowSpeakButton(text: card.referenceAnswer, language: speakLanguage)
                }
                Text(card.referenceAnswer).lineSpacing(3).accessibilityIdentifier("speaking-reference-answer")
                if !card.referenceTranslation.isEmpty {
                    Text(card.referenceTranslation).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background {
                BubbleShape(tail: .trailing)
                    .stroke(Palette.accent.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            }
        }
        .id("sample")
    }

    /// Open questions: the word to use with its meaning, small, at the top of the chat.
    private func wordChip(at index: Int, card: ConversationPromptCard) -> some View {
        HStack(alignment: .center, spacing: 10) {
            header(at: index, card: card)
            Spacer(minLength: 4)
            if attempted {
                Image(systemName: "checkmark.seal.fill")
                    .font(.title3)
                    .foregroundStyle(Palette.known)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.3).combined(with: .opacity))
                    .accessibilityLabel(L.t("已練習", "Practiced"))
            }
            SpeakButton(text: card.keyword, language: speakLanguage)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Palette.fill.opacity(0.6), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .modifier(PromptArrival())
        .id(index)
    }

    /// Recording, the notepad, checking and the follow-up, under the question.
    private func answerPanel(at index: Int, card: ConversationPromptCard, examplesOnly: Bool, proxy: ScrollViewProxy) -> some View {
        // What the keyword means, for the coach: in the learner's language for
        // learners of English, the English for learners of Chinese.
        let meaning: String
        if scenarioRef != nil {
            meaning = turns[index].key.own(mode)
        } else {
            let word = words[index]
            let zh = examplesOnly ? ChineseDisplay.conciseMeaning(word.meaningZh)
                : (SpeakingPractice.entry(for: word)?.keywordZh ?? ChineseDisplay.conciseMeaning(word.meaningZh))
            meaning = model.studyMode == .english ? zh : word.word
        }
        let contextID = coachContextID
        // Ignore a late keyboard commit from a question already left.
        let draft = Binding<String>(
            get: { contextID == coachContextID ? coachAnswer : "" },
            set: { if contextID == coachContextID { coachAnswer = $0 } }
        )
        return SpeakingAnswerPanel(
            request: SpeakingCoach.Request(
                keyword: card.keyword,
                meaning: meaning,
                question: card.question,
                context: examplesOnly ? card.referenceAnswer : "",
                answer: "",
                mode: mode
            ),
            answer: draft,
            needsTranscriptReview: Binding(
                get: { contextID == coachContextID && coachTranscriptNeedsReview },
                set: { if contextID == coachContextID { coachTranscriptNeedsReview = $0 } }
            ),
            session: coachSession,
            composer: composer,
            contextID: contextID,
            scrollTo: { id in withAnimation(reduceMotion ? nil : Motion.reveal) { proxy.scrollTo(id, anchor: .top) } },
            onAttempt: {
                guard contextID == coachContextID, !attempted else { return }
                withAnimation(reduceMotion ? nil : Motion.pop) { attempted = true }
            }
        )
    }

    /// A line was repeated (or skipped): on to the next, and after the last
    /// one the conversation is acted out from the top.
    private func repeated(_ take: ShadowStepView.Take) {
        guard historyOwnerKey == model.speakingHistoryOwnerKey else { start(); return }
        guard shadowing, index < count else { return }
        takes[index] = take
        // Saying a line well is practice; its turn is not counted again when acted.
        if take.said, said.insert(index).inserted { countPractice(true) }
        withAnimation(reduceMotion ? nil : Motion.reveal) {
            if index + 1 < count {
                index += 1
            } else {
                shadowing = false
                index = 0
            }
        }
        if !shadowing {
            Usage.log("speaking_step", SpeakingStep.shadow.name)
            notice = NoticeContent(title: L.t("換你演一遍", "Now act it out"),
                                   detail: L.t("這次不看稿，照提示用自己的話說。", "No script this time: follow the hints, in your own words."),
                                   icon: "theatermasks.fill", tint: TodayView.speakingTint, identifier: "speaking-act-banner")
        }
        savePlace()
    }

    private func next() {
        guard historyOwnerKey == model.speakingHistoryOwnerKey else { start(); return }
        guard index < count else { return }
        // Answering is the practice; skipping is not. A line said well when
        // repeating has counted already.
        if !said.contains(index) { countPractice(attempted) }
        // Word practice: the word itself said in the answer counts as a review
        // of it (read before the answer is cleared below).
        if scenarioRef == nil, attempted, usedPracticeWord(words[index]) {
            model.creditWordUse(words[index].id)
        }
        let answer = attempted ? coachAnswer.trimmingCharacters(in: .whitespacesAndNewlines) : ""
        if attempted { answeredTurns.insert(index) }
        if !answer.isEmpty { replies[index] = answer }
        clearCoach()
        if scenarioRef == nil { model.noteSpeakingPractised(words[index].id) }
        attempted = false
        revealed = false
        index += 1
        if index >= count {
            finishStage()
        } else if scenarioRef != nil {
            savePlace()
            partnerAnswers(answer)
        }
    }

    private func countPractice(_ completed: Bool) { model.recordSpeaking(completed: completed) }

    /// How the stage went so far. Word speaking has no model sentence to say:
    /// each answer counts for both, so every question answered still earns
    /// three stars.
    private var result: SpeakingPath.Result {
        SpeakingPath.Result(words: count, shadowed: scenarioRef == nil ? answered : said.count, answered: answered)
    }

    private func finishStage() {
        if let key = stageKey, model.speakingResume?.stage == key { model.speakingResume = nil }
        let result = result
        model.finishSpeakingStage(stageKey, result: result)
        stageResult = result
        Usage.log("speaking_step", scenarioRef == nil ? "questions_done" : SpeakingStep.answer.name)
        // A cleared stage ends with one of today's words.
        if AppRuntime.speakingRoutine, scenarioRef != nil, result.cleared {
            wordChoices = model.todaysWordChoices()
        }
    }

    /// A line of the finished stage was said again: one said well now counts,
    /// and may bring another star.
    private func saidAgain(_ index: Int, take: ShadowStepView.Take) {
        redo = nil
        guard historyOwnerKey == model.speakingHistoryOwnerKey else { return }
        if take.said || !said.contains(index) { takes[index] = take }
        guard take.said, said.insert(index).inserted else { return }
        if !answeredTurns.contains(index) { countPractice(true) }
        let result = result
        if result.stars != stageResult?.stars { starsLanded = false }
        withAnimation(reduceMotion ? nil : Motion.reveal) { stageResult = result }
        model.finishSpeakingStage(stageKey, result: result)
        Usage.log("speaking_step", "again")
    }

    // MARK: The other person's turn

    /// While acting, the other person types for a moment before their next
    /// line, like someone who heard the answer. With Premium's online AI they
    /// also say something to it; the script goes on whether that comes or not.
    private func partnerAnswers(_ answer: String) {
        typingTask?.cancel()
        guard !AppRuntime.uiTesting else { return }
        let run = runID, turn = index
        partnerTyping = true
        typingTask = Task {
            let asked = ContinuousClock.now
            let reaction = await reaction(to: answer, before: turn)
            let left = ShadowStepView.typingPause - (ContinuousClock.now - asked)
            if left > .zero, !reduceMotion { try? await Task.sleep(for: left) }
            guard !Task.isCancelled, run == runID, index == turn else { return }
            withAnimation(reduceMotion ? nil : Motion.card) {
                if let reaction { reactions[turn] = reaction }
                partnerTyping = false
            }
        }
    }

    /// A short remark to what the learner said, leading into the line at
    /// `turn`; nil without Premium, or when it does not come in time.
    private func reaction(to answer: String, before turn: Int) async -> CloudAI.Reaction? {
        guard !answer.isEmpty, !reactionsUnsupported, turn > 0, turns.indices.contains(turn),
              IntelligenceSettings.shared.coachAllowed, CloudAssistant.shared.reactionsReady else { return nil }
        let input: [String: JSONValue] = [
            "mode": .string(mode.rawValue),
            "scene": .string(SpeakingScenarios.stage(scenarioRef ?? SpeakingScenarios.path[0])?.title.en ?? ""),
            "role": .string(turns[turn].role.en),
            "line": .string(turns[turn - 1].partner.practised(mode)),
            "answer": .string(String(answer.prefix(SpeakingCoach.maximumAnswerCharacters))),
            "next": .string(turns[turn].partner.practised(mode)),
        ]
        let request = Task { try await CloudAssistant.shared.run(.react, input, as: CloudAI.Reaction.self) }
        let limit = Task {
            do { try await Task.sleep(for: .seconds(4.5)) } catch { return }
            request.cancel()
        }
        defer { limit.cancel() }
        do {
            let reply = try await withTaskCancellationHandler { try await request.value } onCancel: { request.cancel() }
            return reply.cleaned(mode: mode)
        } catch {
            if (error as? CloudAI.Failure) == .invalidInput { reactionsUnsupported = true }
            return nil
        }
    }

    /// WordCat Next: where a scenario stage is, for its step chips; nil for
    /// word practice.
    private var routineStep: SpeakingStep? {
        guard AppRuntime.speakingRoutine, started, scenarioRef != nil, count > 0 else { return nil }
        if !listened { return .listen }
        if index < count { return shadowing ? .shadow : .answer }
        return wordChoices.isEmpty ? .done : .useWord
    }

    /// The stage's whole conversation, for the listening step: each line from
    /// the other person, then the reply.
    private var listenLines: [SpeakingListenView.Line] {
        let gloss = model.studyMode != .chinese
        return turns.enumerated().flatMap { item -> [SpeakingListenView.Line] in
            let card = SpeakingScenarios.card(item.element, mode: mode)
            return [SpeakingListenView.Line(id: item.offset * 2, text: card.question, gloss: card.questionGloss ?? "", mine: false,
                                            role: roleName(item.element)),
                    SpeakingListenView.Line(id: item.offset * 2 + 1, text: shadowSentence(card),
                                            gloss: ShadowingCheck.sentence(from: card.referenceTranslation, chinese: gloss), mine: true,
                                            role: L.t("我", "Me"))]
        }
    }

    /// The scenario's name, for "say it at the café".
    private var scenarioPlace: String {
        guard let ref = scenarioRef, let scenario = SpeakingScenarios.scenario(ref) else { return "" }
        return L.t(scenario.title.zh, scenario.title.en)
    }

    private var finished: some View {
        let result = stageResult ?? SpeakingPath.Result(words: count, answered: answered)
        let path = model.speakingPath
        // The same streak as the flame on Today and today's stamp.
        let streak = model.progress.streak
        let ref = scenarioRef
        // The stage that finishes the day leads to its stamp, not to another stage.
        let wrapsUpTheDay = result.cleared && ref != nil && model.dayCompleteDue
        return VStack(spacing: 12) {
            ScrollView {
                VStack(spacing: 16) {
                    Mascot(mood: result.cleared ? .cheer : .encourage, size: 88, hop: finishedBounce)
                        .popIn()
                        .padding(.top, 12)
                    VStack(spacing: 4) {
                        Text(!result.cleared ? L.t("這關還沒過", "Not cleared yet")
                             : ref.map { L.t("第 \(SpeakingScenarios.number($0)) 關過關！", "Stage \(SpeakingScenarios.number($0)) cleared!") }
                             ?? L.t("開放式問答完成！", "Open questions done!"))
                            .font(.display(.title, weight: .bold))
                            .accessibilityIdentifier("speaking-stage-result")
                        if ref != nil {
                            Text(stageCaption).font(.subheadline).foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                    }
                    .entrance(1)
                    // Another star earned in the review lands like the first ones.
                    StageStars(count: result.stars) { starsLanded = true }
                        .id(result.stars)
                        .entrance(2)
                    if result.cleared {
                        if let ref { StagePathView(current: ref, progress: path).entrance(3) }
                        Label(streak < 1 ? L.t("今天的口說完成", "Today's speaking done")
                              : path.clearedToday(model.today)
                              ? L.t("今天的口說完成 · 連續 \(streak) 天", "Today's speaking done · \(streak)-day streak")
                              : L.t("連續 \(streak) 天", "\(streak)-day streak"),
                              systemImage: "flame.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Palette.accent)
                            .symbolEffect(.bounce, value: starsLanded)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Palette.accent.opacity(0.12), in: Capsule())
                            .entrance(4)
                            .accessibilityIdentifier("speaking-streak")
                        Text(starHint(result)).font(.footnote).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .entrance(5)
                    } else {
                        CatVerdict(text: CatQuips.speakingDone(answered: 0), mood: .smug)
                            .entrance(3)
                    }
                    SpeakingReview(lines: reviewLines, language: speakLanguage,
                                   onAgain: ref == nil ? nil : { redo = RedoLine(id: $0) })
                        .entrance(6)
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, 12)
            }
            VStack(spacing: 12) {
                if wrapsUpTheDay {
                    Button { dismiss() } label: {
                        Text(L.done).font(.headline).frame(maxWidth: .infinity)
                    }
                    .prominentAction()
                    .accessibilityIdentifier("speaking-done")
                }
                let nextButton = Button {
                    // Next on the path; the same stage again when not cleared;
                    // another set of words in word practice.
                    let again: Source? = ref == nil ? .words : result.cleared ? nil : source
                    withAnimation(reduceMotion ? nil : Motion.reveal) { start(again) }
                } label: {
                    Text(ref == nil ? L.nextSession
                         : result.cleared ? (wrapsUpTheDay ? L.t("再一關", "One more stage") : L.t("下一關", "Next stage"))
                         : L.t("再試一次", "Try again"))
                        .font(.headline).frame(maxWidth: .infinity)
                }
                .accessibilityIdentifier("speaking-again")
                if wrapsUpTheDay {
                    nextButton.secondaryAction()
                } else {
                    nextButton.prominentAction()
                    Button { dismiss() } label: {
                        Text(result.cleared ? L.t("今天先到這裡", "That's it for today") : L.done)
                            .font(.headline).frame(maxWidth: .infinity)
                    }
                    .secondaryAction()
                }
            }
        }
        .overlay(alignment: .top) {
            // WordCat Next: every cleared stage earns a shower of paper once the
            // stars are down; three stars, a shower of gold.
            if !reduceMotion, result.cleared, starsLanded {
                ConfettiBurst(colors: result.stars == 3 ? ConfettiBurst.gold : ConfettiBurst.paper)
                    .allowsHitTesting(false)
            }
        }
        .soundEffect(trigger: starsLanded) { (_: Bool, landed: Bool) -> SoundEffect? in landed && result.cleared ? .complete : nil }
        .sensoryFeedback(trigger: starsLanded) { (_: Bool, landed: Bool) -> SensoryFeedback? in
            // A stage not cleared lands with a duller knock than a cleared one.
            guard landed, model.settings.hapticsEnabled ?? true else { return nil }
            return result.cleared ? SensoryFeedback.success : SensoryFeedback.warning
        }
        .task {
            try? await Task.sleep(for: .milliseconds(450))
            if !reduceMotion { finishedBounce += 1 }
        }
    }

    /// The stage's sentences with how each went; open questions, with what was answered.
    private var reviewLines: [SpeakingReview.Line] {
        (0..<count).map { index in
            let card = card(at: index)
            let reply = replies[index] ?? ""
            guard scenarioRef != nil else {
                return SpeakingReview.Line(id: index, text: card.question, gloss: card.questionGloss ?? "",
                                           mark: answeredTurns.contains(index) ? .said : .skipped, reply: reply,
                                           sample: isExample(words[index]) ? "" : card.referenceAnswer)
            }
            let missed = takes[index]?.missed ?? []
            return SpeakingReview.Line(id: index, text: shadowSentence(card),
                                       gloss: ShadowingCheck.sentence(from: card.referenceTranslation, chinese: model.studyMode != .chinese),
                                       mark: said.contains(index) ? .said : missed.isEmpty ? .skipped : .again,
                                       missed: missed, reply: reply)
        }
    }

    /// How the stars missing from this stage are earned.
    private func starHint(_ result: SpeakingPath.Result) -> String {
        if result.stars == 3 { return L.t("滿分三顆星！", "All three stars!") }
        // An open question has no line to say after someone; the answers are all there is.
        if scenarioRef == nil { return L.t("每題都開口回答，就有三顆星。", "Answer every question for all three stars.") }
        if result.shadowed < result.words {
            return L.t("每句都跟讀成功，可以多拿一顆星。\n沒說好的，在下面再說一次就算。", "Say every line well for another star.\nSay the missed ones again below and they count.")
        }
        return L.t("每題都開口回答，可以多拿一顆星。", "Answer every question for another star.")
    }
}

/// How long the take is, and how to end it.
private struct RecordingClock: View {
    let listener: LiveListener

    var body: some View {
        HStack(spacing: 6) {
            Text("\(Int(listener.seconds)) / 60 \(L.t("秒", "s"))")
                .monospacedDigit()
                .accessibilityIdentifier("coach-recording-duration")
            Text(L.t("說完再按一下", "Tap again when you're done"))
        }
    }
}

/// What the other person says to the learner's own answer, before going on
/// with their next line. Tapping it shows the translation.
private struct ReactionBubble: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var role: String
    var reaction: CloudAI.Reaction
    @State private var translated = false

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            RoleAvatar(name: role)
            VStack(alignment: .leading, spacing: 4) {
                Text(reaction.reaction).font(.title3.weight(.semibold))
                    .accessibilityIdentifier("speaking-reaction")
                if translated, !reaction.translation.isEmpty {
                    Text(reaction.translation).font(.subheadline).foregroundStyle(Palette.accent)
                        .transition(.opacity)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Palette.fill, in: BubbleShape(tail: .leading))
            .contentShape(Rectangle())
            .onTapGesture { withAnimation(reduceMotion ? nil : Motion.reveal) { translated.toggle() } }
            Spacer(minLength: 24)
        }
    }
}

/// Slides a question's card in from the side. It never starts fully
/// transparent, so it stays readable to VoiceOver while it moves.
private struct PromptArrival: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var delay: Double = 0
    @State private var arrived = false

    func body(content: Content) -> some View {
        let settled = arrived || reduceMotion
        return content
            .opacity(settled ? 1 : 0.3)
            .offset(x: settled ? 0 : 28)
            .onAppear {
                guard !arrived, !reduceMotion else { return }
                withAnimation(Motion.swap.delay(delay)) { arrived = true }
            }
    }
}

/// The question, which turns over into the learner's own language when
/// tapped (and back on a second tap). Until the learner has tried it once in
/// a practice, a small tapping hand under the question shows how.
private struct TranslatableQuestion: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Who asks in a role-play, with their face beside the message and their
    /// name in small type; nil where the cat asks.
    var role: String? = nil
    let question: String
    /// Shown under the question for learners of Chinese.
    let pinyin: String
    let translation: String?
    let language: String
    let showsHint: Bool
    let onTranslate: () -> Void

    @State private var translated = false

    private var canTranslate: Bool { !(translation ?? "").isEmpty }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            if let role {
                RoleAvatar(name: role)
            } else {
                Mascot(mood: .happy, size: 40)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 6) {
                if let role {
                    Text(role).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        .accessibilityIdentifier("speaking-role")
                }
                ZStack(alignment: .topLeading) {
                    if translated, let translation {
                        Text(translation).font(.title3.weight(.semibold)).lineSpacing(3)
                            .foregroundStyle(Palette.accent)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityIdentifier("speaking-question-gloss")
                            .accessibilityAction(named: L.t("看原文", "Show the original")) { toggle() }
                            .transition(flip(from: -90))
                    } else {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(question).font(.title3.weight(.semibold)).lineSpacing(3)
                                .accessibilityIdentifier("speaking-question")
                                .accessibilityAction(named: L.t("看中文翻譯", "Show in English")) { toggle() }
                            if !pinyin.isEmpty {
                                Text(pinyin).font(.subheadline).foregroundStyle(.secondary)
                                    .accessibilityIdentifier("speaking-question-pinyin")
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .transition(flip(from: -90))
                    }
                }
                // Hear it, slowly too, and see it translated: small keys inside the message.
                HStack(spacing: 4) {
                    SpeakButton(text: question, language: language)
                        .accessibilityIdentifier("speaking-question-listen")
                    SlowSpeakButton(text: question, language: language)
                    if canTranslate { translateKey }
                }
                .padding(.top, 2)
            }
            // The question is what the other person says: a chat bubble on the left.
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(Palette.fill, in: BubbleShape(tail: .leading))
            .contentShape(Rectangle())
            .onTapGesture { toggle() }
            Spacer(minLength: 24)
        }
        .sensoryFeedback(.selection, trigger: translated) { _, _ in model.settings.hapticsEnabled ?? true }
    }

    private var hintVisible: Bool { showsHint && canTranslate && !translated }

    /// Translation on a key beside the question. Until it has been used in a
    /// practice, a hand taps it over and over to show what it does.
    private var translateKey: some View {
        Button { toggle() } label: {
            Image(systemName: translated ? "character.bubble.fill" : "character.bubble")
                .font(.title3)
                .foregroundStyle(Palette.accent)
                .frame(width: 36, height: 36)
                .background {
                    if hintVisible {
                        Circle().fill(Palette.accent.opacity(0.14))
                            .phaseAnimator(reduceMotion ? [1.0] : [0.85, 1.2]) { ring, scale in
                                ring.scaleEffect(scale)
                            } animation: { _ in .easeInOut(duration: 0.9) }
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if hintVisible {
                        Image(systemName: "hand.tap.fill")
                            .font(.footnote)
                            .foregroundStyle(Palette.accent)
                            .phaseAnimator(reduceMotion ? [false] : [false, true, false]) { hand, pressed in
                                hand.scaleEffect(pressed ? 0.8 : 1).offset(x: 8, y: pressed ? 8 : 10)
                            } animation: { pressed in pressed ? .easeIn(duration: 0.18) : .spring(duration: 0.5) }
                            .transition(.opacity)
                    }
                }
        }
        .buttonStyle(SoftPressStyle())
        .accessibilityLabel(translated ? L.t("看原文", "Show the original") : L.t("看中文翻譯", "Show in English"))
        .accessibilityIdentifier("speaking-translate")
    }

    private func toggle() {
        guard canTranslate else { return }
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.45, bounce: 0.2)) {
            translated.toggle()
        }
        if translated { onTranslate() }
    }

    /// The face turns over like a card, both ways in the same direction; a
    /// plain fade with Reduce Motion.
    private func flip(from angle: Double) -> AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .modifier(active: QuestionFlip(angle: angle), identity: QuestionFlip(angle: 0))
                .animation(.easeOut(duration: 0.2).delay(0.16)),
            removal: .modifier(active: QuestionFlip(angle: -angle), identity: QuestionFlip(angle: 0))
                .animation(.easeIn(duration: 0.16))
        )
    }
}

/// Turns a face about the horizontal axis, fading it as it goes edge-on.
private struct QuestionFlip: ViewModifier, Animatable {
    var angle: Double
    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func body(content: Content) -> some View {
        content
            .rotation3DEffect(.degrees(angle), axis: (x: 1, y: 0, z: 0), perspective: 0.4)
            .opacity(max(0, 1 - abs(angle) / 90))
    }
}
