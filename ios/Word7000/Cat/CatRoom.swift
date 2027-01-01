import SwiftUI
import Word7000Core

// The cat's corner of the room, by the window (CatWindow): morning, noon, dusk
// or night, with its own things about it (CatRoomItems). It can be stroked and
// prodded; tap one of its things, and it goes and uses it.

/// One of its things, being used.
struct CatUse: Equatable {
    var item: CatItem
    var start: Double

    /// How far along it is, 0 to 1; nil before and after.
    func progress(_ t: Double) -> Double? {
        guard let antic = item.thing?.use else { return nil }
        let p = (t - start) / antic.duration
        return p > 0 && p < 1 ? p : nil
    }
}

/// Something just done to its room: what it says about it, if anything, and
/// the thing it was about, which it tries out at once.
struct CatRemark: Equatable {
    var id: Int
    var text: String?
    var item: CatItem?
    var pleased = false
}

struct CatRoom: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var moment: CatMoment
    /// A word it dreams of.
    var dream: String?
    /// What stands about in the room, and which of it is new today.
    var items: [CatItem] = []
    var gifts: [CatItem] = []
    /// No bowl for a cat that never goes hungry.
    var bowl = true
    var remark: CatRemark?
    /// What else it may bring up when prodded: the learner's own words.
    var talk: [String] = []
    /// Said once, when it has come over.
    var hello: String?
    /// One moment, holding still (see CatFrames).
    var frozenAt: Double? = nil
    var frozenAct: (antic: MascotAntic, start: Double)? = nil
    var frozenUse: CatUse? = nil

    @State private var cue: MascotCue?
    @State private var speech: String?
    @State private var news: String?
    @State private var turns = CatTurns()
    @State private var pats = 0
    @State private var restUntil = Date.distantPast
    /// On its way over from the far side of the room to see who it is.
    @State private var away: CGFloat = 0
    @State private var walking = false
    /// The new things are put out while you watch.
    @State private var unpacked = false
    @State private var greeted = false
    /// What it is using, and whether it has got up from where it lay for it.
    @State private var using: CatUse?
    @State private var risen = false
    @State private var useTask: Task<Void, Never>?
    @State private var width: CGFloat = 350

    private static let height: CGFloat = 236
    private static let cat: CGFloat = 150
    /// Too long for one line, it breaks between sentences, not inside one.
    static func lines(_ text: String) -> String {
        guard text.count > 13, let stop = text.firstIndex(where: { "。？！".contains($0) }),
              text.index(after: stop) < text.endIndex else { return text }
        return text[...stop] + "\n" + text[text.index(after: stop)...]
    }
    private var life: CatLife { moment.life }
    private var activity: CatActivity { moment.activity }
    private var tones: RoomTones { RoomTones(day: moment.day) }
    private var part: CatDay.Part { moment.day.part }
    private var weather: CatDay.Weather { moment.day.weather }
    private var night: Bool { tones.night }
    private var sunny: Bool { weather == .sunny }
    private var birds: Bool { CatWindow.birds(moment.day) }
    /// Sun low enough to fall far into the room.
    private var sunIn: Bool { sunny && (part == .morning || part == .afternoon) }
    private var lampOn: Bool { part == .evening || (weather == .rain && !night) }
    private var playing: Bool { activity == .playing && moment.atEase }
    private var still: Bool { reduceMotion || frozenAt != nil }

    /// The way it is when nobody asks anything of it.
    private var resting: CatLook {
        CatLook(moment, base: life.bites > 0 ? .happy : .smug)
    }
    /// Asleep on its feet or on the floor: only one eye opens for a visitor.
    private var out: Bool { [.sleepy, .faint].contains(resting.mood) }

    private var look: CatLook {
        var look = resting
        if risen || frozenUse != nil {
            look.build.slump = 0
            look.build.book = false
            look.mood = .idle
        }
        return look
    }

    /// How it spends its time here; a change starts over.
    private struct Way: Equatable {
        var habits: [MascotAntic]
        var still: Bool
        var things: [String]
    }

    var body: some View {
        let look = look
        ZStack(alignment: .bottom) {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still)) { timeline in
                scenery(frozenAt ?? (reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate))
            }
            .accessibilityHidden(true)
            .allowsHitTesting(false)
            handles
            HStack(alignment: .bottom, spacing: 0) {
                if bowl {
                    CatBowl(fraction: life.fraction, width: 58)
                        .modifier(BowlJostle(pats: pats))
                        .padding(.bottom, 9)
                        .zIndex(1)
                }
                // Over the bowl when it leaps at a toy, else behind it.
                cat(look).offset(x: away).zIndex((using ?? frozenUse)?.item.place == .rug ? 2 : 0)
            }
            .padding(.bottom, 10)
            // In the same spot with a bowl beside it or without.
            .offset(x: bowl ? 14 : 43)
            if let speech {
                MascotBubble(text: Self.lines(speech))
                    .frame(maxWidth: 220)
                    .padding(.trailing, 14)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(.top, 14)
                    .transition(.scale(scale: 0.6, anchor: .bottom).combined(with: .opacity))
                    .allowsHitTesting(false)
            }
        }
        .frame(height: Self.height)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .onGeometryChange(for: CGFloat.self) { proxy in proxy.size.width.rounded() } action: { width = $0 }
        .onAppear {
            guard !still, CatClock.comes("Visit"), moment.bond.stage >= .friend, life.condition == .well, !look.still else { return }
            away = 190
            walking = true
        }
        .task(id: Way(habits: resting.habits, still: resting.still, things: items.map(\.id).sorted())) { await live() }
        .onChange(of: remark) { _, remark in
            if let remark { react(to: remark) }
        }
        .onDisappear { useTask?.cancel() }
    }

    @ViewBuilder
    private func cat(_ look: CatLook) -> some View {
        if let frozenAt {
            let use = frozenUse.flatMap { used in used.item.thing.map { (antic: $0.use, start: used.start) } }
            let act = use ?? frozenAct
            Mascot(build: look.build, mood: look.mood, size: Self.cat, antic: act?.antic, anticStart: act?.start ?? 0,
                   anticAside: frozenUse.map { aside($0.item) }, watching: watching, frozenAt: frozenAt)
        } else {
            MascotBuddy(mood: look.mood, build: look.build, news: news, size: Self.cat, walking: walking, facing: walking ? -1 : 0,
                        cue: cue, speech: $speech,
                        watching: watching, onTap: prod)
                .accessibilityIdentifier("cat-room-mascot")
        }
    }

    /// With nothing better to do, it keeps an eye on the window.
    private var watching: ((Double) -> CGSize?)? {
        guard moment.atEase, !reduceMotion else { return nil }
        if activity == .playing { return { t in RoomYarn.seenFromTheCat(t) } }
        guard activity == .watching, birds else { return nil }
        return { t in RoomBird.at(t)?.seenFromTheCat }
    }

    /// Each of its things can be tapped.
    private var handles: some View {
        ZStack {
            ForEach(items.filter { $0.place != .collar && $0.thing != nil }) { item in
                Button { use(item) } label: {
                    Color.clear
                        .frame(width: item.place == .sill ? 44 : item.place == .wall ? 50 : 64, height: item.place == .corner ? 68 : 50)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.name)
                .accessibilityHint(L.t("叫傻貓來用", "Has Silly Cat use it"))
                .accessibilityIdentifier("cat-room-\(item.id)")
                .modifier(RoomPlace(place: item.place))
            }
        }
    }

    // MARK: What it does

    private func perform(_ antic: MascotAntic, aside: Double? = nil) {
        cue = MascotCue(antic: antic, id: (cue?.id ?? 0) + 1, aside: aside)
        if antic == .beg { pats += 1 }
    }

    private func say(_ text: String?) {
        // Cleared first: the same line twice is still said.
        news = nil
        guard let text else { return }
        Task { @MainActor in news = text }
    }

    private func live() async {
        guard !still, CatClock.comes("Visit") else {
            unpacked = true
            return
        }
        await comeOver()
        await unpack()
        await greet()
        try? await Task.sleep(for: .seconds(1.6))
        while !Task.isCancelled {
            if Date() > restUntil, speech == nil, using == nil { doSomething() }
            try? await Task.sleep(for: .seconds(Double.random(in: 4.5...8)))
        }
    }

    /// One of its habits, or, up and about, one of its things.
    private func doSomething() {
        let look = resting
        if activity == .watching, watching != nil, let bird = RoomBird.at(Date().timeIntervalSinceReferenceDate) {
            // It talks to a bird on the sill, and leaves it at that.
            if !bird.flying { perform(.chatter) }
            return
        }
        let toy = playing ? items.first { $0.place == .rug } : nil
        if let toy, Bool.random() {
            use(toy, speaking: false)
        } else if life.condition == .well, !look.still, Int.random(in: 0..<3) == 0,
                  let thing = items.filter({ $0.place != .collar }).randomElement() {
            use(thing, speaking: false)
        } else if let habit = look.habits.filter({ $0 != .chatter }).randomElement() {
            perform(habit)
        }
    }

    /// Someone it likes has come: it gets up and walks over. A stranger is
    /// looked at from where it sits.
    private func comeOver() async {
        guard walking else { return }
        withAnimation(.linear(duration: 2.2)) { away = 0 }
        try? await Task.sleep(for: .seconds(2.2))
        walking = false
        try? await Task.sleep(for: .milliseconds(450))
        guard !Task.isCancelled else { return }
        perform(moment.bond.stage >= .close ? .nuzzle : .slowBlink)
        // It cannot wait to show what is new.
        try? await Task.sleep(for: .seconds(gifts.isEmpty ? MascotAntic.nuzzle.duration : 0.4))
    }

    /// Presents appear in their places, and it plays them down.
    private func unpack() async {
        guard !gifts.isEmpty, !unpacked else { return }
        try? await Task.sleep(for: .milliseconds(500))
        guard !Task.isCancelled, !unpacked else { return }
        withAnimation(.spring(response: 0.55, dampingFraction: 0.55)) { unpacked = true }
        restUntil = Date().addingTimeInterval(5)
        say(gifts.count > 1 ? L.t("我佈置了一下。給你看的。", "I did the place up a bit. For you.") : gifts[0].present)
    }

    private func greet() async {
        guard gifts.isEmpty, let hello, !greeted else { return }
        try? await Task.sleep(for: .milliseconds(500))
        guard !Task.isCancelled else { return }
        greeted = true
        restUntil = Date().addingTimeInterval(6)
        say(hello)
    }

    /// Tapped: asleep, one eye opens; awake, it has something to say.
    private func prod() {
        restUntil = Date().addingTimeInterval(5)
        if using == nil { perform(out ? .peek : [.shake, .stretch, .groom].randomElement() ?? .shake) }
        say(turns.next(of: moment.chatter + talk, roll: .random(in: 0..<100_000)))
    }

    /// It goes over and uses one of its things. Flat on the floor it has no
    /// strength for it, and asleep it only looks to see who is asking.
    private func use(_ item: CatItem, speaking: Bool = true) {
        guard let thing = item.thing, frozenAt == nil else { return }
        let word = turns.next(of: thing.remarks, roll: .random(in: 0..<100_000))
        restUntil = Date().addingTimeInterval(thing.use.duration + 3)
        guard !out, !life.isDown else {
            if out { perform(.peek) }
            if speaking {
                say(out ? L.t("別吵。快夢到重點了。", "Shh. It's getting to the good part.")
                    : L.t("現在沒力氣玩。先餵我。", "No strength to play. Food first."))
            }
            return
        }
        guard !reduceMotion else {
            if speaking { say(word) }
            return
        }
        useTask?.cancel()
        let lying = resting.still && !risen
        risen = true
        useTask = Task { @MainActor in
            // Up from where it lay first.
            if lying { try? await Task.sleep(for: .milliseconds(500)) }
            guard !Task.isCancelled else { return }
            using = CatUse(item: item, start: Date().timeIntervalSinceReferenceDate)
            perform(thing.use, aside: aside(item))
            try? await Task.sleep(for: .seconds(thing.use.duration * 0.6))
            guard !Task.isCancelled else { return }
            if speaking { say(word) }
            try? await Task.sleep(for: .seconds(thing.use.duration * 0.4))
            guard !Task.isCancelled else { return }
            using = nil
            risen = false
        }
    }

    /// How far it goes to reach what stands in its place, in its own sizes:
    /// the room is as wide as the phone, and its things keep to the walls.
    private func aside(_ item: CatItem) -> Double {
        let antic = item.thing?.use
        let middle = Double(width) / 2 + 43
        let edge = Double(width)
        /// Where its paw has to get to, and how far out it holds it.
        let (spot, paw): (Double, Double) = switch item.place {
        case .sill: (140, -0.55)
        case .rug: (104, 0)
        case .corner: antic == .nibble ? (edge - 42, 0.52) : (edge - 41, 0.5)
        case .wall: (edge - 54, 0.5)
        case .collar: (middle, 0)
        }
        // A painting is looked at from where it sits.
        return antic == .crave ? 0 : (spot - middle) / Double(Self.cat) - paw
    }

    /// Its room has been changed: it tries the thing out, or says thank you
    /// in its way.
    private func react(to remark: CatRemark) {
        guard frozenAt == nil else { return }
        unpacked = true
        restUntil = Date().addingTimeInterval(5)
        if let item = remark.item {
            use(item, speaking: false)
        } else if !life.isDown, !reduceMotion {
            perform(out ? .peek : remark.pleased ? .nuzzle : .shake)
        }
        say(remark.text)
    }

    // MARK: The room

    private func scenery(_ t: Double) -> some View {
        ZStack(alignment: .bottom) {
            LinearGradient(colors: tones.wall, startPoint: .top, endPoint: .bottom)
                // Over the wall, whatever its own size, so nothing moves for it.
                .overlay(alignment: .topTrailing) { if lampOn { lamp(t) } }
            // A grey day comes in too.
            if weather == .rain { Color(red: 0.36, green: 0.42, blue: 0.52).opacity(night ? 0.12 : 0.2) }
            if sunIn { beam }
            CatWindow(day: moment.day, time: t)
                .padding(.bottom, 78)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 26)
            // The floor, with the light from the window lying on it.
            Rectangle()
                .fill(night ? Color(red: 0.2, green: 0.16, blue: 0.17) : Color(red: 0.73, green: 0.5, blue: 0.33))
                .frame(height: 54)
            Ellipse()
                .fill(tones.light.opacity(night ? 0.1 : sunny ? 0.4 : 0.16))
                .frame(width: 230, height: 34)
                .offset(x: 10, y: -8)
            things(t)
            if sunIn { dust(t) }
            // Out of the way while it speaks.
            if night, let dream, resting.mood == .sleepy, speech == nil { dreaming(dream, t).transition(.opacity) }
        }
    }

    /// What it owns, each in its place. Swapped for another, the old thing
    /// shrinks away as the new one pops up.
    private func things(_ t: Double) -> some View {
        let used = using ?? frozenUse
        return ZStack {
            ForEach(CatItem.Place.allCases.filter { $0 != .collar }, id: \.self) { place in
                let item = items.first { $0.place == place }
                ZStack(alignment: .bottom) {
                    if let item {
                        let there = unpacked || frozenAt != nil || !gifts.contains(item)
                        CatRoomItem(item: item, time: t, night: night, inPlay: playing, use: used?.item == item ? used?.progress(t) : nil)
                            .scaleEffect(there ? 1 : 0.1, anchor: .bottom)
                            .opacity(there ? 1 : 0)
                            .id(item.id)
                            .transition(reduceMotion ? .opacity : .scale(scale: 0.1, anchor: .bottom).combined(with: .opacity))
                    }
                }
                .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.6), value: item?.id)
                .modifier(RoomPlace(place: place))
            }
        }
    }

    /// Light falling in from the window.
    private var beam: some View {
        RoomBeam()
            .fill(LinearGradient(colors: [tones.light.opacity(0.5), tones.light.opacity(0.1)], startPoint: .topLeading, endPoint: .bottomTrailing))
    }

    /// The dust that hangs in it.
    private func dust(_ t: Double) -> some View {
        ZStack {
            ForEach(0..<12, id: \.self) { index in
                let along = CatRhythm.chance(index, 131), across = CatRhythm.chance(index, 132) - 0.5
                let x = 90 + 150 * along + across * 60 + CatRhythm.drift(t * 0.25 + Double(index) * 7, 133) * 12
                let y = 64 + 120 * along + CatRhythm.drift(t * 0.2 + Double(index) * 5, 134) * 12
                Circle()
                    .fill(Color.white.opacity(0.35 + 0.35 * sin(t * 0.8 + Double(index) * 1.7)))
                    .frame(width: index % 3 == 0 ? 3 : 2)
                    .position(x: x, y: y)
            }
        }
    }

    /// A lamp for reading by, hanging in from above.
    private func lamp(_ t: Double) -> some View {
        let glow = Color(red: 1, green: 0.84, blue: 0.55)
        return ZStack(alignment: .top) {
            Circle()
                .fill(RadialGradient(colors: [glow.opacity(0.75), glow.opacity(0)], center: .center, startRadius: 4, endRadius: 130))
                .frame(width: 260, height: 260)
                .offset(y: -84)
            VStack(spacing: 0) {
                Rectangle().fill(tones.rod).frame(width: 2, height: 22)
                RoomShade().fill(Color(red: 0.62, green: 0.29, blue: 0.2)).frame(width: 52, height: 24)
                Circle().fill(Color(red: 1, green: 0.95, blue: 0.8)).frame(width: 14, height: 14).offset(y: -7)
            }
        }
        .rotationEffect(.degrees(sin(t * 0.8) * 1.2), anchor: .top)
        .offset(x: 62)
    }

    /// A thought drifting up from it: a word from today comes and goes.
    private func dreaming(_ word: String, _ t: Double) -> some View {
        let p = CatRhythm.passing(t, every: 11, lasting: 9, seed: 141)
        let shown = p.map { CatRhythm.hold($0, 0...0.12, 0.88...1) } ?? 0
        let float = sin(t * 0.9) * 2.5
        let fill = Color(red: 0.93, green: 0.92, blue: 0.97)
        return ZStack(alignment: .topTrailing) {
            Text(verbatim: word)
                .font(.system(size: 19, weight: .bold, design: .serif))
                .foregroundStyle(Color(red: 0.25, green: 0.23, blue: 0.36))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: 130)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .background {
                    ZStack {
                        Capsule()
                        Circle().frame(width: 34).offset(x: -18, y: -10)
                        Circle().frame(width: 28).offset(x: 16, y: -9)
                    }
                    .foregroundStyle(fill)
                }
                .offset(y: 24 + float)
            Circle().fill(fill).frame(width: 11).offset(x: -92, y: 74 + float * 0.6)
            Circle().fill(fill).frame(width: 7).offset(x: -100, y: 91 + float * 0.3)
        }
        .opacity(shown * 0.95)
        .scaleEffect(0.9 + 0.1 * shown, anchor: .bottom)
        .padding(.trailing, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
    }
}

/// Where in the room each thing goes: the window is on the left, the bowl and
/// the cat in the middle, a lamp above them on the right.
private struct RoomPlace: ViewModifier {
    var place: CatItem.Place

    func body(content: Content) -> some View {
        switch place {
        case .sill: content.padding(.leading, 116).padding(.bottom, 78).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        case .rug: content.padding(.leading, 14).padding(.bottom, 12).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        case .corner: content.padding(.trailing, 2).padding(.bottom, 40).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        case .wall: content.padding(.trailing, 16).padding(.top, 74).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        // Worn, not placed.
        case .collar: EmptyView()
        }
    }
}

/// The light from the window down to the floor.
private struct RoomBeam: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 40, y: 48))
        path.addLine(to: CGPoint(x: 132, y: 48))
        path.addLine(to: CGPoint(x: 330, y: rect.maxY - 14))
        path.addLine(to: CGPoint(x: 120, y: rect.maxY - 14))
        path.closeSubpath()
        return path
    }
}

private struct RoomShade: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.3, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.3, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
