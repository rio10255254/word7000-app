import Foundation

/// How the cat looks at a glance, on the home screen widget.
public enum CatGuise: String, CaseIterable, Codable, Sendable {
    /// Up and about; fed; asleep; an eye on the bowl; a paw on it.
    case well, full, asleep, peckish, begging
    /// Days without a word (see `CatLife.Condition`).
    case hungry, weak, faint, hibernating

    public init(life: CatLife, hour: Int, appetite: CatAppetite) {
        self = switch life.condition {
        case .hungry: .hungry
        case .weak: .weak
        case .faint: .faint
        case .hibernating: .hibernating
        case .well where life.isAsleep(hour: hour): .asleep
        case .well where life.isFull: .full
        case .well: appetite == .hungry ? .begging : appetite == .peckish ? .peckish : .well
        }
    }
}

/// What the widget has to know of the cat beyond the day's counts.
public struct CatGlance: Codable, Equatable, Sendable {
    /// Off in Settings, it never goes hungry.
    public var getsHungry: Bool
    /// Minute of the day it expects its dinner.
    public var mealtime: Int
    /// Today, as the app last saw it: worked out from more than the counts.
    public var life: CatLife

    public init(getsHungry: Bool, mealtime: Int, life: CatLife) {
        self.getsHungry = getsHungry
        self.mealtime = min(1439, max(0, mealtime))
        self.life = life
    }

    /// The minutes at which it changes by itself, for a timeline.
    public var turns: [Int] {
        [0, 5 * 60, mealtime, min(mealtime + CatAppetite.patience, CatAppetite.latest), 22 * 60].filter { $0 < 1440 }
    }
}

extension HomeWidgetSnapshot {
    /// The cat on `day`, which may be later than the day it was written: left
    /// alone, it goes hungry without the app's help. Nil from an app that did
    /// not say.
    public func catPose(on day: String, minute: Int) -> CatGuise? {
        guard let cat else { return nil }
        let life = day <= date ? cat.life : CatLife.now(state: stored, today: day, getsHungry: cat.getsHungry)
        return CatGuise(life: life, hour: minute / 60,
                       appetite: cat.getsHungry ? life.appetite(minute: minute, mealtime: cat.mealtime) : .content)
    }
}
