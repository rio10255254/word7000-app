import SwiftUI

// How a thing is used, shown by the thing itself instead of written beside it
// or pointed at: paper lifts at its corner, a key breathes, a day floats up.
// Slow, quiet and in the thing's own material, until the learner has done it
// once (AppModel.KeyHint keeps what has been learned).

// MARK: Paper

/// The study card's corner, lifted by `lift` (0 flat, 1 well up).
private enum CornerLift {
    static let reach: CGFloat = 78
    /// The square the turned corner is drawn in.
    static let box: CGFloat = 110
}

/// A sheet without the corner that has lifted. It reaches past the sheet's
/// edges, so a shadow drawn around it is kept.
struct LiftedCornerCut: Shape {
    var lift: CGFloat
    var animatableData: CGFloat { get { lift } set { lift = newValue } }

    func path(in rect: CGRect) -> Path {
        let out: CGFloat = 60, cut = CornerLift.reach * max(0, lift)
        guard cut > 0.5 else { return Path(rect.insetBy(dx: -out, dy: -out)) }
        var path = Path()
        path.move(to: CGPoint(x: rect.minX - out, y: rect.minY - out))
        path.addLine(to: CGPoint(x: rect.maxX + out, y: rect.minY - out))
        path.addLine(to: CGPoint(x: rect.maxX + out, y: rect.maxY - cut - out))
        path.addLine(to: CGPoint(x: rect.maxX - cut - out, y: rect.maxY + out))
        path.addLine(to: CGPoint(x: rect.minX - out, y: rect.maxY + out))
        path.closeSubpath()
        return path
    }
}

/// The back of the lifted corner, rolled over the sheet, in the sheet's paper.
struct LiftedCorner: View, Animatable {
    @Environment(\.colorScheme) private var colorScheme
    var lift: CGFloat
    var paper: Color
    var animatableData: CGFloat { get { lift } set { lift = newValue } }

    var body: some View {
        let turn = CornerLift.reach * max(0, lift) / CornerLift.box
        let light = colorScheme == .dark ? 0.12 : 0.4
        let shade = LinearGradient(stops: [.init(color: .black.opacity(0.2), location: 0),
                                           .init(color: .white.opacity(light), location: 0.24),
                                           .init(color: .black.opacity(0.01), location: 0.55),
                                           .init(color: .black.opacity(0.07), location: 1)],
                                   startPoint: UnitPoint(x: 1 - turn / 2, y: 1 - turn / 2),
                                   endPoint: UnitPoint(x: 1 - turn, y: 1 - turn))
        CornerFlap(lift: lift)
            .fill(paper)
            .overlay { PaperGrain(opacity: 0.6).blendMode(.multiply).clipShape(CornerFlap(lift: lift)) }
            .overlay { CornerFlap(lift: lift).fill(shade) }
            .frame(width: CornerLift.box, height: CornerLift.box)
            .compositingGroup()
            .shadow(color: .black.opacity(0.2 * Double(min(1, lift * 2))), radius: 4, x: -3, y: -2)
            .opacity(lift > 0.02 ? 1 : 0)
            .allowsHitTesting(false)
    }

    /// The corner folded back over the crest, its edges bowed as paper bends.
    private struct CornerFlap: Shape {
        var lift: CGFloat

        func path(in rect: CGRect) -> Path {
            let cut = CornerLift.reach * max(0, lift)
            func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.maxX - x * cut, y: rect.maxY - y * cut) }
            var path = Path()
            path.move(to: at(0, 1))
            path.addQuadCurve(to: at(0.8, 0.97), control: at(0.42, 1.04))
            path.addQuadCurve(to: at(0.97, 0.8), control: at(0.98, 0.98))
            path.addQuadCurve(to: at(1, 0), control: at(1.04, 0.42))
            path.addQuadCurve(to: at(0, 1), control: at(0.43, 0.43))
            path.closeSubpath()
            return path
        }
    }
}

/// What is written on the back, soaking through like ink as the paper lifts.
struct InkThrough: View, Animatable {
    var text: String
    var lift: CGFloat
    var animatableData: CGFloat { get { lift } set { lift = newValue } }

    var body: some View {
        Text(text)
            .font(.display(.title, weight: .bold))
            .lineLimit(1)
            .foregroundStyle(Palette.ink)
            .blur(radius: 7 - 3 * lift)
            .opacity(0.42 * Double(max(0, lift)))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

// MARK: Light

/// A soft glow that swells and sinks behind a key at the pace of a breath.
struct BreathingHalo: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var size: CGFloat
    var tint: Color = Palette.accent
    /// What it invites to, for UI tests; it is never up while VoiceOver runs.
    var label: String
    @State private var full = false

    var body: some View {
        Circle()
            .fill(RadialGradient(colors: [tint.opacity(0.5), tint.opacity(0.22), tint.opacity(0)],
                                 center: .center, startRadius: size * 0.42, endRadius: size * 0.82))
            .frame(width: size * 1.64, height: size * 1.64)
            .scaleEffect(full || reduceMotion ? 1 : 0.78)
            .opacity(full || reduceMotion ? 1 : 0.25)
            .allowsHitTesting(false)
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityIdentifier("invitation")
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1.7).repeatForever(autoreverses: true)) { full = true }
            }
    }
}

/// A pencil that draws a short line once and rests beside it.
struct PencilMark: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Draws the line; otherwise it is there already.
    var draws: Bool
    @State private var drawn: CGFloat = 0

    var body: some View {
        let at = draws && !reduceMotion ? drawn : 1
        ZStack {
            Squiggle()
                .trim(from: 0, to: at)
                .stroke(Palette.accent.opacity(0.55), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .frame(width: 24, height: 5)
                .offset(y: 11)
            Image(systemName: "pencil")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Palette.accentText)
                .offset(x: -8 + 14 * at, y: -1)
        }
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
        .onAppear {
            guard draws, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.1).delay(0.5)) { drawn = 1 }
        }
    }

    private struct Squiggle: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addCurve(to: CGPoint(x: rect.maxX, y: rect.midY),
                          control1: CGPoint(x: rect.width * 0.35, y: rect.minY - 3),
                          control2: CGPoint(x: rect.width * 0.6, y: rect.maxY + 3))
            return path
        }
    }
}
