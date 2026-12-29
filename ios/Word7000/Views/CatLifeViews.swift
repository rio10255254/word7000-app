import SwiftUI
import Word7000Core

// The cat's life (CatLife in Word7000Core), as it is seen: the bowl beside it
// on Today fills a bite per word, days without one leave it flat on the
// floor, and once it has eaten it gets on with its day. Tap the bowl for how
// it is doing.

// MARK: What it is up to

/// The hour the cat lives by; screenshot tests set their own.
enum CatClock {
    private static let fixedHour: Int? = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let at = arguments.firstIndex(of: "-uiTestingHour"), at + 1 < arguments.count else { return nil }
        return Int(arguments[at + 1])
    }()

    static var hour: Int { fixedHour ?? Calendar.current.component(.hour, from: Date()) }
    static var activity: CatActivity { .at(hour: hour) }
}

extension AppModel {
    /// Off in Settings, the cat has no bowl and is always well.
    var catGetsHungry: Bool { settings.catGetsHungry ?? true }
    var catLife: CatLife { CatLife.now(state: progress, today: today, getsHungry: catGetsHungry) }
}

/// How the cat looks for how it is doing. `base` is the face it would have
/// on any other day.
struct CatLook: Equatable {
    var mood: Mascot.Mood
    var build = Mascot.Build()
    /// Lying down or busy: it does not wander off.
    var still = false

    init(life: CatLife, activity: CatActivity, base: Mascot.Mood) {
        let eating = life.bites > 0
        mood = base
        switch life.condition {
        case .hungry:
            mood = eating ? .happy : .encourage
            build.girth = eating ? 0.95 : 0.88
        case .weak:
            mood = eating ? .happy : .weak
            build = Mascot.Build(slump: eating ? 0.45 : 0.75, girth: 0.92)
            still = true
        case .faint:
            mood = .faint
            build = Mascot.Build(slump: 1, girth: 0.92, blanket: true)
            still = true
        case .hibernating:
            mood = .sleepy
            build = Mascot.Build(slump: 0.85, blanket: true)
            still = true
        case .well:
            guard life.isFull else { return }
            build.girth = life.isStuffed ? 1.13 : 1.06
            switch activity {
            case .stretching: mood = .cheer
            case .watching: mood = .happy
            case .sunbathing:
                mood = .happy
                build.slump = 0.5
                still = true
            case .reading:
                mood = .idle
                build.book = true
                still = true
            case .sleeping:
                mood = .sleepy
                build.slump = 0.55
                build.blanket = true
                still = true
            }
        }
    }
}

// MARK: What it says

extension CatLife {
    /// In a few words, how it is or what it is doing.
    func title(_ activity: CatActivity) -> String {
        switch condition {
        case .hungry: return bites > 0 ? L.t("好多了", "Much better") : L.t("餓了", "Hungry")
        case .weak: return bites > 0 ? L.t("活過來了", "Back from the dead") : L.t("沒力氣了", "Out of strength")
        case .faint: return L.t("奄奄一息", "At death's door")
        case .hibernating: return L.t("冬眠中", "Hibernating")
        case .well: break
        }
        guard isFull else {
            if bites > 0 { return L.t("還在吃", "Still eating") }
            return ateCan ? L.t("吃了你的罐頭", "Ate your Cat Can") : L.t("等你餵", "Waiting for dinner")
        }
        if isStuffed { return L.t("吃太撐了", "Stuffed") }
        switch activity {
        case .stretching: return L.t("伸懶腰", "Stretching")
        case .watching: return L.t("看窗外", "Watching the birds")
        case .sunbathing: return L.t("曬太陽", "Sunbathing")
        case .reading: return L.t("看書", "Reading")
        case .sleeping: return L.t("睡覺中", "Asleep")
        }
    }

    /// What it has to say about it: the first is its greeting. Short, so the
    /// bubble stays clear of the card on a small phone, and never a reproach:
    /// the worse it is, the more it is acting.
    func lines(_ activity: CatActivity) -> [String] {
        switch condition {
        case .hungry:
            return bites > 0
                ? [L.t("好吃。我還可以再吃。", "Tasty. I could eat more."), L.t("繼續，不要停。", "Keep it coming.")]
                : [L.t("碗是空的。我只是提一下。", "The bowl is empty. Just saying."),
                   L.t("我瘦了。你摸摸看。", "I've lost weight. Look."),
                   L.t("一個字一口，很划算。", "One word, one bite. A bargain.")]
        case .weak:
            return bites > 0
                ? [L.t("有力氣罵你了。一點點。", "Strong enough to scold you. A bit."), L.t("再幾口就站得起來。", "A few more bites and I can stand.")]
                : [L.t("沒力氣罵你了……", "Too weak to scold you…"),
                   L.t("我趴著是為了省電。", "I'm lying down to save battery."),
                   L.t("一個字就好，我不挑。", "One word will do. I'm not picky.")]
        case .faint:
            return [L.t("我的遺言是……abandon。", "My last word is… abandon."),
                    L.t("我看到光了……喔，是你的螢幕。", "I see a light… oh. It's your screen."),
                    L.t("別管我……好啦，管一下。", "Go on without me… okay, don't.")]
        case .hibernating:
            return [L.t("Zzz……誰？", "Zzz… who's there?"),
                    L.t("Zzz……一個字就起床……", "Zzz… one word and I'll get up…")]
        case .well:
            break
        }
        guard isFull else {
            return ateCan && bites == 0 ? [L.t("我開了你的罐頭。不客氣。", "I opened your Cat Can. You're welcome.")] : []
        }
        if isStuffed { return [L.t("太撐了……扶我一下。", "Too full… help me up.")] }
        switch activity {
        case .stretching: return [L.t("吃飽伸懶腰，貓生巔峰。", "Fed and stretching. Peak cat.")]
        case .watching: return [L.t("我在看鳥。牠沒在看我。", "I'm watching a bird. It isn't watching me.")]
        case .sunbathing: return [L.t("曬太陽中，別擋光。", "Sunbathing. You're in my light.")]
        case .reading: return [L.t("我在偷看你明天的字。", "I'm peeking at tomorrow's words.")]
        case .sleeping: return [L.t("吃飽了就睡。你也是。", "Fed, so asleep. You too.")]
        }
    }

    /// What it says as it eats what was just learned.
    func thanks(after old: CatLife) -> String? {
        guard bites > old.bites else { return nil }
        if isFull, !old.isFull { return L.t("吃飽了。今天不罵你。", "I'm full. No scolding today.") }
        if condition < old.condition {
            return condition == .well ? L.t("活過來了。是你救的，勉強記住。", "I live. You did that. Noted.")
                : L.t("嗯……吃到東西了。再來。", "Mm… food. More.")
        }
        guard !isFull else { return nil }
        return L.t("\(bites - old.bites) 口。還行。", "\(bites - old.bites) bites. Not bad.")
    }
}

// MARK: The bowl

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

// MARK: On Today

private struct PageCoveredKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// A practice or the day's stamp covers the page. What changes meanwhile
    /// is shown once the page can be seen again.
    var pageCovered: Bool {
        get { self[PageCoveredKey.self] }
        set { self[PageCoveredKey.self] = newValue }
    }
}

/// The cat and its bowl on the edge of Today's card, in both layouts. What
/// was learned in a round is eaten when the page comes back into view.
struct HomeCat: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pageCovered) private var covered
    var mood: Mascot.Mood
    var size: CGFloat
    var lines: [String]
    var greeting: String
    var tip: MascotTip?
    var hop: Int
    var range: CGFloat
    var pause: Int
    /// How far the bowl stands above the cat's feet: on a small phone the cat
    /// hangs over the card's edge, and the bowl stands on it.
    var bowlLift: CGFloat = 0
    var onTap: () -> Void
    var onBowl: () -> Void

    /// The cat as the page last showed it.
    @State private var shown: CatLife?
    @State private var news: String?
    @State private var munches = 0

    var body: some View {
        let life = shown ?? model.catLife
        let activity = CatClock.activity
        let look = CatLook(life: life, activity: activity, base: mood)
        let own = life.lines(activity)
        ZStack(alignment: .bottomTrailing) {
            if model.catGetsHungry {
                bowl(life)
                    .padding(.trailing, size + 2)
                    .padding(.bottom, size * 0.05 + bowlLift)
            }
            StrollingCompanion(mood: look.mood, build: look.build, still: look.still, news: news, size: size,
                               // Well, it has plenty else to say; in a bad way, only that.
                               lines: life.condition == .well ? own + lines : own,
                               greeting: life.condition == .well && !life.ateCan ? greeting : own.first ?? greeting,
                               tip: life.condition == .well ? tip : nil,
                               hop: hop + munches, range: range, pause: pause, onTap: onTap)
                .accessibilityValue(life.title(activity))
                .accessibilityIdentifier("today-mascot")
        }
        .onAppear { if shown == nil { shown = model.catLife } }
        .onChange(of: model.catLife) { _, new in
            if !covered { show(new) }
        }
        .task(id: covered) {
            guard !covered else { return }
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            show(model.catLife)
        }
    }

    private func show(_ new: CatLife) {
        let old = shown
        guard old != new else { return }
        withAnimation(reduceMotion ? nil : .spring(response: 0.7, dampingFraction: 0.75)) { shown = new }
        guard let old, let thanks = new.thanks(after: old) else { return }
        munches += 1
        news = thanks
    }

    private func bowl(_ life: CatLife) -> some View {
        Button(action: onBowl) {
            CatBowl(fraction: life.fraction, width: size * 0.44)
                // As big as a finger, whatever the size of the bowl.
                .contentShape(Rectangle().inset(by: -10))
        }
        .buttonStyle(SoftPressStyle())
        .accessibilityLabel(L.t("傻貓的碗", "Silly Cat's bowl"))
        .accessibilityValue(L.t("今天 \(life.words) / \(life.target) 口", "\(life.words) of \(life.target) bites today"))
        .accessibilityHint(L.t("看看傻貓過得怎麼樣", "See how Silly Cat is doing"))
        .accessibilityIdentifier("today-cat-bowl")
    }
}

// MARK: How it is doing

/// The cat at home: what it is doing at this hour, what is in its bowl, and
/// on which days of the week it was fed.
private struct CatLifeSheet: View {
    @Environment(AppModel.self) private var model
    var feed: () -> Void
    var close: () -> Void

    var body: some View {
        let life = model.catLife
        let activity = CatClock.activity
        VStack(spacing: 18) {
            CatRoom(life: life, activity: activity)
                .padding(.top, 26)
            VStack(spacing: 6) {
                Text(life.title(activity))
                    .font(.display(.largeTitle, weight: .heavy))
                    .foregroundStyle(Palette.ink)
                    .accessibilityIdentifier("cat-life-title")
                Text(status(life))
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Palette.secondaryLabel)
                    .accessibilityIdentifier("cat-life-status")
            }
            HStack(spacing: 8) {
                ForEach(Array(model.weekStamps.enumerated()), id: \.offset) { index, stamp in
                    DayStamp(mark: stamp.mark, weekday: WeekStamps.label(index), size: 40, index: index)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(diary)
            Text(diary)
                .font(.headline)
                .foregroundStyle(Palette.secondaryLabel)
                .accessibilityHidden(true)
            Button(action: life.isFull ? close : feed) {
                Text(life.isFull ? L.t("知道了", "Got it") : L.t("去餵牠", "Feed it"))
                    .font(.title3.weight(.bold))
                    .frame(maxWidth: .infinity)
            }
            .prominentAction()
            .accessibilityIdentifier("cat-life-feed")
            .padding(.bottom, 12)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, Metrics.gutter)
        .background { Palette.background.ignoresSafeArea() }
    }

    private func status(_ life: CatLife) -> String {
        guard life.condition == .well else {
            let left = max(1, min(CatLife.recovers - life.bites, life.target - life.words))
            return L.t("再背 \(left) 個字就恢復", left == 1 ? "1 more word puts it right" : "\(left) more words put it right")
        }
        return L.t("今天吃了 \(life.words) / \(life.target) 口", "\(life.words) of \(life.target) bites today")
    }

    /// The week in one line. Days before the first word ever are not held
    /// against anyone.
    private var diary: String {
        let first = model.progress.analytics?.days.keys.min() ?? model.today
        let week = model.weekStamps
        let fed = week.filter { $0.mark == .studied }.count
        let missed = week.filter { $0.mark == .missed && $0.date > first }.count
        if fed == 0 { return L.t("這週還沒開飯", "Nothing yet this week") }
        if missed == 0 { return L.t("這週吃了 \(fed) 天，沒餓到", "Fed \(fed) days this week, never hungry") }
        return L.t("這週吃了 \(fed) 天，餓了 \(missed) 天", "Fed \(fed) days this week, hungry \(missed)")
    }
}

/// Its corner of the room, by the window: morning, noon, dusk or night.
private struct CatRoom: View {
    var life: CatLife
    var activity: CatActivity

    var body: some View {
        let base: Mascot.Mood = life.bites > 0 ? .happy : .smug
        let look = CatLook(life: life, activity: activity, base: base)
        let night = activity == .sleeping
        ZStack(alignment: .bottom) {
            LinearGradient(colors: wall, startPoint: .top, endPoint: .bottom)
            window
                .padding(.bottom, 78)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 26)
            // The floor, with the light from the window lying on it.
            Rectangle()
                .fill(night ? Color(red: 0.2, green: 0.16, blue: 0.17) : Color(red: 0.73, green: 0.5, blue: 0.33))
                .frame(height: 54)
            Ellipse()
                .fill(light.opacity(night ? 0.1 : 0.4))
                .frame(width: 230, height: 34)
                .offset(x: 10, y: -8)
            HStack(alignment: .bottom, spacing: 0) {
                CatBowl(fraction: life.fraction, width: 58)
                    .padding(.bottom, 9)
                Mascot(build: look.build, mood: look.mood, size: 150)
            }
            .padding(.bottom, 10)
            .offset(x: 14)
        }
        .frame(height: 230)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityHidden(true)
    }

    private var window: some View {
        ZStack {
            LinearGradient(colors: sky, startPoint: .top, endPoint: .bottom)
            Circle()
                .fill(light)
                .frame(width: 26, height: 26)
                .offset(sun)
        }
        .frame(width: 96, height: 112)
        .overlay {
            // The bars across the panes.
            Rectangle().fill(frame).frame(width: 5)
            Rectangle().fill(frame).frame(height: 5)
        }
        .overlay { Rectangle().strokeBorder(frame, lineWidth: 7) }
    }

    private var frame: Color {
        activity == .sleeping ? Color(red: 0.42, green: 0.36, blue: 0.34) : MascotBubble.cream
    }

    private var sun: CGSize {
        switch activity {
        case .stretching: CGSize(width: -22, height: 30)
        case .watching: CGSize(width: -20, height: -24)
        case .sunbathing: CGSize(width: 20, height: -26)
        case .reading: CGSize(width: 22, height: 32)
        case .sleeping: CGSize(width: 20, height: -24)
        }
    }

    private var light: Color {
        switch activity {
        case .stretching, .watching, .sunbathing: Color(red: 1, green: 0.88, blue: 0.5)
        case .reading: Color(red: 1, green: 0.68, blue: 0.38)
        case .sleeping: Color(red: 0.96, green: 0.94, blue: 0.84)
        }
    }

    private var sky: [Color] {
        switch activity {
        case .stretching: [Color(red: 0.66, green: 0.82, blue: 0.9), Color(red: 1, green: 0.85, blue: 0.7)]
        case .watching, .sunbathing: [Color(red: 0.5, green: 0.74, blue: 0.88), Color(red: 0.8, green: 0.91, blue: 0.94)]
        case .reading: [Color(red: 0.52, green: 0.45, blue: 0.62), Color(red: 0.96, green: 0.62, blue: 0.42)]
        case .sleeping: [Color(red: 0.1, green: 0.12, blue: 0.24), Color(red: 0.2, green: 0.24, blue: 0.4)]
        }
    }

    private var wall: [Color] {
        switch activity {
        case .stretching, .watching, .sunbathing: [Color(red: 0.95, green: 0.88, blue: 0.75), Color(red: 0.92, green: 0.8, blue: 0.64)]
        case .reading: [Color(red: 0.8, green: 0.64, blue: 0.52), Color(red: 0.88, green: 0.68, blue: 0.5)]
        case .sleeping: [Color(red: 0.22, green: 0.2, blue: 0.26), Color(red: 0.3, green: 0.26, blue: 0.3)]
        }
    }
}

private struct CatLifeSheetModifier: ViewModifier {
    @Environment(AppModel.self) private var model
    @Binding var isPresented: Bool
    var feed: () -> Void
    /// Feeding starts once the sheet is gone.
    @State private var feeding = false

    func body(content: Content) -> some View {
        content.sheet(isPresented: $isPresented, onDismiss: {
            guard feeding else { return }
            feeding = false
            feed()
        }) {
            CatLifeSheet(feed: { feeding = true; isPresented = false }, close: { isPresented = false })
                .fittedSheet()
                .onAppear { Usage.log("cat_life", model.catLife.condition.name) }
        }
    }
}

extension View {
    /// How the cat is doing; `feed` starts today's words.
    func catLifeSheet(isPresented: Binding<Bool>, feed: @escaping () -> Void) -> some View {
        modifier(CatLifeSheetModifier(isPresented: isPresented, feed: feed))
    }
}
