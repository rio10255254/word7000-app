import Foundation

/// How well the cat knows the learner: the days they have practised, ever.
/// It only grows. A missed day costs nothing, and nothing can buy it.
public struct CatBond: Equatable, Sendable {
    public enum Stage: Int, CaseIterable, Comparable, Sendable {
        case stranger, familiar, friend, close, family

        public var days: Int { [0, 3, 14, 30, 100][rawValue] }

        public static func < (a: Stage, b: Stage) -> Bool { a.rawValue < b.rawValue }
    }

    public var days: Int
    public var stage: Stage { Stage.allCases.last { days >= $0.days } ?? .stranger }

    public init(days: Int) { self.days = max(0, days) }

    public static func now(state: ProgressState) -> CatBond {
        // Streaks from before the daily counts are days together too.
        CatBond(days: max(counted(state.analytics), state.analytics?.bestStreak ?? 0, state.streak))
    }

    /// Days with any practice in the daily counts.
    static func counted(_ analytics: LearningAnalyticsState?) -> Int {
        (analytics?.days ?? [:]).values.reduce(0) { $0 + ($1.values.contains { $0.practiceActions > 0 } ? 1 : 0) }
    }
}

// MARK: What it owns

/// Something in the cat's room, or on the cat. Only ever for show: how the
/// cat feels and how anything is learned is never for sale.
public struct CatItem: Identifiable, Equatable, Sendable {
    /// One thing shows in each place at a time.
    public enum Place: String, CaseIterable, Sendable { case sill, rug, corner, wall, collar }

    public enum Source: Equatable, Sendable {
        /// The cat brings it, after so many days together.
        case gift(days: Int)
        /// Dried fish, earned by studying.
        case fish(price: Int)
        /// Bought in the App Store.
        case product(String)
    }

    public var id: String
    public var place: Place
    public var source: Source

    public init(id: String, place: Place, source: Source) {
        self.id = id
        self.place = place
        self.source = source
    }
}

/// What there is to have: in each place one present and one thing for fish.
/// More can be added to this list; the ids are stored, so one is never used
/// for something else.
public enum CatGoods {
    public static let leaf = CatItem(id: "leaf", place: .sill, source: .gift(days: 3))
    public static let yarn = CatItem(id: "yarn", place: .rug, source: .gift(days: 14))
    public static let grass = CatItem(id: "grass", place: .corner, source: .gift(days: 30))
    public static let photo = CatItem(id: "photo", place: .wall, source: .gift(days: 60))
    public static let bell = CatItem(id: "bell", place: .collar, source: .gift(days: 100))

    public static let cactus = CatItem(id: "cactus", place: .sill, source: .fish(price: 25))
    public static let mouse = CatItem(id: "mouse", place: .rug, source: .fish(price: 35))
    public static let post = CatItem(id: "post", place: .corner, source: .fish(price: 80))
    public static let painting = CatItem(id: "painting", place: .wall, source: .fish(price: 50))
    public static let bow = CatItem(id: "bow", place: .collar, source: .fish(price: 60))

    public static let gifts = [leaf, yarn, grass, photo, bell]
    public static let forFish = [cactus, mouse, post, painting, bow]
    public static let all = gifts + forFish

    /// The things in rows, each place its own column: what comes first in
    /// each place in the first row, and so on. Nil where there is no more.
    public static func shelves(_ goods: [CatItem] = all) -> [[CatItem?]] {
        let columns = CatItem.Place.allCases.map { place in goods.filter { $0.place == place } }
        return (0..<(columns.map(\.count).max() ?? 0)).map { row in columns.map { row < $0.count ? $0[row] : nil } }
    }

    /// Things to chase about the floor.
    public static let toys: Set<String> = [yarn.id, mouse.id]

    public static func owned(state: ProgressState, bond: CatBond, products: Set<String> = [], goods: [CatItem] = all) -> [CatItem] {
        goods.filter { item in
            switch item.source {
            case .gift(let days): bond.days >= days
            case .fish: state.cat?.bought?[item.id] != nil
            case .product(let product): products.contains(product)
            }
        }
    }

    /// What is on show: in each place what the learner put there, or the
    /// latest thing that belongs there.
    public static func shown(state: ProgressState, bond: CatBond, products: Set<String> = [], goods: [CatItem] = all) -> [CatItem.Place: CatItem] {
        var shown: [CatItem.Place: CatItem] = [:]
        for item in owned(state: state, bond: bond, products: products, goods: goods) {
            if let choice = state.cat?.placed?[item.place.rawValue] {
                if choice.item == item.id { shown[item.place] = item }
            } else {
                shown[item.place] = item
            }
        }
        return shown
    }

    /// The learner's progress with `item` put out in its place, or with the
    /// place left bare. Only what is theirs can be put out.
    public static func placing(_ item: CatItem?, in place: CatItem.Place, _ state: ProgressState, bond: CatBond,
                               products: Set<String> = [], goods: [CatItem] = all, at now: String = DayMath.timestamp()) -> ProgressState? {
        if let item {
            guard item.place == place, owned(state: state, bond: bond, products: products, goods: goods).contains(item) else { return nil }
        }
        return state.catPlaced(item?.id ?? "", in: place, at: now)
    }

    /// The next thing it will bring, and in how many days together.
    public static func nextGift(bond: CatBond) -> (item: CatItem, days: Int)? {
        all.compactMap { item -> (item: CatItem, days: Int)? in
            guard case .gift(let days) = item.source, days > bond.days else { return nil }
            return (item, days - bond.days)
        }.min { $0.days < $1.days }
    }
}

/// What has been bought for the cat and where it was put. Kept in the synced
/// progress. Added in 2.1.4: an older build drops it when it saves, and any
/// device that still has it puts it back at the next sync.
public struct CatKeeping: Codable, Equatable, Sendable {
    public struct Purchase: Codable, Equatable, Sendable {
        public var price: Int
        public var at: String

        public init(price: Int, at: String) {
            self.price = price
            self.at = at
        }
    }

    public struct Choice: Codable, Equatable, Sendable {
        /// Empty: the place is left bare.
        public var item: String
        public var updatedAt: String

        public init(item: String, updatedAt: String) {
            self.item = item
            self.updatedAt = updatedAt
        }
    }

    public var bought: [String: Purchase]?
    public var placed: [String: Choice]?

    public init(bought: [String: Purchase]? = nil, placed: [String: Choice]? = nil) {
        self.bought = bought
        self.placed = placed
    }

    /// Everything bought anywhere is kept, at the price first paid; each
    /// place holds what was last put there.
    static func merge(_ copies: [CatKeeping?]) -> CatKeeping? {
        let copies = copies.compactMap { $0 }
        guard !copies.isEmpty else { return nil }
        var bought: [String: Purchase] = [:], placed: [String: Choice] = [:]
        for copy in copies {
            bought.merge(copy.bought ?? [:]) { ($0.at, $0.price) <= ($1.at, $1.price) ? $0 : $1 }
            placed.merge(copy.placed ?? [:]) { ($0.updatedAt, $0.item) >= ($1.updatedAt, $1.item) ? $0 : $1 }
        }
        return CatKeeping(bought: bought.isEmpty ? nil : bought, placed: placed.isEmpty ? nil : placed)
    }
}

/// Dried fish: a few for each day of study, worked out from the daily counts
/// rather than stored, so every day since the first is paid for, two devices
/// never count one twice, and it cannot be lost. What was spent is in
/// `CatKeeping`.
public enum CatPurse {
    /// The most one day earns: enough for showing up and doing the work, and
    /// nothing for grinding.
    public static let dailyMost = 5

    /// One for each ten words or answers, up to three; one for speaking; one
    /// for a quiz. Any practice at all earns one.
    public static func earned(on day: DailyLearningCounters) -> Int {
        guard day.practiceActions > 0 else { return 0 }
        let fish = min(3, day.goalActions / 10) + (day.speakingCompleted > 0 ? 1 : 0)
            + (day.quizCorrect + day.quizWrong >= CatDay.quizDay ? 1 : 0)
        return max(1, min(dailyMost, fish))
    }

    public static func earned(_ analytics: LearningAnalyticsState?) -> Int {
        guard let analytics else { return 0 }
        return analytics.days.keys.reduce(0) { $0 + earned(on: analytics.day($1)) }
    }

    /// Bought on two phones out of touch, two things may cost more than there
    /// was: both are kept, and the purse is empty until it is made up.
    public static func balance(_ state: ProgressState) -> Int {
        max(0, earned(state.analytics) - (state.cat?.bought ?? [:]).values.reduce(0) { $0 + $1.price })
    }

    /// The learner's progress with `item` bought; nil if it is not sold for
    /// fish, already theirs, or too dear.
    public static func buying(_ item: CatItem, _ state: ProgressState, at now: String = DayMath.timestamp()) -> ProgressState? {
        guard case .fish(let price) = item.source, state.cat?.bought?[item.id] == nil, balance(state) >= price else { return nil }
        // What was just bought is what goes on show.
        var next = state.catPlaced(item.id, in: item.place, at: now)
        var bought = next.cat?.bought ?? [:]
        bought[item.id] = .init(price: price, at: now)
        next.cat?.bought = bought
        return next
    }

    /// There is something it does not have yet, and fish enough for it.
    public static func canBuySomething(_ state: ProgressState, goods: [CatItem] = CatGoods.all) -> Bool {
        let prices = goods.compactMap { item -> Int? in
            guard case .fish(let price) = item.source, state.cat?.bought?[item.id] == nil else { return nil }
            return price
        }
        return prices.min().map { balance(state) >= $0 } ?? false
    }
}

private extension ProgressState {
    func catPlaced(_ id: String, in place: CatItem.Place, at now: String) -> ProgressState {
        var next = self
        var keeping = next.cat ?? CatKeeping()
        keeping.placed = (keeping.placed ?? [:]).merging([place.rawValue: .init(item: id, updatedAt: now)]) { _, new in new }
        next.cat = keeping
        return next
    }
}
