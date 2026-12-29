import SwiftUI
import Word7000Core

/// AI answers kept on this iPhone, newest last, so reopening a word or a quiz
/// question never spends the learner's daily allowance again, even after a relaunch.
@MainActor
final class SavedAnswers<Value: Codable> {
    private struct Item: Codable {
        let key: String
        let value: Value
    }

    private let url: URL?
    private let limit: Int
    private var items: [Item]?

    init(file: String, limit: Int) {
        url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("AIAnswers", isDirectory: true)
            .appendingPathComponent(file)
        self.limit = limit
    }

    subscript(key: String) -> Value? {
        get { loaded().last { $0.key == key }?.value }
        set {
            var all = loaded().filter { $0.key != key }
            if let newValue { all.append(Item(key: key, value: newValue)) }
            items = Array(all.suffix(limit))
            save()
        }
    }

    private func loaded() -> [Item] {
        if let items { return items }
        let saved = url.flatMap { try? Data(contentsOf: $0) }
            .flatMap { try? JSONDecoder().decode([Item].self, from: $0) } ?? []
        items = saved
        return saved
    }

    private func save() {
        guard let url, let items, let data = try? JSONEncoder().encode(items) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }
}

@MainActor
enum CloudAnswerCache {
    /// Raise when the prompts change enough that saved answers should be asked for again.
    private static let version = 3
    static let explanations = SavedAnswers<CloudAI.Explanation>(file: "explanations-v\(version).json", limit: 300)
    static let quiz = SavedAnswers<CloudAI.QuizExplanation>(file: "quiz-v\(version).json", limit: 300)
    static let questions = SavedAnswers<[AskedQuestion]>(file: "questions-v1.json", limit: 200)
}

/// One question a learner asked about a word, with the tutor's answer.
struct AskedQuestion: Codable, Equatable {
    let question: String
    let reply: CloudAI.Answer
}

/// The AI explanation and questions for one word, opened from a study card
/// so a learner can ask the moment a word puzzles them.
struct AIWordSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var model
    let word: WordEntry

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    AIExplanationSection(word: word)
                    AskAISection(word: word)
                }
                .listRowBackground(StyledRowBackground())
            }
            .warmList()
            .navigationTitle(model.face(word).prompt)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L.t("完成", "Done")) { dismiss() }
                        .accessibilityIdentifier("ai-sheet-done")
                }
            }
        }
    }
}

/// The learner's own questions about one word, answered by the AI tutor.
/// The last five answers per word stay on this iPhone.
struct AskAISection: View {
    @Environment(AppModel.self) private var model
    let word: WordEntry
    @State private var asked: [AskedQuestion] = []
    @State private var question = ""
    @State private var pending: String?
    @State private var loading = false
    @State private var failure: CloudAI.Failure?
    @State private var askCloud = false
    /// Bumped when a question fails, so the field gives a small shake.
    @State private var failures = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focused: Bool

    private var cacheKey: String { "\(model.studyMode.rawValue):\(word.id):\(word.meaningZh)" }
    private var exampleLanguage: String { model.studyMode == .english ? "en-US" : "zh-TW" }
    private var suggestions: [String] {
        [L.t("常見的錯誤用法是什麼？", "What mistakes do learners make with it?"),
         L.t("跟意思相近的字有什麼不同？", "How is it different from similar words?"),
         L.t("口語和正式場合都能用嗎？", "Is it casual, formal or both?")]
    }

    var body: some View {
        if CloudAssistant.shared.offered || !asked.isEmpty {
            Section {
                ForEach(Array(asked.enumerated()), id: \.offset) { _, item in
                    VStack(alignment: .leading, spacing: 8) {
                        LearnerSays(text: item.question)
                        CatSays(mood: .happy) { Text(item.reply.answer) }
                    }
                    .padding(.vertical, 4)
                    .entrance(0, distance: 8)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("ai-ask-answer")
                    ForEach(Array(item.reply.examples.enumerated()), id: \.offset) { _, example in
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(example.sentence)
                                if !example.translation.isEmpty {
                                    Text(example.translation).font(.subheadline).foregroundStyle(.secondary)
                                }
                            }
                            Spacer(minLength: 8)
                            SpeakButton(text: example.sentence, language: exampleLanguage)
                        }
                    }
                }
                if loading {
                    AIThinkingRow(text: Cat.thinking(.answer))
                        .accessibilityIdentifier("ai-ask-loading")
                } else if asked.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(Array(suggestions.enumerated()), id: \.element) { offset, suggestion in
                                Button { send(suggestion) } label: {
                                    Text(suggestion)
                                        .font(.subheadline)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(Palette.accent.opacity(0.12), in: Capsule())
                                }
                                .buttonStyle(SoftPressStyle())
                                .entrance(offset, distance: 8)
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                }
                HStack(spacing: 8) {
                    TextField(L.t("問傻貓關於這個字的問題", "Ask Silly Cat about this word"), text: $question)
                        .submitLabel(.send)
                        .focused($focused)
                        .onSubmit { send() }
                        .accessibilityIdentifier("ai-ask-field")
                    Button { send() } label: {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.title2)
                            .symbolEffect(.bounce, value: reduceMotion ? 0 : asked.count)
                    }
                    .buttonStyle(.borderless)
                    .disabled(question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || loading)
                    .accessibilityLabel(L.t("送出問題", "Send question"))
                    .accessibilityIdentifier("ai-ask-send")
                }
                .shake(trigger: failures, enabled: !reduceMotion)
                if let failure { AIFailureNote(failure: failure) }
                // The explanation above already carries the Plus note; repeat it only when today's allowance ran out here.
                if failure == .quota { PlusAIUpsell() }
            } header: {
                Text(L.t("問傻貓", "Ask Silly Cat"))
            } footer: {
                Text(L.t("只聊這個字 · Claude 線上 AI，可能有誤",
                         "About this word only · Claude online AI, may be wrong"))
            }
            .onAppear { asked = CloudAnswerCache.questions[cacheKey] ?? [] }
            .sensoryFeedback(.impact(weight: .light), trigger: loading) { _, new in new && (model.settings.hapticsEnabled ?? true) }
            .sensoryFeedback(.error, trigger: failures) { _, _ in model.settings.hapticsEnabled ?? true }
            .cloudConsentAlert(isPresented: $askCloud) {
                if IntelligenceSettings.shared.cloudConsent == true, let pending { send(pending) }
                pending = nil
            }
        }
    }

    private func send(_ text: String? = nil) {
        let asking = (text ?? question).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !asking.isEmpty, !loading else { return }
        if CloudAssistant.shared.needsConsent { pending = asking; askCloud = true; return }
        let key = cacheKey
        let input: [String: JSONValue] = [
            "word": .string(String(word.word.prefix(80))),
            "partOfSpeech": .string(String(word.partOfSpeech.prefix(40))),
            "meaning": .string(String(ChineseDisplay.conciseMeaning(word.meaningZh).prefix(240))),
            "question": .string(String(asking.prefix(200))),
            "mode": .string(model.studyMode.rawValue),
        ]
        withAnimation(reduceMotion ? nil : Motion.reveal) {
            loading = true
            failure = nil
        }
        question = ""
        focused = false
        Task {
            defer { withAnimation(reduceMotion ? nil : Motion.reveal) { loading = false } }
            do {
                let reply = try await CloudAssistant.shared.run(.ask, input, as: CloudAI.Answer.self).cleaned()
                let saved = Array(((CloudAnswerCache.questions[key] ?? []) + [AskedQuestion(question: asking, reply: reply)]).suffix(5))
                CloudAnswerCache.questions[key] = saved
                if key == cacheKey { withAnimation(reduceMotion ? nil : Motion.reveal) { asked = saved } }
            } catch is CancellationError {
            } catch {
                withAnimation(reduceMotion ? nil : Motion.reveal) { failure = (error as? CloudAI.Failure) ?? .unavailable }
                failures += 1
                // Give the learner their question back to try again.
                if question.isEmpty { question = asking }
            }
        }
    }
}

/// A tutor-style explanation of one word, on the word page.
struct AIExplanationSection: View {
    @Environment(AppModel.self) private var model
    @Environment(PlusModel.self) private var plus
    let word: WordEntry
    @State private var explanation: CloudAI.Explanation?
    @State private var loading = false
    @State private var failure: CloudAI.Failure?
    @State private var askCloud = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var cacheKey: String { "\(model.studyMode.rawValue):\(word.id):\(word.meaningZh)" }

    var body: some View {
        // The offer stays while its paywall (and the welcome after buying) is open.
        if (CloudAssistant.shared.offered && !plus.holdsOffers) || explanation != nil {
            Section {
                if let explanation {
                    content(explanation)
                } else if loading {
                    AIThinkingRow(text: Cat.thinking(.explain))
                        .accessibilityIdentifier("ai-explain-loading")
                } else {
                    Button(action: start) {
                        Label(L.t("解說用法、搭配和例句", "Explain usage, collocations and examples"), systemImage: "sparkles")
                    }
                    .accessibilityIdentifier("ai-explain")
                    if let failure { AIFailureNote(failure: failure) }
                }
                if explanation != nil {
                    if loading {
                        AIThinkingRow(text: Cat.thinking(.explainAgain), compact: true)
                    } else {
                        // Spends one more request; the current explanation stays until the new one arrives.
                        Button(action: start) {
                            Label(L.t("聽不懂，換個講法", "Didn't get it. Explain it differently"), systemImage: "arrow.clockwise")
                                .font(.subheadline)
                        }
                        .accessibilityIdentifier("ai-explain-again")
                    }
                    if let failure { AIFailureNote(failure: failure) }
                }
                if explanation != nil || failure == .quota { PlusAIUpsell() }
            } header: {
                Text(L.t("傻貓解說", "Silly Cat explains"))
            } footer: {
                if explanation != nil { Text(L.t("背後是 Claude 線上 AI，可能有誤。", "Powered by Claude, Anthropic's online AI, and may contain mistakes.")) }
            }
            .onAppear { explanation = CloudAnswerCache.explanations[cacheKey] }
            .sensoryFeedback(.error, trigger: failure) { _, new in new != nil && (model.settings.hapticsEnabled ?? true) }
            .cloudConsentAlert(isPresented: $askCloud) { if IntelligenceSettings.shared.cloudConsent == true { start() } }
        } else if !AppRuntime.uiTesting || ProcessInfo.processInfo.arguments.contains("-uiTestingUpsell") {
            // Without Plus: what the explanation would give, and the way to it.
            Section {
                PlusUpsellCard(feature: .smartAI,
                               title: L.t("叫傻貓解說這個字", "Have Silly Cat explain this word"),
                               detail: L.t("用法、搭配、例句和常見陷阱，還能追問。", "Usage, collocations, examples and common traps, and you can ask more."),
                               compact: true)
            } header: {
                Text(L.t("傻貓解說", "Silly Cat explains"))
            }
        }
    }

    // Each part of the answer settles in a beat after the one above it.
    @ViewBuilder
    private func content(_ explanation: CloudAI.Explanation) -> some View {
        CatSays(mood: .happy) {
            VStack(alignment: .leading, spacing: 6) {
                Text(explanation.summary).font(.body.weight(.semibold))
                if !explanation.usage.isEmpty { Text(explanation.usage) }
            }
        }
        .padding(.vertical, 4)
        .entrance(0, distance: 8)
        .accessibilityIdentifier("ai-explain-summary")
        if !explanation.collocations.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text(L.t("常見搭配", "Common combinations")).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.accentText)
                Text(explanation.collocations.joined(separator: " · "))
                if model.studyMode == .chinese {
                    let pinyin = explanation.collocations.map(ChineseDisplay.sentencePinyin).filter { !$0.isEmpty }.joined(separator: " · ")
                    if !pinyin.isEmpty { Text(pinyin).font(.callout).foregroundStyle(.secondary) }
                }
            }
            .padding(.vertical, 2)
            .entrance(1, distance: 8)
        }
        ForEach(Array(explanation.examples.enumerated()), id: \.offset) { offset, example in
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(example.sentence)
                    if model.studyMode == .chinese {
                        let pinyin = ChineseDisplay.sentencePinyin(example.sentence)
                        if !pinyin.isEmpty { Text(pinyin).font(.callout).foregroundStyle(.secondary) }
                    }
                    if !example.translation.isEmpty {
                        Text(example.translation).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 8)
                SpeakButton(text: example.sentence, language: model.studyMode == .english ? "en-US" : "zh-TW")
            }
            .padding(.vertical, 2)
            .entrance(2 + offset, distance: 8)
        }
        if !explanation.pitfall.isEmpty {
            Label { Text(explanation.pitfall) } icon: { Image(systemName: "exclamationmark.triangle").foregroundStyle(Palette.reviewText) }
                .entrance(5, distance: 8)
        }
        if !explanation.memoryTip.isEmpty {
            Label { Text(explanation.memoryTip) } icon: { Image(systemName: "lightbulb").foregroundStyle(Palette.knownText) }
                .entrance(6, distance: 8)
        }
    }

    private func start() {
        guard !loading else { return }
        if CloudAssistant.shared.needsConsent { askCloud = true; return }
        let key = cacheKey
        // The example already on the page, so the AI writes new ones.
        let example = model.studyMode == .english ? word.example : word.exampleZh
        let input: [String: JSONValue] = [
            "word": .string(String(word.word.prefix(80))),
            "partOfSpeech": .string(String(word.partOfSpeech.prefix(40))),
            "meaning": .string(String(ChineseDisplay.conciseMeaning(word.meaningZh).prefix(240))),
            "example": .string(String(example.prefix(240))),
            "mode": .string(model.studyMode.rawValue),
        ]
        withAnimation(reduceMotion ? nil : Motion.reveal) {
            loading = true
            failure = nil
        }
        Task {
            defer { withAnimation(reduceMotion ? nil : Motion.reveal) { loading = false } }
            do {
                let value = try await CloudAssistant.shared.run(.explain, input, as: CloudAI.Explanation.self).cleaned()
                CloudAnswerCache.explanations[key] = value
                if key == cacheKey { withAnimation(reduceMotion ? nil : Motion.reveal) { explanation = value } }
            } catch is CancellationError {
            } catch {
                withAnimation(reduceMotion ? nil : Motion.reveal) { failure = (error as? CloudAI.Failure) ?? .unavailable }
            }
        }
    }
}

/// After a wrong quiz answer: why the chosen option does not fit.
struct QuizWhyView: View {
    @Environment(AppModel.self) private var model
    let word: WordEntry
    let question: String
    let correctAnswer: String
    let chosenAnswer: String
    @State private var reply: CloudAI.QuizExplanation?
    @State private var loading = false
    @State private var failure: CloudAI.Failure?
    @State private var askCloud = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var cacheKey: String { "\(model.studyMode.rawValue):\(word.id):\(chosenAnswer)" }

    var body: some View {
        if CloudAssistant.shared.offered || reply != nil {
            VStack(alignment: .leading, spacing: 8) {
                if let reply {
                    CatSays(mood: .smug, size: 32) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(L.t("傻貓說你錯在這：", "Here's where you went wrong:"))
                                .font(.subheadline.weight(.semibold)).foregroundStyle(Palette.accentText)
                            Text(reply.explanation)
                                .accessibilityIdentifier("quiz-why-text")
                        }
                    }
                    .entrance(0, distance: 8)
                    if !reply.memoryTip.isEmpty {
                        Label { Text(reply.memoryTip) } icon: { Image(systemName: "lightbulb").foregroundStyle(Palette.knownText) }
                            .font(.subheadline)
                            .entrance(2, distance: 8)
                    }
                    PlusAIUpsell()
                } else if loading {
                    AIThinkingRow(text: Cat.thinking(.why))
                } else {
                    Button(action: start) {
                        Label(L.t("傻貓，我為什麼錯？", "Silly Cat, why was that wrong?"), systemImage: "sparkles")
                            .font(.subheadline.weight(.semibold))
                    }
                    .accessibilityIdentifier("quiz-why")
                    if let failure { AIFailureNote(failure: failure) }
                    if failure == .quota { PlusAIUpsell() }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .onAppear { reply = CloudAnswerCache.quiz[cacheKey] }
            .sensoryFeedback(.error, trigger: failure) { _, new in new != nil && (model.settings.hapticsEnabled ?? true) }
            .cloudConsentAlert(isPresented: $askCloud) { if IntelligenceSettings.shared.cloudConsent == true { start() } }
        }
    }

    private func start() {
        guard !loading else { return }
        if CloudAssistant.shared.needsConsent { askCloud = true; return }
        let key = cacheKey
        let input: [String: JSONValue] = [
            "question": .string(String(question.prefix(120))),
            "correctAnswer": .string(String(correctAnswer.prefix(240))),
            "chosenAnswer": .string(String(chosenAnswer.prefix(240))),
            "word": .string(String(word.word.prefix(80))),
            "mode": .string(model.studyMode.rawValue),
        ]
        withAnimation(reduceMotion ? nil : Motion.reveal) {
            loading = true
            failure = nil
        }
        Task {
            defer { withAnimation(reduceMotion ? nil : Motion.reveal) { loading = false } }
            do {
                let value = try await CloudAssistant.shared.run(.quizWhy, input, as: CloudAI.QuizExplanation.self).cleaned()
                CloudAnswerCache.quiz[key] = value
                if key == cacheKey { withAnimation(reduceMotion ? nil : Motion.reveal) { reply = value } }
            } catch is CancellationError {
            } catch {
                withAnimation(reduceMotion ? nil : Motion.reveal) { failure = (error as? CloudAI.Failure) ?? .unavailable }
            }
        }
    }
}

/// The AI's read of the learner's recent numbers, on the Me tab. One analysis
/// a day is kept on this iPhone, so opening the tab again costs nothing.
struct AIInsightsSection: View {
    @Environment(AppModel.self) private var model
    @State private var insights: CloudAI.Insights?
    @State private var loading = false
    @State private var failure: CloudAI.Failure?
    @State private var askCloud = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if CloudAssistant.shared.offered || insights != nil {
            Section {
                if let insights {
                    content(insights)
                } else if loading {
                    AIThinkingRow(text: Cat.thinking(.insights))
                        .accessibilityIdentifier("ai-insights-loading")
                } else {
                    Button(action: start) {
                        ActionRow(icon: "sparkles", tint: Palette.chinese, title: L.t("讓傻貓評評我最近學得怎樣", "Let Silly Cat judge my recent practice"),
                                  value: L.t("每天一次", "Once a day"))
                    }
                    .tint(.primary)
                    .accessibilityIdentifier("ai-insights-run")
                    if let failure { AIFailureNote(failure: failure) }
                }
            } header: {
                Text(L.t("傻貓的學習分析", "Silly Cat's verdict"))
            } footer: {
                if insights != nil {
                    Text(L.t("近 14 天紀錄 · Claude 線上 AI，可能有誤",
                             "Last 14 days · Claude online AI, may be wrong"))
                }
            }
            .onAppear(perform: restore)
            .sensoryFeedback(.error, trigger: failure) { _, new in new != nil && (model.settings.hapticsEnabled ?? true) }
            .onChange(of: model.studyMode) { _, _ in insights = nil; restore() }
            .cloudConsentAlert(isPresented: $askCloud) { if IntelligenceSettings.shared.cloudConsent == true { start() } }
        }
    }

    @ViewBuilder
    private func content(_ insights: CloudAI.Insights) -> some View {
        CatSays(mood: .smug, size: 32) {
            VStack(alignment: .leading, spacing: 6) {
                Text(insights.headline)
                    .font(.headline)
                    .foregroundStyle(Palette.chinese)
                    .accessibilityIdentifier("ai-insights-headline")
                Text(insights.summary)
            }
        }
        .padding(.vertical, 4)
        .entrance(0, distance: 8)
        if !insights.strengths.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(L.t("做得好的地方", "Going well")).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.knownText)
                ForEach(insights.strengths, id: \.self) { line in
                    Label { Text(line) } icon: { Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.knownText) }
                        .font(.subheadline)
                }
            }
            .padding(.vertical, 2)
            .entrance(1, distance: 8)
        }
        if !insights.focusWords.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(L.t("要加強的字", "Words to focus on")).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.reviewText)
                ForEach(insights.focusWords, id: \.word) { focus in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(focus.word).font(.body.weight(.semibold))
                        if !focus.tip.isEmpty { Text(focus.tip).font(.subheadline).foregroundStyle(.secondary) }
                    }
                }
            }
            .padding(.vertical, 2)
            .entrance(2, distance: 8)
        }
        let focusIds = model.wordIds(forPrompts: insights.focusWords.map(\.word))
        if !focusIds.isEmpty {
            Button {
                model.startStudySession(onlyIds: focusIds)
                PracticeLaunch.shared.requested = .study
            } label: {
                ActionRow(icon: "play.circle.fill", tint: Palette.review,
                          title: L.t("現在練習這 \(focusIds.count) 個字", "Practice these \(focusIds.count) words now"))
            }
            .tint(.primary)
            .accessibilityIdentifier("ai-insights-practice")
        }
        if !insights.plan.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(L.t("接下來幾天", "Next few days")).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.accentText)
                ForEach(Array(insights.plan.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(index + 1)")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Palette.keyInk)
                            .frame(width: 20, height: 20)
                            .background(Palette.accent.forKey, in: Circle())
                            .popIn(delay: 0.3 + Double(index) * 0.1)
                        Text(step).font(.body)
                    }
                }
            }
            .padding(.vertical, 2)
            .entrance(3, distance: 8)
        }
        PlusAIUpsell()
    }

    private func restore() {
        guard insights == nil, let saved = InsightsStore.today(mode: model.studyMode) else { return }
        insights = saved
    }

    private func start() {
        guard !loading else { return }
        if CloudAssistant.shared.needsConsent { askCloud = true; return }
        let mode = model.studyMode.rawValue
        let input = model.insightsInput()
        withAnimation(reduceMotion ? nil : Motion.reveal) {
            loading = true
            failure = nil
        }
        Task {
            defer { withAnimation(reduceMotion ? nil : Motion.reveal) { loading = false } }
            do {
                let value = try await CloudAssistant.shared.run(.insights, input, as: CloudAI.Insights.self).cleaned()
                InsightsStore.save(value, mode: mode)
                if mode == model.studyMode.rawValue {
                    withAnimation(reduceMotion ? nil : Motion.reveal) { insights = value }
                }
            } catch is CancellationError {
            } catch {
                withAnimation(reduceMotion ? nil : Motion.reveal) { failure = (error as? CloudAI.Failure) ?? .unavailable }
            }
        }
    }
}

/// Under a free learner's AI answer: what Plus would have answered with.
/// Hidden for Plus and the trial, and when online AI is off.
struct PlusAIUpsell: View {
    @State private var paywall: PaywallReason?

    var body: some View {
        let assistant = CloudAssistant.shared
        // Kept while its paywall is open, so the welcome after buying shows.
        if assistant.showsUpgrade || paywall != nil {
            Button { paywall = .locked(.smartAI) } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "sparkles").foregroundStyle(Palette.accentText)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(assistant.lastFailure == .quota
                             ? L.t("Premium 每天可問 \(PlusAI.plusDaily) 次", "Premium gets \(PlusAI.plusDaily) AI answers a day")
                             : L.t("想要更聰明的回答？", "Want sharper answers?"))
                            .font(.headline)
                        Text(L.t("免費版是快速回答。Premium 會讓 AI 先深入思考，再回答口說、單字解說和學習分析，每天 \(PlusAI.plusDaily) 次。",
                                 "Free gives quick answers. With Premium the AI thinks deeper before coaching, explaining words and analyzing your progress, \(PlusAI.plusDaily) times a day."))
                            .font(.subheadline).foregroundStyle(.secondary)
                            .multilineTextAlignment(.leading)
                        if let remaining = assistant.remainingText {
                            Text(remaining).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(SoftPressStyle())
            .accessibilityIdentifier("ai-plus-upsell")
            .sheet(item: $paywall) { reason in PaywallView(reason: reason) }
        }
    }
}

/// The cat thinking it over: its puzzled face, what it is up to, and three
/// dots that keep time.
private struct AIThinkingRow: View {
    var text: String
    var compact = false

    var body: some View {
        HStack(spacing: compact ? 8 : 10) {
            Mascot(mood: .thinking, size: compact ? 24 : 32)
            Text(text)
                .font(compact ? .subheadline : .body)
                .foregroundStyle(.secondary)
            ThinkingDots()
        }
        .accessibilityElement(children: .combine)
    }
}

private struct ThinkingDots: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
            let t = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 3) {
                ForEach(0..<3, id: \.self) { index in
                    let wave = max(0, sin(t * 5 - Double(index) * 0.8))
                    Circle()
                        .fill(Palette.accent)
                        .frame(width: 4, height: 4)
                        .opacity(reduceMotion ? 0.6 : 0.3 + 0.7 * wave)
                        .offset(y: reduceMotion ? 0 : -2.5 * wave)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Why the cat could not answer, in its own words: sleepy when today's
/// allowance is spent, apologetic (by its standards) otherwise.
struct AIFailureNote: View {
    var failure: CloudAI.Failure

    var body: some View {
        HStack(spacing: 8) {
            Mascot(mood: failure == .quota ? .sleepy : .encourage, size: 26)
                .popIn(delay: 0.05)
            Text(failure.message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

extension CloudAI.Failure {
    var message: String {
        switch self {
        case .quota: L.t("今天講太多話了，嘴巴好痠。線上 AI 次數用完，明天再來。", "I've talked enough for today. Online AI allowance used up; back tomorrow.")
        case .busy: L.t("一堆人同時在問我，等一下再試啦。", "Everyone's asking me things at once. Try again in a bit.")
        case .invalidInput: L.t("這個我不回答，換個問法。", "Not answering that. Try asking differently.")
        case .plusRequired: L.t("免費的那次用掉了，開通 Premium 我就繼續幫你。", "Your free one is used up. Get Premium and I'll keep helping.")
        case .unavailable, .signInRequired: L.t("我連不上網路……你檢查一下網路再試？", "I can't get online… check your connection and try again?")
        }
    }
}
