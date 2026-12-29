import SwiftUI
import Word7000Core

/// Full-screen flash cards. Tap the card (or the button) to see the answer,
/// then grade it; swiping right or left does the same. The eye toggle in the
/// toolbar skips the tap and opens every card with its answer showing.
struct StudySessionView: View {
    @Environment(AppModel.self) private var model
    @Environment(AccountModel.self) private var account
    @Environment(\.appStyle) private var appStyle
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var startQuiz: () -> Void

    @State private var revealed = false
    @State private var dragOffset: CGFloat = 0
    @State private var feedback = 0
    @State private var phase: CardPhase = .idle
    @State private var cardOpacity = 1.0
    /// The next card grows to full size as it takes the top of the stack.
    @State private var cardScale = 1.0
    @State private var armed = false
    @State private var cardWidth: CGFloat = 340
    @State private var lifetime = UUID()
    @State private var visible = true
    /// The daily goal was reached during this visit, not before it.
    @State private var reachedGoalHere = false
    @State private var goalNotice: NoticeContent?
    /// How the companion on the progress bar feels about the last card.
    @State private var buddyMood: Mascot.Mood = .thinking
    @State private var buddyHop = 0
    @State private var buddyRemark: String?
    /// Where the cat's lines come from this session (gathered once).
    @State private var catLines = CatLineSource.none
    /// A word that has now slipped three times or more, with how to remember it.
    @State private var stuck: WordEntry?
    /// When the card just swiped comes back (明天見, 3 天後見), shown for a
    /// moment so the spacing of reviews can be seen; `comeBackTick` restarts it.
    @State private var comeBack: (text: String, known: Bool)?
    @State private var comeBackTick = 0
    /// How far the card's corner has lifted by itself, the answer soaking
    /// through, until the learner has tapped a card once (or it has been shown
    /// on five cards).
    @State private var lift: CGFloat = 0

    /// Cards whose speaker was tapped this round, and whether the offer to
    /// read every card aloud, made after three of them, is showing.
    @State private var spoken: Set<String> = []
    @State private var offersReading = false

    private enum CardPhase { case idle, dragging, leaving, arriving }
    private var committing: Bool { phase == .leaving || phase == .arriving }
    private var threshold: CGFloat { min(110, cardWidth * 0.28) }
    private var autoReveal: Bool { model.settings.studyAutoReveal ?? false }
    /// Learning Chinese, the pinyin can wait for the answer, to practise
    /// reading the characters; learning English, the pronunciation always shows.
    private var pinyinFirst: Bool { model.studyMode != .chinese || (model.settings.studyShowPinyin ?? true) }
    private var showsAnswer: Bool { revealed || autoReveal }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if let session = model.studySession {
                    if session.total == 0 {
                        MascotMessage(mood: .cheer, title: L.nothingToStudy, text: L.nothingToStudyText)
                    } else if session.isComplete {
                        // WordCat Next: today's words go on to spot checks
                        // before the summary.
                        if let routine = model.activeRoutine, routine.step != .done {
                            RoutineChecksView(routine: routine)
                        } else if let routine = model.activeRoutine {
                            RoutineSummaryView(routine: routine, reachedGoal: reachedGoalHere, done: { dismiss() },
                                               again: { model.startStudySession() })
                        } else if session.warmUp == true {
                            WarmUpSummary(session: session, done: { dismiss() }, goOn: { model.startStudySession() })
                        } else {
                            SessionSummary(session: session, reachedGoal: reachedGoalHere, done: { dismiss() },
                                           again: { model.startStudySession() }, startQuiz: startQuiz)
                        }
                    } else if let cardId = session.currentCardId, let word = model.word(id: cardId) {
                        if let routine = model.activeRoutine {
                            // One bar: the routine's steps, the cat riding the cards' part.
                            RoutineStepStrip(routine: routine, flipped: (session.done, session.total),
                                             rider: .init(mood: buddyMood, hop: buddyHop, remark: buddyRemark))
                        } else {
                            BuddyProgressBar(fraction: Double(session.done) / Double(max(1, session.total)),
                                             mood: buddyMood, hop: buddyHop, remark: buddyRemark)
                        }
                        GeometryReader { proxy in
                            ZStack {
                                // The cards still to come, a pile that thins as they go.
                                pile(left: session.total - session.done)
                                card(word: word)
                                    .onAppear {
                                        cardWidth = proxy.size.width
                                        enterCard()
                                        speakIfAutomatic(word)
                                        // Its example is on the phone by the time the card is turned.
                                        let face = model.face(word)
                                        if model.settings.speech?.appVoices ?? true {
                                            VoiceLibrary.shared.prepare(face.examplePrimary, language: face.speakLanguage)
                                        }
                                        // Every card opens with its answer: straight to the swipe.
                                        if autoReveal { showHowToSwipe() }
                                    }
                                    .onChange(of: proxy.size.width) { _, value in cardWidth = value }
                                    .task(id: showsAnswer) { await inviteTap() }
                                    .id("\(word.id)-\(session.index)")
                            }
                            .overlay(alignment: .bottom) {
                                if let comeBack {
                                    Label(comeBack.text, systemImage: comeBack.known ? "calendar" : "arrow.counterclockwise")
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(comeBack.known ? Palette.knownText : Palette.reviewText)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 7)
                                        .background(Palette.surface, in: Capsule())
                                        .overlay(Capsule().strokeBorder((comeBack.known ? Palette.known : Palette.review).opacity(0.45), lineWidth: 1.5))
                                        .padding(.bottom, 12)
                                        .transition(reduceMotion ? .opacity : .scale(scale: 0.7).combined(with: .opacity))
                                        .allowsHitTesting(false)
                                        .accessibilityIdentifier("study-comes-back")
                                }
                            }
                            .overlay(alignment: .topTrailing) {
                                if offersReading {
                                    ReadAloudOffer { yes in answerReadingOffer(yes) }
                                        // Slides out from under the speaker.
                                        .padding(.top, 74)
                                        .padding(.trailing, 14)
                                        .transition(reduceMotion ? .opacity : .scale(scale: 0.3, anchor: .topTrailing).combined(with: .opacity))
                                }
                            }
                            .task(id: comeBackTick) {
                                guard comeBackTick > 0 else { return }
                                try? await Task.sleep(for: .seconds(1.4))
                                guard !Task.isCancelled else { return }
                                withAnimation(reduceMotion ? nil : Motion.reveal) { comeBack = nil }
                            }
                        }
                        if let stuck {
                            StuckWordTip(word: stuck) {
                                withAnimation(reduceMotion ? nil : Motion.reveal) { self.stuck = nil }
                            }
                            .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                        }
                        controls
                            .disabled(committing)
                    }
                }
            }
            .padding(.horizontal, Metrics.gutter)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background { AmbientBackground(tint: model.goalDone ? Palette.known : Palette.accent) }
            // No set to show (the data was swapped underneath, e.g. a sign-in):
            // close instead of leaving an empty page.
            .task(id: model.studySession == nil) {
                guard model.studySession == nil else { return }
                try? await Task.sleep(for: .milliseconds(400))
                if model.studySession == nil { dismiss() }
            }
            .notice($goalNotice)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel(L.close)
                        .accessibilityIdentifier("study-close")
                }
                ToolbarItem(placement: .principal) {
                    if let session = model.studySession, !session.isComplete, session.total > 0 {
                        VStack(spacing: 0) {
                            // Today's words count their cards on the step strip instead.
                            if model.activeRoutine == nil {
                                Text(L.cardCount(done: session.done, total: session.total))
                                    .font(.display(.headline, weight: .semibold))
                                    .monospacedDigit()
                                    .contentTransition(.numericText(value: Double(session.done)))
                                    .animation(reduceMotion ? nil : Motion.swap, value: session.done)
                                    .accessibilityIdentifier("study-position")
                            }
                            // A guest is reminded, quietly, that none of this is kept.
                            if account.configured, !account.isPermanent {
                                Text(L.t("訪客 · 不會保存", "Guest · not kept"))
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(Palette.reviewText)
                                    .accessibilityIdentifier("study-guest")
                            }
                        }
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                  // The spot checks and their summary have no cards to show or undo.
                  if !(model.studySession?.isComplete == true && model.activeRoutine != nil) {
                    if model.studyMode == .chinese {
                        // Three small icons fit beside the count on every
                        // iPhone; the labels stay for VoiceOver.
                        Toggle(isOn: Binding(
                            get: { pinyinFirst },
                            set: { on in withAnimation(reduceMotion ? nil : Motion.reveal) { model.settings.studyShowPinyin = on } }
                        )) {
                            Label(L.showPinyin, systemImage: "character.phonetic")
                        }
                        .toggleStyle(.button)
                        .accessibilityHint(L.showPinyinHint)
                        .accessibilityIdentifier("study-pinyin")
                    }
                    Toggle(isOn: Binding(
                        get: { autoReveal },
                        set: { on in withAnimation(reduceMotion ? nil : Motion.turn) { model.settings.studyAutoReveal = on } }
                    )) {
                        Label(L.autoReveal, systemImage: autoReveal ? "eye" : "eye.slash")
                    }
                    .toggleStyle(.button)
                    .accessibilityHint(L.autoRevealHint)
                    .accessibilityIdentifier("study-auto-reveal")
                    Button { model.undoStudyGrade() } label: { Image(systemName: "arrow.uturn.backward") }
                        .disabled(!model.canUndoStudy || committing)
                        .accessibilityLabel(L.undo)
                        .accessibilityIdentifier("study-undo")
                  }
                }
            }
        }
        .onAppear {
            visible = true
            // A swipe still under way when the screen last closed never finished.
            if phase != .idle { settleCard() }
            model.ensureStudySession()
            catLines = model.catLines
            // Screenshot tests: the tip that turns up on a word's third slip.
            if AppRuntime.catShowcase, stuck == nil, let id = model.studySession?.currentCardId, let word = model.word(id: id) {
                stuck = word
            }
        }
        .onDisappear { visible = false; lifetime = UUID(); Speaker.shared.stop(); model.saveNow() }
        // A swipe takes well under a second; one still locking the keys after
        // that lost its animation's ending, so the card is put back.
        .task(id: committing) {
            guard committing else { return }
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled, committing else { return }
            settleCard()
        }
        .onChange(of: model.studySession?.index) { _, index in
            if !committing { revealed = false; dragOffset = 0; armed = false }
            // A fresh set starts at the first card.
            if index == 0 { reachedGoalHere = false; spoken = [] }
        }
        .onChange(of: model.goalDone) { was, now in
            guard !was, now, visible else { return }
            reachedGoalHere = true
            // The summary celebrates on its own when the set ends here.
            guard model.studySession?.isComplete == false else { return }
            goalNotice = NoticeContent(title: L.goalReachedBanner, icon: "checkmark.seal.fill",
                                       tint: Palette.known, identifier: "study-goal-banner")
        }
        .sensoryFeedback(.success, trigger: reachedGoalHere) { _, new in new && (model.settings.hapticsEnabled ?? true) }
        .sensoryFeedback(.impact(weight: .medium), trigger: feedback) { _, _ in model.settings.hapticsEnabled ?? true }
        .sensoryFeedback(.impact(weight: .light), trigger: armed) { _, new in new && (model.settings.hapticsEnabled ?? true) }
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.55), trigger: revealed) { _, new in new && (model.settings.hapticsEnabled ?? true) }
        .catTip(.study, shownByItself: true)
    }

    /// How far the card has been dragged toward a verdict, 0 to 1.
    private var dragProgress: Double {
        guard phase == .dragging || phase == .leaving else { return 0 }
        return min(1, Double(abs(dragOffset) / max(threshold, 1)))
    }

    /// The next card peeking out from under this one, rising toward the top
    /// as it is swiped away, and more sheets under it while there are many.
    @ViewBuilder private func pile(left: Int) -> some View {
        if left > 9 { sheet(.sage, tilt: -2.6, inset: 0.9, drop: 15, fade: 0.3) }
        if left > 4 { sheet(.ivory, tilt: -1.4, inset: 0.93, drop: 12, fade: 0.4) }
        if left > 1 {
            sheet(.graph, tilt: 2.2 - 1.5 * dragProgress, inset: 0.92 + 0.05 * dragProgress, drop: 9 - 5 * dragProgress, fade: 0.55 + 0.3 * dragProgress)
        }
    }

    private func sheet(_ paper: PaperKind, tilt: Double, inset: CGFloat, drop: CGFloat, fade: Double) -> some View {
        Group {
            if appStyle == .collage {
                PaperSurface(kind: paper)
                    .overlay { Rectangle().strokeBorder(Collage.ink.opacity(0.08), lineWidth: 1) }
                    .rotationEffect(.degrees(tilt))
            } else {
                RoundedRectangle(cornerRadius: Metrics.wordCardRadius, style: .continuous)
                    .fill(Palette.surface.opacity(fade))
            }
        }
        .scaleEffect(x: inset, y: 1, anchor: .bottom)
        .offset(y: drop)
        .accessibilityHidden(true)
    }

    /// One side of the card: the word alone, or the word with its answer.
    private func side(_ word: WordEntry, showsAnswer: Bool) -> some View {
        let progress = model.progress(for: word.id)
        let face = model.face(word)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Spacer()
                Button { model.toggleFavorite(word.id) } label: {
                    Image(systemName: progress.favorite ? "star.fill" : "star")
                        .font(.title3)
                        .foregroundStyle(progress.favorite ? Palette.reviewText : Palette.secondaryLabel)
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.bounce, value: reduceMotion ? false : progress.favorite)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(SoftPressStyle())
                .sensoryFeedback(.impact(weight: .light), trigger: progress.favorite) { _, _ in model.settings.hapticsEnabled ?? true }
                .accessibilityLabel(progress.favorite ? L.unfavoriteWord : L.favoriteWord)
                SpeakButton(text: face.speakText, language: face.speakLanguage) { noteSpoken(word.id) }
            }

            GeometryReader { area in
                ScrollView {
                    VStack(spacing: 28) {
                        VStack(spacing: 10) {
                            HeadWord(text: face.prompt)
                                .accessibilityIdentifier("study-prompt")
                            if !face.promptDetail.isEmpty, pinyinFirst || showsAnswer {
                                Text(face.promptDetail).font(.title2).foregroundStyle(.secondary)
                                    .transition(.opacity)
                                    .accessibilityIdentifier("study-pinyin-text")
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .overlay(alignment: .bottom) {
                            // Hangs from the bottom of the word, without moving it.
                            Color.clear.frame(height: 0).overlay(alignment: .top) {
                                if !showsAnswer {
                                    InkThrough(text: face.answer, lift: lift)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .padding(.top, 30)
                                }
                            }
                        }
                        .padding(.top, showsAnswer ? 6 : 0)
                        .padding(.bottom, 12)

                        if showsAnswer { WordAnswer(word: word) }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 20)
                    // Before the answer, the word sits in the middle of the card.
                    .frame(minHeight: showsAnswer ? 0 : area.size.height, alignment: showsAnswer ? .top : .center)
                }
                .scrollIndicators(.hidden)
                .scrollDisabled(phase == .dragging || committing)
            }
        }
        .padding(20)
        // Collage: keep the words clear of the index card's red margin.
        .padding(.leading, appStyle == .collage ? 16 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            Group {
                if appStyle == .collage {
                    // Collage: a ruled index card with a red margin, taped on.
                    PaperSurface(kind: .ruled, quiet: true)
                        .overlay { Rectangle().strokeBorder(Collage.ink.opacity(0.12), lineWidth: 1) }
                } else {
                    PremiumSurface(radius: Metrics.wordCardRadius)
                }
            }
            .clipShape(LiftedCornerCut(lift: lift))
        }
        .overlay(alignment: .bottomTrailing) {
            LiftedCorner(lift: lift, paper: appStyle == .collage ? PaperKind.ruled.color : Palette.surface)
                .accessibilityHidden(true)
                .overlay {
                    // For UI tests, only while it is up; VoiceOver never sees it lift.
                    if lift > 0 {
                        Color.clear.accessibilityElement()
                            .accessibilityLabel(L.t("點卡片看答案", "Tap the card for the answer"))
                            .allowsHitTesting(false)
                            .transition(.identity)
                    }
                }
        }
        .overlay(alignment: .top) {
            if appStyle == .collage { TapeStrip(width: 74, angle: 3).offset(y: -10) }
        }
        .overlay(alignment: .topLeading) {
            StatusRibbon(status: progress.status, settled: showsAnswer)
                .padding(.leading, appStyle == .collage ? 42 : 28)
        }
    }

    private func card(word: WordEntry) -> some View {
        TurningCard(turned: showsAnswer ? 1 : 0) {
            side(word, showsAnswer: false)
        } back: {
            side(word, showsAnswer: true)
        }
        .overlay {
            // The verdict colours the card as it is dragged toward it.
            RoundedRectangle(cornerRadius: appStyle == .collage ? 0 : Metrics.wordCardRadius, style: .continuous)
                .fill((dragOffset > 0 ? Palette.known : Palette.miss).opacity(swipeTint))
                .allowsHitTesting(false)
        }
        // Picked up: the shadow deepens the further the card travels.
        .shadow(color: .black.opacity(appStyle == .collage ? 0.08 * dragProgress : 0.06 + 0.06 * dragProgress),
                radius: 12 + 10 * dragProgress, y: 4 + 6 * dragProgress)
        .rotationEffect(.degrees(appStyle == .collage ? -0.8 : 0))
        // Low on the card, under the words, whatever the phone's height.
        .overlay(alignment: .bottom) { swipeMark }
        .scaleEffect(cardScale)
        .rotationEffect(.degrees(reduceMotion ? 0 : Double(dragOffset / max(cardWidth, 1)) * 8), anchor: .bottom)
        .offset(x: dragOffset)
        .opacity(cardOpacity)
        .contentShape(Rectangle())
        .onTapGesture { reveal(byCard: true) }
        .simultaneousGesture(
            DragGesture(minimumDistance: 20)
                .onChanged { value in
                    guard !committing else { return }
                    guard phase == .dragging || abs(value.translation.width) > abs(value.translation.height) * 1.25 else { return }
                    phase = .dragging
                    if lift > 0 { withAnimation(.smooth(duration: 0.3)) { lift = 0 } }
                    dragOffset = value.translation.width
                    armed = abs(dragOffset) >= threshold
                }
                .onEnded { value in
                    guard phase == .dragging else { return }
                    let fast = abs(value.translation.width) > 30 && abs(value.predictedEndTranslation.width) > threshold * 1.5
                    if armed || fast {
                        grade(value.translation.width > 0 ? .known : .review)
                    } else {
                        armed = false
                        phase = .idle
                        withAnimation(reduceMotion ? nil : Motion.card) { dragOffset = 0 }
                    }
                }
        )
        .accessibilityIdentifier("study-card")
        .accessibilityAction(named: L.showAnswer) { reveal() }
    }

    private var swipeTint: Double {
        guard phase == .dragging || phase == .leaving else { return 0 }
        return min(0.16, Double(abs(dragOffset) / max(threshold, 1)) * 0.12)
    }

    /// Which way the card is being drawn, -1 (not yet) to 1 (known).
    private var lean: Double { dragOffset < 0 ? -dragProgress : dragProgress }

    /// The verdict, drawn on the card by the swipe itself: the pen has
    /// finished its tick or cross just as the card is ready to let go.
    @ViewBuilder
    private var swipeMark: some View {
        let known = dragOffset > 0
        let drawn = min(1, max(0, (abs(dragOffset) - 18) / max(1, threshold - 18)))
        if drawn > 0 {
            let tint = known ? Palette.known : Palette.miss
            VStack(spacing: 10) {
                PenMarkShape(right: known)
                    .trim(from: 0, to: drawn)
                    .stroke(tint, style: StrokeStyle(lineWidth: 11, lineCap: .round, lineJoin: .round))
                    .frame(width: 104, height: 96)
                Text(known ? L.knowIt : L.dontKnow)
                    .font(.display(.title2, weight: .heavy))
                    .foregroundStyle(tint.forText)
                    .opacity(Double(drawn))
            }
            .scaleEffect(reduceMotion || !armed ? 1 : 1.1)
            .animation(reduceMotion ? nil : Motion.pop, value: armed)
            .padding(.bottom, 40)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private var controls: some View {
        ButtonRow {
            if showsAnswer {
                Button { grade(.review) } label: {
                    Label(L.dontKnow, systemImage: "xmark").font(.title3.weight(.bold)).frame(maxWidth: .infinity)
                }
                .secondaryAction(tint: Palette.miss)
                .leaning(-lean)
                .accessibilityIdentifier("study-grade-review")

                Button { grade(.known) } label: {
                    Label(L.knowIt, systemImage: "checkmark").font(.title3.weight(.bold)).frame(maxWidth: .infinity)
                }
                .prominentAction(tint: Palette.known)
                .leaning(lean)
                .accessibilityIdentifier("study-grade-known")
            } else {
                Button { reveal() } label: {
                    Text(L.showAnswer).font(.title3.weight(.bold)).frame(maxWidth: .infinity)
                }
                .prominentAction()
                .accessibilityIdentifier("study-show-answer")
            }
        }
    }

    private func reveal(byCard: Bool = false) {
        guard !committing, phase != .dragging, !showsAnswer else { return }
        withAnimation(reduceMotion ? nil : Motion.turn) { revealed = true }
        // Learned by doing it.
        if byCard { model.noteHintLearned(.cardTap) }
        showHowToSwipe()
    }

    /// A card left alone for a moment shows that it can be turned: its corner
    /// lifts slowly, the answer soaking through, and settles into a dog-ear.
    /// With Reduce Motion the dog-ear is simply there.
    private func inviteTap() async {
        if lift > 0 { withAnimation(reduceMotion ? nil : .smooth(duration: 0.35)) { lift = 0 } }
        guard !showsAnswer, !voiceOver, AppRuntime.demos, !model.hintLearned(.cardTap) else { return }
        try? await Task.sleep(for: .milliseconds(1500))
        guard !Task.isCancelled, visible, phase == .idle else { return }
        model.noteHintShown(.cardTap, limit: 5)
        guard !reduceMotion else { lift = 0.5; return }
        for _ in 0..<3 {
            withAnimation(.smooth(duration: 1.1)) { lift = 1 }
            try? await Task.sleep(for: AppRuntime.demoHold(1800))
            guard !Task.isCancelled else { return }
            withAnimation(.smooth(duration: 1.4)) { lift = 0.3 }
            try? await Task.sleep(for: .milliseconds(3200))
            guard !Task.isCancelled, phase == .idle else { return }
        }
    }

    private func grade(_ grade: StudyGrade) {
        guard !committing, let wordId = model.studySession?.currentCardId else { return }
        let token = lifetime
        let source = model.studySession?.sourceKey
        // A quick flick that never armed gets its tap here; an armed swipe
        // had one as it armed, and the keys give their own.
        if phase == .dragging, !armed { feedback += 1 }
        let moment = model.catTakes(right: grade == .known, wordId: wordId)
        buddyMood = grade == .known ? .happy : .encourage
        let entry = model.word(id: wordId)
        // A hard word gets its own note below instead of a quip up here.
        buddyRemark = moment == .hardWord ? nil
            : CatQuips.studied(buddyHop, known: grade == .known, word: entry.map { model.face($0).prompt },
                               run: model.catManner.rightRun, moment: moment, source: catLines)
        withAnimation(reduceMotion ? nil : Motion.reveal) {
            stuck = moment == .hardWord ? entry : nil
        }
        buddyHop += 1
        if offersReading { withAnimation(reduceMotion ? nil : Motion.reveal) { offersReading = false } }
        phase = .leaving
        Speaker.shared.stop()
        withAnimation(reduceMotion ? .easeOut(duration: 0.12) : .easeIn(duration: 0.25), completionCriteria: .removed) {
            if reduceMotion { cardOpacity = 0 } else { dragOffset = (grade == .known ? 1 : -1) * (cardWidth + 60) }
        } completion: {
            guard visible, token == lifetime, model.studySession?.sourceKey == source,
                  model.studySession?.currentCardId == wordId else {
                // The screen went away or the set changed under the swipe:
                // put the card back instead of leaving the keys locked.
                settleCard()
                return
            }
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                phase = .arriving
                dragOffset = reduceMotion ? 0 : 18
                cardScale = reduceMotion ? 1 : 0.94
                cardOpacity = 0
                revealed = false
                armed = false
                lift = 0
                model.gradeCurrentCard(grade, expectedWordId: wordId)
            }
            // When it comes back: the schedule made visible, as Anki prints it on its keys.
            if let text = comeBackText(wordId), model.studySession?.isComplete != true {
                withAnimation(reduceMotion ? nil : Motion.pop) { comeBack = (text, grade == .known) }
                comeBackTick += 1
            }
            if model.studySession?.isComplete == true { phase = .idle; cardOpacity = 1; cardScale = 1; dragOffset = 0 }
        }
    }

    /// When a card just graded comes back: later in this set, or in so many days.
    private func comeBackText(_ wordId: String) -> String? {
        if let session = model.studySession, session.cardIds.dropFirst(session.index).contains(wordId) {
            return L.t("這組等一下再翻一次", "Again later in this set")
        }
        guard let due = model.progress(for: wordId).dueDate, let dueDay = DayMath.dayNumber(due),
              let today = DayMath.dayNumber(model.today) else { return nil }
        return ClozeCard.comeBackLabel(days: max(0, dueDay - today), inThisRound: false)
    }

    /// A third card whose speaker was tapped: offers, once ever, to read
    /// every card. With VoiceOver the words are read already.
    private func noteSpoken(_ wordId: String) {
        spoken.insert(wordId)
        let preferences = model.settings.speech ?? SpeechPreferences()
        guard spoken.count >= 3, preferences.autoSpeak != true, preferences.autoSpeakAsked != true, !voiceOver else { return }
        var next = preferences
        next.autoSpeakAsked = true
        model.settings.speech = next
        model.scheduleSave()
        withAnimation(reduceMotion ? nil : Motion.pop) { offersReading = true }
    }

    private func answerReadingOffer(_ yes: Bool) {
        if yes {
            var next = model.settings.speech ?? SpeechPreferences()
            next.autoSpeak = true
            model.settings.speech = next
            model.scheduleSave()
        }
        Usage.log("read_aloud_offer", yes ? "yes" : "no")
        withAnimation(reduceMotion ? nil : Motion.reveal) { offersReading = false }
    }

    /// Reads the front of each new card aloud when the learner turned that on.
    private func speakIfAutomatic(_ word: WordEntry) {
        let preferences = model.settings.speech ?? SpeechPreferences()
        guard preferences.autoSpeak == true, visible else { return }
        let face = model.face(word)
        guard Speaker.shared.activeText != face.speakText else { return }
        Speaker.shared.speak(face.speakText, language: face.speakLanguage, preferences: preferences, automatic: true)
    }

    /// The first answer ever turned over shows what comes next instead of
    /// saying it: the card leans right until its tick is drawn, then left for
    /// the cross, and settles. With Reduce Motion or VoiceOver the cat says it in words.
    private func showHowToSwipe() {
        guard model.tipDue(.study), !reduceMotion, !voiceOver, AppRuntime.demos else { return }
        let cardId = model.studySession?.currentCardId
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(900))
            for offset in [threshold * 0.97, 0, -threshold * 0.97, 0] {
                // A learner who has started on the card takes over.
                guard visible, phase == .idle, showsAnswer, model.studySession?.currentCardId == cardId else { return }
                model.noteTipSeen(.study)
                withAnimation(.smooth(duration: 0.75)) { dragOffset = offset }
                try? await Task.sleep(for: .milliseconds(offset == 0 ? 650 : 1150))
            }
        }
    }

    private func enterCard() {
        guard phase == .arriving else { return }
        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : Motion.card, completionCriteria: .logicallyComplete) {
            cardOpacity = 1
            cardScale = 1
            dragOffset = 0
        } completion: {
            phase = .idle
        }
    }

    /// Back to a card at rest, keys and swipes working: after a swipe whose
    /// animation was cut short (the screen closed, the app went to the
    /// background, the set was rebuilt), which otherwise left them locked.
    private func settleCard() {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            phase = .idle
            dragOffset = 0
            cardOpacity = 1
            cardScale = 1
            armed = false
        }
    }
}

/// A slip of paper under the speaker: read every card from now on?
private struct ReadAloudOffer: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var answer: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L.t("以後翻到就唸？", "Read every card aloud?"))
                .font(.display(.title3, weight: .bold))
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button { answer(true) } label: { Text(L.t("好", "Yes")).frame(maxWidth: .infinity) }
                    .prominentAction()
                    .accessibilityIdentifier("read-aloud-yes")
                Button { answer(false) } label: { Text(L.t("不用", "No")).frame(maxWidth: .infinity) }
                    .secondaryAction()
                    .accessibilityIdentifier("read-aloud-no")
            }
        }
        .padding(18)
        .frame(width: dynamicTypeSize.isAccessibilitySize ? 310 : 244)
        .background { PaperSurface(kind: .ivory) }
        .rotationEffect(.degrees(1.2))
        .shadow(color: .black.opacity(0.28), radius: 14, y: 8)
        // Cream paper at night too, so it lies clearly on the dark card.
        .environment(\.colorScheme, .light)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("read-aloud-offer")
    }
}

private extension View {
    /// A grading key answers the swipe toward it: it swells as the card
    /// leans its way and fades as it leans the other.
    func leaning(_ toward: Double) -> some View {
        scaleEffect(1 + 0.05 * max(0, toward)).opacity(1 - 0.6 * max(0, -toward))
    }
}

/// Meaning, part of speech, other meanings and the example sentence.
struct WordAnswer: View {
    @Environment(AppModel.self) private var model
    var word: WordEntry
    @State private var aiOpen = false

    var body: some View {
        let face = model.face(word)
        VStack(alignment: .leading, spacing: 20) {
            WordMeaning(face: face)
            .entrance(0, distance: 8)
            if !face.examplePrimary.isEmpty {
                ExampleSentence(primary: face.examplePrimary, pinyin: face.examplePinyin,
                                translation: face.exampleSecondary, speaks: face.speakLanguage)
                .entrance(1, distance: 8)
            }
            MemoLine(word: word)
                .entrance(2, distance: 8)
            if CloudAssistant.shared.offered {
                Button { aiOpen = true } label: {
                    Label(L.t("AI 解說與提問", "AI explanation and questions"), systemImage: "sparkles")
                        .font(.headline)
                }
                .entrance(3, distance: 8)
                .accessibilityIdentifier("study-ai")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sheet(isPresented: $aiOpen) { AIWordSheet(word: word).compactSheet() }
    }
}

struct SessionSummary: View {
    @Environment(AppModel.self) private var model
    @Environment(AccountModel.self) private var account
    @State private var signInOpen = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    var session: StudySession
    /// The daily goal was reached during this set.
    var reachedGoal = false
    var done: () -> Void
    var again: () -> Void
    var startQuiz: () -> Void

    /// Today's words in a quiz, while they are fresh.
    private func quizTodaysWords() {
        model.requestQuizOnTodaysWords()
        startQuiz()
    }

    var body: some View {
        let left = max(0, model.progress.dailyTarget - model.progress.studiedToday)
        ScrollView {
          VStack(spacing: 18) {
            ProgressRing(fraction: model.dailyFraction, color: model.goalDone ? Palette.known : Palette.accent, lineWidth: 14) {
                // The companion sits in the ring, cheering when the goal is met.
                Mascot(mood: reachedGoal || model.goalDone ? .cheer : .happy, size: 78, hop: appeared ? 1 : 0)
                    .offset(y: 4)
            }
            .frame(width: 130, height: 130)
            .entrance(0)
            Text(reachedGoal ? L.goalReachedTitle : L.sessionCompleteTitle)
                .font(.display(.title, weight: .bold))
                .entrance(1)
            SessionVerdict(fallback: CatQuips.studyDone(reachedGoal: reachedGoal || model.goalDone, gentle: model.catManner.isGentle, source: model.catLines),
                           mood: reachedGoal || model.goalDone || model.catManner.isGentle ? .happy : .smug, kind: "study",
                           total: session.knownIds.count + session.reviewIds.count, correct: session.knownIds.count,
                           missedIds: session.reviewIds, gentle: model.catManner.isGentle)
                .entrance(3)
            if account.configured, !account.isPermanent {
                GuestKeepCard(count: session.knownIds.count + session.reviewIds.count) { signInOpen = true }
                    .entrance(3)
            }
            if !session.reviewIds.isEmpty, !AppRuntime.uiTesting {
                PlusUpsellCard(feature: .smartAI,
                               title: session.reviewIds.count == 1 ? L.t("這個字，讓傻貓講給你聽", "Let Silly Cat explain this word")
                                   : L.t("這 \(session.reviewIds.count) 個字，讓傻貓講給你聽", "Let Silly Cat explain these \(session.reviewIds.count) words"),
                               detail: L.t("用法、例句、容易搞混的字", "Usage, examples, look-alikes"))
                    .entrance(4)
            }
            HStack(spacing: 10) {
                SummaryChip(value: session.knownIds.count, label: L.knowIt, icon: "checkmark", tint: Palette.known)
                    .entrance(3)
                SummaryChip(value: session.reviewIds.count, label: L.dontKnow, icon: "arrow.counterclockwise", tint: Palette.review)
                    .entrance(4)
                SummaryChip(value: model.progress.streak, label: L.streak, icon: "flame.fill", tint: Palette.review)
                    .entrance(5)
            }
            .accessibilityElement(children: .contain)
            if left > 0 {
                Text(L.sessionGoalLeft(left))
                    .font(.title3.weight(.semibold))
                    .entrance(6)
            }
            RoundEndActions(done: done, doneId: "study-done",
                            extra: reachedGoal ? quizTodaysWords : nil,
                            extraTitle: L.quizTodaysWords, extraId: "study-quiz-today",
                            again: again, againId: "study-again")
                .padding(.top, 16)
          }
          .padding(.vertical, 24)
        }
        .multilineTextAlignment(.center)
        .overlay(alignment: .top) {
            if reachedGoal && appeared && !reduceMotion { ConfettiBurst().allowsHitTesting(false) }
        }
        .sheet(isPresented: $signInOpen) { SignInSheet(reason: .general) }
        .onAppear { appeared = true }
        .accessibilityIdentifier("study-summary")
    }
}

/// A number with its label, e.g. "12 · Know it", on the end-of-set screen.
private struct SummaryChip: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var value: Int
    var label: String
    var icon: String
    var tint: Color
    /// The number rolls up from zero once the chip is on screen.
    @State private var rolled = false

    var body: some View {
        let shown = rolled || reduceMotion ? value : 0
        VStack(spacing: 4) {
            Label("\(shown)", systemImage: icon)
                .font(.display(.largeTitle, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .monospacedDigit()
                .foregroundStyle(tint.forText)
                .contentTransition(.numericText(value: Double(shown)))
            Text(label)
                .font(.title3)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
        .task {
            guard !rolled else { return }
            try? await Task.sleep(for: .milliseconds(450))
            withAnimation(Motion.entrance(0)) { rolled = true }
        }
    }
}

/// A party popper's worth of paper: a burst flung up from near the top,
/// then a shower falling from above, each piece fluttering as it turns.
/// Purely decorative.
struct ConfettiBurst: View {
    private enum Shape { case strip, square, dot }
    private struct Piece {
        var x: Double, y: Double, vx: Double, vy: Double, delay: Double
        var spin: Double, flutter: Double, drift: Double, size: CGSize, color: Color, shape: Shape
    }

    static let paper: [Color] = [Palette.accent, Palette.known, Palette.review, Palette.chinese, Palette.miss]
    /// Gold leaf and cream, for the dark leather of a finished day.
    static let gold: [Color] = [Color(red: 0.95, green: 0.78, blue: 0.45), Color(red: 0.82, green: 0.6, blue: 0.24),
                                Color(red: 1.0, green: 0.96, blue: 0.88), Color(red: 0.98, green: 0.86, blue: 0.6)]
    @State private var start = Date()
    @State private var finished = false
    private let pieces: [Piece]
    private let duration = 3.2

    init(colors: [Color] = ConfettiBurst.paper) {
        var random = SystemRandomNumberGenerator()
        let shapes: [Shape] = [.strip, .strip, .square, .dot]
        // The burst: flung up and out from just below the top, then falling.
        let burst = (0..<54).map { index in
            Piece(x: .random(in: 0.42...0.58, using: &random), y: 150,
                  vx: .random(in: -330...330, using: &random), vy: .random(in: -620 ... -260, using: &random),
                  delay: .random(in: 0...0.08, using: &random),
                  spin: .random(in: -6...6, using: &random), flutter: .random(in: 5...11, using: &random),
                  drift: .random(in: -20...20, using: &random),
                  size: CGSize(width: .random(in: 6...9, using: &random), height: .random(in: 10...16, using: &random)),
                  color: colors[index % colors.count], shape: shapes[index % shapes.count])
        }
        // The shower: falling from above the top, a beat later.
        let shower = (0..<46).map { index in
            Piece(x: .random(in: 0...1, using: &random), y: -20,
                  vx: 0, vy: .random(in: 140...300, using: &random),
                  delay: .random(in: 0.25...1.0, using: &random),
                  spin: .random(in: -4...4, using: &random), flutter: .random(in: 4...9, using: &random),
                  drift: .random(in: -40...40, using: &random),
                  size: CGSize(width: .random(in: 6...10, using: &random), height: .random(in: 10...16, using: &random)),
                  color: colors[(index + 2) % colors.count], shape: shapes[(index + 1) % shapes.count])
        }
        pieces = burst + shower
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: finished)) { timeline in
            let elapsed = timeline.date.timeIntervalSince(start)
            Canvas { context, size in
                guard !finished, elapsed < duration + 0.6 else { return }
                for piece in pieces {
                    let t = elapsed - piece.delay
                    guard t > 0 else { continue }
                    // Air slows the flung pieces; gravity, kept gentle, brings them down.
                    let drag = 1 - exp(-2.2 * t)
                    let x = piece.x * size.width + piece.vx / 2.2 * drag + piece.drift * sin(t * 3)
                    let y = piece.y + piece.vy / 2.2 * drag + 170 * t * t
                    guard y < size.height + 20, y > -60 else { continue }
                    let fade = max(0, min(1, (duration - t) / 0.7))
                    var pieceContext = context
                    pieceContext.opacity = fade
                    pieceContext.translateBy(x: x, y: y)
                    pieceContext.rotate(by: .radians(piece.spin * t))
                    // Turning over as it falls: narrower, then wide again.
                    pieceContext.scaleBy(x: max(0.15, abs(cos(piece.flutter * t))), y: 1)
                    let rect = CGRect(x: -piece.size.width / 2, y: -piece.size.height / 2,
                                      width: piece.size.width, height: piece.size.height)
                    let path: Path
                    switch piece.shape {
                    case .strip: path = Path(roundedRect: rect, cornerRadius: 2)
                    case .square: path = Path(CGRect(x: -4, y: -4, width: 8, height: 8))
                    case .dot: path = Path(ellipseIn: CGRect(x: -4, y: -4, width: 8, height: 8))
                    }
                    pieceContext.fill(path, with: .color(piece.color))
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 700)
        .onAppear { start = Date() }
        .task {
            // Stop redrawing once the last piece has gone.
            try? await Task.sleep(for: .seconds(duration + 1.2))
            finished = true
        }
        .accessibilityHidden(true)
    }
}

/// Rays turning slowly behind something won: a stamp, a title. Fades out
/// toward its edge; still when Reduce Motion is on.
struct Sunburst: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var color: Color
    var rays = 14
    var size: CGFloat = 320
    @State private var turned = false

    var body: some View {
        Canvas { context, canvas in
            let center = CGPoint(x: canvas.width / 2, y: canvas.height / 2)
            let radius = min(canvas.width, canvas.height) / 2
            let half = Double.pi / Double(rays) / 2
            for ray in 0..<rays {
                let angle = Double(ray) * 2 * .pi / Double(rays)
                var path = Path()
                path.move(to: center)
                path.addArc(center: center, radius: radius, startAngle: .radians(angle - half), endAngle: .radians(angle + half), clockwise: false)
                path.closeSubpath()
                context.fill(path, with: .color(color))
            }
        }
        .frame(width: size, height: size)
        .mask(RadialGradient(colors: [.white, .white.opacity(0.5), .clear], center: .center, startRadius: size * 0.08, endRadius: size / 2))
        .rotationEffect(.degrees(turned ? 360 : 0))
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 24).repeatForever(autoreverses: false)) { turned = true }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// After a guest's round: what they just did is not kept unless they sign in.
struct GuestKeepCard: View {
    var count: Int
    var signIn: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Label {
                Text(L.t("這 \(count) 個字還沒保存。", "These \(count) words aren't saved."))
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "exclamationmark.icloud.fill").foregroundStyle(Palette.reviewText)
            }
            Button(action: signIn) {
                Label(L.t("用 Apple 登入保存", "Sign in with Apple to keep it"), systemImage: "apple.logo")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .prominentAction()
            .accessibilityIdentifier("summary-sign-in")
        }
        .card(radius: 18, padding: 14)
    }
}
