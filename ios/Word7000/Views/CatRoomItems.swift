import SwiftUI
import Word7000Core

// What the cat owns, as it stands in its room. Each thing is drawn by its id
// at the place it belongs to; one this version does not know leaves its place
// empty. A new thing for the shop is an entry in `CatGoods` and a case here
// (or in `MascotCollar`, if it is worn).

struct CatRoomItem: View {
    var item: CatItem
    var time: Double
    var night: Bool
    /// The cat is playing with it.
    var inPlay = false

    var body: some View {
        switch item.id {
        case CatGoods.leaf.id: leaf
        case CatGoods.yarn.id: yarn
        case CatGoods.grass.id: grass
        case CatGoods.photo.id: photo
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
            .rotationEffect(.degrees(6 + sin(time * 0.9) * 2), anchor: .bottom)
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
        let roll = inPlay ? RoomYarn.at(time) : 0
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
        ZStack(alignment: .bottom) {
            ForEach(0..<9, id: \.self) { index in
                let along: Double = Double(index) / 8 - 0.5
                let height: CGFloat = index == 5 || index == 6 ? 13 : 28 + 8 * CatRhythm.chance(index, 151)
                let lean: Double = along * 58 + sin(time * 0.8 + Double(index) * 0.5) * 2.2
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
            // It has been rubbed against.
            .rotationEffect(.degrees(-3), anchor: .top)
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
        path.move(to: CGPoint(x: rect.midX + reach * 15, y: rect.maxY - 1))
        path.addCurve(to: CGPoint(x: rect.maxX, y: rect.maxY - 4),
                      control1: CGPoint(x: rect.midX + 14, y: rect.maxY + 2),
                      control2: CGPoint(x: rect.maxX - 12, y: rect.minY))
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
