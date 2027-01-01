import SwiftUI
import Word7000Core

// The cat at home: what it is doing at this hour, what is in its bowl, and on
// which days of the week it was fed. Tap one of those days and the room goes
// back to it, with what the cat wrote in its diary; or do the room up.

private struct CatPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Starts today's words; nil where there is no way to them.
    var feed: (() -> Void)?
    var close: () -> Void
    @State private var dream: String?
    @State private var talk: [String] = []
    @State private var hello: String?
    @State private var furnishing = false
    @State private var trying: CatItem?
    @State private var remark: CatRemark?
    /// The day its diary is open at.
    @State private var reading: String?
    /// As tall for today as for a page of the diary, so nothing under it moves.
    @ScaledMetric(relativeTo: .title3) private var headHeight: CGFloat = 86

    var body: some View {
        let real = model.catMoment
        let shows = shows(real.bond)
        let page = reading.flatMap { model.catDiary(on: $0) }
        VStack(spacing: 18) {
            // Known from the first moment: the room holds them back until it unpacks.
            CatRoom(moment: page?.moment(collar: shows[.collar]?.id, toy: real.toy) ?? wearing(shows, real),
                    dream: page == nil ? dream : nil, items: Array(shows.values),
                    gifts: furnishing || page != nil ? [] : model.catArrivals,
                    bowl: model.catGetsHungry, remark: remark, talk: page == nil ? talk : [], hello: hello)
                // In what it wore that day.
                .environment(\.catWear, page.map { CatWear(collar: shows[.collar]?.id, hat: $0.day.festival?.hat) } ?? model.catWear)
                .padding(.top, 26)
            if furnishing {
                CatHomeShelf(trying: $trying, say: say, close: { furnish(false) })
                    .transition(.opacity)
            } else {
                Group {
                    if let page { entry(page) } else { about(real) }
                }
                .transition(.opacity)
                week(page?.date ?? model.today, open: page?.date)
                Text(page.map { $0.eaten(bowl: model.catGetsHungry) } ?? together(real.bond))
                    .font(.headline)
                    .foregroundStyle(Palette.secondaryLabel)
                    .contentTransition(.opacity)
                    .accessibilityIdentifier("cat-life-bond")
                keys(real.life, reading: page != nil)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, Metrics.gutter)
        .padding(.bottom, 12)
        .background { Palette.background.ignoresSafeArea() }
        .onAppear {
            if dream == nil { dream = dreamt() }
            talk = model.catTalk()
            if model.catOffersDiary { hello = L.t("點掌印，可以偷看我的日記。", "Tap a paw print to peek at my diary.") }
            model.putOutArrivals()
            model.noteCatIntroduced()
        }
        // Seen once the page has been open: noted on the way out.
        .onDisappear { model.noteGiftsSeen(model.catNewGifts) }
        .sensoryFeedback(.selection, trigger: reading) { _, _ in model.settings.hapticsEnabled ?? true }
    }

    // MARK: Today

    private func about(_ moment: CatMoment) -> some View {
        VStack(spacing: 6) {
            Text(moment.title)
                .font(.display(.largeTitle, weight: .heavy))
                .foregroundStyle(Palette.ink)
                .accessibilityIdentifier("cat-life-title")
            Text(status(moment.life))
                .font(.title3.weight(.semibold))
                .foregroundStyle(Palette.secondaryLabel)
                .accessibilityIdentifier("cat-life-status")
        }
        .frame(minHeight: headHeight)
    }

    private func keys(_ life: CatLife, reading: Bool) -> some View {
        ButtonRow {
            if reading {
                Button { read(nil) } label: {
                    Text(L.t("回到今天", "Back to today")).font(.title3.weight(.bold)).frame(maxWidth: .infinity)
                }
                .secondaryAction()
                .accessibilityIdentifier("cat-diary-close")
            } else {
                Button { furnish(true) } label: {
                    Label(L.t("佈置", "Decorate"), systemImage: "sofa.fill")
                        .font(.title3.weight(.bold))
                        .frame(maxWidth: .infinity)
                }
                .secondaryAction()
                .accessibilityIdentifier("cat-life-home")
                Button(action: life.isFull ? close : feed ?? close) {
                    Text(life.isFull || feed == nil ? L.t("知道了", "Got it")
                         : model.catGetsHungry ? L.t("去餵牠", "Feed it") : L.t("開始學習", "Start"))
                        .font(.title3.weight(.bold))
                        .frame(maxWidth: .infinity)
                }
                .prominentAction()
                .accessibilityIdentifier("cat-life-feed")
            }
        }
    }

    // MARK: Its diary

    /// Monday to Sunday of the week `date` is in; each day opens its page.
    private func week(_ date: String, open: String?) -> some View {
        let stamps = WeekStamps.week(of: date, today: model.today, analytics: model.progress.analytics, coveredDay: model.progress.streakFreezeDate)
        let first = model.catFirstDay
        return HStack(spacing: 8) {
            ForEach(Array(stamps.enumerated()), id: \.element.date) { index, stamp in
                let written = first.map { stamp.date >= $0 && stamp.date <= model.today } ?? false
                Button { read(open == stamp.date ? nil : stamp.date) } label: {
                    DayStamp(mark: stamp.mark, weekday: WeekStamps.label(index), size: 40, index: index)
                        .background {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Palette.accent.opacity(open == stamp.date ? 0.16 : 0))
                                .padding(.horizontal, -4)
                                .padding(.vertical, -6)
                        }
                        .contentShape(Rectangle().inset(by: -4))
                }
                .buttonStyle(SoftPressStyle())
                .disabled(!written)
                .accessibilityLabel(spoken(stamp, index))
                .accessibilityHint(written ? L.t("看傻貓那天的日記", "Opens Silly Cat's diary at that day") : "")
                .accessibilityAddTraits(open == stamp.date ? .isSelected : [])
                .accessibilityIdentifier("cat-day-\(index)")
            }
        }
    }

    /// One page: the day, and what it wrote, with the days on either side.
    private func entry(_ page: CatDiaryPage) -> some View {
        HStack(alignment: .center, spacing: 4) {
            turn(page, by: -1)
            VStack(spacing: 6) {
                Text(page.title)
                    .font(.headline)
                    .foregroundStyle(Palette.secondaryLabel)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(CatRoom.lines(page.entry))
                    .font(.system(.title3, design: .serif, weight: .bold))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(3)
                    .minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("cat-diary")
            }
            .frame(maxWidth: .infinity, minHeight: headHeight)
            .id(page.date)
            .transition(.opacity)
            turn(page, by: 1)
        }
    }

    private func turn(_ page: CatDiaryPage, by days: Int) -> some View {
        let next = DayMath.addDays(page.date, days).flatMap { model.catDiary(on: $0) }
        return Button { read(next?.date) } label: {
            Image(systemName: days < 0 ? "chevron.left" : "chevron.right")
                .font(.title3.weight(.bold))
                .foregroundStyle(Palette.accentText)
                .frame(width: 44, height: 60)
                .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressStyle())
        .opacity(next == nil ? 0 : 1)
        .disabled(next == nil)
        .accessibilityLabel(days < 0 ? L.t("前一天", "The day before") : L.t("後一天", "The day after"))
        .accessibilityIdentifier(days < 0 ? "cat-diary-before" : "cat-diary-after")
    }

    private func read(_ date: String?) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.3)) { reading = date }
        guard date != nil else { return }
        model.noteCatDiaryRead()
        Usage.log("cat_diary", "open")
    }

    private func spoken(_ stamp: WeekStamp, _ index: Int) -> String {
        let day = L.zh ? "星期\(WeekStamps.label(index))" : ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"][index]
        let how = switch stamp.mark {
        case .studied: L.t("有吃飯", "fed")
        case .covered: L.t("開了罐頭", "opened the can")
        case .missed: L.t("沒吃", "not fed")
        case .today: L.t("今天，還沒吃", "today, not fed yet")
        case .ahead: L.t("還沒到", "still to come")
        }
        return L.t("\(day)，\(how)", "\(day), \(how)")
    }

    // MARK: Its room

    private func say(_ text: String?, about item: CatItem?, pleased: Bool) {
        remark = CatRemark(id: (remark?.id ?? 0) + 1, text: text, item: item, pleased: pleased)
    }

    private func furnish(_ on: Bool) {
        trying = nil
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.3)) { furnishing = on }
    }

    /// What stands in the room, with what is being tried out in its place.
    private func shows(_ bond: CatBond) -> [CatItem.Place: CatItem] {
        var shows = model.catShows(bond)
        if let trying { shows[trying.place] = trying }
        return shows
    }

    private func wearing(_ shows: [CatItem.Place: CatItem], _ moment: CatMoment) -> CatMoment {
        var moment = moment
        moment.collar = shows[.collar]?.id
        return moment
    }

    /// One of the words learned today comes back in its dream.
    private func dreamt() -> String? {
        let words = model.bank.words.filter { model.progress.words[$0.id]?.lastStudied == model.today }
        return words.randomElement().map(model.catSpelling)
    }

    private func status(_ life: CatLife) -> String {
        guard life.condition == .well else {
            let left = max(1, min(CatLife.recovers - life.bites, life.target - life.words))
            return L.t("再背 \(left) 個字就恢復", left == 1 ? "1 more word puts it right" : "\(left) more words put it right")
        }
        guard model.catGetsHungry else { return L.t("今天背了 \(life.words) / \(life.target) 個字", "\(life.words) of \(life.target) words today") }
        return L.t("今天吃了 \(life.words) / \(life.target) 口", "\(life.words) of \(life.target) bites today")
    }

    /// The days spent together, and what they are about to bring.
    private func together(_ bond: CatBond) -> String {
        guard bond.days > 0 else { return L.t("今天剛認識", "You've only just met") }
        let days = bond.days == 1 ? "1 day" : "\(bond.days) days"
        if let next = CatGoods.nextGift(bond: bond), next.days <= 7 {
            return L.t("一起念了 \(bond.days) 天，再 \(next.days) 天牠有東西給你",
                       "\(days) together. A present in \(next.days)")
        }
        return L.t("一起念了 \(bond.days) 天", "\(days) of study together")
    }
}

private struct CatPageModifier: ViewModifier {
    @Environment(AppModel.self) private var model
    @Binding var isPresented: Bool
    var feed: (() -> Void)?
    /// Feeding starts once the sheet is gone.
    @State private var feeding = false

    func body(content: Content) -> some View {
        content.sheet(isPresented: $isPresented, onDismiss: {
            guard feeding else { return }
            feeding = false
            feed?()
        }) {
            CatPage(feed: feed == nil ? nil : { feeding = true; isPresented = false }, close: { isPresented = false })
                .fittedSheet(scrolls: true)
                .onAppear { Usage.log("cat_life", model.catLife.condition.name) }
        }
    }
}

extension View {
    /// How the cat is doing; `feed` starts today's words, where there is a way
    /// to them.
    func catLifeSheet(isPresented: Binding<Bool>, feed: (() -> Void)? = nil) -> some View {
        modifier(CatPageModifier(isPresented: isPresented, feed: feed))
    }
}
