import SwiftUI
import Word7000Core

// The cat's corner of the room, by the window: morning, noon, dusk or night,
// with something going on outside that it follows with its eyes. It can be
// stroked, and prodded.

/// The bird that comes to the window sill: in from the right, a few hops and
/// a peck, and off again to the left.
struct RoomBird {
    /// In fractions of the window, from its top left corner.
    var place: CGPoint
    var flying: Bool
    /// Which way it faces: -1 left, 1 right.
    var facing: Double
    /// Up from the sill in the middle of a hop, and down to peck, 0 to 1.
    var hop: Double
    var peck: Double

    static let sill = 0.86
    private static let every = 18.0
    private static let stays = 13.0

    static func at(_ t: Double) -> RoomBird? {
        guard let p = CatRhythm.passing(t, every: every, lasting: stays, seed: 101) else { return nil }
        let visit = Int((t / every).rounded(.down))
        let u = p * stays
        /// Where it stands after its `n`th hop.
        func spot(_ n: Int) -> Double { 0.22 + 0.56 * CatRhythm.chance(visit * 16 + n, 102) }
        if u < 1.2 {
            let q = 1 - pow(1 - u / 1.2, 2)
            return RoomBird(place: CGPoint(x: 1.3 + (spot(0) - 1.3) * q, y: -0.05 + (sill + 0.05) * q), flying: true, facing: -1, hop: 0, peck: 0)
        }
        if u > 11.8 {
            let q = (u - 11.8) / 1.2
            let from = spot(6)
            return RoomBird(place: CGPoint(x: from - (from + 0.35) * q, y: sill - 1.05 * q * q), flying: true, facing: -1, hop: 0, peck: 0)
        }
        let step = (u - 1.2) / 1.6
        let n = min(6, Int(step))
        let moving = n < 6 ? min(1, max(0, (step - Double(n) - 0.82) / 0.18)) : 0
        let from = spot(n), to = spot(min(6, n + 1))
        let pecks = CatRhythm.chance(visit * 16 + n, 103) < 0.55 && moving == 0
        return RoomBird(place: CGPoint(x: from + (to - from) * moving, y: sill), flying: false, facing: to < from ? -1 : 1,
                        hop: sin(moving * .pi), peck: pecks ? max(0, sin((step - Double(n)) * 22)) : 0)
    }

    /// Where the cat, below on the right, has to look to see it.
    var seenFromTheCat: CGSize {
        CGSize(width: max(-1, -0.95 + 0.6 * Double(place.x)), height: max(-1, -0.95 + 0.45 * Double(place.y)))
    }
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
    /// Something for it to say, about what was just done to its room.
    var remark: CatRemark?
    /// One moment, holding still (see CatFrames).
    var frozenAt: Double? = nil
    var frozenAct: (antic: MascotAntic, start: Double)? = nil

    @State private var cue: MascotCue?
    @State private var speech: String?
    @State private var news: String?
    @State private var pats = 0
    @State private var restUntil = Date.distantPast
    /// On its way over from the far side of the room to see who it is.
    @State private var away: CGFloat = 0
    @State private var walking = false
    /// The new things are put out while you watch.
    @State private var unpacked = false

    private static let height: CGFloat = 236
    /// Too long for one line, it breaks between sentences, not inside one.
    static func lines(_ text: String) -> String {
        guard text.count > 13, let stop = text.firstIndex(where: { "。？！".contains($0) }),
              text.index(after: stop) < text.endIndex else { return text }
        return text[...stop] + "\n" + text[text.index(after: stop)...]
    }
    private var life: CatLife { moment.life }
    private var activity: CatActivity { moment.activity }
    private var part: CatDay.Part { moment.day.part }
    private var weather: CatDay.Weather { moment.day.weather }
    private var night: Bool { part == .night }
    private var sunny: Bool { weather == .sunny }
    private var birds: Bool { weather != .rain && part != .evening && !night }
    /// Sun low enough to fall far into the room.
    private var sunIn: Bool { sunny && (part == .morning || part == .afternoon) }
    private var lampOn: Bool { part == .evening || (weather == .rain && !night) }
    private var playing: Bool { activity == .playing && moment.atEase }
    private var still: Bool { reduceMotion || frozenAt != nil }
    /// Asleep on its feet or on the floor: only one eye opens for a visitor.
    private var out: Bool { look.mood == .sleepy || look.mood == .faint }

    private var look: CatLook {
        CatLook(moment, base: life.bites > 0 ? .happy : .smug)
    }

    var body: some View {
        let look = look
        ZStack(alignment: .bottom) {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still)) { timeline in
                scenery(frozenAt ?? (reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate))
            }
            .accessibilityHidden(true)
            .allowsHitTesting(false)
            HStack(alignment: .bottom, spacing: 0) {
                if bowl {
                    CatBowl(fraction: life.fraction, width: 58)
                        .modifier(BowlJostle(pats: pats))
                        .padding(.bottom, 9)
                        .zIndex(1)
                }
                cat(look).offset(x: away)
            }
            .padding(.bottom, 10)
            .offset(x: 14)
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
        .onAppear {
            guard !still, CatClock.comes("Visit"), moment.bond.stage >= .friend, life.condition == .well, !look.still else { return }
            away = 190
            walking = true
        }
        .task { await live() }
        .onChange(of: remark) { _, remark in
            guard let remark, !still else { return }
            unpacked = true
            restUntil = Date().addingTimeInterval(5)
            // Lying flat, it only has something to say.
            if !life.isDown { perform(out ? .peek : remark.pleased ? .nuzzle : .shake) }
            news = nil
            Task { @MainActor in news = remark.text }
        }
    }

    @ViewBuilder
    private func cat(_ look: CatLook) -> some View {
        if let frozenAt {
            Mascot(build: look.build, mood: look.mood, size: 150, antic: frozenAct?.antic,
                   anticStart: frozenAct?.start ?? 0, watching: watching, frozenAt: frozenAt)
        } else {
            MascotBuddy(mood: look.mood, build: look.build, news: news, size: 150, walking: walking, facing: walking ? -1 : 0,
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

    // MARK: What it does

    private func perform(_ antic: MascotAntic) {
        cue = MascotCue(antic: antic, id: (cue?.id ?? 0) + 1)
        if antic == .beg { pats += 1 }
    }

    private func live() async {
        guard !still, CatClock.comes("Visit") else {
            unpacked = true
            return
        }
        await comeOver()
        await unpack()
        try? await Task.sleep(for: .seconds(1.6))
        while !Task.isCancelled {
            if Date() > restUntil, speech == nil {
                let habits = look.habits
                if activity == .watching, watching != nil, let bird = RoomBird.at(Date().timeIntervalSinceReferenceDate) {
                    // It talks to a bird on the sill, and leaves it at that.
                    if !bird.flying { perform(.chatter) }
                } else if let habit = habits.filter({ $0 != .chatter }).randomElement() {
                    perform(habit)
                }
            }
            try? await Task.sleep(for: .seconds(Double.random(in: 4.5...8)))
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
        guard !gifts.isEmpty else { return }
        try? await Task.sleep(for: .milliseconds(500))
        guard !Task.isCancelled, !unpacked else { return }
        withAnimation(.spring(response: 0.55, dampingFraction: 0.55)) { unpacked = true }
        restUntil = Date().addingTimeInterval(5)
        news = gifts.count > 1 ? L.t("我佈置了一下。給你看的。", "I did the place up a bit. For you.") : gifts[0].present
    }

    /// Tapped: asleep, one eye opens; awake, it has something to say.
    private func prod() {
        restUntil = Date().addingTimeInterval(5)
        perform(out ? .peek : [.shake, .stretch, .groom].randomElement() ?? .shake)
        var pool = moment.lines + moment.fondness
        if out { pool += [L.t("別吵。快夢到重點了。", "Shh. It's getting to the good part.")] }
        else { pool += [L.t("手有洗嗎？", "Did you wash your hands?"), L.t("我在忙。看不出來嗎？", "I'm busy. Can't you tell?")] }
        news = nil
        let line = pool.filter { $0 != speech }.randomElement()
        Task { @MainActor in news = line }
    }

    // MARK: The room

    private func scenery(_ t: Double) -> some View {
        ZStack(alignment: .bottom) {
            LinearGradient(colors: wall, startPoint: .top, endPoint: .bottom)
                // Over the wall, whatever its own size, so nothing moves for it.
                .overlay(alignment: .topTrailing) { if lampOn { lamp(t) } }
            // A grey day comes in too.
            if weather == .rain { Color(red: 0.36, green: 0.42, blue: 0.52).opacity(night ? 0.12 : 0.2) }
            if sunIn { beam }
            window(t)
                .padding(.bottom, 78)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 26)
            // The floor, with the light from the window lying on it.
            Rectangle()
                .fill(night ? Color(red: 0.2, green: 0.16, blue: 0.17) : Color(red: 0.73, green: 0.5, blue: 0.33))
                .frame(height: 54)
            Ellipse()
                .fill(light.opacity(night ? 0.1 : sunny ? 0.4 : 0.16))
                .frame(width: 230, height: 34)
                .offset(x: 10, y: -8)
            things(t)
            if sunIn { dust(t) }
            if night, let dream, look.mood == .sleepy { dreaming(dream, t) }
        }
    }

    /// What it owns, each in its place. Swapped for another, the old thing
    /// shrinks away as the new one pops up.
    private func things(_ t: Double) -> some View {
        ZStack {
            ForEach(CatItem.Place.allCases.filter { $0 != .collar }, id: \.self) { place in
                let item = items.first { $0.place == place }
                ZStack(alignment: .bottom) {
                    if let item {
                        let there = unpacked || frozenAt != nil || !gifts.contains(item)
                        CatRoomItem(item: item, time: t, night: night, inPlay: playing)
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

    private static let windowSize = CGSize(width: 112, height: 116)

    /// Where in the window the bird is, from the middle.
    private static func perch(_ bird: RoomBird) -> CGSize {
        let x: CGFloat = (bird.place.x - 0.5) * windowSize.width
        let y: CGFloat = (bird.place.y - 0.5) * windowSize.height
        return CGSize(width: x, height: y - 7 - CGFloat(bird.hop) * 9)
    }

    private func window(_ t: Double) -> some View {
        let w = Self.windowSize.width, h = Self.windowSize.height
        return ZStack {
            LinearGradient(colors: sky, startPoint: .top, endPoint: .bottom)
            if night, sunny { stars(t) }
            if weather != .rain {
                Circle()
                    .fill(light)
                    .frame(width: 26, height: 26)
                    .shadow(color: light.opacity(0.8), radius: 8)
                    .offset(sun)
                    .opacity(sunny ? 1 : 0.55)
            }
            if !night || !sunny {
                cloud(t, seconds: 46, y: -0.24, width: sunny ? 40 : 62, seed: 0)
                cloud(t, seconds: 71, y: 0.04, width: sunny ? 30 : 48, seed: 0.45)
            }
            if !sunny {
                cloud(t, seconds: 58, y: -0.36, width: 70, seed: 0.7)
                cloud(t, seconds: 64, y: -0.12, width: 56, seed: 0.25)
            }
            hills
            if weather == .rain { rain(t) }
            // The bars across the panes.
            Rectangle().fill(frame).frame(width: 5)
            Rectangle().fill(frame).frame(height: 5)
            if birds, let bird = RoomBird.at(t) {
                RoomBirdView(bird: bird, time: t)
                    .offset(Self.perch(bird))
            }
        }
        .frame(width: w, height: h)
        .clipped()
        .overlay { Rectangle().strokeBorder(frame, lineWidth: 7) }
        .overlay { curtains(t) }
        .overlay(alignment: .bottom) {
            // The sill.
            RoundedRectangle(cornerRadius: 2).fill(frame).frame(width: w + 14, height: 8).offset(y: 4)
                .shadow(color: .black.opacity(0.15), radius: 2, y: 2)
        }
    }

    private var hills: some View {
        HStack(spacing: -26) {
            Ellipse().frame(width: 86, height: 44)
            Ellipse().frame(width: 74, height: 34)
        }
        .foregroundStyle(hill)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .offset(y: 14)
    }

    private func cloud(_ t: Double, seconds: Double, y: Double, width: CGFloat, seed: Double) -> some View {
        let along = (t / seconds + seed).truncatingRemainder(dividingBy: 1)
        return ZStack {
            Capsule().frame(width: width, height: width * 0.3)
            Circle().frame(width: width * 0.42).offset(x: -width * 0.1, y: -width * 0.13)
            Circle().frame(width: width * 0.3).offset(x: width * 0.17, y: -width * 0.08)
        }
        .foregroundStyle(weather == .rain && !night ? Color(red: 0.86, green: 0.89, blue: 0.92) : .white)
        // One cloud, not the puffs it is made of.
        .compositingGroup()
        .opacity(night ? 0.14 : part == .evening ? 0.35 : weather == .rain ? 0.55 : 0.85)
        .offset(x: (along - 0.5) * (Self.windowSize.width + width * 1.4), y: y * Self.windowSize.height)
    }

    /// Rain slanting past, and drops running down the glass.
    private func rain(_ t: Double) -> some View {
        let w = Self.windowSize.width, h = Self.windowSize.height
        return ZStack {
            ForEach(0..<26, id: \.self) { index in
                let speed: Double = 1.5 + CatRhythm.chance(index, 171) * 0.8
                let fall: Double = (t * speed + CatRhythm.chance(index, 172)).truncatingRemainder(dividingBy: 1)
                let across: Double = CatRhythm.chance(index, 173) * 1.2 - 0.6
                let x: CGFloat = across * w - fall * 14
                let y: CGFloat = (fall - 0.5) * (h + 24)
                let length: CGFloat = 9 + 7 * CatRhythm.chance(index, 174)
                Capsule()
                    .fill(Color.white.opacity(night ? 0.28 : 0.55))
                    .frame(width: 1.1, height: length)
                    .rotationEffect(.degrees(9))
                    .offset(x: x, y: y)
            }
            ForEach(0..<6, id: \.self) { index in
                // Each stops and goes on its way down.
                let seconds: Double = 7 + 5 * CatRhythm.chance(index, 175)
                let along: Double = 3 * (t / seconds + CatRhythm.chance(index, 176)).truncatingRemainder(dividingBy: 1)
                let slip: Double = (along.rounded(.down) + CatRhythm.ease(along - along.rounded(.down))) / 3
                let x: CGFloat = (CatRhythm.chance(index, 177) - 0.5) * w * 0.86
                let y: CGFloat = (slip - 0.5) * h
                Capsule()
                    .fill(Color.white.opacity(night ? 0.35 : 0.75))
                    .frame(width: 2.6, height: 4.4)
                    .offset(x: x, y: y)
            }
        }
    }

    /// Stars, each twinkling in its own time, and once in a while one that falls.
    private func stars(_ t: Double) -> some View {
        ZStack {
            ForEach(0..<11, id: \.self) { index in
                let x = CatRhythm.chance(index, 111) - 0.5, y = CatRhythm.chance(index, 112) * 0.75 - 0.5
                let bright = 0.55 + 0.45 * sin(t * (0.9 + CatRhythm.chance(index, 113) * 1.6) + Double(index))
                Circle()
                    .fill(Color.white.opacity(bright))
                    .frame(width: index % 3 == 0 ? 2.6 : 1.7)
                    .offset(x: x * Self.windowSize.width, y: y * Self.windowSize.height)
            }
            if let p = CatRhythm.passing(t, every: 16, lasting: 0.8, seed: 114) {
                Capsule()
                    .fill(LinearGradient(colors: [.white.opacity(0), .white], startPoint: .leading, endPoint: .trailing))
                    .frame(width: 24, height: 1.6)
                    .rotationEffect(.degrees(28))
                    .offset(x: -36 + 70 * p, y: -46 + 37 * p)
                    .opacity(sin(p * .pi))
            }
        }
    }

    /// A curtain at each side, breathing in the draught.
    private func curtains(_ t: Double) -> some View {
        let sway = sin(t * 0.9) * 0.6 + CatRhythm.drift(t * 0.5, 121) * 0.6
        return ZStack(alignment: .top) {
            HStack(spacing: 0) {
                RoomCurtain(sway: sway).fill(curtain).frame(width: 30)
                Spacer(minLength: 0)
                RoomCurtain(sway: -sway * 0.8).fill(curtain).frame(width: 30).scaleEffect(x: -1)
            }
            Capsule().fill(rod).frame(height: 5)
        }
        .padding(.horizontal, -15)
        .padding(.top, -10)
        .padding(.bottom, -6)
    }

    /// Light falling in from the window.
    private var beam: some View {
        RoomBeam()
            .fill(LinearGradient(colors: [light.opacity(0.5), light.opacity(0.1)], startPoint: .topLeading, endPoint: .bottomTrailing))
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
                Rectangle().fill(rod).frame(width: 2, height: 22)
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

    // MARK: Colours by the hour

    private var frame: Color {
        night ? Color(red: 0.42, green: 0.36, blue: 0.34) : MascotBubble.cream
    }

    private var rod: Color {
        night ? Color(red: 0.32, green: 0.25, blue: 0.24) : Color(red: 0.52, green: 0.34, blue: 0.23)
    }

    private var curtain: LinearGradient {
        let colors: [Color] = night
            ? [Color(red: 0.36, green: 0.27, blue: 0.33), Color(red: 0.28, green: 0.21, blue: 0.27)]
            : [Color(red: 0.86, green: 0.56, blue: 0.44), Color(red: 0.78, green: 0.45, blue: 0.35)]
        return LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
    }

    private var hill: Color {
        switch part {
        case .evening: Color(red: 0.4, green: 0.34, blue: 0.4)
        case .night: Color(red: 0.09, green: 0.1, blue: 0.18)
        default: weather == .rain ? Color(red: 0.42, green: 0.5, blue: 0.42) : Color(red: 0.56, green: 0.66, blue: 0.42)
        }
    }

    private var sun: CGSize {
        switch part {
        case .morning: CGSize(width: -22, height: 22)
        case .noon: CGSize(width: -20, height: -26)
        case .afternoon: CGSize(width: 22, height: -28)
        case .evening: CGSize(width: 22, height: 26)
        case .night: CGSize(width: 22, height: -26)
        }
    }

    private var light: Color {
        switch part {
        case .evening: Color(red: 1, green: 0.68, blue: 0.38)
        case .night: Color(red: 0.96, green: 0.94, blue: 0.84)
        default: Color(red: 1, green: 0.88, blue: 0.5)
        }
    }

    private var sky: [Color] {
        switch (part, weather) {
        case (.night, .rain): [Color(red: 0.11, green: 0.12, blue: 0.18), Color(red: 0.2, green: 0.22, blue: 0.3)]
        case (.night, _): [Color(red: 0.1, green: 0.12, blue: 0.24), Color(red: 0.2, green: 0.24, blue: 0.4)]
        case (.evening, .rain): [Color(red: 0.32, green: 0.33, blue: 0.44), Color(red: 0.52, green: 0.48, blue: 0.54)]
        case (.evening, _): [Color(red: 0.52, green: 0.45, blue: 0.62), Color(red: 0.96, green: 0.62, blue: 0.42)]
        case (_, .rain): [Color(red: 0.5, green: 0.56, blue: 0.63), Color(red: 0.69, green: 0.74, blue: 0.77)]
        case (_, .cloudy): [Color(red: 0.62, green: 0.72, blue: 0.79), Color(red: 0.83, green: 0.87, blue: 0.88)]
        case (.morning, _): [Color(red: 0.66, green: 0.82, blue: 0.9), Color(red: 1, green: 0.85, blue: 0.7)]
        default: [Color(red: 0.5, green: 0.74, blue: 0.88), Color(red: 0.8, green: 0.91, blue: 0.94)]
        }
    }

    private var wall: [Color] {
        switch part {
        case .evening: [Color(red: 0.8, green: 0.64, blue: 0.52), Color(red: 0.88, green: 0.68, blue: 0.5)]
        case .night: [Color(red: 0.22, green: 0.2, blue: 0.26), Color(red: 0.3, green: 0.26, blue: 0.3)]
        default: [Color(red: 0.95, green: 0.88, blue: 0.75), Color(red: 0.92, green: 0.8, blue: 0.64)]
        }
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

extension CatItem {
    /// What the cat says as it hands this over.
    var present: String {
        switch id {
        case CatGoods.leaf.id: L.t("路上撿的葉子。給你。不要太感動。", "A leaf I found. For you. Don't cry.")
        case CatGoods.yarn.id: L.t("這是我最好的毛線。借你看。", "My best yarn. You may look at it.")
        case CatGoods.grass.id: L.t("我種的草。你可以澆水。", "I grew this grass. You may water it.")
        case CatGoods.photo.id: L.t("掛了一張我們的照片。我比較大。", "I hung a picture of us. I'm the big one.")
        case CatGoods.bell.id: L.t("鈴鐺我戴了。只給你聽。", "I'm wearing the bell. For your ears only.")
        case CatGoods.cactus.id: L.t("這個不能抱。我試過了。", "You can't hug this one. I tried.")
        case CatGoods.mouse.id: L.t("假的。我知道。我還是要抓。", "It's fake. I know. I'll catch it anyway.")
        case CatGoods.post.id: L.t("以後我抓這個。沙發先休息。", "I'll scratch this now. The sofa gets a break.")
        case CatGoods.painting.id: L.t("看著牠吃飯，比較香。", "Dinner tastes better with a view of him.")
        case CatGoods.bow.id: L.t("正式場合用的。例如吃飯。", "For formal occasions. Such as dinner.")
        default: L.t("給你的。", "For you.")
        }
    }

    var name: String {
        switch id {
        case CatGoods.leaf.id: L.t("葉子", "Leaf")
        case CatGoods.yarn.id: L.t("毛線", "Yarn")
        case CatGoods.grass.id: L.t("貓草", "Grass")
        case CatGoods.photo.id: L.t("合照", "Photo")
        case CatGoods.bell.id: L.t("鈴鐺", "Bell")
        case CatGoods.cactus.id: L.t("仙人掌", "Cactus")
        case CatGoods.mouse.id: L.t("老鼠", "Mouse")
        case CatGoods.post.id: L.t("貓抓柱", "Post")
        case CatGoods.painting.id: L.t("魚的畫", "Painting")
        case CatGoods.bow.id: L.t("領結", "Bow tie")
        default: id
        }
    }
}

/// Said once, about something just changed.
struct CatRemark: Equatable {
    var text: String
    var id: Int
    var pleased = false
}

/// A round little bird, 18 points long.
private struct RoomBirdView: View {
    var bird: RoomBird
    var time: Double

    var body: some View {
        let flap = bird.flying ? sin(time * 38) : 0
        ZStack {
            // Tail, body, head and beak; it faces right.
            Capsule().fill(Self.back).frame(width: 9, height: 3).rotationEffect(.degrees(-18)).offset(x: -8, y: 0)
            Ellipse().fill(Self.back).frame(width: 14, height: 11)
            Ellipse().fill(Self.belly).frame(width: 8, height: 7).offset(x: 2, y: 2)
            ZStack {
                Circle().fill(Self.back).frame(width: 8, height: 8)
                Circle().fill(Color.black.opacity(0.8)).frame(width: 1.6, height: 1.6).offset(x: 1.6, y: -0.8)
                Capsule().fill(Color(red: 0.95, green: 0.66, blue: 0.25)).frame(width: 4, height: 2).offset(x: 5, y: 0.4)
            }
            .offset(x: 6 + bird.peck * 1.5, y: -5 + bird.peck * 7)
            Ellipse()
                .fill(Self.wing)
                .frame(width: 9, height: bird.flying ? 10 : 5)
                .scaleEffect(y: bird.flying ? flap : 1)
                .offset(x: -2, y: bird.flying ? -4 * flap : -0.5)
            if !bird.flying {
                HStack(spacing: 2.5) {
                    Rectangle().frame(width: 0.9, height: 4)
                    Rectangle().frame(width: 0.9, height: 4)
                }
                .foregroundStyle(Self.wing)
                .offset(y: 6.5)
            }
        }
        .scaleEffect(x: bird.facing)
        .rotationEffect(.degrees(bird.flying ? bird.facing * -14 : 0))
    }

    private static let back = Color(red: 0.35, green: 0.5, blue: 0.68)
    private static let wing = Color(red: 0.24, green: 0.36, blue: 0.53)
    private static let belly = Color(red: 0.97, green: 0.86, blue: 0.7)
}

/// One curtain hanging at the left of the window, its free edge waving.
private struct RoomCurtain: Shape {
    var sway: Double

    func path(in rect: CGRect) -> Path {
        let move = CGFloat(sway) * 5
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addCurve(to: CGPoint(x: rect.maxX - 8 + move, y: rect.maxY),
                      control1: CGPoint(x: rect.maxX - 2, y: rect.midY * 0.8),
                      control2: CGPoint(x: rect.maxX - 16 + move * 0.3, y: rect.midY * 1.3))
        path.addQuadCurve(to: CGPoint(x: rect.minX + move * 0.4, y: rect.maxY), control: CGPoint(x: rect.midX, y: rect.maxY - 5))
        path.closeSubpath()
        return path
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
