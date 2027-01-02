#if DEBUG
import SwiftUI
import WidgetKit
import Word7000Core

/// The cat's movements frame by frame, to look over (CatFramesTests):
/// `-uiTestingCatFrames groom` lays out one habit from start to end,
/// `room-watching` a stretch of time in its room, `use-post` one of its things
/// in use, `seasons` and `festivals` the year at its window.
struct CatFrames: View {
    static let asked: String? = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let at = arguments.firstIndex(of: "-uiTestingCatFrames"), at + 1 < arguments.count else { return nil }
        return arguments[at + 1]
    }()

    var name: String
    /// Any moment will do; from 18 seconds on, the bird comes and goes.
    private static let start = 820_000_000.0

    var body: some View {
        ZStack {
            Color(red: 0.93, green: 0.88, blue: 0.79).ignoresSafeArea()
            if name.hasPrefix("use-") { uses } else if name == "seasons" { seasons } else if name == "festivals" { festivals } else if name == "goods" { goods }
            else if name.hasPrefix("room-") { rooms } else if name.hasPrefix("film-") { film } else if name.hasPrefix("widget") { widgets } else { cats }
        }
        .accessibilityElement(children: name == "goods" ? .contain : .ignore)
        .accessibilityLabel("WordCat")
        .accessibilityIdentifier("cat-frames")
        .environment(\.colorScheme, .light)
        .statusBarHidden(true)
    }

    // MARK: Habits

    private var antic: MascotAntic? {
        MascotAntic.allCases.first { "\($0)" == name }
    }

    private static func moment(_ life: CatLife, _ activity: CatActivity, _ weather: CatDay.Weather = .sunny,
                               part: CatDay.Part? = nil, collar: String? = nil) -> CatMoment {
        let hour: CatDay.Part = switch activity {
        case .stretching: .morning
        case .watching, .playing: .noon
        case .sunbathing, .listening: .afternoon
        case .reading: .evening
        case .sleeping: .night
        }
        return CatMoment(life: life, day: CatDay(part: part ?? hour, weather: activity == .listening ? .rain : weather, activity: activity),
                         asleep: activity == .sleeping, collar: collar)
    }

    private var look: CatLook {
        var life = CatLife(words: 20)
        var activity = CatActivity.stretching
        switch name {
        case "beg": life = CatLife(condition: .hungry)
        case "turnPage", "nod": activity = .reading
        case "knead": activity = .sunbathing
        case "peek", "asleep": activity = .sleeping
        case "chatter", "pounce", "awake", "slowBlink", "card": activity = .watching
        case "nuzzle": activity = .playing
        case "weak": life = CatLife(condition: .weak)
        case "faint": life = CatLife(condition: .faint)
        default: break
        }
        var look = CatLook(Self.moment(life, activity, collar: ["nuzzle", "slowBlink", "card", "knead", "weak"].contains(name) ? CatGoods.bell.id : nil), base: .smug)
        look.build.card = name == "card"
        return look
    }

    private var cats: some View {
        let count = 32
        let seconds = antic?.duration ?? 8
        let look = look
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 4), spacing: 0) {
            ForEach(0..<count, id: \.self) { index in
                let at = Self.start + seconds * (Double(index) + 0.5) / Double(count)
                ZStack(alignment: .bottomLeading) {
                    Mascot(build: look.build, mood: name == "groom" || name == "scratch" ? .smug : look.mood, size: 62,
                           antic: antic, anticStart: Self.start, frozenAt: at)
                        .offset(x: 28)
                    CatBowl(fraction: name == "beg" || name == "weak" || name == "faint" ? 0 : 0.6, width: 27)
                        .offset(x: 0, y: -3)
                }
                .frame(width: 98, height: 92, alignment: .bottomLeading)
            }
        }
    }

    // MARK: The room

    /// `film-watching-0`, then 1 and 2: 27 frames each, 12 a second.
    private var film: some View {
        let parts = name.split(separator: "-").map(String.init)
        let activity = CatActivity(rawValue: parts[1]) ?? .watching
        let part = Int(parts.last ?? "") ?? 0
        let begin = Self.start + 18
        let antic: MascotAntic? = switch activity {
        case .watching: .chatter
        case .reading: .turnPage
        case .sunbathing: .knead
        case .stretching: .stretch
        case .playing: .pounce
        case .listening: .groom
        case .sleeping: nil
        }
        return LazyVGrid(columns: Array(repeating: GridItem(.fixed(130), spacing: 2), count: 3), spacing: 2) {
            ForEach(0..<27, id: \.self) { index in
                CatRoom(moment: Self.moment(CatLife(words: 20), activity, collar: CatGoods.bell.id), dream: "serendipity", items: CatGoods.gifts,
                        frozenAt: begin + Double(part * 27 + index) / 12,
                        frozenAct: antic.map { ($0, begin + 1.5) })
                    .frame(width: 350)
                    .scaleEffect(130.0 / 350)
                    .frame(width: 130, height: 87)
            }
        }
    }

    private func small(_ room: CatRoom, _ width: CGFloat) -> some View {
        room.frame(width: 350)
            .scaleEffect(width / 350)
            .frame(width: width, height: width * 236 / 350)
    }

    /// `use-post`: the cat going over to it, using it, and back.
    private var uses: some View {
        let item = CatGoods.all.first { "use-\($0.id)" == name } ?? CatGoods.yarn
        let seconds = item.thing?.use.duration ?? 3
        let begin = Self.start + 20
        return LazyVGrid(columns: Array(repeating: GridItem(.fixed(130), spacing: 2), count: 3), spacing: 2) {
            ForEach(0..<27, id: \.self) { index in
                small(CatRoom(moment: Self.moment(CatLife(words: 20), .sunbathing), items: CatGoods.gifts.filter { $0.place != item.place } + [item],
                              frozenAt: begin + seconds * (Double(index) + 0.5) / 27, frozenUse: CatUse(item: item, start: begin)), 130)
            }
        }
    }

    private func year(_ days: [CatDay]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(194), spacing: 4), count: 2), spacing: 4) {
            ForEach(days.indices, id: \.self) { index in
                small(CatRoom(moment: CatMoment(life: CatLife(words: 20), day: days[index]), items: index % 2 == 0 ? CatGoods.gifts : CatGoods.forFish,
                              frozenAt: Self.start + 31.2 + Double(index) * 7), 194)
                    .environment(\.catWear, CatWear(hat: days[index].festival?.hat))
            }
        }
    }

    private var seasons: some View {
        year(CatSeason.allCases.flatMap { season in
            [CatDay(part: .noon, season: season, activity: .stretching), CatDay(part: .afternoon, weather: .cloudy, season: season, activity: .watching),
             CatDay(part: .night, season: season, activity: .watching)]
        })
    }

    private var festivals: some View {
        let all: [(CatFestival, CatSeason)] = [(.newYear, .winter), (.lunarNewYear, .winter), (.midAutumn, .autumn), (.halloween, .autumn), (.christmas, .winter),
                                               (.anniversary(years: 1), .spring)]
        return year(all.flatMap { festival, season in
            [CatDay(part: .noon, season: season, festival: festival, activity: .stretching), CatDay(part: .night, season: season, festival: festival, activity: .watching)]
        })
    }

    /// Everything there is to have, as it stands on the shelf. What has no
    /// entry in `CatThings` shows up as a failure in CatFramesTests.
    private var goods: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 20) {
            ForEach(CatGoods.all) { item in
                VStack {
                    CatItemPicture(item: item)
                    Text(item.thing?.name ?? "MISSING").font(.headline)
                }
            }
        }
        .overlay(alignment: .bottom) {
            Text(CatGoods.all.allSatisfy { $0.thing != nil && !($0.thing?.remarks.isEmpty ?? true) } ? "complete" : "missing")
                .offset(y: 40)
                .accessibilityIdentifier("cat-goods")
        }
    }

    /// `widget` and `widget-dark`: the home screen widget through the days,
    /// with the pictures the app draws for it.
    private var widgets: some View {
        let store = HomeWidgetStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("cat-frames"))
        var pictures: [CatGuise: Data] = [:]
        for pose in CatGuise.allCases { pictures[pose] = CatPictures.draw(pose, collar: CatGoods.bell.id)?.pngData() }
        store.saveCatPictures(pictures, key: "frames")
        let today = "2026-02-16"
        /// Days on from the last study, the hour, and what was done today.
        func entry(_ days: Int, _ hour: Int, studied: Int = 0) -> TodayEntry {
            let progress = ProgressState(dailyTarget: 20, streak: 12, studiedToday: studied, dailyProgressDate: today,
                                         lastStudyDate: studied > 0 ? today : DayMath.addDays(today, -1), streakFreezeDate: DayMath.addDays(today, -2))
            var snapshot = HomeWidgetSnapshot.sample
            snapshot.date = today
            snapshot.studiedToday = studied
            snapshot.streak = 12
            snapshot.lastStudyDate = progress.lastStudyDate
            snapshot.streakFreezeDate = progress.streakFreezeDate
            snapshot.cat = CatGlance(getsHungry: true, mealtime: 720, life: CatLife.now(state: progress, today: today))
            let day = DayMath.addDays(today, days) ?? today
            let date = Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: Date()) ?? Date()
            return TodayEntry(date: date, day: day, snapshot: snapshot, pictures: store)
        }
        let entries = [entry(0, 9), entry(0, 13), entry(0, 19), entry(0, 14, studied: 7), entry(0, 14, studied: 22), entry(0, 23, studied: 22),
                       entry(1, 14), entry(3, 14), entry(8, 14), entry(40, 14)]
        return VStack(spacing: 10) {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(120), spacing: 6), count: 3), spacing: 6) {
                ForEach(entries.indices, id: \.self) { index in
                    TodayWidgetView(entry: entries[index], shownAs: .systemSmall)
                        .padding(16)
                        .frame(width: 158, height: 158)
                        .background { WidgetBackground() }
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .scaleEffect(120.0 / 158)
                        .frame(width: 120, height: 120)
                }
            }
            ForEach([3, 6], id: \.self) { index in
                TodayWidgetView(entry: entries[index], shownAs: .systemMedium)
                    .padding(16)
                    .frame(width: 338, height: 158)
                    .background { WidgetBackground() }
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            }
        }
        .environment(\.colorScheme, name.hasSuffix("dark") ? .dark : .light)
    }

    /// `room-watching`, three moments of it: bare, with what it brings later
    /// on, and with what fish buy, in the rain (or, at night, under cloud).
    private var rooms: some View {
        let activity = CatActivity.allCases.first { name.hasSuffix($0.rawValue) }
        let life = activity == nil ? CatLife(condition: name.hasSuffix("weak") ? .weak : .hungry) : CatLife(words: 20)
        return VStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { index in
                let owns = index > 0 || activity == .playing
                let goods = index == 2 ? CatGoods.forFish : CatGoods.gifts
                CatRoom(moment: Self.moment(life, activity ?? .sunbathing, index == 2 ? (name.hasSuffix("watching") ? .cloudy : .rain) : .sunny,
                                            collar: owns ? goods.last?.id : nil),
                        dream: "serendipity", items: owns ? goods : [], frozenAt: Self.start + 18 + [0.5, 7.2, 9.6][index])
                    .padding(.horizontal, 20)
            }
        }
    }
}
#endif
