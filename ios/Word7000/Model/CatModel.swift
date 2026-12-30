import Foundation
import Word7000Core

// What the cat's rules in Word7000Core come to right now.

/// The hour and the day the cat lives by; screenshot tests set their own.
enum CatClock {
    private static func argument(_ name: String) -> String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let at = arguments.firstIndex(of: name), at + 1 < arguments.count else { return nil }
        return arguments[at + 1]
    }

    private static let fixedHour: Int? = argument("-uiTestingHour").flatMap(Int.init)
    /// An ordinary sunny day, unless a test asks for another.
    private static let fixedDate: String? = AppRuntime.uiTesting ? argument("-uiTestingCatDate") ?? "2026-02-16" : nil

    static var hour: Int { fixedHour ?? Calendar.current.component(.hour, from: Date()) }
    static var minute: Int { hour * 60 + (fixedHour == nil ? Calendar.current.component(.minute, from: Date()) : 0) }
    static func date(_ today: String) -> String { fixedDate ?? today }
    /// What comes by itself (a word, a present) waits to be asked for in tests.
    static func comes(_ name: String) -> Bool {
        !AppRuntime.uiTesting || ProcessInfo.processInfo.arguments.contains("-uiTestingCat\(name)")
    }
}

/// How the cat is at this moment: fed or not, the hour and the weather, how
/// well it knows the learner and what was practised today.
struct CatMoment: Equatable {
    var life = CatLife()
    var day = CatDay(part: .afternoon, activity: .sunbathing)
    var appetite = CatAppetite.content
    var asleep = false
    var bond = CatBond(days: 0)
    var practised = DailyLearningCounters()
    var collar: String?
    /// What lies about for it to chase.
    var toy: String?

    /// What it is up to, when nothing is the matter.
    var activity: CatActivity { asleep ? .sleeping : day.activity }
    /// Fed, or in no hurry to be.
    var atEase: Bool { life.condition == .well && (life.isFull || (life.bites == 0 && !life.ateCan && appetite == .content)) }
}

extension AppModel {
    /// Off in Settings, the cat has no bowl and is always well.
    var catGetsHungry: Bool { settings.catGetsHungry ?? true }
    var catLife: CatLife { CatLife.now(state: progress, today: today, getsHungry: catGetsHungry) }
    var catBond: CatBond { CatBond.now(state: progress) }
    var catPractised: DailyLearningCounters { progress.analytics?.day(today) ?? DailyLearningCounters() }

    /// What is on show in its room and round its neck.
    func catShows(_ bond: CatBond) -> [CatItem.Place: CatItem] { CatGoods.shown(state: progress, bond: bond) }

    var catMoment: CatMoment {
        let life = catLife, bond = catBond, practised = catPractised, shows = catShows(bond)
        let toy = shows[.rug].map(\.id).flatMap { CatGoods.toys.contains($0) ? $0 : nil }
        let hour = CatClock.hour
        return CatMoment(life: life,
                         day: CatDay.at(date: CatClock.date(today), hour: hour, practised: practised, hasToy: toy != nil),
                         // With no bowl there is nothing to beg for.
                         appetite: catGetsHungry ? life.appetite(minute: CatClock.minute, mealtime: settings.reminderMinute ?? 720) : .content,
                         asleep: life.isAsleep(hour: hour), bond: bond, practised: practised, collar: shows[.collar]?.id, toy: toy)
    }

    /// For the home screen widget.
    var catGlance: CatGlance {
        CatGlance(getsHungry: catGetsHungry, mealtime: settings.reminderMinute ?? 720, life: catLife)
    }

    // MARK: Presents

    /// What it has brought and nobody has seen yet.
    var catNewGifts: [CatItem] {
        guard CatClock.comes("Gifts") else { return [] }
        let seen = Set(settings.catGiftsSeen ?? [])
        return CatGoods.owned(state: progress, bond: catBond).filter { item in
            if case .gift = item.source { return !seen.contains(item.id) }
            return false
        }
    }

    /// The new ones that stand, or are about to stand, in its room.
    var catArrivals: [CatItem] {
        let bond = catBond, shows = catShows(bond)
        return catNewGifts.filter { shows[$0.place] == $0 || justBrought($0, bond) }
    }

    /// It puts out what it has just brought, even where something bought
    /// stood. Older presents, new only to this phone, stay as they were left.
    func putOutArrivals() {
        let bond = catBond, shows = catShows(bond)
        for item in catNewGifts where shows[item.place] != item && justBrought(item, bond) {
            guard let next = CatGoods.placing(item, in: item.place, progress, bond: bond) else { continue }
            keepCat(next)
        }
    }

    private func justBrought(_ item: CatItem, _ bond: CatBond) -> Bool {
        guard case .gift(let days) = item.source else { return false }
        return bond.days - days < 3
    }

    func noteGiftsSeen(_ items: [CatItem]) {
        guard !items.isEmpty else { return }
        settings.catGiftsSeen = (settings.catGiftsSeen ?? []) + items.map(\.id)
        scheduleSave()
        for item in items { Usage.log("cat_gift", item.id) }
    }

    // MARK: Its home

    /// Dried fish to spend.
    var catFish: Int { CatPurse.balance(progress) }
    /// What today's study has earned of it.
    var catFishToday: Int { CatPurse.earned(on: catPractised) }

    /// Enough for a first thing, and the learner has never been in to look.
    var catFishWaiting: Bool {
        CatClock.comes("Fish") && settings.catHomeSeen != true && CatPurse.canBuySomething(progress)
    }

    func noteCatHomeSeen() {
        guard settings.catHomeSeen != true else { return }
        settings.catHomeSeen = true
        scheduleSave()
    }

    /// Puts something of the cat's out in its place; nil leaves the place bare.
    func placeCatItem(_ item: CatItem?, in place: CatItem.Place) {
        guard let next = CatGoods.placing(item, in: place, progress, bond: catBond) else { return }
        keepCat(next)
        Usage.log("cat_place", item?.id ?? "bare_\(place.rawValue)")
    }

    /// Whether it could be paid for. What is bought goes on show at once.
    @discardableResult
    func buyCatItem(_ item: CatItem) -> Bool {
        guard let next = CatPurse.buying(item, progress) else { return false }
        keepCat(next)
        Usage.log("cat_buy", item.id)
        return true
    }

    // MARK: The word it brings

    /// A word the learner keeps missing, carried over by the cat: once a day
    /// at most, from someone who knows you, and never on a hard day.
    func catBringsWord() -> WordEntry? {
        guard CatClock.comes("Word"), CatWord.comes(on: today) || AppRuntime.uiTesting, settings.catWordDay != today,
              guideStep == nil, !gentleToday else { return nil }
        let moment = catMoment
        guard moment.life.condition == .well, !moment.asleep, moment.bond.stage >= .familiar || AppRuntime.uiTesting else { return nil }
        // Not one that waits in the cards under way.
        let waiting = Set(studySession.map { $0.isComplete ? [] : $0.cardIds } ?? [])
        let words = waiting.isEmpty ? bank.words : bank.words.filter { !waiting.contains($0.id) }
        return CatWord.pick(words: words, state: progress, today: today).flatMap { word(id: $0) }
    }

    /// The answer to it counts as any card does.
    func answerCatWord(_ wordId: String, known: Bool) {
        settings.catWordDay = today
        gradeWord(wordId, as: known ? .known : .review)
        Usage.log("cat_word", known ? "known" : "missed")
    }
}
