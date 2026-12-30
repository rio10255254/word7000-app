import SwiftUI
import Word7000Core

/// The word the cat has brought: one card, held up in its mouth. Turn it over,
/// say whether you knew it, and it is off to its bowl.
struct CatWordSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var word: WordEntry
    var collar: String?
    var answer: (Bool) -> Void

    @State private var turned = false
    @State private var hop = 0

    var body: some View {
        let face = model.face(word)
        VStack(spacing: 20) {
            VStack(spacing: -16) {
                Mascot(build: Mascot.Build(collar: collar), mood: turned ? .smug : .idle, size: 112, hop: hop)
                card(face)
            }
            .padding(.top, 30)
            ButtonRow {
                if turned {
                    Button { answer(false) } label: {
                        Label(L.dontKnow, systemImage: "xmark").font(.title3.weight(.bold)).frame(maxWidth: .infinity)
                    }
                    .secondaryAction(tint: Palette.miss)
                    .accessibilityIdentifier("cat-word-missed")
                    Button { answer(true) } label: {
                        Label(L.knowIt, systemImage: "checkmark").font(.title3.weight(.bold)).frame(maxWidth: .infinity)
                    }
                    .prominentAction(tint: Palette.known)
                    .accessibilityIdentifier("cat-word-known")
                } else {
                    Button(action: turn) {
                        Text(L.showAnswer).font(.title3.weight(.bold)).frame(maxWidth: .infinity)
                    }
                    .prominentAction()
                    .accessibilityIdentifier("cat-word-show")
                }
            }
            .padding(.bottom, 12)
        }
        .padding(.horizontal, Metrics.gutter)
        .background { Palette.background.ignoresSafeArea() }
        .fittedSheet(scrolls: true)
        .onDisappear { Speaker.shared.stop() }
    }

    private func card(_ face: WordFace) -> some View {
        VStack(spacing: 10) {
            Text(face.prompt)
                .font(.system(size: 42, weight: .heavy, design: .serif))
                .foregroundStyle(Self.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityIdentifier("cat-word")
            HStack(spacing: 6) {
                if !face.promptDetail.isEmpty {
                    Text(face.promptDetail).font(.title3).foregroundStyle(Self.ink.opacity(0.7))
                }
                SpeakButton(text: face.speakText, language: face.speakLanguage)
            }
            if turned {
                VStack(spacing: 10) {
                    Rectangle().fill(Self.ink.opacity(0.15)).frame(height: 1).padding(.horizontal, 30)
                    Text(face.answer)
                        .font(.title.weight(.bold))
                        .foregroundStyle(Self.ink)
                    if !face.examplePrimary.isEmpty {
                        Text(face.examplePrimary)
                            .font(.title3)
                            .foregroundStyle(Self.ink.opacity(0.75))
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .transition(.opacity)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 22)
        .padding(.top, 26)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(MascotBubble.cream)
                .shadow(color: .black.opacity(0.14), radius: 8, y: 4)
        }
        .overlay(alignment: .top) {
            // Its paws on the top edge.
            HStack(spacing: 40) {
                ForEach(0..<2, id: \.self) { _ in
                    Capsule().fill(Color(red: 1, green: 0.95, blue: 0.86))
                        .overlay { Capsule().strokeBorder(Self.ink.opacity(0.16), lineWidth: 1) }
                        .frame(width: 22, height: 15)
                }
            }
            .offset(y: -7)
            .accessibilityHidden(true)
        }
        // The card is cream in dark mode too.
        .environment(\.colorScheme, .light)
        .contentShape(Rectangle())
        .onTapGesture(perform: turn)
    }

    private static let ink = Color(red: 0.24, green: 0.16, blue: 0.11)

    private func turn() {
        guard !turned else { return }
        withAnimation(reduceMotion ? nil : Motion.reveal) { turned = true }
        hop += 1
    }
}
