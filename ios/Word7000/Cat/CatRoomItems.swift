import SwiftUI
import Word7000Core

// What the cat owns, as it stands in its room. Each thing is drawn by its id
// at the place it belongs to; one this version does not know leaves its place
// empty. While the cat uses it, it feels the paw (see `CatPose`).

struct CatRoomItem: View {
    var item: CatItem
    var time: Double
    var night: Bool
    /// The cat is playing with it.
    var inPlay = false
    /// How far along the cat is in using it, 0 to 1.
    var use: Double?

    /// Set swinging at `at`, by `degrees`, and dying away.
    private func ring(from at: Double, _ degrees: Double, speed: Double = 60) -> Double {
        guard let use, use > at else { return 0 }
        return exp((at - use) * 8) * sin((use - at) * speed) * degrees
    }

    /// A toy slapped twice and, once let go, rolling back by itself.
    private var pushed: Double {
        guard let use else { return 0 }
        return -0.75 * CatRhythm.ease((use - 0.5) / 0.05) - 0.75 * CatRhythm.ease((use - 0.61) / 0.06) + 1.5 * CatRhythm.ease((use - 0.72) / 0.26)
    }

    var body: some View {
        switch item.id {
        case CatGoods.leaf.id: leaf
        case CatGoods.yarn.id: yarn
        case CatGoods.grass.id: grass
        case CatGoods.photo.id: photo
        case CatGoods.cactus.id: cactus
        case CatGoods.mouse.id: mouse
        case CatGoods.post.id: post
        case CatGoods.painting.id: painting
        default: EmptyView()
        }
    }

    /// Dimmed with the rest of the room.
    private func shade(_ red: Double, _ green: Double, _ blue: Double) -> Color {
        let dim = night ? 0.55 : 1.0
        return Color(red: red * dim, green: green * dim, blue: blue * dim)
    }

    /// A maple leaf it found, in a glass jar.
    private var leaf: some View {
        ZStack(alignment: .bottom) {
            // Two leaves on one twig, the bigger one in autumn colours.
            ZStack(alignment: .bottom) {
                Rectangle().fill(shade(0.5, 0.3, 0.2)).frame(width: 1.6, height: 22)
                AutumnLeaf(top: shade(0.72, 0.68, 0.3), bottom: shade(0.55, 0.52, 0.22), vein: shade(0.42, 0.38, 0.16))
                    .frame(width: 9, height: 15)
                    .rotationEffect(.degrees(48), anchor: .bottom)
                    .offset(y: -13)
                AutumnLeaf(top: shade(0.96, 0.6, 0.22), bottom: shade(0.8, 0.3, 0.15), vein: shade(0.55, 0.2, 0.12))
                    .frame(width: 14, height: 23)
                    .rotationEffect(.degrees(-12), anchor: .bottom)
                    .offset(y: -18)
            }
            .rotationEffect(.degrees(6 + sin(time * 0.9) * 2 + ring(from: 0.34, 12) + ring(from: 0.56, 12)), anchor: .bottom)
            .offset(y: -2)
            UnevenRoundedRectangle(topLeadingRadius: 2, bottomLeadingRadius: 4, bottomTrailingRadius: 4, topTrailingRadius: 2)
                .fill(Color.white.opacity(night ? 0.18 : 0.42))
                .overlay {
                    UnevenRoundedRectangle(topLeadingRadius: 2, bottomLeadingRadius: 4, bottomTrailingRadius: 4, topTrailingRadius: 2)
                        .strokeBorder(Color.white.opacity(night ? 0.3 : 0.8), lineWidth: 1)
                }
                .frame(width: 15, height: 17)
        }
        .frame(width: 26, height: 44, alignment: .bottom)
    }

    /// A ball of yarn, its end trailing. In play it rolls to and fro.
    private var yarn: some View {
        let roll = (inPlay ? RoomYarn.at(time) : 0) + pushed
        return ZStack(alignment: .bottom) {
            YarnEnd(reach: roll)
                .stroke(shade(0.36, 0.55, 0.62), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                .frame(width: 60, height: 12)
                .offset(x: 6)
            Circle()
                .fill(RadialGradient(colors: [shade(0.55, 0.75, 0.8), shade(0.31, 0.5, 0.58)],
                                     center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 22))
                .overlay {
                    ZStack {
                        ForEach(0..<4, id: \.self) { index in
                            Ellipse()
                                .stroke(Color.white.opacity(night ? 0.14 : 0.32), lineWidth: 1.2)
                                .frame(width: 29, height: 8 + CGFloat(index) * 5)
                                .rotationEffect(.degrees(Double(index) * 47 - 20))
                        }
                    }
                    .clipShape(Circle())
                    .rotationEffect(.degrees(roll * 130))
                }
                .frame(width: 31, height: 31)
                .offset(x: roll * 15)
        }
        .frame(width: 60, height: 32, alignment: .bottom)
    }

    /// A pot of cat grass, a little of it chewed.
    private var grass: some View {
        // Pulled over toward the cat, and let go.
        let tug = (use.map { -24 * CatRhythm.hold($0, 0.12...0.2, 0.24...0.26) } ?? 0) + ring(from: 0.25, 15)
        return ZStack(alignment: .bottom) {
            ForEach(0..<9, id: \.self) { index in
                let along: Double = Double(index) / 8 - 0.5
                let height: CGFloat = index == 5 || index == 6 ? 13 : 28 + 8 * CatRhythm.chance(index, 151)
                let lean: Double = along * 58 + sin(time * 0.8 + Double(index) * 0.5) * 2.2 + tug * (index < 5 ? 1 : 0.4)
                Capsule()
                    .fill(index % 2 == 0 ? shade(0.45, 0.64, 0.3) : shade(0.35, 0.54, 0.25))
                    .frame(width: 3.6, height: height)
                    .rotationEffect(.degrees(lean), anchor: .bottom)
                    .offset(x: along * 16, y: -19)
            }
            UnevenRoundedRectangle(topLeadingRadius: 2, bottomLeadingRadius: 6, bottomTrailingRadius: 6, topTrailingRadius: 2)
                .fill(LinearGradient(colors: [shade(0.83, 0.49, 0.34), shade(0.66, 0.35, 0.24)], startPoint: .top, endPoint: .bottom))
                .frame(width: 30, height: 21)
            Capsule().fill(shade(0.88, 0.56, 0.4)).frame(width: 35, height: 6).offset(y: -18)
        }
        .frame(width: 60, height: 60, alignment: .bottom)
    }

    /// A round little cactus in a pot, in flower.
    private var cactus: some View {
        let green = LinearGradient(colors: [shade(0.5, 0.7, 0.42), shade(0.31, 0.51, 0.31)], startPoint: .leading, endPoint: .trailing)
        return ZStack(alignment: .bottom) {
            // An arm, crooked at the elbow.
            ZStack(alignment: .bottomTrailing) {
                Capsule().fill(green).frame(width: 9, height: 6)
                Capsule().fill(green).frame(width: 6, height: 13)
            }
            .offset(x: 10, y: -19)
            Capsule()
                .fill(green)
                .frame(width: 16, height: 26)
                .overlay {
                    HStack(spacing: 3.4) {
                        ForEach(0..<3, id: \.self) { _ in Capsule().fill(Color.black.opacity(0.13)).frame(width: 1) }
                    }
                    .padding(.vertical, 4)
                }
                .overlay {
                    ForEach(0..<7, id: \.self) { index in
                        Capsule().fill(shade(0.98, 0.97, 0.85).opacity(0.9))
                            .frame(width: 0.9, height: 2.6)
                            .rotationEffect(.degrees(index % 2 == 0 ? 35 : -35))
                            .offset(x: CGFloat(index % 3 - 1) * 4.6, y: CGFloat(index) * 3 - 8)
                    }
                }
                .offset(y: -11)
            // The flower on its head.
            ZStack {
                ForEach(0..<5, id: \.self) { index in
                    Ellipse().fill(shade(0.95, 0.56, 0.6)).frame(width: 4.4, height: 6)
                        .offset(y: -3)
                        .rotationEffect(.degrees(Double(index) * 72))
                }
                Circle().fill(shade(1, 0.85, 0.45)).frame(width: 3.6)
            }
            .offset(x: -2, y: -34)
            UnevenRoundedRectangle(topLeadingRadius: 1, bottomLeadingRadius: 4, bottomTrailingRadius: 4, topTrailingRadius: 1)
                .fill(LinearGradient(colors: [shade(0.95, 0.9, 0.8), shade(0.79, 0.71, 0.6)], startPoint: .leading, endPoint: .trailing))
                .frame(width: 19, height: 12)
            Capsule().fill(shade(0.98, 0.94, 0.86)).frame(width: 23, height: 4).offset(y: -10)
        }
        // Touched, it rocks on its pot.
        .rotationEffect(.degrees(ring(from: 0.41, 13)), anchor: .bottom)
        .frame(width: 32, height: 44, alignment: .bottom)
    }

    /// A clockwork mouse. In play it scuttles to and fro, its key going round.
    private var mouse: some View {
        let drift = self.inPlay ? RoomYarn.at(time) : 0
        let along = drift + pushed
        // Slapped, it runs off, and then back.
        let ahead = use.map { $0 > 0.72 ? 1.0 : -1.0 } ?? (self.inPlay ? RoomYarn.at(time + 0.15) - drift : -1)
        let inPlay = self.inPlay || use != nil
        let grey = LinearGradient(colors: [shade(0.72, 0.73, 0.77), shade(0.49, 0.5, 0.56)], startPoint: .top, endPoint: .bottom)
        return ZStack(alignment: .bottom) {
            MouseTail(sway: inPlay ? sin(time * 9) : sin(time * 0.8) * 0.4)
                .stroke(shade(0.86, 0.6, 0.58), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                .frame(width: 16, height: 12)
                .offset(x: 24, y: -3)
            // The key in its back.
            VStack(spacing: -0.5) {
                HStack(spacing: -0.5) {
                    Circle().strokeBorder(shade(0.88, 0.68, 0.3), lineWidth: 1.7).frame(width: 7, height: 7)
                    Circle().strokeBorder(shade(0.88, 0.68, 0.3), lineWidth: 1.7).frame(width: 7, height: 7)
                }
                .scaleEffect(x: inPlay ? cos(time * 7) : 1)
                Rectangle().fill(shade(0.78, 0.57, 0.22)).frame(width: 2, height: 5)
            }
            .offset(x: 5, y: -17)
            HStack(spacing: 11) {
                ForEach(0..<2, id: \.self) { _ in Circle().fill(shade(0.34, 0.27, 0.27)).frame(width: 6, height: 6) }
            }
            .offset(x: 2)
            MouseBody().fill(grey).frame(width: 36, height: 18).offset(y: -2.5)
            ZStack {
                Circle().fill(grey)
                Circle().fill(shade(0.93, 0.7, 0.68)).padding(2.6)
            }
            .frame(width: 12, height: 12)
            .offset(x: -5, y: -14)
            Circle().fill(Color.black.opacity(0.8)).frame(width: 2.6).offset(x: -11.5, y: -9)
            Circle().fill(shade(0.93, 0.56, 0.56)).frame(width: 4).offset(x: -17.5, y: -5)
        }
        .rotationEffect(.degrees(inPlay ? sin(time * 16) * 1.5 : 0), anchor: .bottom)
        .scaleEffect(x: ahead > 0 ? -1 : 1)
        .offset(x: along * 15)
        .frame(width: 60, height: 32, alignment: .bottom)
    }

    /// A post wound with rope, a shelf on top and a pompom to bat at. It has
    /// been used.
    private var post: some View {
        let plush = LinearGradient(colors: [shade(0.5, 0.62, 0.6), shade(0.35, 0.47, 0.47)], startPoint: .top, endPoint: .bottom)
        let shaking = use.map { CatRhythm.hold($0, 0.18...0.24, 0.8...0.95) } ?? 0
        return ZStack(alignment: .bottom) {
            // Threads coming off it.
            if let use, use > 0.22, use < 0.95 {
                ForEach(0..<5, id: \.self) { index in
                    let fall: Double = ((use - 0.22) / 0.73 * 3.2 + Double(index) * 0.21).truncatingRemainder(dividingBy: 1)
                    let x: Double = -9 - 9 * fall + Double(index % 3) * 2
                    let y: Double = -46 + 42 * fall * fall
                    Capsule().fill(shade(0.93, 0.82, 0.63)).frame(width: 5, height: 1.2)
                        .rotationEffect(.degrees(Double(index) * 70 + fall * 260))
                        .offset(x: x, y: y)
                        .opacity(1 - fall)
                }
            }
            RoundedRectangle(cornerRadius: 3).fill(plush).frame(width: 46, height: 8)
            Rectangle()
                .fill(LinearGradient(colors: [shade(0.9, 0.77, 0.56), shade(0.7, 0.55, 0.36)], startPoint: .leading, endPoint: .trailing))
                .frame(width: 14, height: 48)
                .overlay {
                    VStack(spacing: 2.6) {
                        ForEach(0..<13, id: \.self) { _ in
                            Rectangle().fill(Color.black.opacity(0.16)).frame(width: 18, height: 1).rotationEffect(.degrees(-7))
                        }
                    }
                    .frame(width: 14, height: 48)
                    .clipped()
                }
                // Threads its claws have pulled.
                .overlay(alignment: .topLeading) {
                    ForEach(0..<4, id: \.self) { index in
                        Capsule().fill(shade(0.93, 0.82, 0.63)).frame(width: 5, height: 1.1)
                            .rotationEffect(.degrees(Double(index) * 31 - 62))
                            .offset(x: -3 + CGFloat(index % 2), y: 14 + CGFloat(index) * 4)
                    }
                }
                .offset(y: -8)
            // The pompom, hanging from the shelf.
            VStack(spacing: 0) {
                Rectangle().fill(shade(0.95, 0.9, 0.8)).frame(width: 1.2, height: 12)
                Circle().fill(RadialGradient(colors: [shade(0.98, 0.78, 0.4), shade(0.85, 0.56, 0.2)], center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 7))
                    .frame(width: 9, height: 9)
            }
            .rotationEffect(.degrees(sin(time * 1.3) * 7 + (use == nil ? 0 : sin(time * 9) * 22 * shaking)), anchor: .top)
            .offset(x: -16, y: -35)
            RoundedRectangle(cornerRadius: 4).fill(plush).frame(width: 42, height: 9).offset(y: -55)
        }
        .rotationEffect(.degrees(sin(time * 31) * 1.3 * shaking), anchor: .bottom)
        .frame(width: 60, height: 66, alignment: .bottom)
    }

    private var winking: Bool {
        use.map { ($0 > 0.5 && $0 < 0.56) || ($0 > 0.84 && $0 < 0.9) } ?? (CatRhythm.passing(time, every: 9, lasting: 0.22, seed: 166) != nil)
    }

    /// A portrait of a fish, in a gilt frame.
    private var painting: some View {
        RoundedRectangle(cornerRadius: 1.5)
            .fill(LinearGradient(colors: [shade(0.93, 0.76, 0.42), shade(0.7, 0.48, 0.2)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay {
                ZStack {
                    LinearGradient(colors: [shade(0.33, 0.53, 0.56), shade(0.18, 0.33, 0.4)], startPoint: .top, endPoint: .bottom)
                    ZStack {
                        Triangle().fill(shade(0.9, 0.5, 0.3)).frame(width: 12, height: 8).rotationEffect(.degrees(-90)).offset(x: 11)
                        Triangle().fill(shade(0.9, 0.5, 0.3)).frame(width: 8, height: 6).offset(x: 0, y: -7)
                        Ellipse()
                            .fill(LinearGradient(colors: [shade(1, 0.72, 0.43), shade(0.9, 0.5, 0.3)], startPoint: .top, endPoint: .bottom))
                            .frame(width: 22, height: 13)
                        // It knows. Stared at, it stares back, and winks.
                        Circle().fill(shade(1, 0.98, 0.92)).frame(width: 5).offset(x: -6, y: -1.5)
                        Circle().fill(Color.black.opacity(0.85)).frame(width: 2.4)
                            .offset(x: -5.4 - (use == nil ? 0 : 1.2), y: -1 + (use == nil ? 0 : 0.9))
                        if winking { Ellipse().fill(shade(0.97, 0.63, 0.37)).frame(width: 5.6, height: 5.6).offset(x: -6, y: -1.5) }
                        Capsule().fill(shade(0.5, 0.22, 0.14)).frame(width: 3.6, height: 1).offset(x: -8, y: 3)
                    }
                    .offset(x: -1)
                }
                .clipped()
                .padding(4.5)
            }
            .overlay { RoundedRectangle(cornerRadius: 1.5).strokeBorder(Color.white.opacity(night ? 0.12 : 0.4), lineWidth: 0.8) }
            .frame(width: 46, height: 38)
            .shadow(color: .black.opacity(0.18), radius: 2, y: 2)
            .rotationEffect(.degrees(2), anchor: .top)
            .frame(width: 46, height: 40)
    }

    /// The two of you, as it sees it: a big cat and a small person.
    private var photo: some View {
        RoundedRectangle(cornerRadius: 2)
            .fill(shade(0.98, 0.94, 0.85))
            .overlay {
                ZStack(alignment: .bottom) {
                    LinearGradient(colors: [shade(0.72, 0.84, 0.86), shade(0.9, 0.9, 0.76)], startPoint: .top, endPoint: .bottom)
                    // The person, at the edge of the picture.
                    VStack(spacing: -1) {
                        Circle().fill(shade(0.42, 0.3, 0.25)).frame(width: 8, height: 8)
                        UnevenRoundedRectangle(topLeadingRadius: 5, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: 5)
                            .fill(shade(0.36, 0.5, 0.62)).frame(width: 13, height: 9)
                    }
                    .offset(x: -9)
                    // The cat, in the middle of it.
                    ZStack {
                        HStack(spacing: 7) {
                            Triangle().frame(width: 6, height: 7)
                            Triangle().frame(width: 6, height: 7)
                        }
                        .offset(y: -10)
                        Ellipse().frame(width: 23, height: 21)
                        HStack(spacing: 6) {
                            Capsule().frame(width: 4, height: 1.2)
                            Capsule().frame(width: 4, height: 1.2)
                        }
                        .foregroundStyle(shade(0.25, 0.15, 0.1))
                        .offset(y: -2)
                    }
                    .foregroundStyle(shade(0.93, 0.62, 0.34))
                    .offset(x: 5, y: 4)
                }
                .clipped()
                .padding(4)
            }
            .overlay { RoundedRectangle(cornerRadius: 2).strokeBorder(shade(0.52, 0.34, 0.23), lineWidth: 2) }
            .frame(width: 44, height: 40)
            .shadow(color: .black.opacity(0.18), radius: 2, y: 2)
            // It has been rubbed against. Put straight, it hangs crooked the
            // other way, and slips back once the cat has turned round.
            .rotationEffect(.degrees(-3 + (use.map { 8 * CatRhythm.hold($0, 0.28...0.36, 0.92...0.97) } ?? 0)), anchor: .top)
    }
}

/// The ball of yarn while it is played with: rolling out, stopping, back.
enum RoomYarn {
    /// -1 to 1, from the wall to the bowl.
    static func at(_ t: Double) -> Double { CatRhythm.drift(t * 0.55, 161) }

    /// Where the cat has to look for it.
    static func seenFromTheCat(_ t: Double) -> CGSize { CGSize(width: -0.75 + at(t) * 0.25, height: 0.75) }
}

/// The loose end, from under the ball along the floor.
private struct YarnEnd: Shape {
    var reach: Double

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX + CGFloat(reach) * 15, y: rect.maxY - 1))
        path.addCurve(to: CGPoint(x: rect.maxX, y: rect.maxY - 4),
                      control1: CGPoint(x: rect.midX + 14, y: rect.maxY + 2),
                      control2: CGPoint(x: rect.maxX - 12, y: rect.minY))
        return path
    }
}

/// A mouse from the side, its nose to the left.
private struct MouseBody: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY - 3))
        path.addCurve(to: CGPoint(x: rect.midX + 5, y: rect.minY),
                      control1: CGPoint(x: rect.minX + 5, y: rect.maxY - 9), control2: CGPoint(x: rect.minX + 11, y: rect.minY))
        path.addCurve(to: CGPoint(x: rect.maxX, y: rect.maxY),
                      control1: CGPoint(x: rect.maxX - 3, y: rect.minY), control2: CGPoint(x: rect.maxX, y: rect.minY + 7))
        path.addLine(to: CGPoint(x: rect.minX + 3, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - 3), control: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct MouseTail: Shape {
    var sway: Double

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addCurve(to: CGPoint(x: rect.maxX, y: rect.minY + 3 + CGFloat(sway) * 3),
                      control1: CGPoint(x: rect.midX, y: rect.maxY + 1), control2: CGPoint(x: rect.midX, y: rect.minY + CGFloat(sway) * 3))
        return path
    }
}

/// A pointed leaf standing on its stalk, with the vein down the middle.
private struct AutumnLeaf: View {
    var top: Color
    var bottom: Color
    var vein: Color

    var body: some View {
        LeafBlade()
            .fill(LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom))
            .overlay { Capsule().fill(vein.opacity(0.7)).frame(width: 1).padding(.vertical, 3) }
    }
}

private struct LeafBlade: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let tip = CGPoint(x: rect.midX, y: rect.minY), stalk = CGPoint(x: rect.midX, y: rect.maxY)
        path.move(to: tip)
        path.addCurve(to: stalk, control1: CGPoint(x: rect.maxX + rect.width * 0.12, y: rect.minY + rect.height * 0.32),
                      control2: CGPoint(x: rect.maxX + rect.width * 0.12, y: rect.maxY - rect.height * 0.18))
        path.addCurve(to: tip, control1: CGPoint(x: rect.minX - rect.width * 0.12, y: rect.maxY - rect.height * 0.18),
                      control2: CGPoint(x: rect.minX - rect.width * 0.12, y: rect.minY + rect.height * 0.32))
        path.closeSubpath()
        return path
    }
}

private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
