import SwiftUI

/// Settles a suggestion into place a beat after the one above it. It never
/// starts fully transparent, so it stays readable while it moves.
struct CoachArrival: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var order: Int
    @State private var arrived = false

    func body(content: Content) -> some View {
        let settled = arrived || reduceMotion
        return content
            .opacity(settled ? 1 : 0.3)
            .offset(y: settled ? 0 : 10)
            .onAppear {
                guard !arrived, !reduceMotion else { return }
                withAnimation(.spring(response: 0.5, dampingFraction: 0.82).delay(0.1 + Double(order) * 0.07)) { arrived = true }
            }
    }
}

/// The heading of a part of the cat's message (its corrections): a small
/// line in the accent, as the rest of the chat.
struct CoachHeader: View {
    var title: String
    var icon: String?

    var body: some View {
        Label {
            Text(title)
        } icon: {
            if let icon { Image(systemName: icon) }
        }
        .font(.subheadline.weight(.bold))
        .foregroundStyle(Palette.accentText)
    }
}

/// A round paper key for the recording's small controls in the collage,
/// with a hard ink shadow it is pressed onto; a plain icon in leather.
struct CoachDiscStyle: ButtonStyle {
    var tint: Color
    var size: CGFloat = 44

    func makeBody(configuration: Configuration) -> some View {
        CoachDisc(configuration: configuration, tint: tint, size: size)
    }
}

private struct CoachDisc: View {
    @Environment(\.appStyle) private var appStyle
    @Environment(\.isEnabled) private var isEnabled
    let configuration: ButtonStyleConfiguration
    var tint: Color
    var size: CGFloat

    var body: some View {
        let pressed = configuration.isPressed
        if appStyle == .collage {
            configuration.label
                .font(.headline)
                .foregroundStyle(tint.forText)
                .frame(width: size, height: size)
                .background { Circle().fill(PaperKind.ivory.color).overlay { Circle().strokeBorder(Collage.ink.opacity(0.85), lineWidth: 1.5) } }
                .background { Circle().fill(Collage.ink.opacity(0.8)).offset(x: pressed ? 0 : 2.5, y: pressed ? 0 : 2.5) }
                .offset(x: pressed ? 2.5 : 0, y: pressed ? 2.5 : 0)
                .opacity(isEnabled ? 1 : 0.45)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Circle())
        } else {
            configuration.label
                .font(.headline)
                .foregroundStyle(tint.forText)
                .frame(width: size, height: size)
                .background(tint.opacity(0.12), in: Circle())
                .opacity(isEnabled ? (pressed ? 0.5 : 1) : 0.45)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
    }
}

/// The big record key: a disc of colour with an ink edge and a hard shadow
/// in the collage, a soft-shadowed disc in leather. It pushes in when held.
struct MicKeyStyle: ButtonStyle {
    var live: Bool
    /// Smaller where it sits in a chat's bottom bar.
    var size: CGFloat = 112

    func makeBody(configuration: Configuration) -> some View {
        MicKey(configuration: configuration, live: live, size: size)
    }
}

private struct MicKey: View {
    @Environment(\.appStyle) private var appStyle
    @Environment(\.isEnabled) private var isEnabled
    let configuration: ButtonStyleConfiguration
    var live: Bool
    var size: CGFloat = 112

    var body: some View {
        let pressed = configuration.isPressed
        let tint = live ? Palette.miss : Palette.accent
        let collage = appStyle == .collage
        configuration.label
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background { Circle().fill(tint) }
            .overlay { if collage { Circle().strokeBorder(Collage.ink.opacity(0.85), lineWidth: 2) } }
            .background {
                if collage {
                    Circle().fill(Collage.ink.opacity(0.8)).offset(x: pressed ? 0 : 4, y: pressed ? 0 : 5)
                }
            }
            .shadow(color: collage ? .clear : tint.opacity(0.35), radius: 14, y: 6)
            .offset(x: collage && pressed ? 4 : 0, y: collage && pressed ? 5 : 0)
            .scaleEffect(!collage && pressed ? 0.96 : 1)
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(Circle())
    }
}

