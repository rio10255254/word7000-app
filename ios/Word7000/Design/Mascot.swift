import Combine
import SwiftUI
import Word7000Core

/// The app's little companion: a round lump of a ginger cat, a little fluffy
/// at the cheeks, with a resting face of deep, heavy-lidded disinterest. It
/// has opinions about your practice and shares them, and it can be smacked. It
/// breathes, blinks and flicks its ears and tail while it waits, and its face
/// follows the moment: smug when you haven't practised,
/// happy after a right answer, cheering when the goal is met, encouraging after
/// a miss, sleepy late at night. Drawn in code, so it is sharp at any size.
/// Decorative only: hidden from VoiceOver, and still under Reduce Motion.
struct Mascot: View {
    enum Mood: Equatable {
        case idle, happy, cheer, encourage, sleepy, thinking
        /// Quietly pleased: eyes closed, mouth too. In the sun, or stroked.
        case content
        /// Seeing stars, e.g. after being flung into the end of the card.
        case dizzy
        /// Lids lowered, smirking: it has noticed you haven't practised.
        case smug
        /// Squeezed-shut >< eyes and a wobbly mouth: it has just been smacked.
        case annoyed
        /// WordCat Next: a wink, one brow up and its tongue out at you:
        /// mocking a miss, or just being a little brat.
        case cheeky
        /// Days without a word: lids heavy, brows up in the middle.
        case weak
        /// At death's door, supposedly: eyes shut and tongue out, but one
        /// eye opens now and then to see whether you are watching.
        case faint
    }

    /// How its body is: well fed or thin, sitting or sunk to the floor, and
    /// what it has with it.
    struct Build: Equatable {
        /// 0 sitting, 1 melted flat onto the floor.
        var slump: CGFloat = 0
        /// 1 as ever; less is thin, more is a full belly.
        var girth: CGFloat = 1
        /// Tucked in under a word card.
        var blanket = false
        /// A book open in front of it.
        var book = false
        /// Its eyes keep going to the bowl beside it.
        var eyesBowl = false
        /// A word card in its mouth, brought for you.
        var card = false
        /// What it wears round its neck, if not what it always does: the id
        /// of a `CatItem`.
        var collar: String?
    }

    var build = Build()
    var mood: Mood = .idle
    var size: CGFloat = 96
    /// Bump to make it hop, e.g. when it is tapped.
    var hop = 0
    /// Where it looks, from -1 to 1 on each axis: toward a finger dragging it.
    var gaze: CGSize = .zero
    /// Rosy cheeks, e.g. while it is being held.
    var blush = false
    /// Out for a walk: it rises up on two stubby legs that pop out from
    /// underneath, bobs and sways along as they step in turn, tail swishing,
    /// and plops back down into a lump when it stops.
    var walking = false
    /// How fast the feet go while walking: 1 a waddle, about 2 a run (with dust).
    var pace: Double = 1
    /// A little trick it is doing (a spin, a flip, a dance, a stretch), and
    /// when it began, in `timeIntervalSinceReferenceDate` seconds.
    var antic: MascotAntic? = nil
    var anticStart: Double = 0
    /// How far it goes for it (see `MascotAntic.aside`).
    var anticAside: Double? = nil
    /// Something in the room it keeps an eye on: where it is at a given
    /// moment, -1 to 1 each way, or nil while there is nothing to see.
    var watching: ((Double) -> CGSize?)? = nil
    /// One moment of its life, holding still (see CatFrames).
    var frozenAt: Double? = nil

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    /// Still under Reduce Motion, and for the store art's cut-outs.
    private var reduceMotion: Bool { systemReduceMotion || AppRuntime.mascotPoster != nil }
    @Environment(\.colorScheme) private var colorScheme
    /// What it has on today, everywhere in the app.
    @Environment(\.catWear) private var wear
    /// Hops of its own, when it turns happy or starts cheering.
    @State private var moodHops = 0
    /// When it last started or stopped walking, to pop its legs out or tuck them in.
    @State private var legsChangedAt: Double = 0

    var body: some View {
        let s = size
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || frozenAt != nil)) { timeline in
            figure(time: reduceMotion ? 0 : frozenAt ?? timeline.date.timeIntervalSinceReferenceDate)
        }
        .frame(width: s, height: s)
        .keyframeAnimator(initialValue: MascotHop(), trigger: reduceMotion ? 0 : hop + moodHops) { content, frame in
            content
                .scaleEffect(x: frame.width, y: frame.height, anchor: .bottom)
                .offset(y: frame.lift * s)
        } keyframes: { _ in
            KeyframeTrack(\.height) {
                CubicKeyframe(0.86, duration: 0.09)
                CubicKeyframe(1.08, duration: 0.16)
                CubicKeyframe(0.9, duration: 0.14)
                SpringKeyframe(1, duration: 0.35, spring: .bouncy)
            }
            KeyframeTrack(\.width) {
                CubicKeyframe(1.1, duration: 0.09)
                CubicKeyframe(0.94, duration: 0.16)
                CubicKeyframe(1.08, duration: 0.14)
                SpringKeyframe(1, duration: 0.35, spring: .bouncy)
            }
            KeyframeTrack(\.lift) {
                CubicKeyframe(0, duration: 0.09)
                CubicKeyframe(-0.22, duration: 0.16)
                CubicKeyframe(0, duration: 0.14)
                CubicKeyframe(0, duration: 0.35)
            }
        }
        .onChange(of: mood) { _, new in
            if new == .happy || new == .cheer { moodHops += 1 }
        }
        .onChange(of: walking) { _, _ in
            legsChangedAt = Date().timeIntervalSinceReferenceDate
        }
        .accessibilityHidden(true)
    }

    // MARK: Figure

    private func figure(time t: Double) -> some View {
        let s = size
        let breathe = breath(t)
        let step = walking ? t * 9 * pace : 0
        let pose = anticPose(t)
        let bounce: CGFloat = mood == .cheer ? CGFloat(abs(sin(t * 5.5))) * s * 0.06
            : walking ? CGFloat(abs(sin(step))) * s * (pace > 1.4 ? 0.08 : 0.05) : 0
        let tilt = tiltAngle(time: t, step: step)
        // Legs out: the body rises on them (and bobs on them as it walks, so
        // the feet stay on the ground); tucking them in, it plops down a
        // little past sitting and squashes before settling.
        let legs = legsOut(t)
        let stand = s * 0.11 * legs
        let plop = min(0, legs)
        let walkBob = walking ? bounce : 0
        // Its whole shape: breathing, stretching, and squashed by a plop.
        let stretch = CGFloat(pose.stretch), aside: CGFloat = CGFloat(pose.shift) * s
        let wide: CGFloat = 1 - breathe * 0.6 - stretch * 0.45 - plop * 0.5
        let tall: CGFloat = 1 + breathe + stretch + plop * 0.7
        let lift: CGFloat = bounce + CGFloat(pose.lift) * s + stand
        let leftStep = walking ? CGFloat(max(0, sin(step))) * s * 0.06 : 0
        let rightStep = walking ? CGFloat(max(0, -sin(step))) * s * 0.06 : 0
        let settling = Animation.spring(response: 0.7, dampingFraction: 0.75)
        let head = headTurn(t, pose: pose)
        // Held, it purrs all over.
        let purr: CGFloat = blush && !reduceMotion ? CGFloat(sin(t * 58)) * s * 0.005 : 0
        let facePlace = CGSize(width: head.width * s, height: head.height * s + s * 0.13 * build.slump)
        let collarPlace = CGSize(width: head.width * s * 0.5, height: s * (0.225 + 0.1 * build.slump) + head.height * s * 0.4)
        // On the top of its head, wherever that is.
        let hatPlace = CGSize(width: head.width * s * 0.5, height: s * (0.27 * build.slump - 0.43) + head.height * s * 0.4)
        return ZStack {
            // The shadow on the ground shrinks while the body is up.
            Ellipse()
                .fill(Color.black.opacity(colorScheme == .dark ? 0.4 : 0.14))
                .frame(width: max(s * 0.2, s * 0.58 - (lift - stand) * 0.8), height: s * 0.08)
                .blur(radius: s * 0.025)
                .offset(x: aside, y: s * 0.44)
            if walking && pace > 1.4 { dust(s, time: t) }
            ZStack {
                // The tail curls up behind, swishing: lazily at rest, briskly
                // on the move, wagging when it is pleased.
                tail(s, time: t)
                ears(s, time: t, pose: pose)
                    .offset(x: head.width * s * 0.5, y: head.height * s * 0.35)
                // Stubby legs, only while it stands: from inside the body down to the ground.
                if legs > 0.02 {
                    leg(s, side: -1, length: max(0, stand + walkBob - leftStep))
                    leg(s, side: 1, length: max(0, stand + walkBob - rightStep))
                }
                furBody(s).animation(settling, value: build)
                // Its paws: tucked under the chest while it sits, at the end of its
                // legs while it walks, stepping in turn.
                paws(s, left: legs > 0.02 ? -max(0, stand + walkBob - leftStep) : leftStep + CGFloat(pose.leftPaw) * s,
                     right: legs > 0.02 ? -max(0, stand + walkBob - rightStep) : rightStep + CGFloat(pose.rightPaw) * s,
                     pose: pose, time: t)
                face(s, time: t, pose: pose)
                    // Sunk to the floor, its face goes down with it.
                    .offset(facePlace)
                    .animation(settling, value: build)
                if let hat = wear.hat, !build.blanket {
                    MascotHat(kind: hat, size: s, swing: collarSwing(t, pose: pose, step: step))
                        .rotationEffect(.degrees(4), anchor: .bottom)
                        .offset(hatPlace)
                        .animation(settling, value: build)
                        .transition(.opacity)
                }
                // Its chin covers the top of the collar.
                if let collar = build.collar ?? wear.collar {
                    MascotCollar(item: collar, size: s, width: s * (0.9 * build.girth + 0.14 * build.slump) * 0.9, swing: collarSwing(t, pose: pose, step: step))
                        .offset(collarPlace)
                        .animation(settling, value: build)
                }
                // Put down to eat.
                if build.card, pose.crumbs == nil {
                    mouthCard(s, time: t)
                        .offset(facePlace)
                        .transition(.scale(scale: 0.3).combined(with: .opacity))
                }
                // A paw at the pages is behind the covers; any other is in front.
                if let up = pose.paw, build.book { raisedPaw(s, at: up, side: pose.pawSide) }
                belongings(s, pose: pose)
                if let left = pose.blade {
                    blade(s, left)
                        .offset(pose.bladeInPaw ? CGSize(width: (pose.paw?.x ?? 0) * s, height: (pose.paw?.y ?? 0) * s)
                                : CGSize(width: facePlace.width + s * 0.02, height: facePlace.height + s * 0.14))
                }
                if let up = pose.paw, !build.book { raisedPaw(s, at: up, side: pose.pawSide) }
                if mood == .sleepy, s >= 60, !reduceMotion { noseBubble(s, time: t, breathe: breathe) }
            }
            .scaleEffect(x: wide, y: tall, anchor: .bottom)
            .rotationEffect(.degrees(tilt + pose.sway), anchor: .bottom)
            .rotation3DEffect(.degrees(pose.spin), axis: (x: 0, y: 1, z: 0), perspective: 0.4)
            .rotationEffect(.degrees(pose.roll))
            .offset(x: aside + purr, y: -lift)
            .animation(.spring(response: 0.45, dampingFraction: 0.7), value: mood)
            if let seconds = pose.crumbs { crumbs(s, seconds: seconds) }
            if mood == .cheer { sparkles(s, time: t) }
            if mood == .sleepy { snores(s, time: t) }
            if mood == .dizzy { stars(s, time: t) }
        }
    }

    /// Its chest rising and falling: slow and deep asleep, shallow when it
    /// has no strength, quick when it is excited.
    private func breath(_ t: Double) -> CGFloat {
        guard !reduceMotion else { return 0 }
        switch mood {
        case .sleepy: return CGFloat(sin(t * 1.25) * 0.034)
        case .content: return CGFloat(sin(t * 1.6) * 0.028)
        case .weak: return CGFloat(sin(t * 1.5) * 0.016)
        case .faint: return CGFloat(sin(t * 1.1) * 0.013)
        case .cheer: return CGFloat(sin(t * 3.4) * 0.024)
        default: return CGFloat(sin(t * 2.1) * 0.022)
        }
    }

    /// Awake with its eyes open, so it blinks and looks about.
    private var opensEyes: Bool {
        ([.idle, .smug, .encourage, .thinking, .cheeky, .weak] as [Mood]).contains(mood)
    }

    /// What it would look at of its own accord.
    private func interest(_ t: Double) -> CGSize? {
        if let watching { return watching(t) }
        // Hungry, it can't keep its eyes off the bowl beside it.
        return build.girth < 0.95 || build.eyesBowl ? CGSize(width: -0.9, height: 0.7) : nil
    }

    /// Where its eyes are, -1 to 1 each way.
    private func eyes(_ t: Double, pose: CatPose) -> CGSize {
        if gaze != .zero { return gaze }
        if let look = pose.look { return look }
        guard !reduceMotion, opensEyes || watching != nil else { return .zero }
        if build.book { return CatRhythm.reading(t) }
        if let seen = watching?(t) { return seen }
        return CatRhythm.look(t, interest: interest(t), turn: 0.14)
    }

    /// Something is out there: eyes wide, ears up, whatever its mood.
    private func alert(_ t: Double) -> Bool { !reduceMotion && watching?(t) != nil }

    /// The face moved on the body: its head turning after its eyes, a little
    /// late, and wherever a habit has it. In fractions of its size.
    private func headTurn(_ t: Double, pose: CatPose) -> CGSize {
        var turn = CGSize.zero
        if gaze == .zero, pose.look == nil, !reduceMotion, !build.book, opensEyes || watching != nil {
            turn = watching?(t - 0.12).map { CGSize(width: $0.width * 1.5, height: $0.height * 1.5) }
                ?? CatRhythm.look(t - 0.08, interest: interest(t), turn: 0.5)
        }
        var y = turn.height * 0.018 + pose.head.height
        // No strength: it lifts its head to look at you, and lets it drop.
        if mood == .weak, !reduceMotion, let p = CatRhythm.passing(t, every: 8, lasting: 2.6, seed: 41) {
            y -= 0.05 * CatRhythm.hold(p, 0...0.45, 0.8...0.9)
        }
        return CGSize(width: turn.width * 0.03 + pose.head.width, height: y)
    }

    /// How far it leans: side to side while walking (more when running) or
    /// woozy, and a little one way or the other for some moods.
    private func tiltAngle(time t: Double, step: Double) -> Double {
        if walking { return sin(step) * (pace > 1.4 ? 9 : 6) }
        // Sitting, its weight goes slowly from one side to the other.
        let settling = reduceMotion || build.slump > 0.3 ? 0 : CatRhythm.drift(t * 0.3, 51) * 1.6
        switch mood {
        case .encourage: return -6 + settling
        case .thinking: return 5 + settling
        case .dizzy: return sin(t * 3.2) * 8
        case .cheeky: return -7
        // WordCat Next: never quite still: now and then it cocks its head at you.
        case .idle, .smug: return reduceMotion ? 0 : settling + Self.headCock(t)
        default: return settling
        }
    }

    /// A slow tilt of the head to one side and back: sizing you up.
    private static func headCock(_ t: Double) -> Double {
        guard let p = CatRhythm.passing(t, every: 10, lasting: 1.8, seed: 52) else { return 0 }
        let side: Double = CatRhythm.chance(Int(t / 10), 53) < 0.5 ? 1 : -1
        return CatRhythm.hold(p, 0...0.3, 0.7...1) * 7 * side
    }

    /// How far its legs are out, from 0 (tucked in, a lump) to 1 (standing):
    /// they pop out quickly when it sets off, and tuck in with a little plop,
    /// dipping below 0, when it stops.
    private func legsOut(_ t: Double) -> CGFloat {
        guard !reduceMotion, legsChangedAt > 0 else { return walking ? 1 : 0 }
        let elapsed = t - legsChangedAt
        if walking {
            let p = min(1, max(0, elapsed / 0.16))
            return CGFloat(1 - pow(1 - p, 2))
        }
        let p = min(1, max(0, elapsed / 0.4))
        // 1 minus an ease-out-back: overshoots past tucked in, then settles.
        let c1 = 1.70158
        let back = 1 + (c1 + 1) * pow(p - 1, 3) + c1 * pow(p - 1, 2)
        return CGFloat(1 - back)
    }

    /// One stubby leg, from inside the body down `length` below where the
    /// paw sits when it is tucked in.
    private func leg(_ s: CGFloat, side: CGFloat, length: CGFloat) -> some View {
        let top = s * 0.33
        let bottom = s * 0.42 + length
        return Capsule()
            .fill(LinearGradient(colors: [Self.bottom, Self.shade.opacity(0.85)], startPoint: .top, endPoint: .bottom))
            .frame(width: s * 0.085, height: bottom - top)
            .offset(x: side * s * 0.15, y: (top + bottom) / 2)
    }

    /// Where the current habit or trick has the body. Nothing outside one, or
    /// with Reduce Motion.
    private func anticPose(_ t: Double) -> CatPose {
        guard let antic, !reduceMotion else { return CatPose() }
        return CatPose(antic, at: (t - anticStart) / antic.duration, aside: anticAside)
    }

    /// A blade of grass, sticking up and out from where it is held.
    private func blade(_ s: CGFloat, _ left: Double) -> some View {
        let length: CGFloat = s * 0.22 * CGFloat(left)
        return Capsule()
            .fill(LinearGradient(colors: [Color(red: 0.52, green: 0.72, blue: 0.34), Color(red: 0.35, green: 0.54, blue: 0.25)], startPoint: .top, endPoint: .bottom))
            .frame(width: s * 0.024, height: length)
            .offset(y: -length / 2)
            // Across its cheek, clear of the eye.
            .rotationEffect(.degrees(74))
    }

    /// Biscuit crumbs flying from its mouth, down on the left, as it eats.
    private func crumbs(_ s: CGFloat, seconds: Double) -> some View {
        ZStack {
            ForEach(0..<5, id: \.self) { index in
                let turn = seconds * 1.7 + Double(index) * 0.37
                let age = turn.truncatingRemainder(dividingBy: 1)
                let way = CatRhythm.chance(Int(turn), 61 + index) * 2 - 1
                let x = -0.46 + way * 0.2 * age
                let y = 0.2 - 0.34 * age + 0.6 * age * age
                Circle()
                    .fill(Self.crumbTint)
                    .frame(width: s * 0.028, height: s * 0.024)
                    .offset(x: s * x, y: s * y)
                    .opacity(age < 0.8 ? 1 : (1 - age) * 5)
            }
        }
    }

    /// Asleep, a bubble at its nose grows and shrinks as it breathes.
    private func noseBubble(_ s: CGFloat, time t: Double, breathe: CGFloat) -> some View {
        let full: CGFloat = (breathe / 0.034 + 1) / 2
        let d: CGFloat = s * (0.035 + 0.1 * full)
        return Circle()
            .fill(Color.white.opacity(0.35))
            .overlay { Circle().strokeBorder(Color.white.opacity(0.75), lineWidth: max(0.6, s * 0.008)) }
            .overlay(alignment: .topLeading) {
                Circle().fill(Color.white.opacity(0.9)).frame(width: d * 0.22, height: d * 0.22).offset(x: d * 0.2, y: d * 0.18)
            }
            .frame(width: d, height: d)
            .offset(x: s * 0.03 + d / 2, y: s * (0.085 + 0.13 * build.slump) + d * 0.2)
    }

    /// Puffs of dust kicked up behind it while it runs.
    private func dust(_ s: CGFloat, time t: Double) -> some View {
        let behind: CGFloat = gaze.width < 0 ? 1 : -1
        return ZStack {
            ForEach(0..<3, id: \.self) { index in
                let age = CGFloat((t * 2.4 + Double(index) / 3).truncatingRemainder(dividingBy: 1))
                Circle()
                    .fill(Self.dustTint.opacity(0.55 * Double(1 - age)))
                    .frame(width: s * (0.06 + 0.1 * age), height: s * (0.06 + 0.1 * age))
                    .offset(x: behind * s * (0.24 + 0.26 * age), y: s * (0.42 - 0.1 * age))
            }
        }
    }

    /// Little stars circling its head while it is dizzy.
    private func stars(_ s: CGFloat, time t: Double) -> some View {
        ZStack {
            ForEach(0..<3, id: \.self) { index in
                let angle = t * 3.4 + Double(index) * 2.094
                Image(systemName: "star.fill")
                    .font(.system(size: s * 0.1, weight: .bold))
                    .foregroundStyle(Self.gold)
                    .scaleEffect(0.75 + 0.25 * CGFloat(sin(angle)))
                    .offset(x: CGFloat(cos(angle)) * s * 0.3, y: -s * 0.48 + CGFloat(sin(angle)) * s * 0.07)
            }
        }
        .transition(.opacity)
    }

    /// Both paws on the ground (or lifted off it), less the one that is up.
    /// Asleep, they twitch: it is running in its dream.
    private func paws(_ s: CGFloat, left: CGFloat, right: CGFloat, pose: CatPose, time t: Double) -> some View {
        let apart: CGFloat = s * (0.15 + 0.15 * build.slump)
        var dream: CGFloat = 0
        if mood == .sleepy, !reduceMotion, let p = CatRhythm.passing(t, every: 9, lasting: 1.4, seed: 71) {
            dream = CGFloat(max(0, sin(p * .pi * 8))) * s * 0.018
        }
        return ZStack {
            paw(s, lift: left + dream)
                .offset(x: -apart)
                .opacity(pose.paw != nil && pose.pawSide < 0 ? 0 : 1)
            paw(s, lift: right)
                .offset(x: apart)
                .opacity(pose.paw != nil && pose.pawSide > 0 ? 0 : 1)
        }
        .offset(y: s * 0.42)
    }

    /// A little cream paw.
    private func paw(_ s: CGFloat, lift: CGFloat) -> some View {
        Ellipse()
            .fill(Self.cream)
            .frame(width: s * 0.14, height: s * 0.07)
            .offset(y: -lift)
    }

    /// One paw up, on a stubby arm from the shoulder.
    private func raisedPaw(_ s: CGFloat, at place: CGPoint, side: Double) -> some View {
        let arm = MascotArm(shoulder: CGPoint(x: 0.5 + side * 0.24, y: 0.8), paw: CGPoint(x: 0.5 + place.x, y: 0.5 + place.y), side: side)
        return ZStack {
            // A darker edge, so it reads against the body behind it.
            arm.stroke(Self.shade.opacity(0.3), style: StrokeStyle(lineWidth: s * 0.135, lineCap: .round, lineJoin: .round))
            arm.stroke(LinearGradient(colors: [Self.top, Self.bottom], startPoint: .top, endPoint: .bottom),
                       style: StrokeStyle(lineWidth: s * 0.115, lineCap: .round, lineJoin: .round))
            Circle()
                .fill(Self.cream)
                .frame(width: s * 0.12, height: s * 0.11)
                .offset(x: place.x * s, y: place.y * s)
        }
        .frame(width: s, height: s)
    }

    /// The body (and head: it is all one lump): round on top and settled
    /// flat underneath, with a barely ruffled edge, a tuft of fur at each
    /// cheek and on top, and a small cream chest with a tuft of its own.
    /// Deliberately vague, so the face does the talking.
    private func furBody(_ s: CGFloat) -> some View {
        // Melting, it spreads and loses its height; the floor stays put.
        let width: CGFloat = s * (0.9 * build.girth + 0.14 * build.slump)
        let height: CGFloat = s * (0.74 - 0.27 * build.slump)
        let drop: CGFloat = s * (0.07 + 0.135 * build.slump)
        // The belly fills out, or falls in; lying down hides it.
        let belly: CGFloat = 1 + (build.girth - 1) * 1.8
        let bellyShown: Double = 1 - min(1, Double(build.slump) * 2)
        let cheeks: CGFloat = s * (0.8 * build.girth + 0.14 * build.slump)
        return MascotFluff(tufts: 20, puff: 0.015, roundness: 0.9, settle: 0.92)
            .fill(LinearGradient(colors: [Self.top, Self.bottom], startPoint: .top, endPoint: .bottom))
            .overlay(alignment: .bottom) {
                // The cream chest, with a little tuft on top.
                VStack(spacing: -s * 0.012) {
                    MascotZigzag(points: 2)
                        .fill(Self.cream)
                        .frame(width: s * 0.09, height: s * 0.04)
                    Ellipse()
                        .fill(Self.cream)
                        .frame(width: s * 0.34, height: s * 0.2)
                }
                .scaleEffect(belly, anchor: .bottom)
                .opacity(bellyShown)
                .offset(y: -s * 0.05)
            }
            .overlay(alignment: .top) {
                // A tuft of fur sticking up on top.
                MascotTuft()
                    .fill(Self.top)
                    .frame(width: s * 0.08, height: s * 0.09)
                    .offset(y: -s * 0.06)
            }
            .overlay {
                // A tuft at each cheek, sticking out past the outline.
                HStack(spacing: cheeks) {
                    MascotCheekTuft().fill(Self.top).frame(width: s * 0.065, height: s * 0.105).scaleEffect(x: -1)
                    MascotCheekTuft().fill(Self.top).frame(width: s * 0.065, height: s * 0.105)
                }
                .offset(y: s * 0.06)
            }
            .frame(width: width, height: height)
            .offset(y: drop)
            .shadow(color: Self.bottom.opacity(0.3), radius: s * 0.07, y: s * 0.04)
    }

    /// Two small rounded ears, pink inside. They prick up when it is pleased,
    /// droop when it is sleepy, sad or dizzy, flatten back when it is smug or
    /// has just been smacked, and each flicks now and then.
    private func ears(_ s: CGFloat, time t: Double, pose: CatPose) -> some View {
        let droop: Double = switch mood {
        case .happy, .cheer: -4
        case .sleepy, .encourage: 12
        case .smug: 8
        case .cheeky: 2
        case .weak: 16
        case .faint: 26
        case .annoyed: 14
        case .dizzy: 20
        default: 0
        }
        // Each flicks on its own, and turns a little toward what it hears.
        let pricked: Double = alert(t) ? -7 : 0
        let twitchLeft = reduceMotion ? 0 : Self.twitch(t, every: 6.1, seed: 1) + CatRhythm.drift(t * 0.45, 2) * 4 + pose.ears + pricked
        let twitchRight = reduceMotion ? 0 : Self.twitch(t, every: 7.3, seed: 3) + CatRhythm.drift(t * 0.4, 4) * 4 + pose.ears + pricked
        let height: CGFloat = s * (0.33 - 0.27 * build.slump)
        return ZStack {
            ear(s).rotationEffect(.degrees(-18 - droop - twitchLeft), anchor: .bottom).offset(x: -s * 0.23)
            ear(s).rotationEffect(.degrees(18 + droop + twitchRight), anchor: .bottom).offset(x: s * 0.23)
        }
        .offset(y: -height)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: mood)
        .animation(.spring(response: 0.7, dampingFraction: 0.75), value: build)
    }

    private func ear(_ s: CGFloat) -> some View {
        MascotEar()
            .fill(LinearGradient(colors: [Self.top, Self.bottom], startPoint: .top, endPoint: .bottom))
            .overlay(alignment: .bottom) {
                MascotEar()
                    .fill(Self.innerEar)
                    .frame(width: s * 0.11, height: s * 0.12)
                    .offset(y: -s * 0.035)
            }
            .frame(width: s * 0.22, height: s * 0.2)
    }

    /// A short, plain tail curling up behind the right side. It bends along
    /// its length, the tip always a little behind the root.
    private func tail(_ s: CGFloat, time t: Double) -> some View {
        let lag = walking ? 0.12 : mood == .cheer || mood == .happy ? 0.2 : 0.4
        let bends: [Double] = (0..<MascotTail.joints).map { joint in
            let along = Double(joint) / Double(MascotTail.joints - 1)
            return tailSway(time: reduceMotion ? 0 : t - along * lag) * (0.3 + 1.2 * along)
        }
        return MascotTail(bends: bends)
            .stroke(LinearGradient(colors: [Self.top, Self.bottom], startPoint: .top, endPoint: .bottom),
                    style: StrokeStyle(lineWidth: s * 0.12, lineCap: .round, lineJoin: .round))
            .frame(width: s, height: s)
            // Down on the floor, the tail lies out flat beside it.
            .rotationEffect(.degrees(46 * Double(build.slump)), anchor: UnitPoint(x: MascotTail.base.x, y: MascotTail.base.y))
    }

    private func tailSway(time t: Double) -> Double {
        if walking { return sin(t * 7 * pace) * 16 }
        // It rests, then works itself up again, with a flick in between.
        let stir = reduceMotion ? 1 : 0.25 + 0.75 * abs(CatRhythm.drift(t * 0.35, 81))
        var flick: Double = 0
        if !reduceMotion, let p = CatRhythm.passing(t, every: 6.5, lasting: 0.6, seed: 82) { flick = sin(p * .pi) * 15 }
        switch mood {
        case .cheer, .happy: return sin(t * 6) * 14 * (0.5 + 0.5 * stir)
        case .sleepy: return sin(t * 0.8) * 3 + flick * 0.4
        case .content: return sin(t * 1.5) * 8 * stir + flick * 0.6
        case .weak: return sin(t * 0.8) * 1.5 + flick * 0.3
        case .faint: return 0
        // Unimpressed, and restless with it.
        case .smug, .idle: return (sin(t * 3.4) * 11 + sin(t * 7.1) * 2) * stir + flick
        case .cheeky: return sin(t * 5) * 12
        default: return sin(t * 1.7) * 9 * stir + flick
        }
    }

    /// A quick flick of an ear, once in every `every` seconds.
    private static func twitch(_ t: Double, every: Double, seed: Int) -> Double {
        guard let p = CatRhythm.passing(t, every: every, lasting: 0.34, seed: seed) else { return 0 }
        return sin(p * .pi) * 16
    }

    private func face(_ s: CGFloat, time t: Double, pose: CatPose) -> some View {
        let yawning = pose.yawning
        let atEase = build.girth > 1 || mood == .idle
        let lids = reduceMotion || yawning || !opensEyes ? 0 : CatRhythm.lids(t, atEase: atEase)
        let shut = CGFloat(max(lids, pose.shut))
        let thinking = mood == .thinking ? CGSize(width: s * 0.03, height: -s * 0.03) : .zero
        let toward = eyes(t, pose: pose)
        let look = CGSize(width: thinking.width + toward.width * s * 0.035, height: thinking.height + toward.height * s * 0.03)
        return ZStack {
            HStack(spacing: s * 0.17) {
                eye(s, side: -1, shut: shut, pose: pose, time: t)
                eye(s, side: 1, shut: shut, pose: pose, time: t)
            }
            .offset(x: look.width, y: look.height)
            // WordCat Next: brows, for attitude: one cocked in doubt at rest,
            // knitted when it judges or has been smacked.
            if !yawning { brows(s, time: t).offset(x: look.width * 0.8, y: look.height * 0.6) }
            HStack(spacing: s * 0.36) {
                cheek(s)
                cheek(s)
            }
            .offset(x: look.width * 0.5, y: s * 0.08)
            whiskers(s, time: t)
                .offset(x: look.width * 0.5, y: s * 0.1)
            MascotNose()
                .fill(Self.nose)
                .overlay { MascotNose().stroke(Self.nose, style: StrokeStyle(lineWidth: s * 0.012, lineJoin: .round)) }
                .frame(width: s * 0.045, height: s * 0.028)
                .offset(x: look.width * 0.6, y: s * 0.075)
            mouth(s, pose: pose, time: t)
                .offset(x: look.width * 0.6, y: s * 0.125)
        }
    }

    /// Two short whiskers a side, twitching a touch as it breathes.
    private func whiskers(_ s: CGFloat, time t: Double) -> some View {
        let quiver = reduceMotion ? 0 : sin(t * 2.1) * 2
        return HStack(spacing: s * 0.42) {
            whiskerSet(s, side: -1, quiver: quiver)
            whiskerSet(s, side: 1, quiver: quiver)
        }
    }

    private func whiskerSet(_ s: CGFloat, side: Double, quiver: Double) -> some View {
        VStack(spacing: s * 0.025) {
            ForEach([-8.0, 8], id: \.self) { angle in
                Capsule()
                    .fill(Self.ink.opacity(0.35))
                    .frame(width: s * 0.12, height: max(0.6, s * 0.01))
                    .rotationEffect(.degrees(side * (angle - quiver)))
            }
        }
    }

    @ViewBuilder
    private func eye(_ s: CGFloat, side: Double, shut: CGFloat, pose: CatPose, time t: Double) -> some View {
        if pose.yawning || (pose.shut > 0.9 && opensEyes) {
            MascotArc(bulgesUp: false)
                .stroke(Self.ink, style: StrokeStyle(lineWidth: s * 0.03, lineCap: .round))
                .frame(width: s * 0.12, height: s * 0.035)
        } else if pose.peeking, side < 0 {
            lidEye(s, lid: 0.42, tilt: 0, shut: 0)
        } else if alert(t) {
            wideEye(s, shut: shut)
        } else {
            moodEye(s, side: side, shut: shut, time: t)
        }
    }

    @ViewBuilder
    private func moodEye(_ s: CGFloat, side: Double, shut: CGFloat, time t: Double) -> some View {
        switch mood {
        case .idle:
            // Its resting face: heavy-lidded, thoroughly unimpressed, one
            // eye a little lower than the other, as if doubting you.
            lidEye(s, lid: side < 0 ? 0.36 : 0.52, tilt: side < 0 ? 0 : -7, shut: shut)
        case .cheeky:
            // A wink on the left; the right eye half shut and knowing.
            if side < 0 {
                MascotArc(bulgesUp: true)
                    .stroke(Self.ink, style: StrokeStyle(lineWidth: s * 0.032, lineCap: .round))
                    .frame(width: s * 0.11, height: s * 0.045)
            } else {
                lidEye(s, lid: 0.45, tilt: -10, shut: shut)
            }
        case .smug:
            // Lids lower and slanting in: a knowing, judging look.
            lidEye(s, lid: 0.58, tilt: side * -8, shut: shut)
        case .annoyed:
            // Squeezed shut: > <.
            MascotChevron()
                .stroke(Self.ink, style: StrokeStyle(lineWidth: s * 0.026, lineCap: .round, lineJoin: .round))
                .frame(width: s * 0.085, height: s * 0.09)
                .scaleEffect(x: side < 0 ? 1 : -1)
        case .dizzy:
            // Swirly eyes, turning.
            Circle()
                .trim(from: 0, to: 0.78)
                .stroke(Self.ink, style: StrokeStyle(lineWidth: s * 0.026, lineCap: .round))
                .frame(width: s * 0.1, height: s * 0.1)
                .rotationEffect(.degrees(reduceMotion ? 0 : t * 420))
        case .happy, .cheer, .content:
            MascotArc(bulgesUp: true)
                .stroke(Self.ink, style: StrokeStyle(lineWidth: s * 0.035, lineCap: .round))
                .frame(width: s * 0.12, height: s * 0.05)
        case .sleepy:
            MascotArc(bulgesUp: false)
                .stroke(Self.ink, style: StrokeStyle(lineWidth: s * 0.03, lineCap: .round))
                .frame(width: s * 0.12, height: s * 0.035)
        case .weak:
            // Lids heavy, slanting out: no strength left.
            lidEye(s, lid: 0.6, tilt: side * 9, shut: shut)
        case .faint:
            // Shut, but the left one checks now and then that you are looking.
            if side < 0, !reduceMotion, Self.peeping(t) {
                lidEye(s, lid: 0.42, tilt: 0, shut: 0)
            } else {
                MascotArc(bulgesUp: false)
                    .stroke(Self.ink, style: StrokeStyle(lineWidth: s * 0.03, lineCap: .round))
                    .frame(width: s * 0.12, height: s * 0.03)
            }
        case .encourage, .thinking:
            // Wide open for once.
            wideEye(s, shut: shut)
        }
    }

    private func wideEye(_ s: CGFloat, shut: CGFloat) -> some View {
        Capsule()
            .fill(Self.ink)
            .frame(width: s * 0.1, height: s * 0.135)
            .overlay(alignment: .topTrailing) {
                Circle()
                    .fill(Color.white)
                    .frame(width: s * 0.036, height: s * 0.036)
                    .offset(x: -s * 0.014, y: s * 0.022)
            }
            .scaleEffect(y: 1 - 0.88 * shut)
    }

    /// A round eye with a flat lid across its top: `lid` is how much of it the
    /// lid covers, `tilt` how the lid slants.
    private func lidEye(_ s: CGFloat, lid: CGFloat, tilt: Double, shut: CGFloat) -> some View {
        let d = s * 0.11
        return Circle()
            .fill(Self.ink)
            .overlay(alignment: .topTrailing) {
                // A glint just under the lid.
                Circle()
                    .fill(Color.white)
                    .frame(width: d * 0.26, height: d * 0.26)
                    .offset(x: -d * 0.16, y: d * lid + d * 0.06)
            }
            .frame(width: d, height: d)
            .mask(alignment: .bottom) {
                Rectangle().frame(height: d * (1 - lid))
            }
            .overlay(alignment: .top) {
                Capsule()
                    .fill(Self.ink)
                    .frame(width: d * 1.3, height: s * 0.024)
                    .offset(y: d * lid - s * 0.012)
                    .rotationEffect(.degrees(tilt))
            }
            .scaleEffect(y: 1 - 0.85 * shut)
    }

    private func cheek(_ s: CGFloat) -> some View {
        let shown = blush ? 0.9 : (mood == .happy || mood == .cheer || mood == .content) ? 0.5 : 0
        return Ellipse()
            .fill(Self.blush.opacity(shown))
            .frame(width: s * 0.1, height: s * 0.05)
            .scaleEffect(blush ? 1.3 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: blush)
    }

    @ViewBuilder
    private func mouth(_ s: CGFloat, pose: CatPose, time t: Double) -> some View {
        if pose.yawning {
            Ellipse()
                .fill(Self.ink)
                .frame(width: s * 0.08, height: s * 0.09)
        } else if pose.jaw > 0.15 {
            // Chewing, or trembling at a bird.
            Ellipse()
                .fill(Self.ink)
                .frame(width: s * 0.075, height: s * (0.02 + 0.055 * pose.jaw))
        } else {
            moodMouth(s)
                // WordCat Next: the tongue: always out when cheeky, and now
                // and then at rest, a quick blep at you for no reason at all.
                .overlay(alignment: .top) {
                    if mood == .cheeky || mood == .faint || pose.tongue || (mood == .idle && !reduceMotion && Self.blepping(t)) {
                        tongue(s)
                            .offset(y: s * 0.012)
                            .transition(.scale(scale: 0.2, anchor: .top))
                    }
                }
        }
    }

    private func tongue(_ s: CGFloat) -> some View {
        UnevenRoundedRectangle(topLeadingRadius: s * 0.004, bottomLeadingRadius: s * 0.03,
                               bottomTrailingRadius: s * 0.03, topTrailingRadius: s * 0.004, style: .continuous)
            .fill(Self.tongueTint)
            .overlay {
                Capsule().fill(Self.nose.opacity(0.8)).frame(width: max(0.6, s * 0.006), height: s * 0.022).offset(y: -s * 0.004)
            }
            .frame(width: s * 0.05, height: s * 0.05)
    }

    /// A blep: the tongue out for a moment, once in a while.
    private static func blepping(_ t: Double) -> Bool {
        CatRhythm.passing(t, every: 14, lasting: 1.3, seed: 91) != nil
    }

    /// One eye open for a moment, to see whether you are looking.
    private static func peeping(_ t: Double) -> Bool {
        CatRhythm.passing(t, every: 6.5, lasting: 1.2, seed: 92) != nil
    }

    /// What it has in front of it.
    @ViewBuilder
    private func belongings(_ s: CGFloat, pose: CatPose) -> some View {
        if build.blanket { blanket(s).transition(.opacity) }
        if build.book {
            if let page = pose.page { turningPage(s, page) }
            book(s).transition(.opacity)
        }
    }

    /// The bell swings with whatever the body is doing.
    private func collarSwing(_ t: Double, pose: CatPose, step: Double) -> Double {
        guard !reduceMotion else { return 0 }
        return walking ? sin(step + 0.8) * 16 : -pose.sway * 1.4 + CatRhythm.drift(t * 0.7, 55) * 3
    }

    /// A word card held by its top edge, hanging from its mouth.
    private func mouthCard(_ s: CGFloat, time t: Double) -> some View {
        let sway = reduceMotion ? 0 : sin(t * 1.7) * 2.5
        return RoundedRectangle(cornerRadius: s * 0.02, style: .continuous)
            .fill(MascotBubble.cream)
            .overlay {
                VStack(spacing: s * 0.03) {
                    Capsule().fill(Self.shade.opacity(0.75)).frame(width: s * 0.17, height: s * 0.028)
                    Capsule().fill(Self.shade.opacity(0.3)).frame(width: s * 0.22, height: s * 0.016)
                    Capsule().fill(Self.shade.opacity(0.3)).frame(width: s * 0.22, height: s * 0.016)
                }
            }
            .frame(width: s * 0.33, height: s * 0.2)
            .shadow(color: Self.shade.opacity(0.35), radius: s * 0.02, y: s * 0.012)
            .rotationEffect(.degrees(-5 + sway), anchor: .top)
            .offset(x: s * 0.01, y: s * 0.23)
    }

    /// A word card pulled up to its chin, with the paws holding the edge.
    private func blanket(_ s: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: s * 0.03, style: .continuous)
            .fill(MascotBubble.cream)
            .overlay(alignment: .top) {
                VStack(spacing: s * 0.045) {
                    ForEach(0..<2, id: \.self) { _ in
                        Rectangle().fill(Self.bottom.opacity(0.4)).frame(height: max(0.5, s * 0.008))
                    }
                }
                .padding(.top, s * 0.06)
            }
            .overlay {
                // Large enough to read, it turns out to be the first word of every list.
                if s >= 100 {
                    Text(verbatim: "abandon")
                        .font(.system(size: s * 0.085, weight: .bold, design: .serif))
                        .foregroundStyle(Self.shade)
                        .fixedSize()
                }
            }
            .frame(width: s * 0.86, height: s * 0.17)
            .overlay(alignment: .top) {
                HStack(spacing: s * 0.34) {
                    paw(s, lift: 0)
                    paw(s, lift: 0)
                }
                .offset(y: -s * 0.03)
            }
            .shadow(color: Self.shade.opacity(0.25), radius: s * 0.02, y: s * 0.01)
            .rotationEffect(.degrees(-2))
            .offset(y: s * 0.38)
    }

    /// The page going over, standing up behind the covers.
    private func turningPage(_ s: CGFloat, _ p: Double) -> some View {
        let across: CGFloat = CGFloat(cos(p * .pi))
        return Rectangle()
            .fill(MascotBubble.cream)
            .frame(width: s * 0.19, height: s * 0.15)
            .scaleEffect(x: across, anchor: .leading)
            .offset(x: s * 0.095, y: s * (0.325 - 0.035 * CGFloat(sin(p * .pi))))
    }

    /// An open book, seen from the cover.
    private func book(_ s: CGFloat) -> some View {
        HStack(spacing: 0) {
            bookSide(s, leading: true)
            bookSide(s, leading: false)
        }
        .overlay {
            Image(systemName: "pawprint.fill")
                .font(.system(size: s * 0.06))
                .foregroundStyle(MascotBubble.cream.opacity(0.8))
                .offset(x: s * 0.1)
        }
        .offset(y: s * 0.35)
    }

    private func bookSide(_ s: CGFloat, leading: Bool) -> some View {
        let outer: CGFloat = s * 0.03
        let shape = UnevenRoundedRectangle(topLeadingRadius: leading ? outer : 0, bottomLeadingRadius: leading ? outer : 0,
                                           bottomTrailingRadius: leading ? 0 : outer, topTrailingRadius: leading ? 0 : outer,
                                           style: .continuous)
        return shape
            .fill(Self.bookCover)
            .overlay(alignment: .top) {
                Rectangle().fill(MascotBubble.cream).frame(height: s * 0.018)
            }
            .clipShape(shape)
            .frame(width: s * 0.2, height: s * 0.17)
            .rotationEffect(.degrees(leading ? 7 : -7), anchor: leading ? .bottomTrailing : .bottomLeading)
    }

    /// Brows over the eyes, set by mood: at rest the right one cocked up in
    /// doubt (it twitches higher now and then), knitted when smug or smacked,
    /// raised in the middle when worried, one shot up when cheeky.
    private func brows(_ s: CGFloat, time t: Double) -> some View {
        let raise = reduceMotion ? 0 : CGFloat(Self.twitch(t, every: 5.3, seed: 93) / 16)
        // Each brow's angle and how far it sits below its usual place.
        var left: (angle: Double, drop: CGFloat) = (0, 0)
        var right: (angle: Double, drop: CGFloat) = (0, 0)
        var shown = true
        switch mood {
        case .idle:
            left = (4, 0)
            right = (-14, -s * 0.03 - raise * s * 0.035)
        case .smug:
            left = (14, s * 0.012)
            right = (-14, s * 0.012)
        case .annoyed:
            left = (24, s * 0.02)
            right = (-24, s * 0.02)
        case .encourage, .thinking:
            left = (-14, -s * 0.01)
            right = (14, -s * 0.01)
        case .weak, .faint:
            left = (-16, 0)
            right = (16, 0)
        case .cheeky:
            left = (10, s * 0.016)
            right = (-18, -s * 0.045)
        default:
            shown = false
        }
        return HStack(spacing: s * 0.15) {
            brow(s).rotationEffect(.degrees(left.angle)).offset(y: left.drop)
            brow(s).rotationEffect(.degrees(right.angle)).offset(y: right.drop)
        }
        .offset(y: -s * 0.1)
        .opacity(shown ? 1 : 0)
        .animation(.spring(response: 0.3, dampingFraction: 0.55), value: mood)
    }

    private func brow(_ s: CGFloat) -> some View {
        Capsule()
            .fill(Self.shade)
            .frame(width: s * 0.1, height: max(1, s * 0.022))
    }

    @ViewBuilder
    private func moodMouth(_ s: CGFloat) -> some View {
        switch mood {
        case .happy, .cheer:
            MascotOpenMouth()
                .fill(Self.ink)
                .frame(width: s * 0.12, height: s * 0.06)
        case .annoyed:
            MascotZigzag(points: 2)
                .stroke(Self.ink, style: StrokeStyle(lineWidth: s * 0.02, lineCap: .round, lineJoin: .round))
                .frame(width: s * 0.09, height: s * 0.026)
        case .smug:
            MascotSmirk()
                .stroke(Self.ink, style: StrokeStyle(lineWidth: s * 0.022, lineCap: .round))
                .frame(width: s * 0.1, height: s * 0.04)
        case .sleepy:
            Circle()
                .stroke(Self.ink, lineWidth: s * 0.02)
                .frame(width: s * 0.035, height: s * 0.035)
        case .thinking:
            Capsule()
                .fill(Self.ink)
                .frame(width: s * 0.06, height: s * 0.02)
                .rotationEffect(.degrees(-8))
        case .dizzy:
            MascotArc(bulgesUp: true)
                .stroke(Self.ink, style: StrokeStyle(lineWidth: s * 0.022, lineCap: .round))
                .frame(width: s * 0.08, height: s * 0.025)
                .rotationEffect(.degrees(-10))
        case .weak, .faint:
            MascotArc(bulgesUp: true)
                .stroke(Self.ink, style: StrokeStyle(lineWidth: s * 0.02, lineCap: .round))
                .frame(width: s * 0.07, height: s * 0.016)
        case .idle, .encourage, .cheeky, .content:
            MascotCatMouth()
                .stroke(Self.ink, style: StrokeStyle(lineWidth: s * 0.02, lineCap: .round, lineJoin: .round))
                .frame(width: s * 0.09, height: s * 0.026)
        }
    }

    private func sparkles(_ s: CGFloat, time t: Double) -> some View {
        ZStack {
            ForEach(0..<3, id: \.self) { index in
                let wave = abs(sin(t * 2 + Double(index) * 2.1))
                let spot = Self.sparkleSpots[index]
                Image(systemName: "sparkle")
                    .font(.system(size: s * (index == 1 ? 0.16 : 0.12), weight: .bold))
                    .foregroundStyle(LinearGradient(colors: [Self.gold, Self.amber], startPoint: .top, endPoint: .bottom))
                    .scaleEffect(0.6 + 0.4 * wave)
                    .opacity(0.5 + 0.5 * wave)
                    .offset(x: spot.width * s, y: spot.height * s)
            }
        }
        .transition(.scale.combined(with: .opacity))
    }

    private func snores(_ s: CGFloat, time t: Double) -> some View {
        ZStack {
            ForEach(0..<2, id: \.self) { index in
                let rise = (t * 0.5 + Double(index) * 0.5).truncatingRemainder(dividingBy: 1)
                Text("z")
                    .font(.system(size: s * (0.12 + 0.05 * CGFloat(index)), weight: .bold, design: .rounded))
                    .foregroundStyle(Self.shade.opacity(1 - rise))
                    .offset(x: s * (0.32 + 0.1 * CGFloat(rise)), y: -s * (0.28 + 0.24 * CGFloat(rise)))
            }
        }
    }

    // A ginger kitten in the app's warm apricot and terracotta, with a cream
    // chest, paws and tail tip; the eyes a deep brown.
    private static let top = Color(red: 0.98, green: 0.77, blue: 0.56)
    private static let bottom = Color(red: 0.89, green: 0.54, blue: 0.34)
    private static let shade = Color(red: 0.58, green: 0.29, blue: 0.16)
    private static let cream = Color(red: 1.0, green: 0.95, blue: 0.86)
    private static let innerEar = Color(red: 0.98, green: 0.7, blue: 0.66)
    private static let nose = Color(red: 0.93, green: 0.52, blue: 0.52)
    private static let tongueTint = Color(red: 0.98, green: 0.55, blue: 0.6)
    private static let ink = Color(red: 0.17, green: 0.1, blue: 0.07)
    private static let blush = Color(red: 0.95, green: 0.5, blue: 0.45)
    private static let gold = Color(red: 1.0, green: 0.86, blue: 0.4)
    private static let amber = Color(red: 1.0, green: 0.6, blue: 0.3)
    private static let bookCover = Color(red: 0.36, green: 0.47, blue: 0.6)
    private static let crumbTint = Color(red: 0.66, green: 0.4, blue: 0.2)
    private static let dustTint = Color(red: 0.8, green: 0.68, blue: 0.55)
    private static let sparkleSpots = [CGSize(width: -0.48, height: -0.3), CGSize(width: 0.46, height: -0.4), CGSize(width: 0.44, height: 0.08)]
}

/// A habit or trick asked of the companion from outside; a new id plays it again.
struct MascotCue: Equatable {
    var antic: MascotAntic
    var id: Int
    /// How far to go for it, for what stands somewhere in particular.
    var aside: Double? = nil
}

/// One squash-and-stretch hop.
private struct MascotHop {
    var width: CGFloat = 1
    var height: CGFloat = 1
    var lift: CGFloat = 0
}

/// A soft arc: bulging up for smiling eyes, down for a smile or closed eyes.
private struct MascotArc: Shape {
    var bulgesUp: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        if bulgesUp {
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY), control: CGPoint(x: rect.midX, y: rect.minY - rect.height))
        } else {
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: rect.midX, y: rect.maxY + rect.height))
        }
        return path
    }
}

/// A cloud-edged outline of little tufts of fur around a rounded squircle.
private struct MascotFluff: Shape {
    var tufts = 26
    var puff: CGFloat = 0.06
    /// 1 an ellipse; lower is squarer.
    var roundness: Double = 0.8
    /// Below 1 flattens the bottom half, so it sits like a lump.
    var settle: CGFloat = 1

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let rx = rect.width / 2
        let ry = rect.height / 2
        func point(_ angle: Double, _ scale: CGFloat) -> CGPoint {
            let c = cos(angle)
            let s = sin(angle)
            let x = CGFloat((c < 0 ? -1 : 1) * pow(abs(c), roundness))
            var y = CGFloat((s < 0 ? -1 : 1) * pow(abs(s), roundness))
            if y > 0 { y *= settle }
            return CGPoint(x: center.x + x * rx * scale, y: center.y + y * ry * scale)
        }
        let step = 2 * Double.pi / Double(tufts)
        var path = Path()
        path.move(to: point(0, 1 - puff))
        for index in 0..<tufts {
            let from = Double(index) * step
            path.addQuadCurve(to: point(from + step, 1 - puff), control: point(from + step / 2, 1 + puff))
        }
        path.closeSubpath()
        return path
    }
}

/// A few wisps of fur sticking up, like a cowlick.
private struct MascotTuft: Shape {
    func path(in rect: CGRect) -> Path {
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
        }
        var path = Path()
        path.move(to: at(0, 1))
        path.addQuadCurve(to: at(0.5, 0), control: at(0.2, 0.1))
        path.addQuadCurve(to: at(0.7, 0.3), control: at(0.45, 0.5))
        path.addQuadCurve(to: at(1, 1), control: at(0.8, 0.7))
        path.closeSubpath()
        return path
    }
}

/// An ear with a softly rounded tip.
private struct MascotEar: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.36, y: rect.minY + rect.height * 0.14))
        path.addQuadCurve(to: CGPoint(x: rect.minX + rect.width * 0.64, y: rect.minY + rect.height * 0.14),
                          control: CGPoint(x: rect.midX, y: rect.minY - rect.height * 0.04))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// The tail's curve, in fractions of the figure's square: from behind the body
/// low on the right, curling up, each stretch of it turned by its own angle.
private struct MascotTail: Shape {
    static let base = CGPoint(x: 0.74, y: 0.86)
    static let joints = 8
    /// The stretches of the tail at rest.
    private static let rest: [CGVector] = {
        let tip = CGPoint(x: 0.98, y: 0.52), control = CGPoint(x: 1.04, y: 0.84)
        func at(_ u: CGFloat) -> CGPoint {
            let v = 1 - u
            return CGPoint(x: v * v * base.x + 2 * v * u * control.x + u * u * tip.x,
                           y: v * v * base.y + 2 * v * u * control.y + u * u * tip.y)
        }
        return (0..<joints).map { joint in
            let from = at(CGFloat(joint) / CGFloat(joints)), to = at(CGFloat(joint + 1) / CGFloat(joints))
            return CGVector(dx: to.x - from.x, dy: to.y - from.y)
        }
    }()

    /// Degrees, clockwise, for each stretch from the root to the tip.
    var bends: [Double]

    func path(in rect: CGRect) -> Path {
        var points = [Self.base]
        for (stretch, bend) in zip(Self.rest, bends) {
            let angle = CGFloat(bend * .pi / 180)
            let last = points[points.count - 1]
            points.append(CGPoint(x: last.x + stretch.dx * cos(angle) - stretch.dy * sin(angle),
                                  y: last.y + stretch.dx * sin(angle) + stretch.dy * cos(angle)))
        }
        let places = points.map { CGPoint(x: rect.minX + $0.x * rect.width, y: rect.minY + $0.y * rect.height) }
        var path = Path()
        path.move(to: places[0])
        for index in 1..<(places.count - 1) {
            let next = CGPoint(x: (places[index].x + places[index + 1].x) / 2, y: (places[index].y + places[index + 1].y) / 2)
            path.addQuadCurve(to: next, control: places[index])
        }
        path.addLine(to: places[places.count - 1])
        return path
    }
}

/// A raised foreleg, elbow out, in fractions of the figure's square.
private struct MascotArm: Shape {
    var shoulder: CGPoint
    var paw: CGPoint
    var side: Double

    func path(in rect: CGRect) -> Path {
        func at(_ p: CGPoint) -> CGPoint { CGPoint(x: rect.minX + p.x * rect.width, y: rect.minY + p.y * rect.height) }
        let elbow = CGPoint(x: (shoulder.x + paw.x) / 2 + CGFloat(side) * 0.09, y: (shoulder.y + paw.y) / 2 + 0.03)
        var path = Path()
        path.move(to: at(shoulder))
        path.addQuadCurve(to: at(paw), control: at(elbow))
        return path
    }
}

/// A tuft of fur sticking out sideways (to the right; mirror it for the left).
private struct MascotCheekTuft: Shape {
    func path(in rect: CGRect) -> Path {
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
        }
        var path = Path()
        path.move(to: at(0, 0))
        path.addLine(to: at(1, 0.28))
        path.addLine(to: at(0.3, 0.52))
        path.addLine(to: at(0.95, 0.78))
        path.addLine(to: at(0, 1))
        path.closeSubpath()
        return path
    }
}

/// A row of little peaks along the top: a tuft (filled) or a wobbly mouth (stroked).
private struct MascotZigzag: Shape {
    var points = 2

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let steps = points * 2
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        for index in 1...steps {
            let x = rect.minX + rect.width * CGFloat(index) / CGFloat(steps)
            path.addLine(to: CGPoint(x: x, y: index % 2 == 1 ? rect.minY : rect.maxY))
        }
        return path
    }
}

/// A > shape: one squeezed-shut eye (mirror it for the other).
private struct MascotChevron: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        return path
    }
}

/// A small, rounded triangle of a nose.
private struct MascotNose: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// A cat's ω mouth.
private struct MascotCatMouth: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.minY),
                          control: CGPoint(x: rect.minX + rect.width * 0.25, y: rect.maxY + rect.height))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY),
                          control: CGPoint(x: rect.minX + rect.width * 0.75, y: rect.maxY + rect.height))
        return path
    }
}

/// A one-sided smirk, rising to the right.
private struct MascotSmirk: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: rect.midX, y: rect.maxY + rect.height * 0.3))
        return path
    }
}

/// A wide-open happy mouth: flat on top, round below.
private struct MascotOpenMouth: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.minY), control: CGPoint(x: rect.midX, y: rect.maxY * 2 - rect.minY))
        path.closeSubpath()
        return path
    }
}

/// A short line from the mascot in a rounded bubble, pointing at it: down when
/// the bubble sits above, right when it sits to its left, left when to its right.
struct MascotBubble: View {
    var text: String
    var pointing: Edge = .bottom
    /// Tapping it opens more (the companion's AI note): a sparkle and a chevron say so.
    var actionable = false
    /// The question a whole screen asks (the welcome's): read first, so
    /// big and bold rather than a small aside.
    var large = false
    static let cream = Color(red: 1.0, green: 0.98, blue: 0.94)

    var body: some View {
        HStack(spacing: 5) {
            if actionable {
                Image(systemName: "sparkles")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Palette.accentText)
                    .symbolEffect(.pulse, options: .repeat(2))
            }
            Text(text)
            if actionable {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Palette.accentText)
            }
        }
            .font(large ? .display(.headline, weight: .bold) : .display(.subheadline, weight: .semibold))
            .foregroundStyle(Color(red: 0.23, green: 0.15, blue: 0.11))
            // Room for a whole line from the cat: it is never cut off mid-sentence.
            .lineLimit(large ? 6 : 5)
            .minimumScaleFactor(0.85)
            .multilineTextAlignment(large ? .leading : .center)
            .padding(.horizontal, large ? 16 : 12)
            .padding(.vertical, large ? 12 : 7)
            .background(Self.cream, in: RoundedRectangle(cornerRadius: large ? 18 : 14, style: .continuous))
            .overlay(alignment: tailAlignment) {
                MascotBubbleTail()
                    .fill(Self.cream)
                    .frame(width: 14, height: 8)
                    .rotationEffect(.degrees(pointing == .trailing ? -90 : pointing == .leading ? 90 : 0))
                    .offset(x: pointing == .trailing ? 10 : pointing == .leading ? -10 : 0, y: pointing == .bottom ? 7 : 0)
            }
            .shadow(color: .black.opacity(0.15), radius: 8, y: 4)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var tailAlignment: Alignment {
        switch pointing {
        case .trailing: .trailing
        case .leading: .leading
        default: .bottom
        }
    }
}

/// The little point under a speech bubble.
private struct MascotBubbleTail: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// What it can wear round its neck. An item this version does not know is
/// simply not drawn.
struct MascotCollar: View {
    var item: String
    var size: CGFloat
    /// All the way across the body: anything shorter reads as a second mouth.
    var width: CGFloat
    /// What hangs from it swings to one side, in degrees.
    var swing: Double = 0

    var body: some View {
        let s = size
        switch item {
        case CatGoods.bell.id:
            ZStack(alignment: .top) {
                band([Color(red: 0.25, green: 0.54, blue: 0.57), Color(red: 0.15, green: 0.38, blue: 0.43)])
                ZStack {
                    Circle().fill(RadialGradient(colors: [Color(red: 1, green: 0.88, blue: 0.5), Color(red: 0.83, green: 0.58, blue: 0.16)],
                                                 center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: s * 0.07))
                    Rectangle().fill(Color.black.opacity(0.35)).frame(height: max(0.5, s * 0.008)).offset(y: s * 0.008)
                    Circle().fill(Color.black.opacity(0.45)).frame(width: s * 0.018).offset(y: s * 0.018)
                }
                .frame(width: s * 0.085, height: s * 0.085)
                .rotationEffect(.degrees(swing), anchor: .top)
                .offset(y: s * 0.05)
            }
        case CatGoods.bow.id:
            ZStack(alignment: .top) {
                band([Color(red: 0.3, green: 0.36, blue: 0.5), Color(red: 0.19, green: 0.24, blue: 0.37)])
                ZStack {
                    ForEach([-1.0, 1.0], id: \.self) { side in
                        BowWing()
                            .fill(LinearGradient(colors: [Color(red: 0.97, green: 0.77, blue: 0.35), Color(red: 0.84, green: 0.56, blue: 0.18)],
                                                 startPoint: .top, endPoint: .bottom))
                            .overlay {
                                // The fold, running in to the knot.
                                Capsule().fill(Color.black.opacity(0.16)).frame(width: s * 0.05, height: s * 0.01).offset(x: -s * 0.02)
                            }
                            .frame(width: s * 0.115, height: s * 0.115)
                            .offset(x: s * 0.062)
                            .scaleEffect(x: side)
                    }
                    RoundedRectangle(cornerRadius: s * 0.012)
                        .fill(Color(red: 0.76, green: 0.47, blue: 0.14))
                        .frame(width: s * 0.036, height: s * 0.05)
                }
                .rotationEffect(.degrees(swing * 0.3))
                .offset(y: -s * 0.012)
            }
        default: EmptyView()
        }
    }

    private func band(_ colors: [Color]) -> some View {
        CollarBand()
            .stroke(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom), style: StrokeStyle(lineWidth: size * 0.046, lineCap: .butt))
            .frame(width: width, height: size * 0.045)
    }
}

/// The right half of a bow: narrow at the knot, full at the end.
private struct BowWing: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY - rect.height * 0.12))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - rect.width * 0.08, y: rect.minY), control: CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.04))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - rect.width * 0.08, y: rect.maxY), control: CGPoint(x: rect.maxX + rect.width * 0.12, y: rect.midY))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.midY + rect.height * 0.12), control: CGPoint(x: rect.midX, y: rect.maxY - rect.height * 0.04))
        path.closeSubpath()
        return path
    }
}

private struct CollarBand: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: rect.midX, y: rect.maxY + rect.height))
        return path
    }
}

/// Something the companion can tell you more about: a line for its bubble,
/// and what tapping that bubble opens.
struct MascotTip {
    var text: String
    var action: () -> Void
}

/// The companion you can play with, or smack. Tap it and it takes the hit:
/// knocked sideways away from your finger with a little burst, eyes squeezed
/// shut, and a comeback; keep at it and it gets crosser, until a sixth quick
/// smack leaves it seeing stars (and, on Today, storming off). It keeps count
/// of the day's smacks. Drag it and it leans and stretches after your finger,
/// eyes following, then springs back; press and hold and it blushes as
/// little hearts float up, grudgingly.
/// Its speech bubble takes no touches unless it carries the companion's tip,
/// and then only where it floats over nothing tappable.
/// A double tap, only when asked for: declared before the single tap, so a
/// single tap waits to see whether a second follows.
private struct DoubleTapSmack: ViewModifier {
    var enabled: Bool
    var action: (CGPoint) -> Void

    func body(content: Content) -> some View {
        if enabled {
            content.onTapGesture(count: 2, coordinateSpace: .local) { location in action(location) }
        } else {
            content
        }
    }
}

struct MascotBuddy: View {
    var mood: Mascot.Mood = .idle
    var build = Mascot.Build()
    /// Something that has just happened, said at once when it changes.
    var news: String? = nil
    var size: CGFloat = 64
    /// What it may say when tapped; silent when empty.
    var lines: [String] = []
    /// Said once when it first appears, if anything.
    var greeting: String? = nil
    /// Where the bubble shows: above it (.top), to its left (.leading) or right (.trailing).
    var bubbleSide: Edge = .top
    /// Hops from outside, e.g. a greeting or a right answer.
    var hop = 0
    /// Out for a stroll (see `StrollingCompanion`), and which way it faces: -1 left, 1 right.
    var walking = false
    var facing: CGFloat = 0
    /// Something it can tell you more about (its AI note). Said on the first
    /// tap and now and then after; tapping that bubble runs the action.
    var tip: MascotTip? = nil
    /// Told whenever someone taps, holds or drags it, e.g. to stop wandering for a while.
    var onInteract: (() -> Void)? = nil
    /// How fast it walks (see `Mascot.pace`).
    var pace: Double = 1
    /// A trick asked of it from outside, e.g. while it wanders.
    var cue: MascotCue? = nil
    /// Does a little trick of its own every so often while it waits.
    var fidgets = false
    /// Told how far a quick flick would throw it sideways, e.g. to send it sliding.
    var onFling: ((CGFloat) -> Void)? = nil
    /// When given, what it says goes here for the page to show in its own
    /// layout, instead of a bubble floating over whatever is next to it.
    var speech: Binding<String?>? = nil
    /// Something it keeps an eye on (see `Mascot.watching`).
    var watching: ((Double) -> CGSize?)? = nil
    /// Told when a run of smacks has been too much, e.g. to storm off.
    var onBeatenUp: (() -> Void)? = nil
    /// WordCat Next: when given, a tap does this (e.g. opens the chat)
    /// instead of a smack. Holding and dragging still play.
    var onTap: (() -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppModel.self) private var model
    @State private var bubble: String?
    @State private var bubbleTask: Task<Void, Never>?
    @State private var drag: CGSize = .zero
    @State private var held = false
    @State private var hearts = 0
    @State private var purrs = 0
    /// Stroked: held past the first moment, for as long as the finger stays.
    @GestureState private var stroked = false
    @State private var greeted = false
    @State private var antic: MascotAntic?
    @State private var anticStart: Double = 0
    @State private var anticAside: Double?
    /// Its lines take turns.
    @State private var turns = CatTurns()
    /// Smacks: how many so far, the current run of quick ones, which way the
    /// last one knocked it (-1 left, 1 right; 0 upright), and how it feels.
    @State private var slaps = 0
    @State private var combo = 0
    @State private var lastSlap = Date.distantPast
    @State private var knock: CGFloat = 0
    @State private var burstSide: CGFloat = 0
    @State private var smarting = false
    @State private var seeingStars = false
    @State private var smartTask: Task<Void, Never>?
    @State private var shakes = 0
    /// WordCat Next: after the sting wears off, it sticks its tongue out at you.
    @State private var sassing = false

    var body: some View {
        let pull = CGSize(width: max(-1, min(1, drag.width / 80)), height: max(-1, min(1, drag.height / 80)))
        // Eyes on the finger while dragged, else where it is heading.
        let look = drag == .zero ? CGSize(width: facing * 0.8, height: 0) : pull
        let actionable = tip != nil && bubble == tip?.text
        let loved = held || stroked
        Mascot(build: build, mood: loved ? .content : seeingStars ? .dizzy : smarting ? .annoyed : sassing ? .cheeky : mood,
               size: size, hop: hop, gaze: look, blush: loved, walking: walking && drag == .zero,
               pace: pace, antic: antic, anticStart: anticStart, anticAside: anticAside, watching: watching)
            // Knocked sideways by a smack, squashed a little, then wobbling back upright.
            .scaleEffect(x: 1 + abs(knock) * 0.1, y: 1 - abs(knock) * 0.1, anchor: .bottom)
            .rotationEffect(.degrees(Double(knock) * 18), anchor: .bottom)
            .offset(x: knock * size * 0.16)
            // Leans after the finger and stretches toward it, like soft clay.
            .scaleEffect(x: 1 + abs(pull.width) * 0.12 - abs(pull.height) * 0.05,
                         y: 1 + abs(pull.height) * 0.1 - abs(pull.width) * 0.06, anchor: .bottom)
            .rotationEffect(.degrees(Double(pull.width) * 12), anchor: .bottom)
            .offset(x: pull.width * size * 0.12, y: min(0, pull.height) * size * 0.1)
            .overlay {
                if hearts > 0 { MascotHearts(size: size).id(hearts) }
            }
            .overlay {
                if slaps > 0, !reduceMotion {
                    MascotSmack(size: size)
                        .offset(x: burstSide * size * 0.42, y: -size * 0.12)
                        .id(slaps)
                }
            }
            .overlay(alignment: bubbleAnchor) {
                if let bubble, speech == nil {
                    MascotBubble(text: bubble, pointing: bubblePointing, actionable: actionable)
                        .frame(width: actionable ? 230 : 210, alignment: bubbleAnchor)
                        .offset(x: bubbleSide == .leading ? -size - 6 : bubbleSide == .trailing ? size + 6 : 0,
                                // Beside it, clear of the bowl at its feet.
                                y: bubbleSide == .top ? -size * 0.62 : -size * 0.15)
                        .transition(.scale(scale: 0.6, anchor: bubbleSide == .top ? .bottom : bubbleSide == .leading ? .trailing : .leading)
                            .combined(with: .opacity))
                        .onTapGesture { if actionable { tip?.action() } }
                        .allowsHitTesting(actionable)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Circle().inset(by: -size * 0.04))
            // With a tap action (Today: the chat), a double tap smacks it.
            .modifier(DoubleTapSmack(enabled: onTap != nil) { location in
                smack(from: location.x < size / 2 ? -1 : 1)
            })
            .onTapGesture(coordinateSpace: .local) { location in
                if let onTap {
                    onInteract?()
                    onTap()
                    return
                }
                // Hit on its left, it flies right, and the other way round.
                smack(from: location.x < size / 2 ? -1 : 1)
            }
            .onLongPressGesture(minimumDuration: 0.4, maximumDistance: 12) {
                love()
            } onPressingChanged: { pressing in
                if pressing { onInteract?() }
                withAnimation(Motion.pop) { held = pressing && !reduceMotion }
            }
            .simultaneousGesture(
                LongPressGesture(minimumDuration: 0.4, maximumDistance: 12)
                    .sequenced(before: DragGesture(minimumDistance: 0))
                    .updating($stroked) { value, state, _ in
                        if case .second(true, _) = value { state = true }
                    }
            )
            .simultaneousGesture(
                DragGesture(minimumDistance: 8)
                    .onChanged { value in
                        onInteract?()
                        guard !reduceMotion else { return }
                        withAnimation(.interactiveSpring(response: 0.25, dampingFraction: 0.7)) { drag = value.translation }
                    }
                    .onEnded { value in
                        withAnimation(.spring(response: 0.45, dampingFraction: 0.45)) { drag = .zero }
                        // A quick sideways flick: the throw goes further than the finger did.
                        let flick = value.predictedEndTranslation.width - value.translation.width
                        if abs(flick) > 60, !reduceMotion { onFling?(value.predictedEndTranslation.width) }
                    }
            )
            .onChange(of: cue) { _, new in
                if let new { play(new.antic, aside: new.aside) }
            }
            .onChange(of: news) { _, new in
                if let new { say(new, for: 3.2) }
            }
            // Shake the phone and it gets dizzy, and lets you know about it.
            .onReceive(NotificationCenter.default.publisher(for: .deviceDidShake)) { _ in shaken() }
            .onChange(of: bubble) { _, new in
                speech?.wrappedValue = new
            }
            .task(id: fidgets) {
                guard fidgets, !reduceMotion, !AppRuntime.uiTesting else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(Double.random(in: 10...20)))
                    guard !Task.isCancelled else { return }
                    if drag == .zero, !held { play(.everyday()) }
                }
            }
            .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.4), trigger: anticStart) { _, _ in haptics && antic == .flip }
            .sensoryFeedback(.impact(weight: .heavy, intensity: 0.9), trigger: slaps) { _, _ in haptics }
            .sensoryFeedback(.warning, trigger: shakes) { _, _ in haptics }
            // Purring, for as long as it is held.
            .task(id: stroked) {
                guard stroked else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(110))
                    guard !Task.isCancelled else { return }
                    purrs += 1
                }
            }
            .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.35), trigger: purrs) { _, _ in haptics && stroked }
            .sensoryFeedback(.success, trigger: hearts) { _, new in new > 0 && haptics }
            .task(id: greeting) {
                // Once per appearance, except that a tip arriving later (today's
                // AI note, once worked out) is always said.
                guard let greeting, !greeted || greeting == tip?.text else { return }
                greeted = true
                try? await Task.sleep(for: .milliseconds(900))
                guard !Task.isCancelled else { return }
                // A tip stays up longer, so there is time to tap it.
                say(greeting, for: greeting == tip?.text ? 6 : 3.2)
            }
            // For VoiceOver a button that says hello, so it can be played with too.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L.t("傻貓", "Silly Cat"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { if let onTap { onTap() } else { poke() } }
            .accessibilityHint(onTap == nil ? L.t("點一下扁它", "Tap to smack it") : L.t("點一下和傻貓聊天，點兩下扁它", "Tap to chat with Silly Cat; double-tap to smack it"))
            .accessibilityActions {
                if let tip { Button(tip.text) { tip.action() } }
            }
    }

    private var haptics: Bool { model.settings.hapticsEnabled ?? true }

    /// The side of the companion the bubble is pinned to, and so where it grows from.
    private var bubbleAnchor: Alignment {
        switch bubbleSide {
        case .leading: .trailing
        case .trailing: .leading
        default: .top
        }
    }

    private var bubblePointing: Edge {
        switch bubbleSide {
        case .leading: .trailing
        case .trailing: .leading
        default: .bottom
        }
    }

    /// VoiceOver's way to play with it.
    private func poke() {
        smack(from: -1)
    }

    /// Takes a smack from one side (-1 its left, 1 its right): it is knocked
    /// the other way, winces and answers back. The first answer is its tip,
    /// if it has one, or one of its lines; quick smacks after that make it
    /// crosser, and a sixth in a row leaves it seeing stars.
    private func smack(from side: CGFloat) {
        onInteract?()
        let now = Date()
        combo = now.timeIntervalSince(lastSlap) < 2.5 ? combo + 1 : 1
        lastSlap = now
        slaps += 1
        burstSide = side
        let today = MascotGrudge.record()
        if !reduceMotion {
            withAnimation(.spring(response: 0.12, dampingFraction: 0.9)) { knock = -side }
        }
        smartTask?.cancel()
        smarting = true
        sassing = false
        let beaten = combo >= 6
        if beaten {
            combo = 0
            seeingStars = true
            onBeatenUp?()
        }
        smartTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(140))
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.35)) { knock = 0 }
            try? await Task.sleep(for: .seconds(beaten ? 1.8 : 1.1))
            guard !Task.isCancelled else { return }
            smarting = false
            seeingStars = false
            guard !beaten else { return }
            sassing = true
            try? await Task.sleep(for: .seconds(1.3))
            guard !Task.isCancelled else { return }
            sassing = false
        }

        if beaten {
            say(L.t("夠了喔！我走！", "That's it. I'm leaving."), for: 2.4)
        } else if MascotGrudge.milestones.contains(today) {
            say(L.t("今天第 \(today) 下了。我都記在小本本上。", "That's \(today) today. I'm keeping a list."), for: 2.6)
        } else if let tip, slaps == 1 || slaps % 5 == 0 {
            say(tip.text, for: 6)
        } else if combo == 1, !lines.isEmpty {
            say(turns.next(of: lines, roll: .random(in: 0..<100_000)) ?? lines[0], for: 2.4)
        } else {
            say(Self.comeback(combo: combo, avoiding: bubble), for: 2.2)
        }
    }

    /// What it says back to a run of smacks: indignant, then cross.
    private static func comeback(combo: Int, avoiding last: String?) -> String {
        let indignant = [
            L.t("你打我？", "Did you just hit me?"),
            L.t("很痛欸。你背單字有這麼認真就好了。", "Ow. Wish you hit the books this hard."),
            L.t("打我不會加分喔。", "Hitting me isn't worth any points."),
            L.t("有種去背單字啊。", "Hit the books, not me."),
            L.t("蛤？你是來亂的嗎？", "Excuse me? Are you here to study or to fight?"),
        ]
        let cross = [
            L.t("再打我就把你的連續天數吃掉。", "One more and I eat your streak."),
            L.t("好喔，記住了。永遠。", "Noted. Remembered. Forever."),
            L.t("你是不是對我有什麼意見？", "Got a problem with me?"),
            L.t("我要報警了。單字警察。", "I'm calling the vocab police."),
            L.t("你打得這麼爽，單字背了幾個？", "Having fun? How many words have you learned today?"),
        ]
        let pool = combo >= 4 ? cross : indignant
        return pool.filter { $0 != last }.randomElement() ?? pool[0]
    }

    private func shaken() {
        onInteract?()
        shakes += 1
        smartTask?.cancel()
        seeingStars = true
        smartTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            seeingStars = false
        }
        say([L.t("幹嘛搖我！頭好暈……", "Stop shaking me! I'm dizzy…"),
             L.t("地震嗎？喔，是你。", "Earthquake? Oh. It's you."),
             L.t("搖我也不會掉出單字。", "Shaking me won't make words fall out.")].randomElement() ?? "", for: 2.4)
    }

    private func play(_ trick: MascotAntic, aside: Double? = nil) {
        guard !reduceMotion else { return }
        antic = trick
        anticAside = aside
        anticStart = Date().timeIntervalSinceReferenceDate
    }

    private func love() {
        hearts += 1
        say(L.t("……好啦，可以再摸一下。不要跟別人說。", "…Fine. Keep going. Tell no one."), for: 2)
    }

    private func say(_ text: String, for seconds: Double) {
        withAnimation(reduceMotion ? nil : Motion.pop) { bubble = text }
        bubbleTask?.cancel()
        bubbleTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : Motion.reveal) { bubble = nil }
        }
    }
}

/// The burst of a smack: a yellow star that pops and fades.
private struct MascotSmack: View {
    var size: CGFloat
    @State private var shown = false

    var body: some View {
        MascotStar()
            .fill(Color(red: 1.0, green: 0.85, blue: 0.35))
            .overlay { MascotStar().stroke(Color(red: 0.95, green: 0.55, blue: 0.25), lineWidth: max(1, size * 0.015)) }
            .frame(width: size * 0.32, height: size * 0.32)
            .scaleEffect(shown ? 1.1 : 0.3)
            .opacity(shown ? 0 : 1)
            .allowsHitTesting(false)
            .onAppear {
                withAnimation(.easeOut(duration: 0.4)) { shown = true }
            }
    }
}

/// A spiky eight-pointed star.
private struct MascotStar: Shape {
    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outer = min(rect.width, rect.height) / 2
        var path = Path()
        for index in 0..<16 {
            let angle = Double(index) * .pi / 8
            let radius = index % 2 == 0 ? outer : outer * 0.48
            let point = CGPoint(x: center.x + CGFloat(cos(angle)) * radius, y: center.y + CGFloat(sin(angle)) * radius)
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

/// The companion keeps count of how often it has been smacked today.
enum MascotGrudge {
    private static let dayKey = "word7000.mascot.smackDay"
    private static let countKey = "word7000.mascot.smacks"
    /// Counts it remarks on.
    static let milestones: Set<Int> = [10, 25, 50, 100, 200]

    /// Smacks so far today.
    static var today: Int {
        UserDefaults.standard.string(forKey: dayKey) == DayMath.today() ? UserDefaults.standard.integer(forKey: countKey) : 0
    }

    /// Counts one more smack and returns today's total.
    @discardableResult
    static func record() -> Int {
        let count = today + 1
        UserDefaults.standard.set(DayMath.today(), forKey: dayKey)
        UserDefaults.standard.set(count, forKey: countKey)
        return count
    }
}

/// A few small hearts floating up from the companion and fading.
private struct MascotHearts: View {
    var size: CGFloat
    @State private var risen = false

    var body: some View {
        ZStack {
            ForEach(0..<4, id: \.self) { index in
                let spread = CGFloat(index) - 1.5
                Image(systemName: "heart.fill")
                    .font(.system(size: size * (index % 2 == 0 ? 0.16 : 0.12)))
                    .foregroundStyle(Color(red: 0.93, green: 0.45, blue: 0.42))
                    .offset(x: spread * size * (risen ? 0.22 : 0.08), y: risen ? -size * (0.75 + 0.1 * CGFloat(index % 2)) : -size * 0.1)
                    .opacity(risen ? 0 : 1)
                    .scaleEffect(risen ? 1.1 : 0.4)
            }
        }
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(.easeOut(duration: 1.1)) { risen = true }
        }
    }
}

extension Mascot.Mood {
    /// How the companion feels about a result, from 0 (none right) to 1 (all right).
    init(score: Double) {
        self = score >= 0.999 ? .cheer : score >= 0.6 ? .happy : .encourage
    }
}

/// The companion with a short title and line, for empty and finished states.
struct MascotMessage: View {
    var mood: Mascot.Mood
    var title: String
    var text: String

    var body: some View {
        VStack(spacing: 14) {
            Mascot(mood: mood, size: 110)
                .popIn()
            Text(title)
                .font(.display(.title2, weight: .bold))
                .entrance(1)
            Text(text)
                .foregroundStyle(.secondary)
                .entrance(2)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }
}

/// The label of an empty state, with the companion in place of a symbol.
struct MascotLabel: View {
    var mood: Mascot.Mood
    var title: String
    var size: CGFloat = 72

    var body: some View {
        VStack(spacing: 10) {
            Mascot(mood: mood, size: size)
                .popIn()
            Text(title)
        }
    }
}
