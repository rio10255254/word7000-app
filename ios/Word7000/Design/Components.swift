import SwiftUI

/// Today's progress as a ring, with the count in the middle. It fills up from
/// empty the first time it appears and glows softly once the goal is met.
struct ProgressRing<Label: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var fraction: Double
    var color: Color
    var lineWidth: CGFloat = 12
    /// The unfilled part of the ring.
    var track: Color = Palette.fill
    @ViewBuilder var label: () -> Label
    /// What the ring draws right now; nil until it has appeared.
    @State private var shown: Double? = nil

    var body: some View {
        let drawn = min(1, max(0, reduceMotion ? fraction : shown ?? 0))
        let complete = fraction >= 1
        ZStack {
            Circle()
                .stroke(track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, drawn))
                .stroke(AngularGradient(colors: [color.opacity(0.6), color], center: .center, startAngle: .degrees(0), endAngle: .degrees(360)),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: color.opacity(complete ? 0.45 : 0), radius: complete ? lineWidth * 0.7 : 0)
                .animation(reduceMotion ? nil : Motion.reveal, value: complete)
            // A small glowing head riding the end of the fill, like a bead of light.
            if drawn > 0.03, !complete {
                Color.clear
                    .overlay(alignment: .top) {
                        Circle()
                            .fill(Color.white.opacity(0.95))
                            .frame(width: lineWidth * 0.62, height: lineWidth * 0.62)
                            .shadow(color: color, radius: lineWidth * 0.5)
                            .shadow(color: .white.opacity(0.7), radius: lineWidth * 0.25)
                            .offset(y: -lineWidth * 0.31)
                    }
                    .rotationEffect(.degrees(360 * drawn))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            label()
        }
        .onAppear {
            guard shown == nil else { return }
            withAnimation(Motion.fill.delay(0.12)) { shown = fraction }
        }
        .onChange(of: fraction) { _, value in
            withAnimation(Motion.fill) { shown = value }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue("\(Int((fraction * 100).rounded()))%")
    }
}

/// A big rounded number over a small caption. The number rolls up from zero
/// the first time it appears.
struct StatTile: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var value: Int?
    var label: String
    var color: Color = .primary
    @State private var rolled = false

    var body: some View {
        let shown = rolled || reduceMotion ? value : value.map { _ in 0 }
        VStack(spacing: 2) {
            Text(shown.map { String($0) } ?? "–")
                .font(.displaySize(42, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(color.forText)
                .contentTransition(.numericText(value: Double(shown ?? 0)))
                // Later changes roll too, not only the first roll-up.
                .animation(reduceMotion ? nil : Motion.fill, value: value)
                .accessibilityLabel(value.map { String($0) } ?? L.t("尚無資料", "No data"))
            Text(label)
                .font(.body)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .onAppear {
            guard !rolled else { return }
            withAnimation(Motion.entrance(2)) { rolled = true }
        }
    }
}

/// A Settings-style row: tinted icon square, title, optional value, chevron.
struct ActionRow: View {
    var icon: String
    var tint: Color
    var title: String
    var value: String? = nil
    /// A "Premium" badge for features locked right now.
    var locked = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(tint, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text(title)
                .font(.body)
                .foregroundStyle(.primary)
            Spacer(minLength: 8)
            if let value {
                Text(value)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            if locked { PlusBadge() }
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Palette.tertiaryLabel)
        }
        .contentShape(Rectangle())
    }
}

/// A capsule tag, e.g. the level of a word.
struct Tag: View {
    var text: String
    var color: Color = Palette.accent

    var body: some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(color.forText)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.14), in: Capsule())
    }
}

/// Thin linear progress for a session, with a soft glow on the filled part.
struct SessionBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var fraction: Double
    var tint: Color = Palette.accent
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.fill)
                Capsule()
                    .fill(LinearGradient(colors: [tint.opacity(0.65), tint], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(6, proxy.size.width * min(1, fraction)))
                    .shadow(color: tint.opacity(0.35), radius: 4)
                    .animation(reduceMotion ? nil : Motion.fill, value: fraction)
                    .animation(reduceMotion ? nil : Motion.reveal, value: tint)
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// A result's score: a filling ring in the leather style, a rubber stamp
/// pressed on at an angle in the collage.
struct ResultRing<Label: View>: View {
    @Environment(\.appStyle) private var appStyle
    var fraction: Double
    var color: Color
    var lineWidth: CGFloat = 14
    @ViewBuilder var label: () -> Label

    var body: some View {
        if appStyle == .collage {
            GeometryReader { proxy in
                StampMark(color: Palette.accent, size: min(proxy.size.width, proxy.size.height), angle: -8) { label() }
            }
        } else {
            ProgressRing(fraction: fraction, color: color, lineWidth: lineWidth) { label() }
        }
    }
}

/// A session's progress bar with the companion riding along the filled end:
/// pondering while you think, a happy hop for a right answer, a wobble of
/// encouragement for a miss. Decorative: it takes no touches and VoiceOver
/// skips it, like the bar itself.
struct BuddyProgressBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var fraction: Double
    var tint: Color = Palette.accent
    var mood: Mascot.Mood = .idle
    var hop = 0
    var size: CGFloat = 28
    /// A quip about the answer just given, said beside it for a moment each
    /// time `hop` changes.
    var remark: String? = nil
    var barHeight: CGFloat = 6

    @State private var saying: String?
    /// Halfway and the end each throw a few sparks off the bar's filled end.
    @State private var milestone = 0
    @State private var milestoneAt = 0.0

    var body: some View {
        SessionBar(fraction: fraction, tint: tint, height: barHeight)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    let x = proxy.size.width * min(1, max(0, fraction))
                    if milestone > 0, !reduceMotion {
                        SparkleBurst(color: tint, radius: 22)
                            .id(milestone)
                            .position(x: proxy.size.width * milestoneAt, y: proxy.size.height / 2)
                    }
                    // The bubble opens toward the room, judged on the screen rather
                    // than this bar (a routine step is a third of the width):
                    // right of the cat on the left half, left of it beyond.
                    let opensRight = proxy.frame(in: .global).minX + x < 200
                    Mascot(mood: mood, size: size, hop: hop)
                        .overlay(alignment: opensRight ? .leading : .trailing) {
                            if let saying {
                                MascotBubble(text: saying, pointing: opensRight ? .leading : .trailing)
                                    .fixedSize()
                                    .offset(x: opensRight ? size + 6 : -(size + 6))
                                    .transition(.scale(scale: 0.6, anchor: opensRight ? .leading : .trailing).combined(with: .opacity))
                            }
                        }
                        // Its feet on the bar, just behind the filled end.
                        .position(x: min(max(size / 2, x - size * 0.2), proxy.size.width - size / 2),
                                  y: proxy.size.height / 2 - size * 0.42)
                        // The same spring as the bar under it, so the cat stays on its end.
                        .animation(reduceMotion ? nil : Motion.fill, value: fraction)
                }
            }
            .onChange(of: fraction) { old, new in
                guard let mark = [0.5, 1.0].first(where: { old < $0 - 0.001 && new >= $0 - 0.001 }) else { return }
                Task { @MainActor in
                    // Once the fill has got there.
                    try? await Task.sleep(for: .milliseconds(450))
                    milestoneAt = mark
                    milestone += 1
                }
            }
            .task(id: hop) {
                guard hop > 0, let remark else { return }
                withAnimation(reduceMotion ? nil : Motion.pop) { saying = remark }
                try? await Task.sleep(for: .seconds(1.8))
                guard !Task.isCancelled else { return }
                withAnimation(reduceMotion ? nil : Motion.reveal) { saying = nil }
            }
            .padding(.top, size * 0.8)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// A small burst of sparks flying out from a point and fading, e.g. from the
/// check mark of a right answer. Purely decorative.
struct SparkleBurst: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var color: Color = Palette.known
    var radius: CGFloat = 34
    @State private var spread = false

    var body: some View {
        ZStack {
            // Decoration only: nothing at all with Reduce Motion.
            if !reduceMotion {
            ForEach(0..<8, id: \.self) { index in
                let angle = Double(index) / 8 * 2 * Double.pi
                Image(systemName: index % 2 == 0 ? "sparkle" : "circle.fill")
                    .font(.system(size: index % 2 == 0 ? 12 : 5, weight: .bold))
                    .foregroundStyle(color.forText)
                    .offset(x: spread ? CGFloat(cos(angle)) * radius : 0, y: spread ? CGFloat(sin(angle)) * radius : 0)
                    .scaleEffect(spread ? 0.4 : 1)
                    .opacity(spread ? 0 : 1)
            }
            }
        }
        .onAppear { withAnimation(.easeOut(duration: 0.7)) { spread = true } }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
