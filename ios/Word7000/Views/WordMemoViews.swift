import SwiftUI
import Word7000Core

// The learner's own way to remember a word (WordMemo in Word7000Core),
// written on the answer side of its card in their own blue ink.

extension AppModel {
    func memo(for wordId: String) -> String { customSets.memo(for: wordId) }

    /// Whether the cat may ask about this word: nothing written yet, and not
    /// asked today.
    func memoAskDue(_ wordId: String) -> Bool {
        memo(for: wordId).isEmpty && !(settings.memoAskedDay == today && (settings.memoAskedIds ?? []).contains(wordId))
    }

    func noteMemoAsked(_ wordId: String) {
        settings.memoAskedIds = (settings.memoAskedDay == today ? settings.memoAskedIds ?? [] : []) + [wordId]
        settings.memoAskedDay = today
        scheduleSave()
    }
}

extension Palette {
    /// The learner's pen.
    static let pen = chinese
}

/// Under the example: a faint pencil on the empty lines, or what was written.
/// Either opens the page to write on.
struct MemoLine: View {
    @Environment(AppModel.self) private var model
    var word: WordEntry
    @State private var writing = false

    var body: some View {
        let memo = model.memo(for: word.id)
        Button { writing = true } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                if !memo.isEmpty {
                    Text(memo)
                        .font(.hand(25))
                        .foregroundStyle(Palette.pen)
                        .lineSpacing(5)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Image(systemName: "pencil")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(memo.isEmpty ? Palette.secondaryLabel : Palette.pen)
                    .opacity(0.75)
            }
            .frame(maxWidth: memo.isEmpty ? nil : .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressStyle())
        .accessibilityLabel(memo.isEmpty ? L.t("寫下你的記法", "Write your own way to remember it")
                            : L.t("你的記法：\(memo)", "Your note: \(memo)"))
        .accessibilityHint(memo.isEmpty ? "" : L.t("修改", "Edit"))
        .accessibilityIdentifier("word-memo")
        .sheet(isPresented: $writing) { MemoEditor(word: word).fittedSheet() }
    }
}

/// One line of paper to write on: how would you remember it?
struct MemoEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var word: WordEntry
    @State private var text = ""
    @State private var loaded = false
    @FocusState private var focused: Bool

    var body: some View {
        let face = model.face(word)
        VStack(alignment: .leading, spacing: 22) {
            RoutineCatLine(text: L.t("你會怎麼記？", "How would you remember it?"), mood: .thinking)
            VStack(alignment: .leading, spacing: 4) {
                Text(face.prompt).font(.display(.title, weight: .bold)).foregroundStyle(Palette.ink)
                Text(face.answer).font(.title3).foregroundStyle(Palette.secondaryLabel)
            }
            .lineLimit(2)
            .minimumScaleFactor(0.7)
            TextField(L.t("諧音、畫面、故事都可以", "A sound, a picture, a story"), text: $text, axis: .vertical)
                .font(.hand(26))
                .foregroundStyle(Palette.pen)
                .tint(Palette.accent)
                .lineLimit(1...3)
                .focused($focused)
                .submitLabel(.done)
                .onChange(of: text) { _, value in
                    // Return finishes; a memo is one line of thought.
                    if value.contains(where: \.isNewline) {
                        text = value.filter { !$0.isNewline }
                        save()
                    } else if value.count > WordMemo.maxLength {
                        text = String(value.prefix(WordMemo.maxLength))
                    }
                }
                .padding(.bottom, 10)
                .overlay(alignment: .bottom) {
                    InkLine(seed: 4, wobble: 1.2)
                        .stroke(Palette.pen.opacity(0.8), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .frame(height: 6)
                }
                .accessibilityIdentifier("memo-input")
            ButtonRow {
                Button { dismiss() } label: {
                    Text(L.t("先不要", "Not now")).font(.title3.weight(.bold)).frame(maxWidth: .infinity)
                }
                .secondaryAction()
                .accessibilityIdentifier("memo-cancel")
                Button(action: save) {
                    Text(L.t("寫在卡片上", "Write it down")).font(.title3.weight(.bold)).frame(maxWidth: .infinity)
                }
                .prominentAction()
                // An emptied line clears the note.
                .disabled(WordMemo.clean(text) == model.memo(for: word.id))
                .accessibilityIdentifier("memo-save")
            }
        }
        .padding(.horizontal, Metrics.gutter + 4)
        .padding(.top, 28)
        .padding(.bottom, 14)
        .background { Palette.background.ignoresSafeArea() }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            text = model.memo(for: word.id)
            focused = true
        }
    }

    private func save() {
        model.writeMemo(text, for: word.id)
        dismiss()
    }
}
