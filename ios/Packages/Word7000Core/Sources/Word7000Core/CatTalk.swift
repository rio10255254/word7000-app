import Foundation

/// Something true about the learner's own words, for the cat to bring up:
/// it has been paying attention.
public enum CatFact: Equatable, Sendable {
    /// Waiting for review, and missed this often.
    case slipping(word: String, times: Int)
    /// Used to slip, and has been known for a while now.
    case stuck(word: String)
    /// How many come back tomorrow.
    case tomorrow(Int)
    /// So many more words than yesterday.
    case moreThanYesterday(Int)
    /// A round number of days in a row, this close.
    case streakNear(days: Int, left: Int)

    static let slips = 3
    static let marks = [7, 14, 30, 50, 100, 150, 200, 300, 365, 500, 730, 1000]

    /// Everything there is to say today, at most one of each. Which word comes
    /// up changes from day to day.
    public static func now(words: [WordEntry], state: ProgressState, today: String) -> [CatFact] {
        var slipping: [(id: String, times: Int, order: Int)] = [], stuck: [String] = []
        var due = 0
        let tomorrow = DayMath.addDays(today, 1) ?? today
        for (order, word) in words.enumerated() {
            guard let progress = state.words[word.id], progress.status != .new else { continue }
            let times = max(progress.reviewCount, progress.lapses ?? 0)
            if progress.status == .review, times >= slips { slipping.append((word.id, times, order)) }
            if progress.status == .mastered, (progress.lapses ?? 0) >= 2, (progress.stage ?? 0) >= 2 { stuck.append(word.id) }
            if progress.dueDate == tomorrow { due += 1 }
        }
        func pick(_ count: Int, _ seed: String) -> Int {
            Int(SeededRandom.scramble(SeededRandom.hash("\(today)|\(seed)")) % UInt32(count))
        }
        var facts: [CatFact] = []
        slipping.sort { ($1.times, $0.order) < ($0.times, $1.order) }
        let worst = slipping.prefix(5)
        if !worst.isEmpty {
            let word = worst[pick(worst.count, "slipping")]
            facts.append(.slipping(word: word.id, times: word.times))
        }
        if !stuck.isEmpty { facts.append(.stuck(word: stuck[pick(stuck.count, "stuck")])) }
        if let mark = marks.first(where: { $0 > state.streak }), state.streak > 0, mark - state.streak <= 3 {
            facts.append(.streakNear(days: mark, left: mark - state.streak))
        }
        if let analytics = state.analytics, let yesterday = DayMath.addDays(today, -1) {
            let before = analytics.day(yesterday).goalActions, more = analytics.day(today).goalActions - before
            if before > 0, more >= 5 { facts.append(.moreThanYesterday(more)) }
        }
        if due > 0 { facts.append(.tomorrow(due)) }
        return facts
    }
}

/// Everything it has to say once before anything twice, and never the same
/// line two times running.
public struct CatTurns: Equatable, Sendable {
    private static let memory = 60
    private var said: [String] = []

    public init() {}

    /// The next of `lines`; `roll` is any number, and decides which.
    public mutating func next(of lines: [String], roll: Int) -> String? {
        guard !lines.isEmpty else { return nil }
        var fresh = lines.filter { !said.contains($0) }
        if fresh.isEmpty {
            let last = said.last
            said.removeAll { lines.contains($0) }
            fresh = lines.filter { $0 != last }
            if fresh.isEmpty { fresh = lines }
        }
        let line = fresh[Int(roll.magnitude % UInt(fresh.count))]
        said.removeAll { $0 == line }
        said.append(line)
        if said.count > Self.memory { said.removeFirst() }
        return line
    }
}
