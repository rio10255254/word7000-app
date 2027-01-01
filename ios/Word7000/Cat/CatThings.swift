import SwiftUI
import Word7000Core

// What each of the cat's things is to it: what it is called, what the cat says
// about it, and how the cat uses it. One entry for each thing in `CatGoods`.
//
// To add a thing (see docs/貓咪系統.md):
//   1. `CatGoods` in Word7000Core: its id, its place, and how it is come by;
//   2. an entry here;
//   3. its picture, in `CatRoomItem` (or `MascotCollar`, if it is worn).
// CatFramesTests.testGoods fails for anything left out.

struct CatThing {
    var name: String
    /// What the cat says as it hands this over, or first sees it.
    var present: String
    /// What it says when it is asked to use it.
    var remarks: [String]
    /// How it uses it.
    var use: MascotAntic
}

extension CatItem {
    /// Nil for a thing this version does not know: it is simply not there.
    var thing: CatThing? {
        switch id {
        // On the sill.
        case CatGoods.leaf.id:
            CatThing(name: L.t("葉子", "Leaf"),
                     present: L.t("路上撿的葉子。給你。不要太感動。", "A leaf I found. For you. Don't cry."),
                     remarks: [L.t("還在。我每天都有檢查。", "Still here. I check every day."),
                               L.t("聞起來像那天。", "Smells like that day.")],
                     use: .pat)
        case CatGoods.cactus.id:
            CatThing(name: L.t("仙人掌", "Cactus"),
                     present: L.t("這個不能抱。我試過了。", "You can't hug this one. I tried."),
                     remarks: [L.t("痛。……我再確認一次。", "Ow. …Let me check again."),
                               L.t("我們的關係很複雜。", "We have a complicated relationship.")],
                     use: .prick)
        // On the floor.
        case CatGoods.yarn.id:
            CatThing(name: L.t("毛線", "Yarn"),
                     present: L.t("這是我最好的毛線。借你看。", "My best yarn. You may look at it."),
                     remarks: [L.t("是它先動的。", "It moved first."),
                               L.t("這叫運動。你也該試試。", "This is exercise. You should try it.")],
                     use: .leap)
        case CatGoods.mouse.id:
            CatThing(name: L.t("老鼠", "Mouse"),
                     present: L.t("假的。我知道。我還是要抓。", "It's fake. I know. I'll catch it anyway."),
                     remarks: [L.t("抓到了。又放走了。我人很好。", "Caught it. Let it go. I'm kind."),
                               L.t("它的發條聲音很挑釁。", "Listen to that clockwork. Such attitude.")],
                     use: .leap)
        // In the corner.
        case CatGoods.grass.id:
            CatThing(name: L.t("貓草", "Grass"),
                     present: L.t("我種的草。你可以澆水。", "I grew this grass. You may water it."),
                     remarks: [L.t("沙拉。我有在控制體重。", "Salad. I'm watching my weight."),
                               L.t("長回來了。像你忘掉的字。", "It grows back. Like the words you forget.")],
                     use: .nibble)
        case CatGoods.post.id:
            CatThing(name: L.t("貓抓柱", "Post"),
                     present: L.t("以後我抓這個。沙發先休息。", "I'll scratch this now. The sofa gets a break."),
                     remarks: [L.t("我在磨爪子，也在磨你的耐心。", "Sharpening my claws. And your patience."),
                               L.t("一個錯字，抓一下。", "One scratch for every word you missed.")],
                     use: .claw)
        // On the wall.
        case CatGoods.photo.id:
            CatThing(name: L.t("合照", "Photo"),
                     present: L.t("掛了一張我們的照片。我比較大。", "I hung a picture of us. I'm the big one."),
                     remarks: [L.t("那天你背得不錯。我有修圖。", "You studied well that day. I retouched it."),
                               L.t("你在左邊。小小的那個。", "You're on the left. The small one.")],
                     use: .straighten)
        case CatGoods.painting.id:
            CatThing(name: L.t("魚的畫", "Painting"),
                     present: L.t("看著牠吃飯，比較香。", "Dinner tastes better with a view of him."),
                     remarks: [L.t("牠在看我。我也在看牠。", "He's looking at me. I'm looking at him."),
                               L.t("藝術。而且看起來很好吃。", "Art. And it looks delicious.")],
                     use: .crave)
        // Round its neck.
        case CatGoods.bell.id:
            CatThing(name: L.t("鈴鐺", "Bell"),
                     present: L.t("鈴鐺我戴了。只給你聽。", "I'm wearing the bell. For your ears only."),
                     remarks: [L.t("叮。聽到了就去背字。", "Ding. That means study.")],
                     use: .shake)
        case CatGoods.bow.id:
            CatThing(name: L.t("領結", "Bow tie"),
                     present: L.t("正式場合用的。例如吃飯。", "For formal occasions. Such as dinner."),
                     remarks: [L.t("有沒有歪？不准說有。", "Is it crooked? Don't say yes.")],
                     use: .groom)
        default: nil
        }
    }

    var name: String { thing?.name ?? id }
    var present: String { thing?.present ?? L.t("給你的。", "For you.") }
}

// MARK: What it wears

/// What the cat has on, wherever in the app it turns up: the collar its
/// learner chose, and a hat on the days that call for one.
struct CatWear: Equatable {
    /// The id of a `CatItem` worn round the neck.
    var collar: String?
    var hat: MascotHat.Kind?
}

private struct CatWearKey: EnvironmentKey {
    static let defaultValue = CatWear()
}

extension EnvironmentValues {
    /// Worn by every `Mascot` below that is not dressed by hand.
    var catWear: CatWear {
        get { self[CatWearKey.self] }
        set { self[CatWearKey.self] = newValue }
    }
}

/// Dresses every cat in the app. Apart from the views it dresses, so that
/// only this is worked out again as progress is made.
struct CatDressed: ViewModifier {
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        content.environment(\.catWear, model.catWear)
    }
}

extension CatFestival {
    var hat: MascotHat.Kind {
        switch self {
        case .newYear, .anniversary: .party
        case .lunarNewYear: .mandarin
        case .midAutumn: .pomelo
        case .halloween: .witch
        case .christmas: .santa
        }
    }
}

/// A hat for a festival, drawn from its brim up in a square of the cat's size.
struct MascotHat: View {
    enum Kind: String, CaseIterable { case party, mandarin, pomelo, witch, santa }

    var kind: Kind
    /// The cat's size.
    var size: CGFloat
    /// What dangles from it swings, in degrees.
    var swing: Double = 0

    var body: some View {
        ZStack(alignment: .bottom) {
            switch kind {
            case .party: party
            case .mandarin: mandarin
            case .pomelo: pomelo
            case .witch: witch
            case .santa: santa
            }
        }
        .frame(width: size * 0.5, height: size * 0.34, alignment: .bottom)
        .accessibilityHidden(true)
    }

    private var party: some View {
        let s = size
        return ZStack(alignment: .bottom) {
            HatCone(lean: 0)
                .fill(LinearGradient(colors: [Color(red: 0.33, green: 0.58, blue: 0.62), Color(red: 0.2, green: 0.42, blue: 0.48)], startPoint: .leading, endPoint: .trailing))
                .overlay {
                    VStack(spacing: s * 0.03) {
                        ForEach(0..<4, id: \.self) { index in
                            Rectangle().fill(index % 2 == 0 ? Self.gold : MascotBubble.cream)
                                .frame(width: s * 0.3, height: s * 0.022)
                                .rotationEffect(.degrees(-14))
                        }
                    }
                    .offset(y: s * 0.02)
                    .frame(width: s * 0.2, height: s * 0.24)
                    .clipShape(HatCone(lean: 0))
                }
                .frame(width: s * 0.2, height: s * 0.24)
            Circle()
                .fill(RadialGradient(colors: [Color(red: 0.99, green: 0.72, blue: 0.5), Color(red: 0.86, green: 0.4, blue: 0.3)],
                                     center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: s * 0.05))
                .frame(width: s * 0.065, height: s * 0.065)
                .offset(y: -s * 0.215)
        }
    }

    /// For luck, and it is not allowed to roll off.
    private var mandarin: some View {
        let s = size
        return ZStack(alignment: .bottom) {
            Ellipse()
                .fill(RadialGradient(colors: [Color(red: 1, green: 0.73, blue: 0.3), Color(red: 0.9, green: 0.45, blue: 0.1)],
                                     center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: s * 0.17))
                .frame(width: s * 0.235, height: s * 0.19)
                .overlay {
                    ForEach(0..<6, id: \.self) { index in
                        Circle().fill(Color(red: 0.78, green: 0.36, blue: 0.06).opacity(0.35))
                            .frame(width: s * 0.008)
                            .offset(x: s * [-0.07, -0.03, 0.02, 0.06, -0.05, 0.04][index], y: s * [0.01, 0.05, 0.02, 0.045, -0.03, -0.035][index])
                    }
                }
            HatLeaf()
                .fill(LinearGradient(colors: [Color(red: 0.5, green: 0.68, blue: 0.32), Color(red: 0.3, green: 0.48, blue: 0.2)], startPoint: .leading, endPoint: .trailing))
                .frame(width: s * 0.12, height: s * 0.055)
                .rotationEffect(.degrees(-16 + swing * 0.4), anchor: .leading)
                .offset(x: s * 0.06, y: -s * 0.17)
            Capsule().fill(Color(red: 0.42, green: 0.3, blue: 0.16)).frame(width: s * 0.014, height: s * 0.035).offset(y: -s * 0.175)
        }
    }

    /// The peel of a pomelo, turned upside down and worn.
    private var pomelo: some View {
        let s = size
        return ZStack(alignment: .bottom) {
            // The flaps, white inside.
            HStack(spacing: -s * 0.012) {
                ForEach(0..<4, id: \.self) { index in
                    HatLeaf()
                        .fill(index % 2 == 0 ? Color(red: 0.79, green: 0.8, blue: 0.38) : Color(red: 0.72, green: 0.74, blue: 0.32))
                        .overlay { HatLeaf().stroke(Color(red: 0.97, green: 0.95, blue: 0.82), lineWidth: max(0.6, s * 0.01)) }
                        .frame(width: s * 0.1, height: s * 0.075)
                        .rotationEffect(.degrees([128, 100, 80, 52][index]))
                }
            }
            .offset(y: s * 0.022)
            HatDome()
                .fill(LinearGradient(colors: [Color(red: 0.9, green: 0.88, blue: 0.5), Color(red: 0.71, green: 0.72, blue: 0.3)], startPoint: .top, endPoint: .bottom))
                .frame(width: s * 0.32, height: s * 0.17)
                .offset(y: -s * 0.03)
            Capsule().fill(Color(red: 0.45, green: 0.48, blue: 0.2)).frame(width: s * 0.022, height: s * 0.03).offset(y: -s * 0.19)
        }
    }

    private var witch: some View {
        let s = size
        let cloth = LinearGradient(colors: [Color(red: 0.53, green: 0.41, blue: 0.65), Color(red: 0.35, green: 0.26, blue: 0.46)], startPoint: .leading, endPoint: .trailing)
        return ZStack(alignment: .bottom) {
            HatCone(lean: 0.3)
                .fill(cloth)
                .frame(width: s * 0.22, height: s * 0.28)
                .offset(y: -s * 0.02)
            Rectangle().fill(Color(red: 0.91, green: 0.56, blue: 0.2)).frame(width: s * 0.19, height: s * 0.035)
                .overlay { RoundedRectangle(cornerRadius: s * 0.004).stroke(Self.gold, lineWidth: max(0.8, s * 0.012)).frame(width: s * 0.035, height: s * 0.03) }
                .offset(y: -s * 0.035)
            Ellipse().fill(cloth).frame(width: s * 0.4, height: s * 0.055)
        }
    }

    private var santa: some View {
        let s = size
        return ZStack(alignment: .bottom) {
            HatCone(lean: 0.62)
                .fill(LinearGradient(colors: [Color(red: 0.86, green: 0.3, blue: 0.25), Color(red: 0.68, green: 0.18, blue: 0.17)], startPoint: .leading, endPoint: .trailing))
                .frame(width: s * 0.27, height: s * 0.24)
                .offset(y: -s * 0.02)
            Circle().fill(MascotBubble.cream).frame(width: s * 0.075, height: s * 0.075)
                .rotationEffect(.degrees(swing))
                .offset(x: s * 0.165, y: -s * 0.215)
            Capsule().fill(MascotBubble.cream).frame(width: s * 0.31, height: s * 0.065)
        }
    }

    private static let gold = Color(red: 0.98, green: 0.8, blue: 0.38)
}

/// A cone standing on its rim; `lean` puts the tip that far to the right, in
/// halves of its width.
private struct HatCone: Shape {
    var lean: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let tip = CGPoint(x: rect.midX + lean * rect.width, y: rect.minY)
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addQuadCurve(to: tip, control: CGPoint(x: rect.midX - rect.width * 0.12, y: rect.minY + rect.height * (0.42 - lean * 0.5)))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY), control: CGPoint(x: rect.midX + rect.width * 0.24, y: rect.minY + rect.height * 0.5))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY), control: CGPoint(x: rect.midX, y: rect.maxY + rect.height * 0.1))
        path.closeSubpath()
        return path
    }
}

/// The top half of something round.
private struct HatDome: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addCurve(to: CGPoint(x: rect.maxX, y: rect.maxY),
                      control1: CGPoint(x: rect.minX + rect.width * 0.06, y: rect.minY - rect.height * 0.33),
                      control2: CGPoint(x: rect.maxX - rect.width * 0.06, y: rect.minY - rect.height * 0.33))
        path.closeSubpath()
        return path
    }
}

/// A pointed oval lying on its side.
private struct HatLeaf: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.midY), control: CGPoint(x: rect.midX, y: rect.minY - rect.height * 0.4))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.midY), control: CGPoint(x: rect.midX, y: rect.maxY + rect.height * 0.4))
        path.closeSubpath()
        return path
    }
}
