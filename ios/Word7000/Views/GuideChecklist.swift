import SwiftUI

/// The new learner's checklist on Today, as one slim row: the cat, how many
/// stops are done (a dot each), the next one, and a way to hide it. The whole
/// row opens the next stop. It used to be a big card with every stop, the
/// cat's line again and a button, which crowded Today on first launch.
struct GuideChecklist: View {
    @Environment(\.appStyle) private var appStyle
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let stops: [GuideStop]
    /// The stop to do next (the first round, or the cat's suggestion), if any.
    let current: GuideStop?
    let go: () -> Void
    let hide: () -> Void

    private var doneCount: Int { stops.filter(\.done).count }

    var body: some View {
        HStack(spacing: 10) {
            Button(action: go) {
                HStack(spacing: 10) {
                    Mascot(mood: .happy, size: 26)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(L.t("新手任務", "Starter quests"))
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Palette.ink)
                            HStack(spacing: 3) {
                                ForEach(stops) { stop in
                                    Circle()
                                        .fill(stop.done ? Palette.known : stop.id == current?.id ? Palette.accent : Color.secondary.opacity(0.3))
                                        .frame(width: 6, height: 6)
                                }
                            }
                            .accessibilityHidden(true)
                            Text("\(doneCount)/\(stops.count)")
                                .font(.subheadline.weight(.bold))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .contentTransition(.numericText(value: Double(doneCount)))
                                .animation(reduceMotion ? nil : Motion.fill, value: doneCount)
                        }
                        if let current {
                            Label(L.t("下一步：\(current.title)", "Next: \(current.title)"), systemImage: current.icon)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Palette.accentText)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                    }
                    Spacer(minLength: 4)
                    if current != nil {
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(Palette.accentText)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(current == nil)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("guide-checklist-go")
            Button(action: hide) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L.t("隱藏新手任務", "Hide starter quests"))
            .accessibilityIdentifier("guide-checklist-hide")
        }
        .padding(.leading, 12)
        .padding(.trailing, 6)
        .padding(.vertical, 8)
        .background(Palette.surface.opacity(0.6), in: RoundedRectangle(cornerRadius: appStyle == .collage ? 2 : 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: appStyle == .collage ? 2 : 14, style: .continuous)
            .strokeBorder(Palette.accent.opacity(0.35), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("guide-checklist")
    }
}
