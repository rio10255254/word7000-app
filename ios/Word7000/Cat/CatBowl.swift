import SwiftUI
import Word7000Core

// The bowl beside it fills a bite per word.

/// Its bowl, seen from the side, and the biscuits heaped in it.
struct CatBowl: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var fraction: Double
    var width: CGFloat

    /// Where each biscuit lies: three, two, and one on top.
    private static let heap = [CGPoint(x: -0.19, y: 0), CGPoint(x: 0.19, y: 0), CGPoint(x: 0, y: 0.01),
                               CGPoint(x: -0.1, y: 0.13), CGPoint(x: 0.1, y: 0.13), CGPoint(x: 0, y: 0.25)]

    private var biscuits: Int {
        fraction <= 0 ? 0 : max(1, Int((fraction * Double(Self.heap.count)).rounded(.down)))
    }

    var body: some View {
        let w = width
        return ZStack(alignment: .bottom) {
            ForEach(Self.heap.indices, id: \.self) { index in
                let spot = Self.heap[index]
                let there = index < biscuits
                let falls: CGFloat = there || reduceMotion ? 0 : w * 0.5
                let lies: CGFloat = w * (0.34 + spot.y)
                Circle()
                    .fill(RadialGradient(colors: [Color(red: 0.86, green: 0.6, blue: 0.34), Color(red: 0.62, green: 0.36, blue: 0.18)],
                                         center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: w * 0.16))
                    .frame(width: w * 0.24, height: w * 0.2)
                    .offset(x: spot.x * w, y: -lies - falls)
                    .opacity(there ? 1 : 0)
                    .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.6).delay(Double(index) * 0.09), value: biscuits)
            }
            CatDish()
                .fill(LinearGradient(colors: [Color(red: 0.45, green: 0.56, blue: 0.7), Color(red: 0.31, green: 0.41, blue: 0.54)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: w * 0.92, height: w * 0.4)
                .overlay {
                    Image(systemName: "fish.fill")
                        .font(.system(size: w * 0.19, weight: .bold))
                        .foregroundStyle(MascotBubble.cream.opacity(0.9))
                }
            Capsule()
                .fill(MascotBubble.cream)
                .overlay { Capsule().strokeBorder(Color.black.opacity(0.12), lineWidth: 0.5) }
                .frame(width: w, height: w * 0.1)
                .offset(y: -w * 0.36)
        }
        .frame(width: w, height: w * 0.86, alignment: .bottom)
        .accessibilityHidden(true)
    }
}

/// The side of a dish: narrower toward the foot.
private struct CatDish: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - rect.width * 0.2, y: rect.maxY),
                          control: CGPoint(x: rect.maxX - rect.width * 0.05, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.2, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.minY),
                          control: CGPoint(x: rect.minX + rect.width * 0.05, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// The bowl rocks when it is patted, and trembles while it is eaten from.
struct BowlJostle: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var pats: Int
    var meals = 0

    func body(content: Content) -> some View {
        content
            .keyframeAnimator(initialValue: 0.0, trigger: reduceMotion ? 0 : pats) { view, tilt in
                view.rotationEffect(.degrees(tilt), anchor: .bottom)
            } keyframes: { _ in
                // The paw comes down twice (see `CatPose`, begging).
                LinearKeyframe(0, duration: 0.72)
                CubicKeyframe(-8, duration: 0.09)
                SpringKeyframe(0, duration: 0.38, spring: .bouncy)
                CubicKeyframe(-9, duration: 0.09)
                SpringKeyframe(0, duration: 0.5, spring: .bouncy)
            }
            .keyframeAnimator(initialValue: 0.0, trigger: reduceMotion ? 0 : meals) { view, push in
                view.offset(x: push)
            } keyframes: { _ in
                LinearKeyframe(0, duration: 0.6)
                CubicKeyframe(-2, duration: 0.3)
                CubicKeyframe(1, duration: 0.4)
                CubicKeyframe(-2, duration: 0.4)
                CubicKeyframe(1, duration: 0.4)
                SpringKeyframe(0, duration: 0.4, spring: .smooth)
            }
    }
}
