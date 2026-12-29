import SwiftUI

/// WordCat Next: the keys at the end of every round, in one order. The
/// missed words again lead when there are any, Done is always there (never
/// only the ✕ in the corner), and another round is a quiet link under them,
/// called the same everywhere.
struct RoundEndActions: View {
    @Environment(AppModel.self) private var model
    /// Words missed this round; with `reviewMissed`, going over them leads,
    /// unless the day is done or the round was a hard one: then the cat says
    /// to rest, and Done leads as it does.
    var missed: Int = 0
    var reviewMissed: (() -> Void)? = nil
    var reviewTitle: String? = nil
    var reviewId = "round-review-missed"
    var done: () -> Void
    var doneId = "round-done"
    /// One more thing worth doing, under Done (today's words in a quiz).
    var extra: (() -> Void)? = nil
    var extraTitle = ""
    var extraId = "round-extra"
    var again: (() -> Void)? = nil
    var againTitle: String = L.nextSession
    var againId = "round-again"

    var body: some View {
        VStack(spacing: 12) {
            if missed > 0, let reviewMissed, model.restsAfterRound {
                doneKey
                Button(action: reviewMissed) {
                    Text(reviewTitle ?? L.practiceMissed(missed)).font(.title3.weight(.bold)).frame(maxWidth: .infinity)
                }
                .secondaryAction(tint: Palette.review)
                .accessibilityIdentifier(reviewId)
            } else if missed > 0, let reviewMissed {
                Button(action: reviewMissed) {
                    Text(reviewTitle ?? L.practiceMissed(missed)).font(.title3.weight(.bold)).frame(maxWidth: .infinity)
                }
                .prominentAction(tint: Palette.review)
                .accessibilityIdentifier(reviewId)
                Button(action: done) {
                    Text(L.done).font(.title3.weight(.bold)).frame(maxWidth: .infinity)
                }
                .secondaryAction()
                .accessibilityIdentifier(doneId)
            } else {
                doneKey
            }
            if let extra {
                Button(action: extra) {
                    Text(extraTitle).font(.headline).frame(maxWidth: .infinity)
                }
                .secondaryAction()
                .accessibilityIdentifier(extraId)
            }
            if let again {
                Button(action: again) {
                    Text(againTitle)
                        .font(.headline)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(SoftPressStyle())
                .foregroundStyle(Palette.accentText)
                .accessibilityIdentifier(againId)
            }
        }
    }

    private var doneKey: some View {
        Button(action: done) {
            Text(L.done).font(.title3.weight(.bold)).frame(maxWidth: .infinity)
        }
        .prominentAction()
        .accessibilityIdentifier(doneId)
    }
}

/// The page at the end of a round: as tall as the screen, its keys at the
/// foot; on a small phone, or with large text, it scrolls instead of being cut.
struct RoundEndPage<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                content.frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            // The cat and its stamp may stand out past the page's margins.
            .scrollClipDisabled()
        }
    }
}
