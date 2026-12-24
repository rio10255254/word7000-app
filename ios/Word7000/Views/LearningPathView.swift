import SwiftUI
import Word7000Core

/// The classic layout's Language learning tab: the chapters of the built-in
/// words as a path, opened in order. The chapter being read opens today's
/// words as four big tiles (cards, writing, quiz, speaking: ChapterPageView); a
/// chapter read through, or one the level test skipped, opens a round of its
/// words to review; the chapters after the one being read stay locked until
/// it is read through (four in five of its words known).
struct LearningPathView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// A chapter already read or skipped, asking how to review it.
    @State private var reviewing: Int?

    var start: (Activity) -> Void
    /// Opens the Words tab.
    var showWords: () -> Void = {}

    /// Where a chapter stands on the path.
    enum Stop: Equatable {
        /// Read through: four in five of its words known.
        case read
        /// Below where the level test started, not read through.
        case skipped
        /// The one being read: today's words come from here.
        case current
        case locked
    }

    var body: some View {
        let chapters = model.shelfChapters
        let current = model.readingChapter
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                summary(chapters)
                if current == nil {
                    todayLink(note: outsideNote(chapters))
                }
                ForEach(chapters.indices, id: \.self) { index in
                    row(index, chapter: chapters[index], stop: stop(index, chapters[index], current: current))
                        .entrance(1 + min(index, 6), distance: 10)
                }
            }
            .padding(.horizontal, Metrics.gutter)
            .padding(.vertical, 12)
        }
        .scrollIndicators(.hidden)
        .background { AmbientBackground(tint: TodayView.speakingTint) }
        .navigationTitle(L.t("語言學習", "Language learning"))
        .navigationDestination(for: Int.self) { chapter in
            ChapterPageView(chapter: chapter, start: start)
        }
        .warmActions(isPresented: Binding(get: { reviewing != nil }, set: { if !$0 { reviewing = nil } }),
                     title: reviewing.map { L.t("第 \($0 + 1) 章：想怎麼複習？", "Chapter \($0 + 1): how do you want to review?") },
                     actions: reviewing.map(reviewActions) ?? [])
    }

    /// A chapter read through has the same four ways in as the one being
    /// read: cards, writing, a quiz and speaking, all on its own words.
    private func reviewActions(_ index: Int) -> [WarmAction] {
        [
            WarmAction(title: L.t("翻卡", "Cards"), icon: "rectangle.on.rectangle.angled",
                       identifier: "path-review-cards") { review(index) },
            WarmAction(title: model.studyMode == .english ? L.t("拼字", "Spelling") : L.t("寫字", "Writing"), icon: "pencil.line",
                       identifier: "path-review-spelling") { scoped(index, .spelling) },
            WarmAction(title: L.t("考考看", "Quiz"), icon: "checklist",
                       identifier: "path-review-quiz") { scoped(index, .quickExam) },
            WarmAction(title: L.t("開放式問答", "Open questions"), icon: "mic.fill",
                       identifier: "path-review-speaking") {
                model.settings.speakingWordsTab = true
                scoped(index, .speaking)
            },
        ]
    }

    private func scoped(_ index: Int, _ activity: Activity) {
        model.chapterScope = Set(model.chapterWordIds(index))
        start(activity)
    }

    private func stop(_ index: Int, _ chapter: ShelfChapter, current: Int?) -> Stop {
        if index == current { return .current }
        if chapter.fraction >= MasteryShelf.readFraction { return .read }
        if let start = model.placementStart, index < start - 1 { return .skipped }
        // Nothing being read (another word bank, or every chapter read): the
        // chapters can still be reviewed but not started out of order.
        return current.map { index < $0 ? .skipped : .locked } ?? .locked
    }

    // MARK: Top

    /// The whole list on a light olive card, as Today's: a ring of the words
    /// known, and how the chapters open.
    private func summary(_ chapters: [ShelfChapter]) -> some View {
        let mastered = chapters.reduce(0) { $0 + $1.mastered }
        let total = chapters.reduce(0) { $0 + $1.total }
        let cream = TodayView.cream
        return HStack(spacing: 16) {
            ProgressRing(fraction: total > 0 ? Double(mastered) / Double(total) : 0, color: cream, lineWidth: 9, track: cream.opacity(0.22)) {
                Image(systemName: "books.vertical.fill")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(cream)
            }
            .frame(width: 88, height: 88)
            VStack(alignment: .leading, spacing: 4) {
                Text(L.t("已會 \(mastered.formatted()) / \(total.formatted()) 個字", "\(mastered.formatted()) of \(total.formatted()) known"))
                    .font(.display(.title2, weight: .bold))
                    .foregroundStyle(cream)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                // The rule, for someone who has not started; the locks show it after.
                if mastered == 0 {
                    Text(L.t("會了八成，下一章就打開。", "Know four in five and the next one opens."))
                        .font(.body)
                        .foregroundStyle(cream.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .background { HeroBackground(tone: .done, loops: false) }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("path-summary")
    }

    /// Why no chapter is open, when none is.
    private func outsideNote(_ chapters: [ShelfChapter]) -> String {
        if model.settings.activeBankId != WordBanks.coreBankId {
            return L.t("你現在學的是「\(model.bankName)」，章節只用在內建單字。今天的單字在這裡：",
                       "You're studying \"\(model.bankName)\"; chapters are for the built-in words. Today's words are here:")
        }
        return L.t("每一章都讀完了！今天的單字在這裡：", "Every chapter is read! Today's words are here:")
    }

    /// Today's four steps, outside the chapters.
    private func todayLink(note: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(note)
                .font(.body)
                .foregroundStyle(Palette.secondaryLabel)
                .fixedSize(horizontal: false, vertical: true)
            NavigationLink {
                ChapterPageView(chapter: nil, start: start)
            } label: {
                HStack {
                    Image(systemName: "rectangle.on.rectangle.angled")
                    Text(L.t("今天的單字", "Today's words"))
                    Spacer()
                    Image(systemName: "chevron.right")
                }
                .font(.title3.weight(.semibold))
                .foregroundStyle(TodayView.speakingTint)
                .padding(.horizontal, 16)
                .frame(minHeight: 56)
                .background { PremiumSurface(radius: 16) }
            }
            .buttonStyle(SoftPressStyle())
            .accessibilityIdentifier("path-today")
        }
    }

    // MARK: A chapter

    @ViewBuilder
    private func row(_ index: Int, chapter: ShelfChapter, stop: Stop) -> some View {
        let label = rowLabel(index, chapter: chapter, stop: stop)
        switch stop {
        case .current:
            NavigationLink(value: index) { label }
                .buttonStyle(SoftPressStyle())
                .accessibilityIdentifier("path-chapter-\(index + 1)")
        case .read, .skipped:
            Button { reviewing = index } label: { label }
                .buttonStyle(SoftPressStyle())
                .accessibilityHint(L.t("複習這一章的字", "Review this chapter's words"))
                .accessibilityIdentifier("path-chapter-\(index + 1)")
        case .locked:
            label
                .opacity(0.55)
                .accessibilityIdentifier("path-chapter-\(index + 1)")
        }
    }

    private func rowLabel(_ index: Int, chapter: ShelfChapter, stop: Stop) -> some View {
        let current = stop == .current
        // A chapter not opened yet is its number and its lock: an empty bar
        // and "0/500" thirteen times over told nothing.
        let counted = stop != .locked || chapter.mastered > 0
        return HStack(spacing: 14) {
            ZStack {
                Circle().fill(badgeFill(stop))
                Image(systemName: badgeIcon(stop))
                    .font(.system(size: current ? 22 : 18, weight: .bold))
                    .foregroundStyle(stop == .locked ? Palette.secondaryLabel : .white)
                    .accessibilityLabel(current ? "" : status(stop))
            }
            .frame(width: current ? 54 : 44, height: current ? 54 : 44)
            VStack(alignment: .leading, spacing: current ? 9 : 7) {
                HStack(spacing: 8) {
                    Text(L.t("第 \(index + 1) 章", "Chapter \(index + 1)"))
                        .font(.display(current ? .title2 : .title3, weight: .bold))
                        .foregroundStyle(Palette.ink)
                    // The badge says read, skipped or locked; only the one to go on with is named.
                    if current {
                        Text(status(stop))
                            .font(.body.weight(.bold))
                            .foregroundStyle(Self.olive)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    Spacer(minLength: 4)
                    if counted {
                        Text("\(chapter.mastered)/\(chapter.total)")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Palette.secondaryLabel)
                            .monospacedDigit()
                            .lineLimit(1)
                            .accessibilityLabel(L.t("已會 \(chapter.mastered) / \(chapter.total) 個字", "\(chapter.mastered) of \(chapter.total) known"))
                    }
                }
                if counted {
                    ProgressView(value: chapter.fraction)
                        .tint(stop == .read ? Palette.known : Self.olive)
                        .animation(reduceMotion ? nil : Motion.fill, value: chapter.fraction)
                        .accessibilityHidden(true)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, current ? 18 : 12)
        .background { ChapterRowBackground(index: index, current: current) }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func status(_ stop: Stop) -> String {
        switch stop {
        case .read: L.t("讀完了", "Read")
        case .skipped: L.t("程度測驗跳過", "Skipped")
        case .current: L.t("正在讀", "Reading now")
        case .locked: L.t("還沒開", "Locked")
        }
    }

    private func badgeIcon(_ stop: Stop) -> String {
        switch stop {
        case .read: "checkmark"
        case .skipped: "forward.fill"
        case .current: "book.fill"
        case .locked: "lock.fill"
        }
    }

    private func badgeFill(_ stop: Stop) -> Color {
        switch stop {
        case .read: Palette.known
        case .skipped: Palette.chinese
        case .current: Self.olive
        case .locked: Palette.secondaryLabel.opacity(0.18)
        }
    }

    private static let olive = TodayView.speakingTint

    /// A round of the chapter's words: those studied, the most due first;
    /// for a chapter never studied (one the level test skipped), its first words.
    private func review(_ index: Int) {
        let ids = model.chapterWordIds(index)
        let studied = ids.filter { (model.progress.words[$0]?.status ?? .new) != .new }
        model.startStudySession(onlyIds: studied.isEmpty ? ids : studied, limit: model.progress.dailyTarget)
        start(.study)
    }
}

/// A chapter's row as Today's practice tiles are: cut from coloured paper in
/// the collage (each chapter its own paper, laid down at a slight slant), a
/// soft card otherwise; the chapter being read ringed in light olive and
/// taped on.
private struct ChapterRowBackground: View {
    @Environment(\.appStyle) private var appStyle
    var index: Int
    var current: Bool

    // Plain ivory rather than ruled: the rules ran through the names.
    private static let papers: [PaperKind] = [.ivory, .graph, .peach, .sage, .mustard]

    var body: some View {
        let olive = TodayView.speakingTint
        if appStyle == .collage {
            PaperSurface(kind: Self.papers[index % Self.papers.count])
                .clipShape(TornEdgeShape(edges: index % 2 == 0 ? [.bottom] : [], depth: 3, seed: index + 2))
                .overlay { if current { Rectangle().strokeBorder(olive, lineWidth: 2.5) } }
                .overlay(alignment: .top) { if current { TapeStrip(width: 54, angle: -4).offset(y: -9) } }
                .rotationEffect(.degrees(index % 2 == 0 ? -0.4 : 0.4))
        } else {
            PremiumSurface(radius: 18)
                .overlay {
                    if current {
                        RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(olive, lineWidth: 2)
                    }
                }
        }
    }
}
