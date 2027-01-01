import SwiftUI
import Word7000Core

// The cat on Today, with its bowl: it eats what was learned, says thank you
// in its way, and comes over when it has something to show.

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
    /// What it has noticed about the learner's words, as of this visit.
    @State private var talk: [String] = []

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
        // Someone new: what the bowl is for comes before anything in it.
        let intro = well && !moment.asleep && model.catIntroducesBowl
            ? MascotTip(text: L.t("這是我的碗。一個字，一口。", "My bowl. One word, one bite.")) { onBowl() } : nil
        let special = brought ?? intro ?? gift ?? shop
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
                               lines: well ? own + moment.fondness + talk + lines : own,
                               greeting: special?.text ?? moment.occasion ?? (well && !life.ateCan ? greeting : own.first ?? greeting),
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
            talk = model.catTalk()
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
            talk = model.catTalk()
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
