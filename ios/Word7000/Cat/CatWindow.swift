import SwiftUI
import Word7000Core

// The window of the cat's room: the sky at this hour, the weather, a tree that
// goes through the year, the bird that comes to the sill, and lights along the
// rod on the days that call for them.

/// The colours of the room at one moment of the day.
struct RoomTones {
    var day: CatDay

    private var part: CatDay.Part { day.part }
    private var rain: Bool { day.weather == .rain }
    var night: Bool { part == .night }

    var frame: Color {
        night ? Color(red: 0.42, green: 0.36, blue: 0.34) : MascotBubble.cream
    }

    var rod: Color {
        night ? Color(red: 0.32, green: 0.25, blue: 0.24) : Color(red: 0.52, green: 0.34, blue: 0.23)
    }

    var curtain: LinearGradient {
        let colors: [Color] = night
            ? [Color(red: 0.36, green: 0.27, blue: 0.33), Color(red: 0.28, green: 0.21, blue: 0.27)]
            : [Color(red: 0.86, green: 0.56, blue: 0.44), Color(red: 0.78, green: 0.45, blue: 0.35)]
        return LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
    }

    /// Green, golden or white with the year; by evening and night the light
    /// says more than the season.
    var hill: Color {
        switch (part, day.season) {
        case (.evening, .winter): Color(red: 0.62, green: 0.56, blue: 0.64)
        case (.evening, .autumn): Color(red: 0.5, green: 0.36, blue: 0.36)
        case (.evening, _): Color(red: 0.4, green: 0.34, blue: 0.4)
        case (.night, .winter): Color(red: 0.24, green: 0.27, blue: 0.4)
        case (.night, _): Color(red: 0.09, green: 0.1, blue: 0.18)
        case (_, .spring): rain ? Color(red: 0.46, green: 0.56, blue: 0.43) : Color(red: 0.64, green: 0.75, blue: 0.47)
        case (_, .summer): rain ? Color(red: 0.42, green: 0.5, blue: 0.42) : Color(red: 0.53, green: 0.66, blue: 0.4)
        case (_, .autumn): rain ? Color(red: 0.56, green: 0.49, blue: 0.38) : Color(red: 0.8, green: 0.66, blue: 0.38)
        case (_, .winter): rain ? Color(red: 0.72, green: 0.76, blue: 0.79) : Color(red: 0.94, green: 0.96, blue: 0.97)
        }
    }

    /// What the light does to everything outside.
    var cast: Color {
        switch part {
        case .evening: Color(red: 0.86, green: 0.68, blue: 0.68)
        case .night: Color(red: 0.34, green: 0.37, blue: 0.56)
        default: rain ? Color(red: 0.8, green: 0.83, blue: 0.86) : .white
        }
    }

    var light: Color {
        switch part {
        case .evening: Color(red: 1, green: 0.68, blue: 0.38)
        case .night: Color(red: 0.96, green: 0.94, blue: 0.84)
        default: Color(red: 1, green: 0.88, blue: 0.5)
        }
    }

    var sky: [Color] {
        switch (part, day.weather) {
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

    var wall: [Color] {
        switch part {
        case .evening: [Color(red: 0.8, green: 0.64, blue: 0.52), Color(red: 0.88, green: 0.68, blue: 0.5)]
        case .night: [Color(red: 0.22, green: 0.2, blue: 0.26), Color(red: 0.3, green: 0.26, blue: 0.3)]
        default: [Color(red: 0.95, green: 0.88, blue: 0.75), Color(red: 0.92, green: 0.8, blue: 0.64)]
        }
    }
}

struct CatWindow: View {
    var day: CatDay
    var time: Double

    static let size = CGSize(width: 112, height: 116)
    /// Birds come by day, and not in the rain.
    static func birds(_ day: CatDay) -> Bool { day.weather != .rain && day.part != .evening && day.part != .night }

    private var tones: RoomTones { RoomTones(day: day) }
    private var night: Bool { tones.night }
    private var sunny: Bool { day.weather == .sunny }

    var body: some View {
        let w = Self.size.width, h = Self.size.height
        ZStack {
            LinearGradient(colors: tones.sky, startPoint: .top, endPoint: .bottom)
            if night, sunny { stars(time) }
            if day.weather != .rain { sun }
            if night, day.weather != .rain, day.festival == .newYear || day.festival == .lunarNewYear { fireworks(time) }
            clouds(time)
            country
            if day.weather == .rain { rain(time) } else { falling(time) }
            // The bars across the panes.
            Rectangle().fill(tones.frame).frame(width: 5)
            Rectangle().fill(tones.frame).frame(height: 5)
            if Self.birds(day), let bird = RoomBird.at(time) {
                RoomBirdView(bird: bird, time: time)
                    .offset(Self.perch(bird))
            }
        }
        .frame(width: w, height: h)
        .clipped()
        .overlay { Rectangle().strokeBorder(tones.frame, lineWidth: 7) }
        .overlay { curtains(time) }
        .overlay(alignment: .top) {
            if let festival = day.festival { RoomGarland(festival: festival, time: time, lit: night || day.part == .evening).offset(y: -7) }
        }
        .overlay(alignment: .bottom) {
            // The sill.
            RoundedRectangle(cornerRadius: 2).fill(tones.frame).frame(width: w + 14, height: 8).offset(y: 4)
                .shadow(color: .black.opacity(0.15), radius: 2, y: 2)
        }
    }

    /// Where in the window the bird is, from the middle.
    private static func perch(_ bird: RoomBird) -> CGSize {
        let x: CGFloat = (bird.place.x - 0.5) * size.width
        let y: CGFloat = (bird.place.y - 0.5) * size.height
        return CGSize(width: x, height: y - 7 - CGFloat(bird.hop) * 9)
    }

    /// The sun, or the moon; at Mid-Autumn the whole of it.
    private var sun: some View {
        let full = night && day.festival == .midAutumn
        let place: CGSize = switch day.part {
        case .morning: CGSize(width: -22, height: 22)
        case .noon: CGSize(width: -20, height: -26)
        case .afternoon: CGSize(width: 22, height: -28)
        case .evening: CGSize(width: 22, height: 26)
        case .night: full ? CGSize(width: 20, height: -22) : CGSize(width: 22, height: -26)
        }
        return Circle()
            .fill(tones.light)
            .overlay {
                // Close to, there is a rabbit's worth of shade on it.
                if full {
                    ZStack {
                        Ellipse().frame(width: 13, height: 9).offset(x: -5, y: 5)
                        Circle().frame(width: 6).offset(x: 7, y: -3)
                        Circle().frame(width: 4).offset(x: -2, y: -9)
                    }
                    .foregroundStyle(Color(red: 0.86, green: 0.8, blue: 0.62).opacity(0.7))
                }
            }
            .frame(width: full ? 40 : 26, height: full ? 40 : 26)
            .shadow(color: tones.light.opacity(0.8), radius: full ? 12 : 8)
            .offset(place)
            .opacity(sunny || full ? 1 : 0.55)
    }

    @ViewBuilder
    private func clouds(_ t: Double) -> some View {
        if !night || !sunny {
            cloud(t, seconds: 46, y: -0.24, width: sunny ? 40 : 62, seed: 0)
            cloud(t, seconds: 71, y: 0.04, width: sunny ? 30 : 48, seed: 0.45)
        }
        if !sunny {
            cloud(t, seconds: 58, y: -0.36, width: 70, seed: 0.7)
            cloud(t, seconds: 64, y: -0.12, width: 56, seed: 0.25)
        }
    }

    /// The hills, and one tree that goes through the year.
    private var country: some View {
        ZStack(alignment: .bottom) {
            HStack(spacing: -26) {
                Ellipse().frame(width: 86, height: 44)
                Ellipse().frame(width: 74, height: 34)
            }
            .foregroundStyle(tones.hill)
            .offset(y: 14)
            RoomTree(season: day.season)
                .colorMultiply(tones.cast)
                .offset(x: 25, y: -12)
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
    }

    /// Petals in spring, leaves in autumn, and under a grey winter sky, snow.
    @ViewBuilder
    private func falling(_ t: Double) -> some View {
        switch day.season {
        case .spring: drifting(t, count: 7, width: 3.4, height: 2.4, colors: [Color(red: 0.99, green: 0.8, blue: 0.84), Color(red: 0.95, green: 0.66, blue: 0.74)])
        case .autumn: drifting(t, count: 5, width: 4, height: 2.6, colors: [Color(red: 0.93, green: 0.55, blue: 0.25), Color(red: 0.84, green: 0.68, blue: 0.28)])
        case .winter: if !sunny { snow(t) }
        case .summer: EmptyView()
        }
    }

    /// Off the tree and away on the wind, turning over as they go.
    private func drifting(_ t: Double, count: Int, width: CGFloat, height: CGFloat, colors: [Color]) -> some View {
        ZStack {
            ForEach(0..<count, id: \.self) { index in
                let seconds: Double = 7 + 5 * CatRhythm.chance(index, 181)
                let p: Double = (t / seconds + CatRhythm.chance(index, 182)).truncatingRemainder(dividingBy: 1)
                let wander: Double = sin(p * 9 + Double(index)) * 5
                let x: Double = 34 - 92 * p + wander
                let y: Double = -4 + 62 * p + 22 * CatRhythm.chance(index, 183) - 20
                Ellipse()
                    .fill(colors[index % colors.count])
                    .frame(width: width, height: height)
                    .scaleEffect(y: 0.45 + 0.55 * abs(cos(p * 14 + Double(index))))
                    .rotationEffect(.degrees(p * 420 + Double(index) * 50))
                    .opacity(CatRhythm.hold(p, 0...0.08, 0.9...1))
                    .offset(x: x, y: y)
            }
        }
        .colorMultiply(tones.cast)
    }

    private func snow(_ t: Double) -> some View {
        ZStack {
            ForEach(0..<26, id: \.self) { index in
                let seconds: Double = 5 + 5 * CatRhythm.chance(index, 191)
                let p: Double = (t / seconds + CatRhythm.chance(index, 192)).truncatingRemainder(dividingBy: 1)
                let x: Double = (CatRhythm.chance(index, 193) - 0.5) * Double(Self.size.width) + sin(t * 0.8 + Double(index)) * 4
                let y: Double = (p - 0.5) * Double(Self.size.height + 8)
                let flake: CGFloat = 1.8 + 1.8 * CatRhythm.chance(index, 194)
                Circle()
                    .fill(Color.white.opacity(night ? 0.7 : 0.95))
                    .frame(width: flake, height: flake)
                    .offset(x: x, y: y)
            }
        }
    }

    /// Far off, over the hills: a burst every few seconds.
    private func fireworks(_ t: Double) -> some View {
        ZStack {
            ForEach(0..<3, id: \.self) { shell in
                let every = 4.2 + Double(shell) * 1.3
                if let p = CatRhythm.passing(t, every: every, lasting: 1.7, seed: 201 + shell) {
                    let burst = Int((t / every).rounded(.down)) * 3 + shell
                    let color = [Color(red: 1, green: 0.6, blue: 0.45), Color(red: 1, green: 0.85, blue: 0.5), Color(red: 0.6, green: 0.85, blue: 0.9)][burst % 3]
                    let reach = 20 * (1 - pow(1 - p, 3))
                    ZStack {
                        ForEach(0..<12, id: \.self) { spark in
                            let angle = Double(spark) / 12 * 2 * .pi
                            Circle()
                                .fill(color)
                                .frame(width: 2.4, height: 2.4)
                                .offset(x: cos(angle) * reach, y: sin(angle) * reach + 7 * p * p)
                        }
                    }
                    .opacity(1 - p * p)
                    .offset(x: (CatRhythm.chance(burst, 205) - 0.5) * 70, y: -16 - 22 * CatRhythm.chance(burst, 206))
                }
            }
        }
    }

    private func cloud(_ t: Double, seconds: Double, y: Double, width: CGFloat, seed: Double) -> some View {
        let along = (t / seconds + seed).truncatingRemainder(dividingBy: 1)
        return ZStack {
            Capsule().frame(width: width, height: width * 0.3)
            Circle().frame(width: width * 0.42).offset(x: -width * 0.1, y: -width * 0.13)
            Circle().frame(width: width * 0.3).offset(x: width * 0.17, y: -width * 0.08)
        }
        .foregroundStyle(day.weather == .rain && !night ? Color(red: 0.86, green: 0.89, blue: 0.92) : .white)
        // One cloud, not the puffs it is made of.
        .compositingGroup()
        .opacity(night ? 0.14 : day.part == .evening ? 0.35 : day.weather == .rain ? 0.55 : 0.85)
        .offset(x: (along - 0.5) * (Self.size.width + width * 1.4), y: y * Self.size.height)
    }

    /// Rain slanting past, and drops running down the glass.
    private func rain(_ t: Double) -> some View {
        let w = Self.size.width, h = Self.size.height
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
                    .offset(x: x * Self.size.width, y: y * Self.size.height)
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
                RoomCurtain(sway: sway).fill(tones.curtain).frame(width: 30)
                Spacer(minLength: 0)
                RoomCurtain(sway: -sway * 0.8).fill(tones.curtain).frame(width: 30).scaleEffect(x: -1)
            }
            Capsule().fill(tones.rod).frame(height: 5)
        }
        .padding(.horizontal, -15)
        .padding(.top, -10)
        .padding(.bottom, -6)
    }
}

/// One small tree: in flower, in leaf, in gold, or bare with snow on it.
private struct RoomTree: View {
    var season: CatSeason

    var body: some View {
        ZStack(alignment: .bottom) {
            Capsule().fill(Self.bark).frame(width: 3.6, height: 17)
            if season == .winter {
                ForEach([-38.0, -14, 16, 40], id: \.self) { lean in
                    Capsule().fill(Self.bark).frame(width: 1.8, height: 16)
                        .overlay(alignment: .top) { Capsule().fill(.white).frame(width: 3.4, height: 5) }
                        .rotationEffect(.degrees(lean), anchor: .bottom)
                        .offset(y: abs(lean) > 30 ? -10 : -14)
                }
            } else {
                ZStack {
                    ForEach(Self.crown.indices, id: \.self) { index in
                        let puff = Self.crown[index]
                        Circle().fill(index % 2 == 0 ? colors.0 : colors.1)
                            .frame(width: puff.size, height: puff.size)
                            .offset(x: puff.x, y: puff.y)
                    }
                }
                .offset(y: -12)
            }
        }
        .frame(width: 34, height: 40, alignment: .bottom)
    }

    private static let bark = Color(red: 0.45, green: 0.32, blue: 0.25)
    /// Where each puff of the crown sits, and how big it is.
    private static let crown: [(x: CGFloat, y: CGFloat, size: CGFloat)] = [(-7, -1, 14), (7, -2, 14), (0, -8, 17), (1, 1, 12)]

    private var colors: (Color, Color) {
        switch season {
        case .spring: (Color(red: 0.98, green: 0.77, blue: 0.82), Color(red: 0.94, green: 0.65, blue: 0.73))
        case .autumn: (Color(red: 0.92, green: 0.56, blue: 0.26), Color(red: 0.83, green: 0.42, blue: 0.21))
        default: (Color(red: 0.43, green: 0.6, blue: 0.32), Color(red: 0.34, green: 0.51, blue: 0.27))
        }
    }
}

/// Along the curtain rod on a festival: lanterns for the two kept by the
/// moon, a string of lights for the rest.
private struct RoomGarland: View {
    var festival: CatFestival
    var time: Double
    var lit: Bool

    private static let width: CGFloat = 132
    private static let sag: CGFloat = 9

    private var lanterns: Bool { festival == .lunarNewYear || festival == .midAutumn }

    private var colors: [Color] {
        switch festival {
        case .christmas: [Color(red: 0.86, green: 0.3, blue: 0.25), Color(red: 0.98, green: 0.8, blue: 0.38), Color(red: 0.4, green: 0.64, blue: 0.4)]
        case .halloween: [Color(red: 0.95, green: 0.58, blue: 0.2), Color(red: 0.55, green: 0.4, blue: 0.7)]
        case .lunarNewYear: [Color(red: 0.85, green: 0.25, blue: 0.2)]
        case .midAutumn: [Color(red: 0.98, green: 0.72, blue: 0.34), Color(red: 0.95, green: 0.58, blue: 0.36)]
        case .newYear, .anniversary: [Color(red: 0.36, green: 0.65, blue: 0.7), Color(red: 0.95, green: 0.55, blue: 0.42), Color(red: 0.98, green: 0.8, blue: 0.38)]
        }
    }

    var body: some View {
        let count = lanterns ? 3 : 7
        ZStack(alignment: .top) {
            GarlandString()
                .stroke(Color(red: 0.3, green: 0.22, blue: 0.18).opacity(0.7), lineWidth: 1)
                .frame(width: Self.width, height: Self.sag)
            ForEach(0..<count, id: \.self) { index in
                let along = (Double(index) + 0.5) / Double(count)
                let x: CGFloat = CGFloat(along - 0.5) * Self.width
                let y: CGFloat = Self.sag * CGFloat(4 * along * (1 - along))
                Group {
                    if lanterns { lantern(index) } else { bulb(index) }
                }
                .rotationEffect(.degrees(sin(time * 1.1 + Double(index) * 1.4) * 4), anchor: .top)
                .offset(x: x, y: y)
            }
        }
        .frame(width: Self.width)
    }

    private func bulb(_ index: Int) -> some View {
        // Each fades and comes back in its own time.
        let glow = 0.7 + 0.3 * sin(time * 1.9 + Double(index) * 2.1)
        let color = colors[index % colors.count]
        return VStack(spacing: -0.5) {
            Rectangle().fill(Color(red: 0.3, green: 0.3, blue: 0.28)).frame(width: 3, height: 2.5)
            Ellipse().fill(color).frame(width: 6.5, height: 8.5)
                .overlay { Ellipse().fill(.white.opacity(0.55)).frame(width: 2, height: 3).offset(x: -1, y: -1.5) }
        }
        .shadow(color: color.opacity(lit ? glow : 0.25 * glow), radius: lit ? 6 : 3)
    }

    private func lantern(_ index: Int) -> some View {
        let color = colors[index % colors.count]
        let gold = Color(red: 0.96, green: 0.78, blue: 0.38)
        return VStack(spacing: -0.5) {
            Rectangle().fill(gold).frame(width: 1, height: 3)
            Capsule().fill(gold).frame(width: 8, height: 2.5)
            Ellipse()
                .fill(color)
                .overlay { Ellipse().fill(RadialGradient(colors: [.white.opacity(lit ? 0.45 : 0.18), .white.opacity(0)], center: .center, startRadius: 0, endRadius: 9)) }
                .overlay {
                    HStack(spacing: 2.6) {
                        ForEach(0..<3, id: \.self) { _ in Capsule().fill(Color.black.opacity(0.12)).frame(width: 0.8) }
                    }
                    .padding(.vertical, 2)
                }
                .frame(width: 17, height: 14)
            Capsule().fill(gold).frame(width: 8, height: 2.5)
            Rectangle().fill(color).frame(width: 2, height: 6)
        }
        .shadow(color: color.opacity(lit ? 0.9 : 0), radius: 7)
    }
}

/// A string hanging between its two ends.
private struct GarlandString: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: rect.midX, y: rect.minY + rect.height * 2))
        return path
    }
}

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
