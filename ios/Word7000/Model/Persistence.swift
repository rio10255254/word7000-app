import Foundation
import Word7000Core

/// Settings that are not part of learning progress.
struct AppSettings: Codable, Equatable, Sendable {
    var theme: AppearancePreference = .system
    var activeBankId: String = WordBanks.coreBankId
    var studyFilter = FilterSelection()
    var quizFilter = FilterSelection()
    var libraryFilter = FilterSelection()
    var quizQuestionCount = 10
    /// Identifies this device in per-device activity counters.
    var deviceSourceId = "ios-\(UUID().uuidString.prefix(8).lowercased())"
    /// Set once data from the previous (React Native) app has been imported.
    var migratedLegacyData = false
    // Added after 2.0.0 (27). New fields must be optional so settings saved
    // by an older build still decode.
    /// Whose data the local files hold (nil: not yet tied to an account).
    var localOwnerId: String?
    var localOwnerIsAnonymous: Bool?
    /// Once a permanent account was used here, Google sign-in no longer tries
    /// to link the guest identity.
    var permanentAccountUsed: Bool?
    /// nil means `.english`, the default.
    var studyMode: StudyMode?
    /// Lock screen study reminders; nil means on.
    var streakReminder: Bool?
    var reminderMinute: Int?
    var onboardingComplete: Bool?
    var hapticsEnabled: Bool?
    /// Study cards open with the answer already showing; nil means off.
    var studyAutoReveal: Bool?
    /// Learning Chinese: the pinyin shows on a card before its answer; nil means on.
    var studyShowPinyin: Bool?
    /// The note on where speaking answers go has been shown once.
    var coachPrivacySeen: Bool?
    /// WordCat Next: the tip to download the iPhone's natural voice was put
    /// away until this day (yyyy-MM-dd); nil means it shows while it helps.
    /// No longer read: the strip offering the iPhone's natural voice is gone.
    var voiceTipHiddenUntil: String?
    var speakingFilter: FilterSelection?
    var speakingActivity: SpeakingPractice.Activity?
    var savedBankFilters: [String: BankFilterSettings]?
    var speech: SpeechPreferences?
    /// Legacy device-wide history, consumed once before changing owners.
    var recentSpeakingIds: [String]?
    /// Local account copies, oldest first; guests never share an account's copy.
    var speakingHistoryByOwner: [String: [String]]?
    /// The speaking path (stages and their stars) of each owner and study
    /// mode, keyed `owner|mode` with the owner keyed as for speaking history.
    var speakingPathByOwner: [String: SpeakingPath.Progress]?
    /// Where a speaking stage was left halfway, keyed as the path; gone once
    /// the stage is finished.
    var speakingResumeByOwner: [String: SpeakingPath.Resume]?
    /// Speaking opens on word practice rather than the scenario path; nil means the path.
    var speakingWordsTab: Bool?
    /// The look of the whole app; nil means the default, the paper collage.
    var appStyle: AppStyle?
    /// The learner has chosen a style (in the one-time chooser or Settings).
    var stylePicked: Bool?
    /// The home-screen icon follows the style; nil means yes.
    var iconFollowsStyle: Bool?
    /// The cat suggests features one at a time (learners who started after it
    /// was added); what they have tried, and when each was first suggested.
    var guideActive: Bool?
    var guideTried: [String]?
    var guideOffered: [String: String]?
    /// The screens whose one-time tip the cat has given.
    var seenTips: [String]?
    /// Whether the cat has asked to send notifications (once).
    var pushAsked: Bool?
    /// The learner closed the new-learner checklist on Today.
    var guideHidden: Bool?
    /// Progress has been split between learning English and Chinese.
    var splitModeProgress: Bool?
    /// WordCat Next: which of words and speaking the learner wants first on
    /// the home page (nil: words).
    var homeLead: Pillar?
    /// WordCat Next: the speaking card on the home page (nil: shown).
    var homeShowsSpeaking: Bool?
    /// WordCat Next: the day today's stamp was last shown.
    var dayCompleteShownOn: String?
    /// WordCat Next: what the first launch learned about the learner (school,
    /// what they want to get better at, how well they spell), used to shape
    /// each day's checks. Only added to; an older build drops it.
    var learnerProfile: LearnerProfile?
    /// WordCat Next: sounds for answers and celebrations; nil means on.
    var soundEffectsEnabled: Bool?
    /// WordCat Next: the day the learner said "not now" to a daily reminder;
    /// the summary asks again a week later, not after every round.
    var reminderAskDeclinedOn: String?
    /// WordCat Next: the day the weekly quiz was last taken, so its note
    /// leaves Today once done.
    var weeklyQuizDoneOn: String?
    /// The classic layout (2.0.2's Today with its practice tiles, and the
    /// chapters as a tab of their own) or the easy mode (today's path); nil
    /// means classic, the default since 2.1.0 (4) (it meant the path before).
    var classicLayout: Bool?
    /// A new learner has picked classic or easy mode at the end of the first
    /// launch; nil means not asked (learners from before are not asked).
    var layoutChosen: Bool?
    /// In the classic layout: no writing (spelling) step after the cards and
    /// no writing tile; nil means writing stays.
    var classicWritingOff: Bool?
    /// The words the cat asked "how would you remember it?" about, and the
    /// day it did: once a day each at most.
    var memoAskedDay: String?
    var memoAskedIds: [String]?
    /// Silly Cat poking its head in now and then; nil means it does.
    var catPeeks: Bool?
    /// The cat has a bowl and goes hungry without words; nil means it does.
    var catGetsHungry: Bool?
    /// The day the cat last brought a word that was answered, and which of
    /// its presents have been seen, on this phone.
    var catWordDay: String?
    var catGiftsSeen: [String]?
    /// Its home has been looked into, where dried fish buy things.
    var catHomeSeen: Bool?
    /// The bowl has been explained, and its diary opened, once.
    var catIntroduced: Bool?
    var catDiaryRead: Bool?
    /// After a right answer the next question comes by itself; nil means yes.
    var advancesByItself: Bool?
    /// A mock exam put down halfway, and how the last round of each kind of
    /// practice went, keyed as the speaking path is.
    var mockExamByOwner: [String: MockExamSheet]?
    var practiceLogByOwner: [String: PracticeLog]?

    var speakingHistoryOwnerKey: String {
        Self.speakingHistoryKey(ownerId: localOwnerId, anonymous: localOwnerIsAnonymous)
    }

    private static func speakingHistoryKey(ownerId: String?, anonymous: Bool?) -> String {
        guard let ownerId else { return "guest" }
        return anonymous == true ? "guest:\(ownerId)" : "account:\(ownerId)"
    }

    var currentRecentSpeakingIds: [String] {
        speakingHistoryByOwner?[speakingHistoryOwnerKey] ?? []
    }

    mutating func migrateSpeakingHistory() {
        // A missing map means pre-isolation settings. Never seed later accounts
        // from the legacy list, even if that field reappears in an older backup.
        if speakingHistoryByOwner == nil {
            speakingHistoryByOwner = [speakingHistoryOwnerKey: Array((recentSpeakingIds ?? []).suffix(SpeakingPractice.recentLimit))]
        }
        recentSpeakingIds = nil
    }

    mutating func rememberSpeaking(_ wordId: String) {
        migrateSpeakingHistory()
        let key = speakingHistoryOwnerKey
        let history = SpeakingPractice.remembering(wordId, in: currentRecentSpeakingIds)
        speakingHistoryByOwner?[key] = history
    }

    mutating func setLocalOwner(_ ownerId: String?, anonymous: Bool) {
        migrateSpeakingHistory()
        // A local-only guest becomes an identified guest once. Move, never
        // copy, that history so later anonymous accounts start independently.
        if localOwnerId == nil, ownerId != nil, anonymous,
           let pending = speakingHistoryByOwner?.removeValue(forKey: "guest") {
            let key = Self.speakingHistoryKey(ownerId: ownerId, anonymous: true)
            let history = pending.reduce(speakingHistoryByOwner?[key] ?? []) {
                SpeakingPractice.remembering($1, in: $0)
            }
            speakingHistoryByOwner?[key] = history
            moveSpeakingPath(from: "guest", to: key)
        }
        // Linking preserves the same learner; signing into a different ID
        // must leave the anonymous history with its original owner.
        if let ownerId, localOwnerId == ownerId, localOwnerIsAnonymous == true, !anonymous {
            let guestKey = speakingHistoryOwnerKey
            if let pending = speakingHistoryByOwner?.removeValue(forKey: guestKey) {
                let key = Self.speakingHistoryKey(ownerId: ownerId, anonymous: false)
                let history = ((speakingHistoryByOwner?[key] ?? []) + pending).reduce([String]()) {
                    SpeakingPractice.remembering($1, in: $0)
                }
                speakingHistoryByOwner?[key] = history
            }
            moveSpeakingPath(from: guestKey, to: Self.speakingHistoryKey(ownerId: ownerId, anonymous: false))
        }
        localOwnerId = ownerId
        localOwnerIsAnonymous = anonymous
    }

    mutating func forgetSpeakingHistory(ownerId: String, anonymous: Bool) {
        migrateSpeakingHistory()
        let owner = Self.speakingHistoryKey(ownerId: ownerId, anonymous: anonymous)
        speakingHistoryByOwner?.removeValue(forKey: owner)
        for mode in [StudyMode.english, .chinese] {
            speakingPathByOwner?.removeValue(forKey: Self.speakingPathKey(owner: owner, mode: mode))
            speakingResumeByOwner?.removeValue(forKey: Self.speakingPathKey(owner: owner, mode: mode))
            mockExamByOwner?.removeValue(forKey: Self.speakingPathKey(owner: owner, mode: mode))
            practiceLogByOwner?.removeValue(forKey: Self.speakingPathKey(owner: owner, mode: mode))
        }
    }

    /// The mock exam this learner put down halfway in the current study mode.
    var currentMockExam: MockExamSheet? {
        get { mockExamByOwner?[currentOwnerModeKey] }
        set {
            guard newValue != nil || mockExamByOwner?[currentOwnerModeKey] != nil else { return }
            var sheets = mockExamByOwner ?? [:]
            sheets[currentOwnerModeKey] = newValue
            mockExamByOwner = sheets
        }
    }

    /// How this learner's last rounds went in the current study mode.
    var currentPracticeLog: PracticeLog {
        get { practiceLogByOwner?[currentOwnerModeKey] ?? PracticeLog() }
        set {
            var logs = practiceLogByOwner ?? [:]
            logs[currentOwnerModeKey] = newValue
            practiceLogByOwner = logs
        }
    }

    private var currentOwnerModeKey: String {
        Self.speakingPathKey(owner: speakingHistoryOwnerKey, mode: studyMode ?? .english)
    }

    static func speakingPathKey(owner: String, mode: StudyMode) -> String { "\(owner)|\(mode.rawValue)" }

    var currentSpeakingPath: SpeakingPath.Progress {
        speakingPathByOwner?[Self.speakingPathKey(owner: speakingHistoryOwnerKey, mode: studyMode ?? .english)] ?? SpeakingPath.Progress()
    }

    /// The stage this learner left halfway in the current study mode.
    var currentSpeakingResume: SpeakingPath.Resume? {
        get { speakingResumeByOwner?[Self.speakingPathKey(owner: speakingHistoryOwnerKey, mode: studyMode ?? .english)] }
        set {
            let key = Self.speakingPathKey(owner: speakingHistoryOwnerKey, mode: studyMode ?? .english)
            guard newValue != nil || speakingResumeByOwner?[key] != nil else { return }
            var places = speakingResumeByOwner ?? [:]
            places[key] = newValue
            speakingResumeByOwner = places
        }
    }

    /// `stage` is the path stage's key; nil for word practice.
    mutating func clearSpeakingStage(_ stage: String?, stars: Int, today: String) {
        let key = Self.speakingPathKey(owner: speakingHistoryOwnerKey, mode: studyMode ?? .english)
        var paths = speakingPathByOwner ?? [:]
        paths[key] = currentSpeakingPath.clearing(stage, stars: stars, today: today)
        speakingPathByOwner = paths
    }

    /// The same learner under a new owner key keeps the path walked further,
    /// in each study mode; a path is never copied to another learner.
    private mutating func moveSpeakingPath(from old: String, to new: String) {
        for mode in [StudyMode.english, .chinese] {
            // The stage they were in the middle of goes with them.
            if let place = speakingResumeByOwner?.removeValue(forKey: Self.speakingPathKey(owner: old, mode: mode)) {
                speakingResumeByOwner?[Self.speakingPathKey(owner: new, mode: mode)] = place
            }
            if let sheet = mockExamByOwner?.removeValue(forKey: Self.speakingPathKey(owner: old, mode: mode)) {
                mockExamByOwner?[Self.speakingPathKey(owner: new, mode: mode)] = sheet
            }
            if let log = practiceLogByOwner?.removeValue(forKey: Self.speakingPathKey(owner: old, mode: mode)) {
                practiceLogByOwner?[Self.speakingPathKey(owner: new, mode: mode)] = log
            }
            guard let moved = speakingPathByOwner?.removeValue(forKey: Self.speakingPathKey(owner: old, mode: mode)) else { continue }
            let key = Self.speakingPathKey(owner: new, mode: mode)
            if (speakingPathByOwner?[key]?.cleared ?? -1) < moved.cleared { speakingPathByOwner?[key] = moved }
        }
    }
}

struct BankFilterSettings: Codable, Equatable, Sendable {
    var study = FilterSelection()
    var quiz = FilterSelection()
    var library = FilterSelection()
    var speaking = FilterSelection()
}

struct FilterSelection: Codable, Equatable, Hashable, Sendable {
    var status: LibraryFilter = .all
    var level = "all"
    var initial = "all"
    var sort: LibrarySort = .alphabetical

    var isActive: Bool { status != .all || level != "all" || initial != "all" }

    /// The chosen levels, in the bank's order; empty for all of them.
    var levels: [String] {
        guard level != "all" else { return [] }
        return level.split(separator: ",").map(String.init)
    }

    /// Ticks or unticks a level; none left means every level.
    mutating func toggleLevel(_ group: String, order: [String]) {
        var chosen = Set(levels)
        if chosen.contains(group) { chosen.remove(group) } else { chosen.insert(group) }
        let sorted = order.filter(chosen.contains) + chosen.subtracting(order).sorted()
        level = sorted.isEmpty || sorted.count == order.count ? "all" : sorted.joined(separator: ",")
    }

    var options: LibraryFilterOptions {
        LibraryFilterOptions(initial: initial, level: level, sort: sort)
    }
}

/// Small JSON documents in Application Support. Each is written atomically,
/// so a crash mid-write can never leave a half-written file behind.
struct AppSnapshot: Codable, Sendable {
    var progress: ProgressState
    var customSets: CustomSetState
    var settings: AppSettings
    var studySession: StudySession?
    var sessionDay: String?
    /// WordCat Next (3.x) only; a 2.x build ignores and drops it.
    var wordRoutine: WordRoutine? = nil
    /// WordCat Next: whether the saved session is today's set (not a round
    /// of chosen words). Optional: older snapshots lack it.
    var sessionIsDaySet: Bool? = nil
}

struct Persistence: Sendable {
    let directory: URL
    let store: LearningFileStore

    init(directory: URL) {
        self.directory = directory
        self.store = LearningFileStore(directory: directory)
    }

    static let live: Persistence = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return Persistence(directory: base.appendingPathComponent("Word7000", isDirectory: true))
    }()

    func load<T: Decodable>(_ type: T.Type, from name: String) -> T? {
        try? store.load(type, from: name)
    }

    @discardableResult
    func save<T: Encodable>(_ value: T, to name: String) -> Bool {
        do {
            try store.save(value, to: name)
            return true
        } catch {
            return false
        }
    }
}
