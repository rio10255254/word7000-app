import SwiftUI
import Word7000Core

/// The sentences of a stage once it is over: which came across, which to
/// polish, and what the learner said when acting. Any of them can be said
/// again on the spot, and one said well then counts towards the stars.
struct SpeakingReview: View {
    enum Mark { case said, again, skipped }

    struct Line: Identifiable, Equatable {
        let id: Int
        let text: String
        let mark: Mark
        /// The words (characters) that did not come across.
        var missed: [String] = []
        /// What the learner answered in their own words, if they did.
        var reply: String = ""
        /// Open questions: one way to answer, to compare with and to hear.
        var sample: String = ""
    }

    var lines: [Line]
    var language: String
    /// Opens one line to say again; nil where there is no model to repeat.
    var onAgain: ((Int) -> Void)?

    /// Open questions heard here: their sample answer is written out from then on.
    @State private var heard: Set<Int> = []

    private var toPolish: Int { lines.filter { $0.mark != .said }.count }

    private var heading: String {
        guard onAgain != nil else { return L.t("這次的問題", "This round's questions") }
        return toPolish == 0 ? L.t("這關的句子，都說出來了", "This stage's lines, all said")
            : L.t("還有 \(toPolish) 句可以再練", toPolish == 1 ? "1 line to polish" : "\(toPolish) lines to polish")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(heading)
                .font(.title3.weight(.bold))
                .foregroundStyle(Palette.ink)
                .padding(.bottom, 4)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("speaking-review-heading")
            ForEach(lines) { line in
                if line.id != lines.first?.id { Divider() }
                row(line)
            }
        }
        .card(padding: 16)
        .onChange(of: Speaker.shared.activeText) { _, text in
            guard let text, let line = lines.first(where: { !$0.sample.isEmpty && $0.sample == text }) else { return }
            withAnimation { _ = heard.insert(line.id) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("speaking-review")
    }

    private func row(_ line: Line) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: line.mark == .said ? "checkmark.circle.fill" : line.mark == .again ? "arrow.counterclockwise.circle.fill" : "circle.dashed")
                .font(.title3)
                .foregroundStyle(line.mark == .said ? Palette.knownText : line.mark == .again ? Palette.reviewText : Palette.secondaryLabel)
                .contentTransition(.symbolEffect(.replace))
                .padding(.top, 1)
                .accessibilityLabel(line.mark == .said ? L.t("說好了", "Said") : line.mark == .again ? L.t("可以再練", "To polish") : L.t("還沒說", "Not said yet"))
            VStack(alignment: .leading, spacing: 3) {
                Text(line.text).font(.title3.weight(.semibold)).foregroundStyle(Palette.ink)
                if !line.missed.isEmpty {
                    Text(L.t("留意：\(line.missed.prefix(4).joined(separator: "、"))", "Mind: \(line.missed.prefix(4).joined(separator: ", "))"))
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Palette.reviewText)
                }
                if !line.reply.isEmpty {
                    // One's own words, in one's own colour.
                    Text("\u{201C}\(line.reply)\u{201D}")
                        .font(.body)
                        .foregroundStyle(Palette.accentText)
                        .accessibilityLabel(L.t("你說：\(line.reply)", "You said: \(line.reply)"))
                }
                // The sample answer, once it has been played.
                if !line.sample.isEmpty, heard.contains(line.id) {
                    Text(line.sample)
                        .font(.body)
                        .foregroundStyle(Palette.secondaryLabel)
                        .transition(.opacity)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 0) {
                SpeakButton(text: line.sample.isEmpty ? line.text : line.sample, language: language)
                if let onAgain {
                    Button { onAgain(line.id) } label: { Image(systemName: "mic.fill") }
                        .buttonStyle(CoachDiscStyle(tint: line.mark == .said ? Palette.secondaryLabel : Palette.accent, size: 38))
                        .frame(width: 44, height: 44)
                        .accessibilityLabel(L.t("再說一次這句", "Say this line again"))
                        .accessibilityIdentifier("speaking-review-again-\(line.id)")
                }
            }
        }
        .padding(.vertical, 10)
    }
}

/// One line of the stage to say again, over the result.
struct SpeakingAgainSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var sentence: String
    var translation: String
    var chinese: Bool
    var partner: ShadowStepView.Partner
    var onDone: (ShadowStepView.Take) -> Void

    private var language: String { chinese ? "zh-TW" : "en-US" }

    var body: some View {
        NavigationStack {
            ShadowStepView(sentence: sentence, translation: translation, chinese: chinese, partner: partner,
                           nextTitle: L.done, nextIcon: "checkmark", onDone: onDone)
                .padding(.horizontal, Metrics.gutter)
                .padding(.bottom, 8)
                .background { AmbientBackground(tint: Palette.known) }
                .navigationTitle(L.t("再說一次", "Say it again"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { dismiss() } label: { Image(systemName: "xmark") }
                            .accessibilityLabel(L.close)
                            .accessibilityIdentifier("speaking-again-close")
                    }
                }
        }
        .task {
            let preferences = model.settings.speech ?? SpeechPreferences()
            guard preferences.autoReadQuestions ?? true, !AppRuntime.uiTesting else { return }
            do { try await Task.sleep(for: .milliseconds(600)) } catch { return }
            Speaker.shared.speak(sentence, language: language, preferences: preferences)
        }
        .onDisappear { Speaker.shared.stop() }
    }
}
