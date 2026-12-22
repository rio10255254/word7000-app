import SwiftUI
import AVFoundation
import Word7000Core

// A speaking stage as a rehearsal. First listen to the whole conversation;
// then repeat every reply, one after another; then act the conversation out
// once without the script (SpeakingSessionView); last, use one of today's
// words in a sentence of one's own. Big type, and the cat says what to do.

/// Where a speaking stage is.
enum SpeakingStep: Int, Comparable {
    case listen, shadow, answer, useWord, done

    static func < (a: SpeakingStep, b: SpeakingStep) -> Bool { a.rawValue < b.rawValue }

    /// For the usage numbers.
    var name: String {
        switch self {
        case .listen: "listen"
        case .shadow: "repeat"
        case .answer: "act"
        case .useWord: "word"
        case .done: "done"
        }
    }
}

/// Where a scenario stage is, in named parts: listen to the conversation,
/// repeat its replies, act it out, and one of today's words when there is one
/// to use. It is the stage's only progress indicator: the part under way also
/// says which line it is on, and finished parts get a check.
struct SpeakingStepStrip: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var step: SpeakingStep
    /// The line under way (0-based) and how many there are.
    var turn: Int
    var turns: Int
    /// The stage ends with one of today's words.
    var endsWithWord: Bool

    private var parts: [SpeakingStep] { endsWithWord ? [.listen, .shadow, .answer, .useWord] : [.listen, .shadow, .answer] }
    private var current: Int { parts.firstIndex(of: step) ?? (step == .done ? parts.count : parts.count - 1) }

    private func fill(_ index: Int) -> Double {
        if index != current { return index < current ? 1 : 0 }
        switch step {
        case .shadow, .answer: return max(0.08, Double(turn) / Double(max(1, turns)))
        default: return 0.2
        }
    }

    /// "先聽", "跟讀 2/5", "換你演", "今天的字".
    private func caption(_ index: Int) -> String {
        let place = index == current ? " \(min(turn + 1, turns))/\(turns)" : ""
        switch parts[index] {
        case .listen: return L.t("先聽", "Listen")
        case .shadow: return L.t("跟讀", "Repeat") + place
        case .answer: return L.t("換你演", "Act") + place
        case .useWord, .done: return L.t("今天的字", "Word")
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(Array(parts.indices), id: \.self) { index in
                let fill = fill(index)
                VStack(alignment: .leading, spacing: 5) {
                    GeometryReader { proxy in
                        Capsule().fill(Palette.fill)
                            .overlay(alignment: .leading) {
                                Capsule().fill(index < current ? Palette.known : Palette.accent)
                                    .frame(width: max(fill > 0 ? 8 : 0, proxy.size.width * fill))
                                    .animation(reduceMotion ? nil : Motion.fill, value: fill)
                            }
                    }
                    .frame(height: 8)
                    HStack(spacing: 3) {
                        if index < current {
                            Image(systemName: "checkmark").font(.caption2.weight(.heavy))
                                .transition(.scale.combined(with: .opacity))
                        }
                        Text(caption(index))
                            .monospacedDigit()
                            .contentTransition(.opacity)
                    }
                    .font(.caption.weight(index == current ? .heavy : .semibold))
                    .foregroundStyle(index < current ? Palette.known : index == current ? Palette.accent : Palette.tertiaryLabel)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .animation(reduceMotion ? nil : Motion.reveal, value: current)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L.t("第 \(min(current + 1, parts.count)) 步，共 \(parts.count) 步，", "Step \(min(current + 1, parts.count)) of \(parts.count), ")
                            + caption(min(current, parts.count - 1)))
        .accessibilityIdentifier("speaking-steps")
    }
}

/// The first step: the whole conversation of the stage as a chat room.
/// The other person writes from the left with their face and name, the
/// learner's lines arrive on the right; each line appears as it is read
/// aloud, after a moment of "typing", and the play key sits where a chat's
/// input bar would.
struct SpeakingListenView: View {
    struct Line: Identifiable, Equatable {
        let id: Int
        let text: String
        let gloss: String
        /// Said by the learner's side (on the right).
        let mine: Bool
        /// Who says it: the role (a waiter, the doctor), or "me".
        var role: String = ""
    }

    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var title: String
    var lines: [Line]
    var language: String
    /// The map is open or a stage's curtain is up: nothing is read aloud.
    var paused = false
    var onDone: () -> Void

    @State private var shown = 0
    /// It has started reading by itself once; after a pause it waits for the play key.
    @State private var autoStarted = false
    @State private var typing = false
    @State private var playing: Int?
    @State private var playTask: Task<Void, Never>?
    @State private var played = false

    private var partner: String { lines.first { !$0.mine }?.role ?? "" }

    var body: some View {
        VStack(spacing: 0) {
            chatHeader
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 12) {
                        Text(L.t("先聽一遍他們怎麼說", "First, listen to how it goes"))
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Palette.secondaryLabel)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(Palette.fill, in: Capsule())
                            .padding(.top, 8)
                        ForEach(lines.prefix(shown)) { line in
                            bubble(line)
                                .id(line.id)
                                .transition(reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .opacity))
                        }
                        if typing { ChatTypingBubble(role: partner).id("typing").transition(.opacity) }
                    }
                    .padding(.horizontal, 4)
                    .padding(.bottom, 12)
                }
                .onChange(of: shown) { _, _ in scrollToEnd(proxy) }
                .onChange(of: typing) { _, _ in scrollToEnd(proxy) }
                .onChange(of: playing) { _, now in
                    guard let now else { return }
                    withAnimation(reduceMotion ? nil : Motion.reveal) { proxy.scrollTo(now, anchor: .center) }
                }
            }
            inputBar
        }
        .task(id: paused) {
            // Read aloud by itself, as the stage's lines always were (Settings → Reading voice),
            // once the stage's curtain is down.
            guard !AppRuntime.uiTesting, model.settings.speech?.autoReadQuestions ?? true else {
                shown = lines.count
                return
            }
            guard !paused, !autoStarted else { return }
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled, !paused, playTask == nil, !played else { return }
            autoStarted = true
            togglePlayback()
        }
        .onChange(of: paused) { _, now in if now { stopPlayback() } }
        .onDisappear { stopPlayback() }
    }

    /// Who the learner is talking to, like the top of a chat.
    private var chatHeader: some View {
        HStack(spacing: 10) {
            RoleAvatar(name: partner, size: 40)
            VStack(alignment: .leading, spacing: 1) {
                Text(partner.isEmpty ? title : partner)
                    .font(.display(.headline, weight: .bold))
                    .foregroundStyle(Palette.ink)
                // The stage's name is already at the top of the screen.
                Text(L.t("\(lines.count) 句對話", "\(lines.count) lines"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Palette.secondaryLabel)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if playTask != nil {
                Label(L.t("對話中", "Talking"), systemImage: "waveform")
                    .font(.caption.weight(.bold))
                    // Adaptive, so it stays legible at night.
                    .foregroundStyle(Palette.known)
                    .symbolEffect(.variableColor.iterative, isActive: !reduceMotion)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background { PremiumSurface(radius: 18) }
    }

    private func bubble(_ line: Line) -> some View {
        let speaking = playing == line.id
        let shape = UnevenRoundedRectangle(topLeadingRadius: line.mine ? 20 : 6, bottomLeadingRadius: 20,
                                           bottomTrailingRadius: 20, topTrailingRadius: line.mine ? 6 : 20, style: .continuous)
        return HStack(alignment: .top, spacing: 8) {
            if line.mine { Spacer(minLength: 44) } else { RoleAvatar(name: line.role) }
            VStack(alignment: .leading, spacing: 4) {
                Text(line.text)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Palette.ink)
                if !line.gloss.isEmpty {
                    Text(line.gloss)
                        .font(.subheadline)
                        .foregroundStyle(Palette.secondaryLabel)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            // The same bubbles as the steps after it (ShadowStepView's chat):
            // the other person on the paper's fill, the learner in clay.
            .background {
                shape.fill(line.mine ? Palette.accent.opacity(0.14) : Palette.fill)
            }
            .overlay { shape.strokeBorder(speaking ? Palette.accent : .clear, lineWidth: 2) }
            .scaleEffect(speaking && !reduceMotion ? 1.02 : 1)
            .animation(reduceMotion ? nil : Motion.press, value: speaking)
            if !line.mine { Spacer(minLength: 44) }
        }
        .accessibilityElement(children: .combine)
    }

    /// Where a chat's input bar would be: play it again, or go on.
    private var inputBar: some View {
        HStack(spacing: 12) {
            Button(action: togglePlayback) {
                Image(systemName: playTask == nil ? (played ? "arrow.counterclockwise" : "play.fill") : "stop.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.white)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 56, height: 56)
                    .background(Circle().fill(Palette.accent))
                    .shadow(color: Palette.accent.opacity(0.35), radius: 6, y: 3)
            }
            .buttonStyle(SoftPressStyle())
            .accessibilityLabel(playTask == nil ? L.t("播放對話", "Play the conversation") : L.t("停止", "Stop"))
            .accessibilityIdentifier("speaking-listen-play")
            Button {
                stopPlayback()
                shown = lines.count
                onDone()
            } label: {
                HStack(spacing: 8) {
                    Text(L.t("我聽懂了", "Got it"))
                    Image(systemName: "arrow.right")
                }
                .font(.title3.weight(.bold))
                .frame(maxWidth: .infinity)
            }
            .prominentAction(tint: TodayView.speakingTint)
            .accessibilityIdentifier("speaking-listen-done")
        }
        .padding(.top, 10)
        .padding(.bottom, 4)
    }

    private func scrollToEnd(_ proxy: ScrollViewProxy) {
        let last: AnyHashable = typing ? AnyHashable("typing") : AnyHashable(lines.prefix(shown).last?.id ?? 0)
        withAnimation(reduceMotion ? nil : Motion.reveal) { proxy.scrollTo(last, anchor: .bottom) }
    }

    private func togglePlayback() {
        if playTask != nil { stopPlayback(); return }
        let preferences = model.settings.speech ?? SpeechPreferences()
        let replay = shown >= lines.count
        playTask = Task { @MainActor in
            for (index, line) in lines.enumerated() {
                guard !Task.isCancelled else { break }
                if !replay, index >= shown {
                    // The other person types for a moment before their line arrives.
                    if !line.mine, !reduceMotion {
                        withAnimation { typing = true }
                        try? await Task.sleep(for: .milliseconds(700))
                        guard !Task.isCancelled else { break }
                        withAnimation { typing = false }
                    }
                    withAnimation(reduceMotion ? nil : .spring(duration: 0.35)) { shown = index + 1 }
                }
                playing = line.id
                Speaker.shared.speak(line.text, language: language, preferences: preferences)
                for _ in 0..<200 {
                    do { try await Task.sleep(for: .milliseconds(150)) } catch { break }
                    if Speaker.shared.activeText != line.text { break }
                }
                guard !Task.isCancelled else { break }
                try? await Task.sleep(for: .milliseconds(300))
            }
            if !Task.isCancelled { played = true }
            typing = false
            playing = nil
            playTask = nil
        }
    }

    private func stopPlayback() {
        playTask?.cancel()
        playTask = nil
        playing = nil
        typing = false
        Speaker.shared.stop()
        shown = lines.count
    }
}

/// The last step: pick one of today's words and say a sentence of one's
/// own with it. The phone checks the word was said, in a sentence, and that
/// the sentence is not just the example read out: the example shows how the
/// word is used, and hides while the learner speaks.
struct UseTodaysWordView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    /// Where the conversation took place, for the cat's line ("a café").
    var place: String
    var wordIds: [String]
    var onDone: (_ wordId: String?, _ used: Bool) -> Void

    @State private var chosen: String?
    @State private var listener = LiveListener()
    @State private var verdict: TodaysWordUse.Verdict?

    private var word: WordEntry? { chosen.flatMap { model.word(id: $0) } }
    private var live: Bool { listener.listening }
    /// This phone cannot turn speech into text: saying something is enough.
    private var uncheckable: Bool { listener.support == .recordOnly }
    private var done: Bool { verdict?.counts == true || (uncheckable && listener.hasRecording) }

    var body: some View {
        VStack(spacing: 14) {
            ScrollView {
                VStack(spacing: 18) {
                    RoutineCatLine(text: catLine, mood: done ? .cheer : verdict == nil ? .thinking : .encourage)
                    HStack(spacing: 10) {
                        ForEach(wordIds, id: \.self) { id in
                            if let entry = model.word(id: id) { wordKey(entry) }
                        }
                    }
                    if let word {
                        example(word)
                            .transition(.opacity)
                    }
                    if let verdict, listener.isFinal {
                        heard(verdict)
                            .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 8)))
                    }
                }
                .padding(.vertical, 4)
            }
            dock
        }
        .onAppear { if chosen == nil { choose(wordIds.first) } }
        .task { await listener.refresh(language: "en-US") }
        .onDisappear { listener.clear() }
        .onChange(of: listener.isFinal) { _, final in
            guard final, let word else { return }
            withAnimation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.25)) {
                verdict = TodaysWordUse.check(heard: listener.text, word: word.word, example: word.example)
            }
        }
        // Stops by itself once the learner stops speaking.
        .task(id: live) {
            guard live else { return }
            while !Task.isCancelled, listener.listening {
                do { try await Task.sleep(for: .milliseconds(150)) } catch { return }
                guard listener.listening else { return }
                if listener.heardVoice, listener.silentFor > 1.5 { listener.stop(); return }
                if listener.support == .live, !listener.text.isEmpty, listener.quietFor > 3 { listener.stop(); return }
                if !listener.heardVoice, listener.text.isEmpty, listener.seconds > 8 { listener.stop(); return }
                if listener.seconds > 25 { listener.stop(); return }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { listener.interrupt() }
        }
        .sensoryFeedback(trigger: verdict) { _, new in
            guard model.settings.hapticsEnabled ?? true, let new else { return nil }
            return new.counts ? .success : .warning
        }
        // The chime of a right answer when the word was used.
        .soundEffect(trigger: verdict) { (_: TodaysWordUse.Verdict?, new: TodaysWordUse.Verdict?) -> SoundEffect? in
            new?.counts == true ? .correct : nil
        }
        // A knock as listening starts, a lighter one as it stops.
        .sensoryFeedback(trigger: live) { _, new in
            guard model.settings.hapticsEnabled ?? true else { return nil }
            return .impact(weight: new ? .medium : .light)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("speaking-word-step")
    }

    private var catLine: String {
        guard let verdict, let word else {
            return L.t("挑一個今天背的字，\n在\(place)用它說一句話。", "Pick one of today's words\nand say a sentence with it at \(place).")
        }
        switch verdict {
        case .used, .usedOtherForm: return L.t("有用到 \(word.word)！\n今天的字活起來了。", "You used \(word.word)!\nToday's word came alive.")
        case .copied: return L.t("這是例句喔。\n換成你自己的事，再說一次？", "That was the example.\nMake it about you, and say it again?")
        case .tooShort: return L.t("說一整句，不要只說單字。", "A whole sentence, not just the word.")
        case .missing: return L.t("沒聽到 \(word.word)，再說一次？", "Didn't hear \(word.word). Once more?")
        }
    }

    private func choose(_ id: String?) {
        guard let id, id != chosen else { return }
        listener.clear()
        withAnimation(reduceMotion ? nil : Motion.reveal) {
            verdict = nil
            chosen = id
        }
        #if DEBUG
        // A simulated take says a sentence of its own with the word in it, or
        // reads the example out where a test asks for that.
        listener.simulatedText = ProcessInfo.processInfo.arguments.contains("-uiTestingSpeakingCopy")
            ? model.word(id: id)?.example : model.word(id: id).map { "Today I will say \($0.word) to my best friend" }
        #endif
    }

    private func wordKey(_ entry: WordEntry) -> some View {
        let selected = entry.id == chosen
        return Button { choose(entry.id) } label: {
            VStack(spacing: 2) {
                Text(entry.word)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(ChineseDisplay.conciseMeaning(entry.meaningZh))
                    .font(.footnote)
                    .foregroundStyle(Palette.secondaryLabel)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 68)
            .background(selected ? Palette.known.opacity(0.16) : Palette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(selected ? Palette.known : Palette.separator, lineWidth: selected ? 2.5 : 1)
            }
        }
        .buttonStyle(SoftPressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("speaking-word-\(entry.id)")
    }

    /// The word's example sentence, the word picked out, as a model to lean on.
    private func example(_ word: WordEntry) -> some View {
        var text = AttributedString(L.t("例如：", "For example: "))
        text.foregroundColor = Palette.secondaryLabel
        if let sentence = Cloze.sentence(for: word) {
            for piece in sentence.pieces {
                switch piece {
                case .text(let part): text += AttributedString(part)
                case .blank:
                    var mark = AttributedString(sentence.answer)
                    mark.foregroundColor = Palette.known
                    mark.font = .body.weight(.bold)
                    text += mark
                }
            }
        } else {
            text += AttributedString(word.example)
        }
        // While speaking it hides, so the sentence is the learner's own.
        return Text(text)
            .font(.body)
            .opacity(live ? 0 : 1)
            .overlay {
                if live {
                    Label(L.t("例句先藏起來，說你自己的", "Example hidden: say your own"), systemImage: "eye.slash.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Palette.secondaryLabel)
                        .transition(.opacity)
                }
            }
            .animation(reduceMotion ? nil : Motion.reveal, value: live)
            .accessibilityHidden(live)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    /// The same bar as the other steps: the record key, Skip and Done.
    private var dock: some View {
        let ready = done && !listener.busy
        return SpeakingDock(
            listener: listener, again: listener.hasRecording, micID: "speaking-word-record", micDisabled: word == nil,
            skip: DockKey(title: L.t("跳過", "Skip"), id: "speaking-word-skip", enabled: !ready) {
                listener.clear()
                onDone(chosen, false)
            },
            next: DockKey(title: L.t("完成", "Done"), id: "speaking-word-done", icon: "checkmark", tint: Palette.known, enabled: ready) {
                listener.clear()
                onDone(chosen, true)
            },
            onMic: {
                guard let word else { return }
                if live {
                    listener.stop()
                } else {
                    Speaker.shared.stop()
                    withAnimation(reduceMotion ? nil : Motion.reveal) { verdict = nil }
                    listener.start(hints: [word.word])
                }
            },
            extra: { EmptyView() },
            hint: {
                if live {
                    Text(L.t("說吧，說完會自動停", "Go ahead; it stops when you're done"))
                } else if listener.state == .finishing {
                    HStack(spacing: 6) { ProgressView(); Text(L.t("聽聽看你說了什麼…", "Listening back…")) }
                } else if listener.hasRecording {
                    Text(L.t("按一下再說一次", "Tap to say it again"))
                } else if let word {
                    Text(L.t("按一下，用 \(word.word) 說一句話", "Tap, then say a sentence with \(word.word)"))
                }
            },
            corner: { EmptyView() }
        )
    }

    /// What was heard, with the word marked when it was.
    private func heard(_ verdict: TodaysWordUse.Verdict) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: verdict.counts ? "checkmark.seal.fill" : "arrow.counterclockwise.circle.fill")
                .font(.title2)
                .foregroundStyle(verdict.counts ? Palette.known : Palette.review)
                .popIn(delay: 0.1)
            VStack(alignment: .leading, spacing: 4) {
                Text(listener.text.isEmpty ? L.t("沒聽清楚，靠近一點再說一次？", "Didn't catch that. Closer, and once more?") : "「\(listener.text)」")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Palette.ink)
                    .accessibilityIdentifier("speaking-word-heard")
                if verdict == .usedOtherForm, let word {
                    Text(L.t("用了 \(word.word) 的變化形，也算！", "A form of \(word.word): that counts!"))
                        .font(.subheadline)
                        .foregroundStyle(Palette.known)
                }
                if verdict.counts, let word {
                    // Saying it is the strongest recall: it counts as a review
                    // when one is due (or the word was shaky); a word just
                    // learned keeps its wait, and the line says that instead.
                    Label(model.wordUseCounts(word.id)
                          ? L.t("說得出來才是真的會，這次算你複習一次。", "Saying it is knowing it: that counts as a review.")
                          : L.t("說得出來，這個字就更牢了。", "Said it: that word is sticking."),
                          systemImage: "arrow.up.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Palette.known)
                        .accessibilityIdentifier("speaking-word-credit")
                }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background((verdict.counts ? Palette.known : Palette.review).opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("speaking-word-result")
    }
}
