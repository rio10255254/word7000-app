import SwiftUI
import Word7000Core

// The first day back after a break (ComingBack in Word7000Core): Today
// welcomes the learner with a few easy cards instead of a zero-day streak
// and a pile of late reviews.

extension ComingBack.Welcome {
    static var title: String { L.t("歡迎回來", "Welcome back") }

    /// What was learned is not gone.
    var kept: String { L.t("你學過的 \(learned.formatted()) 個字都還在", "All \(learned.formatted()) words you've met are still here") }

    static var relight: String { L.t("今天重新點亮", "Light it again today") }
    static var relightLabel: String { L.t("連續天數今天重新開始", "Your streak starts again today") }

    var action: String { L.t("暖身 \(warmUpIds.count) 張", "Warm up with \(warmUpIds.count)") }

    /// Short: on a small phone the cat's bubble hangs over the card's title,
    /// and the button already says how many cards.
    var greeting: String {
        isLongBreak
            ? L.t("好久不見。忘了很正常。", "It's been a while. Forgetting is normal.")
            : L.t("還認得我嗎？先翻你熟的。", "Remember me? Easy ones first.")
    }
}

/// The streak's flame: burning, or before it is lit again only its outline,
/// waiting to be filled in.
struct StreakFlame: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var lit: Bool
    var bounce = 0
    var outline: Color = .primary

    var body: some View {
        Image(systemName: "flame.fill")
            .foregroundStyle(LinearGradient(colors: [Color(red: 1, green: 0.85, blue: 0.35), Color(red: 1, green: 0.55, blue: 0.25)],
                                            startPoint: .top, endPoint: .bottom))
            .symbolEffect(.bounce, value: bounce)
            .opacity(lit ? 1 : 0)
            .scaleEffect(lit || reduceMotion ? 1 : 0.4, anchor: .bottom)
            .overlay {
                FlameOutline()
                    .stroke(outline, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: [2.4, 3.6]))
                    .opacity(lit ? 0 : 0.9)
            }
            .accessibilityHidden(true)
    }
}

/// A flame drawn in one line, leaning a little to one side at its tip.
private struct FlameOutline: Shape {
    func path(in rect: CGRect) -> Path {
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + rect.width * x, y: rect.minY + rect.height * y) }
        var path = Path()
        path.move(to: at(0.46, 0.04))
        path.addCurve(to: at(0.92, 0.64), control1: at(0.56, 0.26), control2: at(0.92, 0.38))
        path.addCurve(to: at(0.5, 0.97), control1: at(0.92, 0.85), control2: at(0.72, 0.97))
        path.addCurve(to: at(0.08, 0.64), control1: at(0.28, 0.97), control2: at(0.08, 0.85))
        path.addCurve(to: at(0.46, 0.04), control1: at(0.08, 0.4), control2: at(0.42, 0.34))
        return path
    }
}

/// The warm-up is over: the flame lights, and stopping here is as good a
/// choice as going on.
struct WarmUpSummary: View {
    @Environment(AppModel.self) private var model
    @Environment(AccountModel.self) private var account
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var session: StudySession
    var done: () -> Void
    var goOn: () -> Void
    @State private var lit = false
    @State private var signInOpen = false

    /// What is left of today, in one set.
    private var more: Int { model.goalDone ? 0 : model.studyPlan.total }

    var body: some View {
        let count = session.initialCount
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 18) {
                    Spacer(minLength: 24)
                    Text(L.t("\(count) 張，都翻完了", "All \(count) cards done"))
                        .font(.displaySize(36, weight: .bold))
                        .multilineTextAlignment(.center)
                        .entrance(0)
                    HStack(spacing: 8) {
                        StreakFlame(lit: lit, outline: Palette.secondaryLabel)
                        Text(L.t("\(model.progress.streak) 天", "\(model.progress.streak)d"))
                    }
                    .font(.display(.title, weight: .bold))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(L.t("連續 \(model.progress.streak) 天", "\(model.progress.streak)-day streak"))
                    .accessibilityIdentifier("warm-up-streak")
                    .entrance(1)
                    Mascot(mood: .happy, size: 128, hop: lit ? 1 : 0)
                        .padding(.top, 20)
                        .entrance(2)
                    Text(session.knownIds.count * 2 > count
                         ? L.t("手感還在嘛。", "You've still got it.")
                         : L.t("忘了很正常，翻過就會慢慢回來。", "Forgetting is normal. It comes back as you go."))
                        .font(.display(.title2, weight: .semibold))
                        .multilineTextAlignment(.center)
                        .entrance(3)
                    if account.configured, !account.isPermanent {
                        GuestKeepCard(count: count) { signInOpen = true }
                            .entrance(4)
                    }
                    Spacer(minLength: 24)
                    VStack(spacing: 12) {
                        Button(action: done) {
                            Text(L.t("今天這樣就好", "That's enough for today")).font(.title3.weight(.bold)).frame(maxWidth: .infinity)
                        }
                        .prominentAction()
                        .accessibilityIdentifier("warm-up-done")
                        if more > 0 {
                            Button(action: goOn) {
                                Text(L.t("再學 \(more) 個", "\(more) more")).font(.title3.weight(.bold)).frame(maxWidth: .infinity)
                            }
                            .secondaryAction()
                            .accessibilityIdentifier("warm-up-more")
                        }
                    }
                    .entrance(5)
                }
                .padding(.bottom, 8)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
        .sheet(isPresented: $signInOpen) { SignInSheet(reason: .general) }
        .task {
            guard !lit else { return }
            if !reduceMotion { try? await Task.sleep(for: .milliseconds(650)) }
            withAnimation(reduceMotion ? nil : Motion.pop) { lit = true }
        }
        .sensoryFeedback(.success, trigger: lit) { _, now in now && (model.settings.hapticsEnabled ?? true) }
        .soundEffect(trigger: lit) { (_: Bool, now: Bool) -> SoundEffect? in now ? .complete : nil }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("warm-up-summary")
    }
}
