import SwiftUI
import Word7000Core

// How the cat looks for how it is doing (CatLife, CatDay, CatBond in
// Word7000Core): its face, its body, and what it does now and then.

/// How the cat looks for how it is doing. `base` is the face it would have
/// on any other day.
struct CatLook: Equatable {
    var mood: Mascot.Mood
    var build = Mascot.Build()
    /// Lying down or busy: it does not wander off.
    var still = false
    /// What it does now and then, the way it is.
    var habits: [MascotAntic] = MascotAntic.habits

    init(_ moment: CatMoment, base: Mascot.Mood) {
        let life = moment.life
        let eating = life.bites > 0
        mood = base
        switch life.condition {
        case .hungry:
            mood = eating ? .happy : .encourage
            build.girth = eating ? 0.95 : 0.88
            habits = eating ? [.groom, .beg, .stretch] : [.beg, .beg, .beg, .groom]
        case .weak:
            mood = eating ? .happy : .weak
            build = Mascot.Build(slump: eating ? 0.45 : 0.75, girth: 0.92)
            habits = eating ? [.beg, .groom] : [.beg]
            still = true
        case .faint:
            mood = .faint
            build = Mascot.Build(slump: 1, girth: 0.92, blanket: true)
            habits = []
            still = true
        case .hibernating:
            mood = .sleepy
            build = Mascot.Build(slump: 0.85, blanket: true)
            habits = []
            still = true
        case .well:
            if life.isFull { build.girth = life.isStuffed ? 1.13 : 1.06 }
            if moment.atEase || moment.asleep {
                settle(into: moment.activity)
            } else if life.bites == 0, !life.ateCan {
                // Past its mealtime: first the eyes, then the paw.
                build.eyesBowl = true
                if moment.appetite == .hungry {
                    mood = .encourage
                    habits = [.beg, .beg, .groom]
                } else {
                    habits = [.beg, .groom, .stretch, .shake]
                }
            }
            // The better it knows you, the more of this.
            if !moment.asleep, !habits.isEmpty {
                if moment.bond.stage >= .friend { habits.append(.slowBlink) }
                if moment.bond.stage >= .close { habits.append(.nuzzle) }
                if moment.bond.stage >= .family { habits += [.slowBlink, .nuzzle] }
            }
        }
        build.collar = moment.collar
    }

    private mutating func settle(into activity: CatActivity) {
        switch activity {
        case .stretching:
            mood = .content
            habits = [.stretch, .stretch, .shake, .groom]
        case .watching:
            // Eyes open, on the window.
            mood = .idle
            habits = [.pounce, .groom, .chatter]
        case .sunbathing:
            mood = .content
            build.slump = 0.5
            habits = [.knead, .groom, .stretch]
            still = true
        case .listening:
            mood = .content
            build.slump = 0.4
            habits = [.groom, .knead, .nod]
            still = true
        case .playing:
            mood = .idle
            habits = [.pounce, .pounce, .pounce, .shake]
        case .reading:
            mood = .idle
            build.book = true
            habits = [.turnPage, .turnPage, .turnPage, .nod]
            still = true
        case .sleeping:
            mood = .sleepy
            build.slump = 0.55
            build.blanket = true
            habits = []
            still = true
        }
    }
}
