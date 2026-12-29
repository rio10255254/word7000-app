import SwiftUI
import Word7000Core

/// WordCat Next: every way to practise outside today's path, in one tab,
/// the way Duolingo keeps its practice hub. Two short lists, words and
/// speaking; each row is one tap into a round.
struct PracticeView: View {
    @Environment(AppModel.self) private var model
    @Environment(PlusModel.self) private var plus
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var start: (Activity) -> Void
    @State private var quizSetupOpen = false
    @State private var quizQueued = false

    /// One way to practise, as the page shows it.
    private struct Item {
        var id: String
        /// Whose last round its corner shows; nil keeps no record.
        var kind: PracticeKind?
        var icon: String
        var tint: Color
        var title: String
        /// What it is, for VoiceOver; the icon and the name say it on the page.
        var detail: String
        var locked = false
        var action: () -> Void
    }

    private var wordItems: [Item] {
        var items: [Item] = []
        if model.stats.review > 0 {
            items.append(Item(id: "practice-missed", kind: .missed, icon: "arrow.counterclockwise", tint: Palette.miss,
                              title: L.t("錯題本", "Missed words"),
                              detail: L.t("\(model.stats.review) 個還不熟", "\(model.stats.review) still shaky")) {
                model.startStudySession(onlyIds: model.missedRoundIds)
                start(.study)
            })
        }
        let english = model.studyMode == .english
        items.append(Item(id: "practice-spell", kind: .spelling, icon: "pencil.line", tint: Palette.accent,
                          title: english ? L.t("拼字", "Spelling") : L.t("寫字", "Writing"),
                          detail: english ? L.t("看中文拼出句中字", "Type the missing word")
                                          : L.t("看英文寫中文", "Write the Chinese")) {
            // Fill-the-gap needs example sentences; a scanned or own list
            // without them is spelled from its meanings instead.
            start(english && model.clozeAvailable ? .cloze : .spelling)
        })
        // Both languages: a learner of Chinese is asked in the Chinese sentence.
        items.append(Item(id: "practice-exam-style", kind: .quiz, icon: "checklist", tint: Palette.chinese,
                          title: L.t("考考看", "Quiz"),
                          detail: L.t("\(model.examStyleName) · 10 題", "\(model.examStyleName) · 10 questions")) {
            start(.quickExam)
        })
        items.append(Item(id: "practice-meaning", kind: .meaning, icon: "list.bullet.rectangle", tint: Palette.known,
                          title: L.t("看字選意思", "Pick the meaning"), detail: L.t("快速四選一", "Quick multiple choice")) {
            quizSetupOpen = true
        })
        items.append(Item(id: "practice-mock", kind: .mockExam, icon: "timer", tint: Palette.review,
                          title: L.t("模擬考", "Mock exam"),
                          detail: L.t("限時 \(ExamView.minutes) 分鐘", "\(ExamView.minutes) minutes, timed"),
                          locked: plus.decide(.examPractice) != .allowed) {
            start(.exam)
        })
        return items
    }

    private var speakingItems: [Item] {
        [
            Item(id: "practice-scenarios", kind: .rolePlay, icon: "bubble.left.and.text.bubble.right.fill", tint: TodayView.speakingTint,
                 title: L.t("情境對話", "Role-play"), detail: L.t("餐廳、商店、看醫生", "Restaurant, shop, doctor")) {
                model.settings.speakingWordsTab = false
                start(.speaking)
            },
            Item(id: "practice-word-speaking", kind: .questions, icon: "mic.fill", tint: TodayView.speakingTint,
                 title: L.t("開放式問答", "Open questions"), detail: L.t("用學過的字自由回答", "Answer freely with your words")) {
                model.settings.speakingWordsTab = true
                start(.speaking)
            },
        ]
    }

    /// The page: the one most worth doing now, why, and the rest.
    private struct Desk {
        var featured: Item
        var reason: String
        /// What its key says.
        var action = L.t("開始", "Start")
        var rest: [Item]
    }

    /// The one to do now leads, big; the rest are smaller papers two by two.
    private var desk: Desk {
        let words = wordItems, speaking = speakingItems
        let all = words + speaking
        let exam = model.unfinishedExam.map { (answered: $0.answers.count, total: $0.wordIds.count) }
        let suggestion = model.practiceLog.suggestion(kinds: all.filter { !$0.locked }.compactMap(\.kind),
                                                      shaky: model.stats.review, unfinishedExam: exam, today: model.today)
        let featured = all.first { $0.kind == suggestion?.kind } ?? all[0]
        var rest = words.filter { $0.id != featured.id }
        let talk = speaking.filter { $0.id != featured.id }
        // The papers lie in pairs: an odd one out left a hole in the grid. The
        // pair is made up with another set of cards.
        if (rest.count + talk.count) % 2 == 1 {
            rest.append(Item(id: "practice-cards", icon: "rectangle.on.rectangle.angled", tint: Palette.accent,
                             title: L.t("翻卡", "Cards"), detail: L.t("再背一組", "One more set")) {
                model.startStudySession()
                start(.study)
            })
        }
        return Desk(featured: featured, reason: suggestion.map(Self.reason) ?? featured.detail,
                    action: exam != nil && featured.kind == .mockExam ? L.t("接著考", "Go on") : L.t("開始", "Start"), rest: rest + talk)
    }

    /// Why this one, in a few words.
    private static func reason(_ suggestion: PracticeLog.Suggestion) -> String {
        switch suggestion.reason {
        case let .unfinished(answered, total): L.t("考到 \(answered) / \(total)", "\(answered) of \(total) done")
        case let .shaky(count): L.t("\(count) 個字還不熟", count == 1 ? "1 shaky word" : "\(count) shaky words")
        case .untried: L.t("今天練這個", "Today's pick")
        case let .weak(mark): L.t("上次 \(mark.score ?? "")，再試一次", "Last time \(mark.score ?? ""), try again")
        case let .rested(days): L.t("\(days) 天沒練了", days == 1 ? "Not since yesterday" : "Not for \(days) days")
        case .again: L.t("再來一輪", "One more round")
        }
    }

    private func marks(_ item: Item, size: CGFloat, inRow: Bool = false) -> PracticeMarks {
        PracticeMarks(mark: item.kind.flatMap { model.practiceLog[$0] },
                      unfinished: item.kind == .mockExam ? model.unfinishedExam?.answers.count : nil,
                      today: model.today, size: size, inRow: inRow)
    }

    private func open(_ item: Item) {
        ZoomOrigin.current = item.id
        item.action()
    }

    var body: some View {
        let desk = desk
        // The tiles grow to fill whatever phone it is, so a tall screen has
        // no empty bottom half; where even the short tiles do not fit (a
        // small phone, the large text sizes), the page scrolls instead.
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                ScrollView { page(desk, rowHeight: nil) }
                    .scrollBounceBehavior(.basedOnSize)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    featuredCard(desk)
                    // Every row of tiles gets the same share of what is left,
                    // so all of them look alike and the page is filled.
                    GeometryReader { proxy in
                        let rows = (desk.rest.count + 1) / 2
                        let height = rowHeight(available: proxy.size.height, rows: rows)
                        if height >= Self.shortTile {
                            grid(desk.rest, rowHeight: height)
                        } else {
                            ScrollView { grid(desk.rest, rowHeight: Self.shortTile).padding(.bottom, Self.tabBarRoom) }
                                .scrollBounceBehavior(.basedOnSize)
                        }
                    }
                }
                .padding(.horizontal, Metrics.gutter)
                .padding(.top, 8)
            }
        }
        .background { AmbientBackground() }
        .navigationTitle(L.t("練習", "Practice"))
        .sheet(isPresented: $quizSetupOpen, onDismiss: {
            guard quizQueued else { return }
            quizQueued = false
            start(.quizReady)
        }) {
            NavigationStack {
                QuizConfiguration(start: {
                    quizQueued = true
                    quizSetupOpen = false
                })
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(L.close) { quizSetupOpen = false } }
                }
            }
            .compactSheet()
        }
    }

    /// The whole page in one scroll, for the accessibility text sizes: the
    /// tiles as tall as their words.
    private func page(_ desk: Desk, rowHeight: CGFloat?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            featuredCard(desk)
            grid(desk.rest, rowHeight: rowHeight)
        }
        .padding(.horizontal, Metrics.gutter)
        .padding(.top, 8)
        .padding(.bottom, Self.tabBarRoom)
    }

    /// The height left under the card, less the gaps and
    /// the tab bar, shared by the rows; never taller than a comfortable tile.
    private func rowHeight(available: CGFloat, rows: Int) -> CGFloat {
        let gaps = CGFloat(rows - 1) * 10
        let spare = available - Self.tabBarRoom - gaps
        return min(Self.tallestTile, floor(spare / CGFloat(max(1, rows))))
    }

    private static let shortTile: CGFloat = 68
    private static let tallestTile: CGFloat = 170
    /// A little air above the tab bar (the page's safe area already ends at
    /// it: the 100 points kept here before left a strip of empty paper).
    private static let tabBarRoom: CGFloat = 14
    /// From this height a tile shows its icon above the name.
    private static let tallFrom: CGFloat = 112

    /// The practice to do now, on the same leather or paper as Today's card,
    /// with a key of its own: the one large thing on the page.
    private func featuredCard(_ desk: Desk) -> some View {
        let item = desk.featured
        return Button { open(item) } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 16) {
                    Image(systemName: item.icon)
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(TodayView.cream)
                        .frame(width: 64, height: 64)
                        .background(Circle().fill(TodayView.cream.opacity(0.16)))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title)
                            .font(.display(.largeTitle, weight: .heavy))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        Text(desk.reason)
                            .font(.title3.weight(.semibold))
                            .opacity(0.9)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
                            .minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(TodayView.cream)
                    Spacer(minLength: 0)
                }
                HStack(spacing: 8) {
                    Text(desk.action)
                    Image(systemName: "arrow.right")
                }
                .font(.title3.weight(.heavy))
                .foregroundStyle(TodayView.deep)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(TodayView.cream, in: Capsule())
                .accessibilityHidden(true)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { HeroBackground(tone: .words, loops: false) }
            .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressStyle())
        .zoomSource(item.id)
        .accessibilityHint(item.detail)
        .accessibilityIdentifier(item.id)
    }

    private func grid(_ items: [Item], rowHeight: CGFloat?) -> some View {
        // One column at the accessibility text sizes, where two cut the titles short.
        let columns = dynamicTypeSize.isAccessibilitySize ? 1 : 2
        let rows: [[Item]] = stride(from: 0, to: items.count, by: columns).map { Array(items[$0..<min(items.count, $0 + columns)]) }
        return VStack(spacing: 10) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 10) {
                    ForEach(row, id: \.id) { tile($0, tall: (rowHeight ?? 0) >= Self.tallFrom) }
                    if row.count < columns { Color.clear.frame(maxWidth: .infinity) }
                }
                .frame(minHeight: Self.shortTile)
                .frame(height: rowHeight)
            }
        }
    }

    /// Every row on the same plain paper, laid down a little by hand: one
    /// colour per row was too busy, and ruled or graph paper ran lines
    /// through the text.
    private static let tilts: [String: Double] = [
        "practice-missed": -0.5, "practice-spell": 0.4, "practice-exam-style": -0.3,
        "practice-meaning": 0.5, "practice-mock": -0.4, "practice-scenarios": 0.4,
        "practice-word-speaking": -0.4, "practice-cards": 0.3,
    ]

    /// A tile on the same plain paper as the rest, laid down a little by hand.
    private func tile(_ item: Item, tall: Bool) -> some View {
        let tilt = Self.tilts[item.id] ?? 0
        let marks = marks(item, size: tall ? 28 : 18, inRow: !tall)
        return Button { open(item) } label: {
            // Every tile on the page has the same face: icon above the name
            // when the rows are tall, beside it when they are short.
            Group {
                if tall { tallTile(item, marks).padding(14) } else { shortTile(item, marks).padding(12) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(alignment: .topTrailing) {
                // A big faint copy of the icon in the empty top corner of a
                // tall tile, clear of the words at its foot; it gives way to
                // what was written there.
                if tall, marks.isEmpty {
                    Image(systemName: item.icon)
                        .font(.system(size: 56, weight: .bold))
                        .foregroundStyle(item.tint.opacity(0.1))
                        .rotationEffect(.degrees(-10))
                        .offset(x: 6, y: -4)
                        .accessibilityHidden(true)
                }
            }
            .clipped()
            .background { PracticePaper(paper: .ivory) }
            .overlay(alignment: .topTrailing) {
                if item.locked { PlusBadge(compact: true).padding(6) }
            }
            .rotationEffect(.degrees(tilt))
            .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressStyle())
        .zoomSource(item.id)
        .accessibilityValue(marks.spoken)
        .accessibilityHint(item.detail)
        .accessibilityIdentifier(item.id)
    }
}

extension PracticeView {
    /// Icon on top, the name at the foot.
    private func tallTile(_ item: Item, _ marks: PracticeMarks) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 4) {
                icon(item, size: 52)
                Spacer(minLength: 0)
                if !item.locked { marks }
            }
            // The stamp under the score may hang into the room below.
            .frame(height: 52, alignment: .top)
            Spacer(minLength: 10)
            Text(item.title)
                .font(.display(.title2, weight: .bold))
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
    }

    /// Icon beside the name, for a short screen; the score under the name,
    /// which it pushed out when it stood beside it.
    private func shortTile(_ item: Item, _ marks: PracticeMarks) -> some View {
        let marked = !item.locked && !marks.isEmpty
        return HStack(spacing: 10) {
            icon(item, size: 40)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title)
                    .font(.display(.title3, weight: .bold))
                    .foregroundStyle(Palette.ink)
                    // A Chinese name is never broken in two.
                    .lineLimit(item.title.contains(" ") && !marked ? 2 : 1)
                    .minimumScaleFactor(0.7)
                if marked { marks }
            }
            Spacer(minLength: 0)
        }
        .frame(maxHeight: .infinity)
    }

    private func icon(_ item: Item, size: CGFloat) -> some View {
        Image(systemName: item.icon)
            .font(.system(size: size * 0.43, weight: .bold))
            .foregroundStyle(Palette.keyInk)
            .frame(width: size, height: size)
            .background { RaisedFill(shape: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous), tint: item.tint, depth: 3) }
    }
}

/// A practice row's paper: cut paper, torn along the bottom, in the
/// collage; a soft leather-edged card otherwise.
private struct PracticePaper: View {
    @Environment(\.appStyle) private var appStyle
    var paper: PaperKind

    var body: some View {
        if appStyle == .collage {
            PaperSurface(kind: paper)
                .clipShape(TornEdgeShape(edges: [.bottom], depth: 3, seed: 5))
                .shadow(color: .black.opacity(0.07), radius: 3, y: 2)
        } else {
            PremiumSurface(radius: 20)
        }
    }
}
