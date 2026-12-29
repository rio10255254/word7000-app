import Foundation
import UIKit
import Word7000Core

// WordCat Next: what the home page shows, from the rules in Word7000Core.
extension AppModel {
    /// Today's stage on the speaking path is cleared.
    var speakingDoneToday: Bool { speakingPath.clearedToday(today) }

    var homeShowsSpeaking: Bool { settings.homeShowsSpeaking ?? true }

    /// The classic layout: 2.0.2's Today, and the chapters in a tab of their
    /// own. The default; easy mode (today's path) is chosen. UI tests written
    /// for the path keep it unless they ask for classic.
    var classicLayout: Bool { settings.classicLayout ?? !AppRuntime.uiTesting }

    /// The classic layout without writing: no spelling step after the cards.
    var skipsWriting: Bool { classicLayout && settings.classicWritingOff == true }

    /// What the cat says on Today on the first day back; nil on any other day.
    var gentleGreeting: String? {
        if let welcomeBack { return welcomeBack.greeting }
        guard gentleToday else { return nil }
        return goalDone ? L.t("今天很夠了，好好休息。", "That's plenty for today. Rest well.")
            : L.t("今天有翻就很好了。", "You showed up today. That's what counts.")
    }

    func setClassicLayout(_ on: Bool) {
        settings.classicLayout = on
        settings.layoutChosen = true
        scheduleSave()
        Usage.log("classic_layout", on ? "on" : "off")
    }

    /// Which of the looks is really used, to know which ones to keep working on.
    var lookInUse: String {
        "\(classicLayout ? "classic" : "easy").\((settings.appStyle ?? .standard).rawValue).\(settings.theme.rawValue)"
    }

    func setWritingOff(_ off: Bool) {
        settings.classicWritingOff = off
        scheduleSave()
    }

    // MARK: Rounds outside today's words

    /// How the last round of each kind went, for its tile.
    var practiceLog: PracticeLog { settings.currentPracticeLog }

    func notePractice(_ kind: PracticeKind, right: Int? = nil, total: Int? = nil) {
        refreshToday()
        settings.currentPracticeLog.note(kind, right: right, total: total, today: today)
        scheduleSave()
    }

    /// The mock exam to go on with, if one was put down halfway.
    var unfinishedExam: MockExamSheet? {
        guard let sheet = settings.currentMockExam, sheet.canResume(bank: settings.activeBankId, today: today),
              sheet.wordIds.allSatisfy({ bank.index(of: $0) != nil }) else { return nil }
        return sheet
    }

    /// Puts the paper aside, or (nil) throws it away.
    func keepExam(_ sheet: MockExamSheet?) {
        settings.currentMockExam = sheet
        scheduleSave()
    }

    /// The rest of the round is without teasing: after a run of misses, or
    /// on the first day back.
    var isGentleNow: Bool { catManner.isGentle || gentleToday }

    /// The day's goal is met, or the round was a hard one: Done leads at the
    /// end of a round, and going over the misses is there for who wants it.
    var restsAfterRound: Bool { goalDone || catManner.isGentle }

    /// The next question comes by itself after a right answer. Not under
    /// VoiceOver, which would be cut off before it has read the answer out.
    var advancesByItself: Bool {
        AutoAdvance.enabled && (settings.advancesByItself ?? true) && !UIAccessibility.isVoiceOverRunning
    }

    /// The steps of the day: the words' cards, writing and quiz, and the
    /// speaking stage first or last (or not at all). The classic layout can
    /// leave writing out.
    var todayNodes: [TodayNode] {
        let words: [TodayNode] = skipsWriting ? [.cards, .quiz] : [.cards, .spell, .quiz]
        guard homeShowsSpeaking else { return words }
        return settings.homeLead == .speaking ? [.speaking] + words : words + [.speaking]
    }

    /// Whether a step of the day is done.
    func isDone(_ node: TodayNode) -> Bool {
        let routine = activeRoutine
        let routineDone = routine?.step == .done
        // A set shorter than the goal (the first after the welcome) leaves
        // today's words to do until the goal is met; a bank smaller than the
        // goal is done with one set.
        let enough = goalDone || (routineDone && wordsLeftForGoal == 0)
        let wordsDone = enough && (routine == nil || routineDone)
        switch node {
        case .cards: return wordsDone || routine?.step == .spell || routine?.step == .exam
        case .spell: return wordsDone || routine?.step == .exam
        case .quiz: return wordsDone
        case .speaking: return speakingDoneToday
        case .weekly, .mockExam, .chest: return false
        }
    }

    /// The step to do now; nil once all are done.
    /// The first day back opens with the warm-up, whichever pillar leads.
    var currentTodayNode: TodayNode? { welcomeBack != nil ? .cards : todayNodes.first { !isDone($0) } }

    /// The built-in words of one chapter (0-based), in list order.
    func chapterWordIds(_ chapter: Int) -> [String] {
        let groups = shelfChapters.map(\.group)
        guard groups.indices.contains(chapter) else { return [] }
        let group = groups[chapter]
        return coreWords.filter { $0.group == group }.map(\.id)
    }

    /// The pillar shown as the big card.
    var homeLead: Pillar {
        HomeLayout.lead(preferred: settings.homeLead ?? .words, wordsDone: goalDone,
                        speakingDone: speakingDoneToday, speakingShown: homeShowsSpeaking)
    }

    /// The learner chose which card to do first.
    func setHomeLead(_ pillar: Pillar) {
        settings.homeLead = pillar
        scheduleSave()
        Usage.log("home_lead", pillar.rawValue)
    }

    /// Monday to Sunday of this week, stamped where studied.
    var weekStamps: [WeekStamp] {
        WeekStamps.week(today: today, analytics: progress.analytics, coveredDay: progress.streakFreezeDate)
    }

    /// Streak protection is ready to cover a missed day: the cat's can is full.
    var catCanReady: Bool { streakProtectionReadyOn == nil }

    /// The built-in list as fourteen chapters, with the words mastered in each.
    var shelfChapters: [ShelfChapter] { MasteryShelf.chapters(words: coreWords, state: progress) }

    /// What the exam-style questions are called, after the exam the learner
    /// said they prepare for (學測 by default).
    var examStyleName: String {
        // Learners of Chinese prepare for no exam here: a plain fill-in-the-gap.
        if learnsChinese { return L.t("句子填空", "Fill the gap") }
        return switch settings.learnerProfile?.exam {
        case "tvee": L.t("統測題型", "Exam style")
        case "cap": L.t("會考題型", "Exam style")
        case "proficiency": L.t("檢定題型", "Test style")
        case "none": L.t("句子填空", "Fill the gap")
        default: L.t("學測題型", "Exam style")
        }
    }

    /// Words still to do today after the current set, for a set shorter than
    /// the goal (the first one after the welcome); 0 once the goal is met, or
    /// once every word the study range holds has been studied today (five
    /// favourites cannot make a goal of twenty).
    var wordsLeftForGoal: Int {
        guard !goalDone else { return 0 }
        let left = studyCandidates.lazy.filter { [today, progress] in progress.words[$0.id]?.lastStudied != today }.count
        return min(progress.dailyTarget - progress.studiedToday, left)
    }

    /// The chapter of the built-in words being read (0-based), from where
    /// the level test placed the learner; nil while another bank is studied.
    var readingChapter: Int? {
        guard settings.activeBankId == WordBanks.coreBankId else { return nil }
        return MasteryShelf.current(shelfChapters, from: placementStart)
    }

    /// The words a quiz outside today's routine asks about: the chosen bank's
    /// learned words, or for the weekly quiz everything studied this week.
    func examRoundIds(_ kind: ExamRoundKind, seed: String) -> [String] {
        refreshToday()
        let words = kind == .weekly ? vocabularyWords : scoped(bank.words)
        return ExamRound.pick(kind, words: words, state: progress, today: today, seed: seed, chinese: learnsChinese)
    }

    /// Words the quick quiz could ask now.
    var quickQuizWordCount: Int {
        ExamRound.available(.quick, words: bank.words, state: progress, today: today, chinese: learnsChinese)
    }

    /// Sunday's weekly quiz is waiting (in the language being learned).
    var weeklyQuizDue: Bool {
        if ProcessInfo.processInfo.arguments.contains("-uiTestingWeeklyQuiz") { return true }
        guard settings.weeklyQuizDoneOn != today else { return false }
        return ExamRound.weeklyDue(words: vocabularyWords, state: progress, today: today, chinese: learnsChinese)
    }

    /// A finished quiz outside the routine, for the usage numbers.
    func noteExamRound(_ kind: ExamRoundKind, asked: Int, right: Int) {
        if kind == .weekly {
            settings.weeklyQuizDoneOn = today
            scheduleSave()
        } else {
            notePractice(.quiz, right: right, total: asked)
        }
        Usage.log("exam_round", "\(kind.rawValue).\(asked).\(right)")
    }

    /// Whether today has words to use at the end of a speaking stage: a quick
    /// look, before the stage works out which.
    var studiedTodayForSpeaking: Bool {
        studyMode == .english && progress.words.values.contains { $0.status != .new && $0.lastStudied == today }
    }

    /// The words to offer at the end of a speaking stage: today's, those
    /// marked known in today's cards first. Learners of English.
    func todaysWordChoices() -> [String] {
        guard studyMode == .english else { return [] }
        refreshToday()
        let preferred = wordRoutine?.day == today ? (wordRoutine?.cardIds ?? []) : []
        // Words whose example has them in it, so the example can show how.
        let words = vocabularyWords.filter { Cloze.sentence(for: $0) != nil }
        return TodaysWordUse.pick(words: words, state: progress, today: today, preferred: preferred)
    }

    /// Today's word said in a sentence at the end of a speaking stage (or skipped).
    func recordTodaysWordUse(wordId: String?, used: Bool) {
        Usage.log("speaking_word_use", used ? "used" : "skipped")
        if used {
            recordSpeaking(completed: true)
            if let wordId { creditWordUse(wordId) }
        }
    }

    /// Today's words and speaking are both done and the stamp not shown yet.
    var dayCompleteDue: Bool {
        guard AppRuntime.dayComplete, goalDone, speakingDoneToday || !homeShowsSpeaking else { return false }
        return settings.dayCompleteShownOn != today
    }

    func noteDayCompleteShown() {
        settings.dayCompleteShownOn = today
        scheduleSave()
        Usage.log("day_complete", "\(progress.streak)")
    }
}
