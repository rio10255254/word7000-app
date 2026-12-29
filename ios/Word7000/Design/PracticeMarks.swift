import SwiftUI
import Word7000Core

/// What the corner of a practice paper says without a caption: the last
/// score in a teacher's red pen, how far an unfinished exam got in pencil,
/// and a paw stamp for what was done today.
struct PracticeMarks: View {
    var mark: PracticeMark?
    /// Questions answered on an exam put down halfway.
    var unfinished: Int?
    var today: String
    var size: CGFloat = 30
    /// The stamp goes beside the score rather than under it.
    var inRow = false

    var isEmpty: Bool { unfinished == nil && mark?.score == nil && mark?.day != today }

    var body: some View {
        let layout = inRow ? AnyLayout(HStackLayout(alignment: .center, spacing: 6)) : AnyLayout(VStackLayout(alignment: .trailing, spacing: 4))
        layout {
            if let unfinished {
                HStack(spacing: 4) {
                    Image(systemName: "bookmark.fill").font(.system(size: size * 0.55, weight: .bold)).foregroundStyle(Palette.redPen)
                    Text(verbatim: "\(unfinished)").font(.hand(size))
                }
                .foregroundStyle(Palette.ink)
                .rotationEffect(.degrees(-4))
            } else if let score = mark?.score {
                Text(verbatim: score)
                    .font(.hand(size))
                    .foregroundStyle(Palette.redPen)
                    .padding(.bottom, mark?.isFull == true ? 5 : 0)
                    .overlay(alignment: .bottom) {
                        if mark?.isFull == true { FullMarksLine(color: Palette.redPen, delay: 0.5) }
                    }
                    .rotationEffect(.degrees(-7))
            }
            if unfinished == nil, mark?.day == today {
                StampMark(color: Palette.known, size: size * 1.05, angle: 14) {
                    Image(systemName: "pawprint.fill").font(.system(size: size * 0.46, weight: .bold))
                }
                .opacity(0.85)
            }
        }
        .lineLimit(1)
        .fixedSize()
        // Written by hand: it stays its size, as ink does.
        .dynamicTypeSize(...DynamicTypeSize.large)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    func sized(_ size: CGFloat, inRow: Bool) -> PracticeMarks {
        var copy = self
        copy.size = size
        copy.inRow = inRow
        return copy
    }

    /// The same, read out.
    var spoken: String {
        if let unfinished { return L.t("考到一半，答了 \(unfinished) 題", "Halfway, \(unfinished) answered") }
        var parts: [String] = []
        if let mark, let right = mark.right, let total = mark.total { parts.append(L.t("上次答對 \(right) / \(total)", "Last time \(right) of \(total)")) }
        if mark?.day == today { parts.append(L.t("今天練過", "Done today")) }
        return parts.joined(separator: L.t("，", ", "))
    }
}
