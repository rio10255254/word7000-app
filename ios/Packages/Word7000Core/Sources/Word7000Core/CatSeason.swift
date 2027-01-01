import Foundation

/// The time of year outside the cat's window.
public enum CatSeason: String, CaseIterable, Sendable {
    case spring, summer, autumn, winter

    public init(date: String) {
        self = switch CatCalendar.month(date) {
        case 3...5: .spring
        case 6...8: .summer
        case 9...11: .autumn
        default: .winter
        }
    }
}

/// A day the cat dresses up for. Worked out from the date (and the first day
/// of study), like everything else about its day.
public enum CatFestival: Equatable, Sendable {
    case newYear, lunarNewYear, midAutumn, halloween, christmas
    /// So many years since the first day of study.
    case anniversary(years: Int)

    public var name: String {
        switch self {
        case .newYear: "newYear"
        case .lunarNewYear: "lunarNewYear"
        case .midAutumn: "midAutumn"
        case .halloween: "halloween"
        case .christmas: "christmas"
        case .anniversary: "anniversary"
        }
    }

    /// The first day of each lunar year, and the night of the full moon in
    /// autumn. Written out: the calendar built into the system puts some of
    /// these a day off (the new moon of 2027 comes four minutes before
    /// midnight), and everyone is to see the same.
    static let lunarNewYears = ["2026-02-17", "2027-02-06", "2028-01-26", "2029-02-13", "2030-02-03", "2031-01-23",
                                "2032-02-11", "2033-01-31", "2034-02-19", "2035-02-08", "2036-01-28"]
    static let midAutumns: Set<String> = ["2026-09-25", "2027-09-15", "2028-10-03", "2029-09-22", "2030-09-12", "2031-10-01",
                                          "2032-09-19", "2033-09-08", "2034-09-27", "2035-09-16", "2036-10-04"]

    /// The day the two of you met comes before any other.
    public static func on(_ date: String, firstDay: String? = nil) -> CatFestival? {
        if let years = anniversary(date, firstDay: firstDay) { return .anniversary(years: years) }
        if midAutumns.contains(date) { return .midAutumn }
        if let day = DayMath.dayNumber(date) {
            // From the eve to the fifth day.
            for first in lunarNewYears {
                if let start = DayMath.dayNumber(first), (-1...4).contains(day - start) { return .lunarNewYear }
            }
        }
        switch CatCalendar.monthDay(date) {
        case "12-31", "01-01": return .newYear
        case "10-31": return .halloween
        case "12-24", "12-25": return .christmas
        default: return nil
        }
    }

    private static func anniversary(_ date: String, firstDay: String?) -> Int? {
        guard let firstDay, firstDay < date, let from = CatCalendar.year(firstDay), let to = CatCalendar.year(date), to > from else { return nil }
        var day = CatCalendar.monthDay(firstDay)
        // Met on a leap day: kept on the last of February in other years.
        if day == "02-29", DayMath.dayNumber("\(to)-02-29") == nil { day = "02-28" }
        return CatCalendar.monthDay(date) == day ? to - from : nil
    }
}

/// The parts of a `YYYY-MM-DD` date.
enum CatCalendar {
    static func year(_ date: String) -> Int? { Int(date.prefix(4)) }
    static func month(_ date: String) -> Int { Int(date.dropFirst(5).prefix(2)) ?? 1 }
    static func monthDay(_ date: String) -> String { String(date.dropFirst(5)) }
}
