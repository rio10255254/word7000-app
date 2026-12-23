import SwiftUI
import Word7000Core

// What a hand does on paper: it writes the missing word in the gap, ticks and
// crosses with a pen, and turns the card over.

// MARK: Handwriting

extension Font {
    /// What the learner writes, told apart from what is printed. Characters
    /// fall back to the system's Chinese face.
    static func hand(_ size: CGFloat, relativeTo style: Font.TextStyle = .title2) -> Font {
        .custom("BradleyHandITCTT-Bold", size: size, relativeTo: style)
    }
}

/// The keyboard's end of writing on the card: the field itself is never seen,
/// as the letters and the cursor stand in the card's gap. It stays put from
/// one word to the next, so the keyboard stays up.
struct WritingField: View {
    var label: String
    @Binding var text: String
    var chinese = false
    var submitLabel: SubmitLabel = .done
    var focus: FocusState<Bool>.Binding
    var identifier: String
    var submit: () -> Void

    var body: some View {
        TextField(label, text: $text, prompt: Text(verbatim: ""))
            .font(.system(size: 10))
            .foregroundStyle(.clear)
            .tint(.clear)
            // From the leading edge: a touch in the middle leaves the cursor
            // at the end, where the card shows it.
            .multilineTextAlignment(.leading)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .keyboardType(chinese ? .default : .asciiCapable)
            .submitLabel(submitLabel)
            .focused(focus)
            .onSubmit(submit)
            .frame(height: 12)
            .dynamicTypeSize(.large)
            .accessibilityIdentifier(identifier)
    }
}

/// Keeps the gap being written in above the keyboard, however long the
/// sentence: the scroll follows once the keyboard is up and as writing starts.
struct FollowsWriting: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The word being asked.
    var question: String
    var focused: Bool
    var writing: Bool

    func body(content: Content) -> some View {
        ScrollViewReader { proxy in
            content
                .task(id: focused) { await follow(proxy, after: 350) }
                .task(id: writing) { await follow(proxy, after: 60) }
                .task(id: question) { await follow(proxy, after: 450) }
        }
    }

    private func follow(_ proxy: ScrollViewProxy, after milliseconds: Int) async {
        guard focused else { return }
        try? await Task.sleep(for: .milliseconds(milliseconds))
        guard !Task.isCancelled else { return }
        withAnimation(reduceMotion ? nil : Motion.reveal) { proxy.scrollTo(WritingEnd.id, anchor: .bottom) }
    }
}

/// Stands right under the card, for `FollowsWriting` to bring into view.
struct WritingEnd: View {
    static let id = "writing-end"
    var body: some View { Color.clear.frame(height: 1).id(Self.id).accessibilityHidden(true) }
}

// MARK: Pen marks

/// A tick made in one movement: a short stroke down, a long one up and away.
struct PenTick: Shape {
    func path(in rect: CGRect) -> Path {
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height) }
        var path = Path()
        path.move(to: at(0.06, 0.52))
        path.addQuadCurve(to: at(0.36, 0.9), control: at(0.25, 0.64))
        path.addCurve(to: at(0.97, 0.08), control1: at(0.44, 0.62), control2: at(0.68, 0.26))
        return path
    }
}

/// A cross in two quick strokes, neither quite straight.
struct PenCross: Shape {
    func path(in rect: CGRect) -> Path {
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height) }
        var path = Path()
        path.move(to: at(0.14, 0.1))
        path.addQuadCurve(to: at(0.88, 0.92), control: at(0.58, 0.44))
        path.move(to: at(0.9, 0.12))
        path.addQuadCurve(to: at(0.1, 0.88), control: at(0.44, 0.46))
        return path
    }
}

/// A line under something worth it, struck twice as a teacher does under full marks.
struct PenUnderline: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.3))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.1),
                          control: CGPoint(x: rect.midX, y: rect.minY - rect.height * 0.1))
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.12, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX * 0.98, y: rect.minY + rect.height * 0.75),
                          control: CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.6))
        return path
    }
}

/// A tick or a cross, drawn stroke by stroke as it appears.
struct PenMark: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var right: Bool
    var size: CGFloat = 26
    var delay: Double = 0
    @State private var drawn = false

    var body: some View {
        PenMarkShape(right: right)
            .trim(from: 0, to: drawn || reduceMotion ? 1 : 0)
            .stroke(right ? Palette.known : Palette.miss,
                    style: StrokeStyle(lineWidth: max(3, size * 0.13), lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
            .onAppear {
                withAnimation(.easeOut(duration: right ? 0.32 : 0.36).delay(delay)) { drawn = true }
            }
            .accessibilityHidden(true)
    }
}

struct PenMarkShape: Shape {
    var right: Bool
    func path(in rect: CGRect) -> Path { right ? PenTick().path(in: rect) : PenCross().path(in: rect) }
}

/// The double line under full marks, drawn once the number has landed.
struct FullMarksLine: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var color: Color = Palette.known
    var delay: Double = 0.35
    @State private var drawn = false

    var body: some View {
        PenUnderline()
            .trim(from: 0, to: drawn || reduceMotion ? 1 : 0)
            .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            .frame(height: 8)
            .onAppear { withAnimation(.easeOut(duration: 0.4).delay(delay)) { drawn = true } }
            .accessibilityHidden(true)
    }
}

// MARK: Turning over

extension Motion {
    /// A card turning over, front to back. Slowed down for a UI test that
    /// photographs it on the way.
    static let turn = Animation.smooth(duration: AppRuntime.slowTurn ? 8 : 0.44)
    /// A card slipping back under the pile.
    static let tuck = Animation.smooth(duration: AppRuntime.slowTurn ? 4 : 0.5)
}

/// A card with two sides that turns about its upright middle. The side shown
/// follows from how far it has turned, so no step of the turn can be missed
/// and leave the card on edge.
struct TurningCard<Front: View, Back: View>: View, Animatable {
    /// 0 the front, 1 the back.
    var turned: Double
    var front: Front
    var back: Back
    var animatableData: Double { get { turned } set { turned = newValue } }

    init(turned: Double, @ViewBuilder front: () -> Front, @ViewBuilder back: () -> Back) {
        self.turned = turned
        self.front = front()
        self.back = back()
    }

    var body: some View {
        // How near the card is to standing on edge, 0 flat to 1.
        let edge = 1 - abs(turned - 0.5) * 2
        ZStack {
            if turned < 0.5 { front.transition(.identity) } else { back.transition(.identity) }
        }
        .overlay { Color.black.opacity(0.14 * max(0, edge)).allowsHitTesting(false) }
        .rotation3DEffect(.degrees((turned < 0.5 ? turned : turned - 1) * 180), axis: (x: 0, y: 1, z: 0), perspective: 0.35)
        .scaleEffect(1 - 0.04 * max(0, edge))
    }
}
