import SwiftUI
import Word7000Core

// The cat's life (CatLife in Word7000Core), as it is seen: the bowl beside it
// on Today fills a bite per word, days without one leave it flat on the
// floor, and once it has eaten it gets on with its day. Tap the bowl for how
// it is doing.

// MARK: How it looks

/// How the cat looks for how it is doing. `base` is the face it would have
/// on any other day.
struct CatLook: Equatable {
    var mood: Mascot.Mood
    var build = Mascot.Build()
    /// Lying down or busy: it does not wander off.
    var still = false
    /// What it does now and then, the way it is.
    var habits: [MascotAntic] = MascotAntic.habits

    init(_ moment: CatMoment, base: Mascot.Mood) {
        let life = moment.life
        let eating = life.bites > 0
        mood = base
        switch life.condition {
        case .hungry:
            mood = eating ? .happy : .encourage
            build.girth = eating ? 0.95 : 0.88
            habits = eating ? [.groom, .beg, .stretch] : [.beg, .beg, .beg, .groom]
        case .weak:
            mood = eating ? .happy : .weak
            build = Mascot.Build(slump: eating ? 0.45 : 0.75, girth: 0.92)
            habits = eating ? [.beg, .groom] : [.beg]
            still = true
        case .faint:
            mood = .faint
            build = Mascot.Build(slump: 1, girth: 0.92, blanket: true)
            habits = []
            still = true
        case .hibernating:
            mood = .sleepy
            build = Mascot.Build(slump: 0.85, blanket: true)
            habits = []
            still = true
        case .well:
            if life.isFull { build.girth = life.isStuffed ? 1.13 : 1.06 }
            if moment.atEase || moment.asleep {
                settle(into: moment.activity)
            } else if life.bites == 0, !life.ateCan {
                // Past its mealtime: first the eyes, then the paw.
                build.eyesBowl = true
                if moment.appetite == .hungry {
                    mood = .encourage
                    habits = [.beg, .beg, .groom]
                } else {
                    habits = [.beg, .groom, .stretch, .shake]
                }
            }
            // The better it knows you, the more of this.
            if !moment.asleep, !habits.isEmpty {
                if moment.bond.stage >= .friend { habits.append(.slowBlink) }
                if moment.bond.stage >= .close { habits.append(.nuzzle) }
                if moment.bond.stage >= .family { habits += [.slowBlink, .nuzzle] }
            }
        }
        build.collar = moment.collar
    }

    private mutating func settle(into activity: CatActivity) {
        switch activity {
        case .stretching:
            mood = .content
            habits = [.stretch, .stretch, .shake, .groom]
        case .watching:
            // Eyes open, on the window.
            mood = .idle
            habits = [.pounce, .groom, .chatter]
        case .sunbathing:
            mood = .content
            build.slump = 0.5
            habits = [.knead, .groom, .stretch]
            still = true
        case .listening:
            mood = .content
            build.slump = 0.4
            habits = [.groom, .knead, .nod]
            still = true
        case .playing:
            mood = .idle
            habits = [.pounce, .pounce, .pounce, .shake]
        case .reading:
            mood = .idle
            build.book = true
            habits = [.turnPage, .turnPage, .turnPage, .nod]
            still = true
        case .sleeping:
            mood = .sleepy
            build.slump = 0.55
            build.blanket = true
            habits = []
            still = true
        }
    }
}

// MARK: What it says

extension CatMoment {
    /// In a few words, how it is or what it is doing.
    var title: String {
        switch life.condition {
        case .hungry: return life.bites > 0 ? L.t("好多了", "Much better") : L.t("餓了", "Hungry")
        case .weak: return life.bites > 0 ? L.t("活過來了", "Back from the dead") : L.t("沒力氣了", "Out of strength")
        case .faint: return L.t("奄奄一息", "At death's door")
        case .hibernating: return L.t("冬眠中", "Hibernating")
        case .well: break
        }
        guard atEase || asleep else {
            if life.bites > 0 { return L.t("還在吃", "Still eating") }
            if life.ateCan { return L.t("吃了你的罐頭", "Ate your Cat Can") }
            return appetite == .hungry ? L.t("拍碗抗議中", "Banging the bowl") : L.t("等你餵", "Waiting for dinner")
        }
        if life.isStuffed, !asleep { return L.t("吃太撐了", "Stuffed") }
        switch activity {
        case .stretching: return L.t("伸懶腰", "Stretching")
        case .watching: return L.t("看窗外", "Watching the birds")
        case .sunbathing: return L.t("曬太陽", "Sunbathing")
        case .listening: return L.t("聽雨", "Listening to the rain")
        case .playing: return toy == CatGoods.mouse.id ? L.t("抓老鼠", "Hunting its mouse") : L.t("玩毛線", "Playing with yarn")
        case .reading: return L.t("看書", "Reading")
        case .sleeping: return L.t("睡覺中", "Asleep")
        }
    }

    /// What it has to say about it: the first is its greeting. Short, so the
    /// bubble stays clear of the card on a small phone, and never a reproach:
    /// the worse it is, the more it is acting.
    var lines: [String] {
        let bites = life.bites
        switch life.condition {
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
        guard atEase || asleep else {
            if bites > 0 { return [] }
            if life.ateCan { return [L.t("我開了你的罐頭。不客氣。", "I opened your Cat Can. You're welcome.")] }
            return appetite == .hungry
                ? [L.t("（拍碗）（看你）（拍碗）", "(bangs bowl) (looks at you) (bangs bowl)"), L.t("都這個時間了，碗還是亮的。", "This late, and the bowl is still shiny.")]
                : [L.t("碗在那邊。我只是說說。", "The bowl is over there. Just saying.")]
        }
        if life.isStuffed, !asleep { return [L.t("太撐了……扶我一下。", "Too full… help me up.")] }
        switch activity {
        case .stretching:
            return [life.isFull ? L.t("吃飽伸懶腰，貓生巔峰。", "Fed and stretching. Peak cat.") : L.t("先伸懶腰，再等你。", "Stretch first. Then you.")]
        case .watching:
            // It heard the learner practise, and does the same.
            return [practised.speakingCompleted > 0 ? L.t("你練口說，我也在練。跟鳥。", "You practised speaking. So am I. With a bird.")
                : L.t("我在看鳥。牠沒在看我。", "I'm watching a bird. It isn't watching me.")]
        case .sunbathing: return [L.t("曬太陽中，別擋光。", "Sunbathing. You're in my light.")]
        case .listening: return [L.t("下雨天，適合背字，也適合裝睡。", "Rain. Good for words. Better for naps.")]
        case .playing:
            return [toy == CatGoods.mouse.id ? L.t("這隻老鼠很假。我照抓。", "This mouse is so fake. Still counts.")
                : L.t("這顆毛線在挑釁我。", "This yarn started it.")]
        case .reading:
            return [practised.quizCorrect + practised.quizWrong > 0 ? L.t("我在看你今天的考卷。嗯。", "I'm going over your quiz. Hm.")
                : L.t("我在偷看你明天的字。", "I'm peeking at tomorrow's words.")]
        case .sleeping: return [life.isFull ? L.t("吃飽了就睡。你也是。", "Fed, so asleep. You too.") : L.t("Zzz……很晚了……", "Zzz… it's late…")]
        }
    }

    /// How it talks to someone it has known this long.
    var fondness: [String] {
        guard life.condition == .well, !asleep else { return [] }
        switch bond.stage {
        case .stranger: return [L.t("我們很熟嗎？", "Do I know you?"), L.t("看可以，摸要預約。", "Look all you like. Petting is by appointment.")]
        case .familiar: return [L.t("喔，又是你。", "Oh. You again."), L.t("可以摸。三秒。", "You may pet me. Three seconds.")]
        case .friend: return [L.t("我沒有在等你。剛好坐在門口。", "I wasn't waiting. I just happen to sit by the door.")]
        case .close: return [L.t("你的膝蓋借我一下。", "I'll be needing your lap."), L.t("今天也來了。還行。", "You came again. Good.")]
        case .family: return [L.t("這裡是我家，你住這也可以。", "This is my home. You may live here."), L.t("我把你當自己貓。", "You're practically a cat to me.")]
        }
    }

    /// What it says as it eats what was just learned. `rescued`: words that
    /// left the missed words in that round.
    func thanks(after old: CatMoment, rescued: Int) -> String? {
        let life = life, before = old.life
        guard life.bites > before.bites else { return nil }
        if life.isFull, !before.isFull { return L.t("吃飽了。今天不罵你。", "I'm full. No scolding today.") }
        if life.condition < before.condition {
            return life.condition == .well ? L.t("活過來了。是你救的，勉強記住。", "I live. You did that. Noted.")
                : L.t("嗯……吃到東西了。再來。", "Mm… food. More.")
        }
        if rescued >= 3 { return L.t("老是忘的字，救回 \(rescued) 個。香。", "\(rescued) lost words rescued. Delicious.") }
        if practised.speakingCompleted > old.practised.speakingCompleted { return L.t("聽到你開口了。有點像人話。", "I heard you speak. Almost human.") }
        let right = practised.quizCorrect - old.practised.quizCorrect, wrong = practised.quizWrong - old.practised.quizWrong
        if right >= 5, wrong == 0 { return L.t("全對？你是不是偷看我。", "All right? Were you copying off me?") }
        guard !life.isFull else { return nil }
        return L.t("\(life.bites - before.bites) 口。還行。", "\(life.bites - before.bites) bites. Not bad.")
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
    @Environment(\.scenePhase) private var scenePhase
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

    /// The cat as the page last showed it, and the missed words there were.
    @State private var shown: CatMoment?
    @State private var missed = 0
    @State private var news: String?
    /// Bumped with each meal, and with each pat it gives the bowl.
    @State private var meals = 0
    @State private var pats = 0
    /// What it will say once it has swallowed.
    @State private var thanks: String?
    /// A word it has brought over, and the answer given to it.
    @State private var word: WordEntry?
    @State private var opened: WordEntry?
    @State private var answer: Bool?

    var body: some View {
        let moment = shown ?? model.catMoment
        let life = moment.life
        let look = appearance(moment)
        let own = moment.lines
        let well = life.condition == .well
        // Something of its own to show comes before anything else it might say.
        let gift = model.catNewGifts.isEmpty || !well || moment.asleep ? nil
            : MascotTip(text: L.t("我家多了東西。來看。", "Something new at my place. Come see.")) { onBowl() }
        let brought = word.map { word in
            MascotTip(text: L.t("撿到你掉的字。", "You dropped a word.")) { opened = word }
        }
        let shop = well && !moment.asleep && model.catFishWaiting
            ? MascotTip(text: L.t("小魚乾存夠了。來我家。", "Enough fish saved. Come over.")) { onBowl() } : nil
        let special = brought ?? gift ?? shop
        ZStack(alignment: .bottomTrailing) {
            if model.catGetsHungry {
                bowl(life)
                    .modifier(BowlJostle(pats: pats, meals: meals))
                    .padding(.trailing, size + 2)
                    .padding(.bottom, size * 0.05 + bowlLift)
                    // In front of the cat: its face goes in behind the biscuits.
                    .zIndex(1)
            }
            StrollingCompanion(mood: look.mood, build: look.build, still: look.still, news: news, size: size,
                               // Well, it has plenty else to say; in a bad way, only that.
                               lines: well ? own + moment.fondness + lines : own,
                               greeting: special?.text ?? (well && !life.ateCan ? greeting : own.first ?? greeting),
                               tip: special ?? (well ? tip : nil),
                               hop: hop, range: range, pause: pause,
                               // With a word in its mouth, that is what a tap is for.
                               onTap: { if let word { opened = word } else { onTap() } },
                               habits: look.habits, meal: meals, onAct: acted)
                .accessibilityValue(moment.title)
                .accessibilityIdentifier("today-mascot")
        }
        .onAppear {
            guard shown == nil else { return }
            shown = model.catMoment
            missed = model.stats.review
        }
        .onChange(of: model.catMoment) { _, new in
            if !covered { show(new) }
        }
        .task(id: covered) {
            guard !covered else { return }
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            show(model.catMoment)
            fetchWord()
        }
        // Back in the app hours later: it has moved on with its day.
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active, !covered else { return }
            show(model.catMoment)
            fetchWord()
        }
        .sheet(item: $opened, onDismiss: answered) { word in
            CatWordSheet(word: word, collar: moment.collar) { known in
                answer = known
                opened = nil
            }
        }
    }

    private func appearance(_ moment: CatMoment) -> CatLook {
        var look = CatLook(moment, base: mood)
        if !model.catGetsHungry { look.habits.removeAll { $0 == .beg } }
        guard word != nil else { return look }
        // It has come over with its mouth full, and waits.
        look.mood = .idle
        look.build.slump = 0
        look.build.book = false
        look.build.card = true
        look.still = true
        look.habits = [.nuzzle, .shake]
        return look
    }

    private func fetchWord() {
        let new = model.catBringsWord()
        guard new?.id != word?.id, opened == nil else { return }
        withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.7)) { word = new }
    }

    /// The card is put away: now it counts, and the cat has its bite.
    private func answered() {
        guard let known = answer, let word else { return }
        answer = nil
        withAnimation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.8)) { self.word = nil }
        thanks = known ? L.t("記得嘛。害我白叼了。", "You did remember. I carried it for nothing.")
            : L.t("沒關係，我改天再叼來。", "Never mind. I'll bring it again.")
        model.answerCatWord(word.id, known: known)
    }

    private func show(_ new: CatMoment) {
        guard let old = shown, old != new else { return }
        withAnimation(reduceMotion ? nil : .spring(response: 0.7, dampingFraction: 0.75)) { shown = new }
        guard new.life.bites != old.life.bites || new.practised != old.practised else { return }
        let left = model.stats.review
        // What it says about a word it brought itself comes first.
        guard let said = thanks ?? new.thanks(after: old, rescued: missed - left) else {
            missed = left
            return
        }
        missed = left
        thanks = said
        meals += 1
    }

    /// It has started something at its bowl.
    private func acted(_ antic: MascotAntic) {
        switch antic {
        case .beg:
            pats += 1
        case .eat:
            // With its mouth full it says nothing.
            guard let said = thanks else { return }
            thanks = nil
            Task { @MainActor in
                if !reduceMotion { try? await Task.sleep(for: .seconds(MascotAntic.eat.duration * 0.9)) }
                news = said
            }
        default: break
        }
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
/// on which days of the week it was fed. The same room can be done up.
private struct CatLifeSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Starts today's words; nil where there is no way to them.
    var feed: (() -> Void)?
    var close: () -> Void
    @State private var dream: String?
    @State private var furnishing = false
    @State private var trying: CatItem?
    @State private var remark: CatRemark?

    var body: some View {
        let real = model.catMoment
        let shows = shows(real.bond)
        VStack(spacing: 18) {
            // Known from the first moment: the room holds them back until it unpacks.
            CatRoom(moment: wearing(shows, real), dream: dream, items: Array(shows.values),
                    gifts: furnishing ? [] : model.catArrivals,
                    bowl: model.catGetsHungry, remark: remark)
                .padding(.top, 26)
            if furnishing {
                CatHomeShelf(trying: $trying, say: { remark = CatRemark(text: $0, id: (remark?.id ?? 0) + 1, pleased: $1) },
                             close: { furnish(false) })
                    .transition(.opacity)
            } else {
                about(real)
                    .transition(.opacity)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, Metrics.gutter)
        .padding(.bottom, 12)
        .background { Palette.background.ignoresSafeArea() }
        .onAppear {
            if dream == nil { dream = dreamt() }
            model.putOutArrivals()
        }
        // Seen once the page has been open: noted on the way out.
        .onDisappear { model.noteGiftsSeen(model.catNewGifts) }
    }

    @ViewBuilder
    private func about(_ moment: CatMoment) -> some View {
        let life = moment.life
        VStack(spacing: 6) {
            Text(moment.title)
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
        Text(together(moment.bond))
            .font(.headline)
            .foregroundStyle(Palette.secondaryLabel)
            .accessibilityIdentifier("cat-life-bond")
        ButtonRow {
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
        guard let word = words.randomElement() else { return nil }
        return model.studyMode == .chinese ? ChineseSpelling.targets(word.meaningZh).first : word.word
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

private struct CatLifeSheetModifier: ViewModifier {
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
            CatLifeSheet(feed: feed == nil ? nil : { feeding = true; isPresented = false }, close: { isPresented = false })
                .fittedSheet(scrolls: true)
                .onAppear { Usage.log("cat_life", model.catLife.condition.name) }
        }
    }
}

extension View {
    /// How the cat is doing; `feed` starts today's words, where there is a way
    /// to them.
    func catLifeSheet(isPresented: Binding<Bool>, feed: (() -> Void)? = nil) -> some View {
        modifier(CatLifeSheetModifier(isPresented: isPresented, feed: feed))
    }
}
