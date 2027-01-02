import Foundation

// How the cat moves: when it blinks and looks about, and what its body does
// through each of its habits. Pure sums of the time, so any moment can be
// drawn on its own (see CatFrames), and nothing repeats like clockwork.

/// Irregular timing worked out from the time alone.
enum CatRhythm {
    /// A number from 0 to 1 that is always the same for the same slot and seed.
    static func chance(_ slot: Int, _ seed: Int) -> Double {
        var z = UInt64(bitPattern: Int64(slot &* 1_000_003 &+ seed &* 7_919))
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z ^= z >> 31
        return Double(z >> 11) / Double(1 << 53)
    }

    /// How far along something is that happens once in every `every` seconds,
    /// at no particular moment, and takes `lasting`; nil in between.
    static func passing(_ t: Double, every: Double, lasting: Double, seed: Int) -> Double? {
        let slot = Int((t / every).rounded(.down))
        let start = Double(slot) * every + chance(slot, seed) * max(0, every - lasting)
        let p = (t - start) / lasting
        return p >= 0 && p < 1 ? p : nil
    }

    /// Wanders smoothly between -1 and 1, about one change of mind a second.
    static func drift(_ t: Double, _ seed: Int) -> Double {
        let slot = Int(t.rounded(.down))
        let from = chance(slot, seed) * 2 - 1
        let to = chance(slot + 1, seed) * 2 - 1
        return from + (to - from) * ease(t - Double(slot))
    }

    /// 0 to 1, slow at both ends.
    static func ease(_ p: Double) -> Double {
        let x = min(1, max(0, p))
        return x * x * (3 - 2 * x)
    }

    /// Rises from 0 to 1 while `p` crosses the first range, and falls back
    /// while it crosses the second.
    static func hold(_ p: Double, _ up: ClosedRange<Double>, _ down: ClosedRange<Double>) -> Double {
        let rising = ease((p - up.lowerBound) / max(0.001, up.upperBound - up.lowerBound))
        let falling = ease((p - down.lowerBound) / max(0.001, down.upperBound - down.lowerBound))
        return rising * (1 - falling)
    }

    /// How far its lids are shut: a quick blink every few seconds, now and
    /// then two; at ease, sometimes the slow one a cat keeps for its friends.
    static func lids(_ t: Double, atEase: Bool) -> Double {
        let every = 3.7
        let slot = Int((t / every).rounded(.down))
        let kind = chance(slot, 11)
        let start = Double(slot) * every + chance(slot, 12) * 2
        let since = t - start
        if atEase, kind < 0.25 { return hold(since / 1.5, 0...0.35, 0.6...1) }
        let first = blink(since)
        return kind > 0.8 ? max(first, blink(since - 0.32)) : first
    }

    private static func blink(_ since: Double) -> Double {
        guard since > 0, since < 0.24 else { return 0 }
        return since < 0.08 ? since / 0.08 : 1 - (since - 0.08) / 0.16
    }

    /// Where it is looking, -1 to 1 each way: a while at you, then a quick
    /// glance somewhere else. `interest` is what it keeps coming back to.
    /// `turn` is how long the glance takes: the eyes go first, the head after.
    static func look(_ t: Double, interest: CGSize?, turn: Double) -> CGSize {
        let every = 2.3
        let slot = Int((t / every).rounded(.down))
        func target(_ slot: Int) -> CGSize {
            let kind = chance(slot, 21)
            if let interest, kind > 0.5 { return interest }
            if kind < 0.45 { return .zero }
            return CGSize(width: chance(slot, 22) * 2 - 1, height: chance(slot, 23) * 0.9 - 0.6)
        }
        let from = target(slot - 1), to = target(slot)
        let p = ease((t - Double(slot) * every) / turn)
        return CGSize(width: from.width + (to.width - from.width) * p, height: from.height + (to.height - from.height) * p)
    }

    /// Eyes going along the lines of a page, and back for the next.
    static func reading(_ t: Double) -> CGSize {
        let line = (t / 1.9).truncatingRemainder(dividingBy: 1)
        let x = line < 0.86 ? -0.75 + 1.5 * line / 0.86 : 0.75 - 1.5 * ease((line - 0.86) / 0.14)
        return CGSize(width: x, height: 0.85)
    }
}

/// What the companion does now and then, or when something happens.
enum MascotAntic: CaseIterable, Equatable, Hashable {
    /// Tricks, to show off.
    case spin, flip, dance
    /// What cats do all day.
    case stretch, groom, scratch, knead, shake, nod, pounce, chatter
    /// At its bowl: the bowl is on its right-hand side, left as you see it.
    case eat, beg
    /// Reading, and half awake.
    case turnPage, peek
    /// For someone it knows: the slow blink, and its cheek rubbed against you.
    case slowBlink, nuzzle
    /// With its own things (see `CatThing`): pats at what stands on the sill,
    /// a touch of what pricks, a leap at a toy, a blade of grass, claws down
    /// the post, a picture put straight, and a painted fish coveted.
    case pat, prick, leap, nibble, claw, straighten, crave

    static let tricks: [MascotAntic] = [.spin, .flip, .dance]
    static let habits: [MascotAntic] = [.groom, .groom, .scratch, .stretch, .knead, .shake]

    /// Mostly a cat, sometimes a show-off.
    static func everyday() -> MascotAntic {
        (Int.random(in: 0..<5) == 0 ? tricks : habits).randomElement() ?? .groom
    }

    var duration: Double {
        switch self {
        case .spin: 0.8
        case .flip, .shake: 1.0
        case .dance, .turnPage: 1.6
        case .stretch: 1.9
        case .peek: 2.0
        case .slowBlink, .nuzzle: 2.6
        case .pounce, .beg, .scratch: 2.2
        case .chatter: 2.4
        case .eat: 3.4
        case .knead, .nod: 3.4
        case .groom: 3.8
        case .pat: 2.4
        case .prick, .claw: 3.0
        case .straighten, .crave: 3.2
        case .leap: 3.6
        case .nibble: 4.2
        }
    }

    /// How far it goes for it, in its own sizes, when nobody says: left is
    /// less than nothing.
    var aside: Double {
        switch self {
        case .leap: -0.76
        case .nibble, .claw: 0.1
        default: 0
        }
    }
}

/// How the body is at one moment of a habit or a trick. Places and lengths
/// are in fractions of the cat's size from its middle, angles in degrees.
struct CatPose {
    var lift: Double = 0
    var spin: Double = 0
    var roll: Double = 0
    var sway: Double = 0
    var stretch: Double = 0
    var yawning = false
    /// Sideways, along the ground.
    var shift: Double = 0
    /// The face on the body: the head turned or lowered.
    var head = CGSize.zero
    /// Where the eyes go, instead of wherever they were wandering.
    var look: CGSize?
    /// Lids: 0 as its mood has them, 1 shut.
    var shut: Double = 0
    /// Mouth open, 0 to 1.
    var jaw: Double = 0
    var tongue = false
    /// Ears back (positive) or pricked forward.
    var ears: Double = 0
    /// One paw up: where it is, and which one (-1 left, 1 right).
    var paw: CGPoint?
    var pawSide: Double = 1
    /// Paws lifted off the ground in turn.
    var leftPaw: Double = 0
    var rightPaw: Double = 0
    /// Seconds into the meal, while crumbs fly.
    var crumbs: Double?
    /// A page on its way over, 0 to 1.
    var page: Double?
    /// How much is left of the blade of grass it is chewing, 1 to 0, and
    /// whether it is still in its paw.
    var blade: Double?
    var bladeInPaw = false
    var peeking = false

    init() {}

    /// `aside` is how far it goes for the habits that take it somewhere.
    init(_ antic: MascotAntic, at p: Double, aside: Double? = nil) {
        guard p > 0, p < 1 else { return }
        let seconds = p * antic.duration
        let way = aside ?? antic.aside
        func ease(_ from: Double, _ to: Double) -> Double { CatRhythm.ease((p - from) / (to - from)) }
        func hold(_ up: ClosedRange<Double>, _ down: ClosedRange<Double>) -> Double { CatRhythm.hold(p, up, down) }
        /// The paw on its way from the ground to `place` and back.
        func reach(_ side: Double, _ place: CGPoint, _ amount: Double) {
            guard amount > 0.01 else { return }
            pawSide = side
            let rest = CGPoint(x: side * 0.15, y: 0.42)
            paw = CGPoint(x: rest.x + (place.x - rest.x) * amount, y: rest.y + (place.y - rest.y) * amount)
        }
        /// On its way there or back: little quick steps.
        func go(_ there: Double) {
            shift = way * there
            guard abs(way) > 0.04, there > 0.02, there < 0.98 else { return }
            leftPaw = max(0, sin(seconds * 18)) * 0.045
            rightPaw = max(0, -sin(seconds * 18)) * 0.045
            sway += sin(seconds * 18) * 1.6
        }
        /// From one place to another, `along` of the way.
        func between(_ a: CGPoint, _ b: CGPoint, _ along: Double) -> CGPoint {
            CGPoint(x: a.x + (b.x - a.x) * along, y: a.y + (b.y - a.y) * along)
        }
        switch antic {
        case .spin:
            // Once round on the spot, with a little hop.
            spin = ease(0, 1) * 360
            lift = sin(p * .pi) * 0.12
        case .flip:
            // Crouch, leap, a somersault in the air, and a soft landing.
            let air = max(0, min(1, (p - 0.18) / 0.64))
            lift = sin(air * .pi) * 0.5
            roll = -air * 360
            if p < 0.18 { stretch = -sin(p / 0.18 * .pi) * 0.14 }
            if p > 0.82 { stretch = -sin((p - 0.82) / 0.18 * .pi) * 0.12 }
        case .dance:
            // A little side-to-side jig, bouncing on each beat.
            sway = sin(p * .pi * 6) * 13
            lift = abs(sin(p * .pi * 6)) * 0.07
        case .stretch:
            // Low in front first, then up on tiptoe with a big yawn.
            stretch = -0.12 * hold(0...0.16, 0.2...0.34) + 0.17 * hold(0.28...0.55, 0.72...1)
            yawning = p > 0.34 && p < 0.84
            ears = 14 * hold(0.3...0.5, 0.75...0.95)
        case .groom:
            // Licks a paw, then washes its face with it, twice over the ear.
            let up = hold(0...0.12, 0.88...1)
            let washing = ease(0.44, 0.54)
            let rub = (1 - cos((p - 0.5) / 0.38 * 4 * .pi)) / 2
            let atMouth = CGPoint(x: 0.045, y: 0.215 + 0.018 * sin(seconds * 13))
            let atFace = CGPoint(x: 0.27 - 0.1 * rub, y: -0.2 + 0.27 * rub)
            reach(1, CGPoint(x: atMouth.x + (atFace.x - atMouth.x) * washing, y: atMouth.y + (atFace.y - atMouth.y) * washing), up)
            head = CGSize(width: 0.025 * up, height: 0.03 * up)
            sway = up * (3 + washing * (3 - 5 * rub))
            shut = up * (0.55 + 0.45 * washing)
            tongue = p > 0.13 && p < 0.44 && sin(seconds * 13) > -0.2
            look = CGSize(width: 0.5, height: 0.8)
            ears = washing * up * 10 * rub
        case .scratch:
            // A hind foot at the back of the ear, faster than the eye.
            let up = hold(0...0.12, 0.82...0.95)
            reach(1, CGPoint(x: 0.33 + 0.02 * sin(seconds * 40), y: -0.05 + 0.05 * sin(seconds * 40)), up)
            sway = up * (11 + 1.4 * sin(seconds * 40))
            head = CGSize(width: 0.03 * up, height: 0.02 * up)
            shut = up
            ears = up * (8 + 6 * sin(seconds * 40))
        case .knead:
            // Treading the ground, left, right, eyes nearly shut with it.
            let on = hold(0...0.1, 0.9...1)
            leftPaw = on * max(0, sin(seconds * 5.2)) * 0.06
            rightPaw = on * max(0, -sin(seconds * 5.2)) * 0.06
            sway = on * -sin(seconds * 5.2) * 2.6
            stretch = on * -0.03 * abs(sin(seconds * 5.2))
            shut = on * 0.8
        case .shake:
            // From the nose to the tail, dying away.
            let on = hold(0...0.08, 0.5...1)
            sway = on * sin(seconds * 34) * 9
            shut = on > 0.2 ? 1 : 0
            ears = on * (12 + 14 * sin(seconds * 34 + 1.2))
        case .nod:
            // Head sinking, sinking, up with a start; and sinking again.
            let drop = p < 0.62 ? ease(0.05, 0.56) * (1 - ease(0.57, 0.62)) : ease(0.68, 0.95) * (1 - ease(0.96, 1))
            head = CGSize(width: 0, height: 0.11 * drop)
            sway = 5 * drop
            shut = min(1, drop * 1.3)
            ears = 9 * drop
        case .pounce:
            // Down low, a wiggle, a leap at nothing; then back as if nothing happened.
            let low = hold(0...0.12, 0.44...0.5)
            let away = ease(0.48, 0.66) * (1 - ease(0.8, 0.98))
            stretch = -0.17 * low
            sway = low * sin(seconds * 17) * 3.4
            shift = -0.34 * away
            lift = p > 0.48 && p < 0.68 ? 0.26 * sin((p - 0.48) / 0.2 * .pi) : p > 0.8 && p < 0.98 ? 0.07 * sin((p - 0.8) / 0.18 * .pi) : 0
            if p >= 0.68, p < 0.76 { stretch = -0.12 * sin((p - 0.68) / 0.08 * .pi) }
            look = CGSize(width: p < 0.78 ? -0.9 : 0.2, height: p < 0.78 ? 0.25 : -0.2)
            ears = -7 * low
        case .chatter:
            // At a bird: neck up, ears forward, jaw trembling.
            let on = hold(0...0.12, 0.88...1)
            stretch = 0.05 * on
            head = CGSize(width: -0.03 * on, height: -0.03 * on)
            jaw = on * (0.35 + 0.3 * sin(seconds * 44)) * (sin(seconds * 5) > -0.5 ? 1 : 0)
            ears = -8 * on
        case .eat:
            // Over to the bowl, face down in it, munching; a lick round the lips.
            let over = hold(0...0.12, 0.78...0.9)
            shift = -0.24 * over
            sway = -14 * over
            head = CGSize(width: -0.08 * over, height: (0.1 + 0.03 * sin(seconds * 7.5)) * over)
            look = CGSize(width: -0.5 * over, height: 0.9 * over)
            if p > 0.13, p < 0.8 {
                jaw = abs(sin(seconds * 9)) * 0.8
                crumbs = seconds
            }
            shut = 0.4 * over
            tongue = p > 0.86 && p < 0.97
        case .beg:
            // Two pats at the bowl, then a look at you.
            let up = hold(0...0.14, 0.56...0.7)
            let pat = abs(sin((p - 0.14) / 0.42 * 2 * .pi))
            reach(-1, CGPoint(x: -0.52, y: 0.08 + 0.1 * pat), up)
            sway = -6 * up
            shift = -0.06 * up
            look = p < 0.55 ? CGSize(width: -1, height: 0.8) : .zero
            ears = p > 0.55 ? 8 * hold(0.55...0.65, 0.9...1) : 0
        case .turnPage:
            // A paw along the top of the book, and the page goes over.
            let up = hold(0...0.2, 0.8...1)
            let across = ease(0.25, 0.75)
            reach(1, CGPoint(x: 0.17 - 0.3 * across, y: 0.225 - 0.02 * sin(across * .pi)), up)
            page = p > 0.25 && p < 0.75 ? across : nil
            look = CGSize(width: 0.6 - 1.2 * across, height: 0.8)
        case .peek:
            // One eye, to see who it is.
            peeking = p > 0.12 && p < 0.82
            head = CGSize(width: 0, height: -0.02 * hold(0...0.15, 0.8...1))
            ears = -8 * hold(0...0.15, 0.8...1)
        case .slowBlink:
            // Looks at you, lets its eyes close, and opens them again.
            look = .zero
            shut = hold(0.08...0.4, 0.6...0.95)
            head = CGSize(width: 0, height: -0.015 * hold(0...0.3, 0.7...1))
        case .nuzzle:
            // One cheek, then the other, up against the glass.
            let on = hold(0...0.14, 0.86...1)
            let rub = sin(seconds * 3.6)
            head = CGSize(width: 0.055 * rub * on, height: (-0.02 + 0.02 * abs(rub)) * on)
            sway = on * rub * 8
            stretch = 0.04 * on
            shut = on
            ears = on * (6 + 4 * rub)
        case .pat:
            // Two soft pats, and a look at what that did.
            go(hold(0...0.12, 0.88...1))
            let up = hold(0.1...0.24, 0.72...0.84)
            let tap = (1 - cos(min(1, max(0, (p - 0.26) / 0.44)) * 4 * .pi)) / 2
            reach(-1, CGPoint(x: -0.5, y: -0.17 + 0.11 * tap), up)
            sway -= 5 * up
            head = CGSize(width: -0.025 * up, height: -0.01 * up)
            look = CGSize(width: -1, height: 0.1)
            ears = -7 * up
        case .prick:
            // Closer, closer, ow; and the paw has to be licked better.
            go(hold(0...0.12, 0.9...1))
            let spines = CGPoint(x: -0.5, y: -0.06)
            if p < 0.42 {
                let near = ease(0.1, 0.4)
                reach(-1, spines, near)
                sway -= 5 * near
                head = CGSize(width: -0.03 * near, height: 0)
                look = CGSize(width: -1, height: 0.1)
                ears = -8 * near
            } else {
                let sting = hold(0.42...0.46, 0.56...0.68)
                let mouth = CGPoint(x: -0.045, y: 0.215 + 0.018 * sin(seconds * 13))
                reach(-1, between(spines, mouth, ease(0.42, 0.52)), 1 - ease(0.84, 0.94))
                if p < 0.54 { lift = 0.12 * sin((p - 0.42) / 0.12 * .pi) }
                sway += -5 * (1 - ease(0.42, 0.5)) + 7 * sting
                shut = p < 0.56 ? sting : 0.45 * hold(0.56...0.62, 0.84...0.92)
                tongue = p > 0.58 && p < 0.84 && sin(seconds * 13) > -0.2
                ears = 22 * sting
                look = p < 0.76 ? CGSize(width: -0.8, height: 0.3) : .zero
            }
        case .leap:
            // Down low, over the bowl, and on it: two slaps. Then home, as if
            // nothing had happened.
            let low = hold(0...0.1, 0.2...0.24)
            let out = ease(0.22, 0.36), home = ease(0.76, 0.9)
            shift = way * (out - home)
            sway = low * sin(seconds * 17) * 3.4
            stretch = -0.16 * low
            if p > 0.22, p < 0.36 { lift = 0.42 * sin((p - 0.22) / 0.14 * .pi) }
            if p > 0.76, p < 0.9 { lift = 0.38 * sin((p - 0.76) / 0.14 * .pi) }
            if p >= 0.36, p < 0.42 { stretch = -0.12 * sin((p - 0.36) / 0.06 * .pi) }
            if p >= 0.9, p < 0.97 { stretch = -0.12 * sin((p - 0.9) / 0.07 * .pi) }
            let up = hold(0.38...0.46, 0.7...0.76)
            reach(-1, CGPoint(x: -0.42, y: 0.12 + 0.24 * Self.slap(p)), up)
            sway -= 7 * up
            head = CGSize(width: -0.03 * up, height: 0.03 * up)
            look = CGSize(width: p < 0.78 ? -0.9 : 0.2, height: p < 0.78 ? 0.6 : -0.2)
            ears = -7 * max(low, up)
        case .nibble:
            // A blade pulled from the pot, and chewed down from one end.
            go(hold(0...0.1, 0.36...0.46))
            let grass = CGPoint(x: 0.5, y: -0.02), lips = CGPoint(x: 0.06, y: 0.2)
            reach(1, between(grass, lips, ease(0.22, 0.34)), hold(0.06...0.16, 0.42...0.5))
            if p > 0.2, p < 0.94 { blade = 1 - ease(0.5, 0.94) }
            bladeInPaw = p < 0.34
            let chewing = hold(0.4...0.46, 0.92...0.98)
            sway += 4 * hold(0.06...0.16, 0.26...0.36)
            jaw = chewing * abs(sin(seconds * 8)) * 0.55
            head = CGSize(width: 0.02 * hold(0.06...0.16, 0.26...0.36), height: 0.012 * sin(seconds * 8) * chewing)
            shut = 0.75 * chewing
            look = p < 0.3 ? CGSize(width: 1, height: 0.2) : CGSize(width: 0.1, height: 0.6)
        case .claw:
            // Five strokes down the post, eyes nearly shut with it.
            go(hold(0...0.1, 0.9...1))
            let up = hold(0.08...0.18, 0.82...0.9)
            let down = Self.stroke(p)
            reach(1, CGPoint(x: 0.46, y: -0.22 + 0.26 * down), up)
            stretch = 0.07 * up * (1 - 0.6 * down)
            sway += up * (5 - 2 * down)
            head = CGSize(width: 0.03 * up, height: (-0.015 + 0.03 * down) * up)
            shut = 0.7 * up
            ears = up * (9 + 3 * down)
            look = CGSize(width: 0.9, height: -0.2)
        case .straighten:
            // Up on tiptoe, one push at the frame, and a long look at it.
            go(hold(0...0.1, 0.9...1))
            let up = hold(0.12...0.26, 0.44...0.54)
            stretch = 0.13 * up
            sway += 3 * up
            reach(1, CGPoint(x: 0.47, y: -0.13 - 0.07 * ease(0.28, 0.38)), up)
            head = CGSize(width: 0.03 * hold(0...0.14, 0.84...0.94), height: -0.03 * hold(0...0.14, 0.84...0.94))
            look = p < 0.88 ? CGSize(width: 1, height: -0.9) : .zero
            shut = hold(0.6...0.68, 0.74...0.82)
            ears = -6 * up
        case .crave:
            // It looks at the fish. The fish looks at it. It licks its lips.
            let on = hold(0...0.14, 0.86...1)
            head = CGSize(width: 0.04 * on, height: -0.035 * on)
            stretch = 0.06 * on
            sway = 2.5 * on
            look = CGSize(width: 1, height: -0.9)
            tongue = (p > 0.26 && p < 0.4) || (p > 0.66 && p < 0.8)
            jaw = p > 0.44 && p < 0.62 ? 0.3 + 0.3 * sin(seconds * 44) : 0
            ears = -8 * on
        }
    }

    // What the things feel of it (see `CatRoomItem`).

    /// The two slaps at a toy: 1 with the paw on the floor.
    static func slap(_ p: Double) -> Double {
        (1 - cos(min(1, max(0, (p - 0.46) / 0.22)) * 4 * .pi)) / 2
    }

    /// Claws on the post: 0 at the top, 1 at the end of a stroke.
    static func stroke(_ p: Double) -> Double {
        guard p > 0.18, p < 0.82 else { return 0 }
        let phase = ((p - 0.18) / 0.64 * 5).truncatingRemainder(dividingBy: 1)
        return phase < 0.4 ? CatRhythm.ease(phase / 0.4) : 1 - CatRhythm.ease((phase - 0.4) / 0.6)
    }
}
