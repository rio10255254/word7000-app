import SwiftUI

// How a thing is used, shown on the thing itself instead of written beside it:
// a hand taps it, or it moves the way it can be moved, until the learner has
// done it once (AppModel.KeyHint keeps what has been learned).

/// A hand and the ripple of its tap. `pressed` follows the thing under it.
struct TapHand: View {
    var pressed: Bool
    var size: CGFloat = 28
    var tint: Color = Palette.accent
    /// What it shows, for UI tests; it is never up while VoiceOver runs.
    var label: String

    var body: some View {
        Image(systemName: "hand.tap.fill")
            .font(.system(size: size))
            .foregroundStyle(tint)
            .scaleEffect(pressed ? 0.82 : 1)
            .offset(y: pressed ? -4 : 0)
            .background {
                // The ripple: tight as the finger lands, then out and away.
                Circle()
                    .strokeBorder(tint, lineWidth: 2)
                    .frame(width: size * 1.6, height: size * 1.6)
                    .scaleEffect(pressed ? 0.6 : 1.8)
                    .opacity(pressed ? 0.6 : 0)
            }
            .accessibilityLabel(label)
            .accessibilityIdentifier("tap-hand")
            .allowsHitTesting(false)
    }
}

enum TapDemo {
    /// Presses and lets go `times` times, as a finger would. Stops when the
    /// task around it is cancelled; whoever starts it lets go again first.
    @MainActor
    static func play(times: Int, press: (Bool) -> Void) async {
        for _ in 0..<times {
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.16)) { press(true) }
            try? await Task.sleep(for: .milliseconds(260))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) { press(false) }
            try? await Task.sleep(for: .milliseconds(1100))
            guard !Task.isCancelled else { return }
        }
    }
}
