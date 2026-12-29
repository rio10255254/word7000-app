import SwiftUI
import Word7000Core

/// WordCat Next: the plan the first launch made, to read and to change:
/// the exam and its date, words a day, what to get better at, which of
/// words and speaking comes first, where new words start, and a new level
/// test. Every change shows at once in the plan at the top.
struct LearningPlanView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var memory = CatMemory.shared
    @State private var retestOpen = false
    @State private var examDateOpen = false
    /// New words met over the next month, and by the exam, counted the way
    /// sessions are built (LearningEngine.projectedNewWords).
    @State private var monthNew: Int?
    @State private var examNew: Int?
    /// What a focus just picked suggests, offered once, applied only on a tap.
    @State private var suggestion: Suggestion?
    /// Bumped when a suggestion is applied, for the success haptic.
    @State private var applied = 0

    enum Suggestion: Equatable {
        case target(Int)
        case lead(Pillar)
    }

    private let dailyTargetOptions = [10, 20, 30, 50]

    private var profile: LearnerProfile { model.learnerProfile }
    private var english: Bool { model.studyMode == .english }
    private var exam: WelcomeExam? { profile.exam.flatMap(WelcomeExam.init(rawValue:)) }
    private var usesBuiltInWords: Bool { model.settings.activeBankId == WordBanks.coreBankId }

    /// The chapter new words come from now: the test's, or the one being read.
    private var startChapter: Int {
        model.placementStart ?? (model.readingChapter.map { $0 + 1 } ?? 1)
    }

    /// Counts the pace again: after a change to the goal or the start.
    private func project() {
        monthNew = model.projectedNewWords(days: 30)
        // From the start chapter on: the words studied already, then the new ones to come.
        examNew = memory.daysToExam.map { model.projectedNewWords(days: $0) + model.wordsStudied(fromChapter: startChapter) }
    }

    private func update(_ change: (inout LearnerProfile) -> Void) {
        var changed = profile
        change(&changed)
        withAnimation(reduceMotion ? nil : Motion.reveal) { model.saveLearnerProfile(changed) }
        model.scheduleSave()
    }

    var body: some View {
        Form {
            Group {
                Section { planCard }
                    .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                    .listRowBackground(Color.clear)
                // The exams are Taiwan's English exams: learners of English only.
                if english { examSection }
                dailySection
                focusSection
                startSection
            }
            .listRowBackground(StyledRowBackground())
        }
        .warmList()
        .sensoryFeedback(.success, trigger: applied) { _, _ in model.settings.hapticsEnabled ?? true }
        .onAppear(perform: project)
        .onChange(of: model.progress.dailyTarget) { _, _ in project() }
        .onChange(of: startChapter) { _, _ in project() }
        .onChange(of: memory.examDate) { _, _ in project() }
        .navigationTitle(L.t("我的學習計畫", "My learning plan"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $examDateOpen) {
            WarmDateSheet(title: L.t("考試日期", "Exam date"), date: Binding(
                get: { memory.examDate.flatMap(Self.date(from:)) ?? Date() },
                set: { memory.examDate = DayMath.today($0) }
            ))
        }
        .fullScreenCover(isPresented: $retestOpen) {
            WelcomeView(retest: true) { _, _, knownIds, learningIds, _ in
                model.applyPlacement(knownIds: knownIds, learningIds: learningIds)
                retestOpen = false
                model.saveNow()
            }
        }
    }

    // MARK: The plan

    private var planCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L.t("你的學習路線", "Your plan"))
                .font(.display(.title3, weight: .heavy))
                .foregroundStyle(Palette.ink)
            if usesBuiltInWords {
                row("book.fill", L.t("從第 \(startChapter) 章開始", "From chapter \(startChapter)"),
                    model.placementStart == nil ? L.t("還沒測過程度", "No level check yet") : nil)
            } else {
                row("books.vertical.fill", L.t("正在學「\(model.bankName)」", "Studying \(model.bankName)"),
                    L.t("換回 7000 單字才照章節走", "Chapters follow the 7000-word list"))
            }
            row("plus.circle.fill", L.t("每天 \(model.progress.dailyTarget) 個字", "\(model.progress.dailyTarget) words a day"),
                dailyDetail)
            row("pencil.line", english ? L.t("翻卡後拼 \(profile.spellChecks) 個、考 \(profile.examChecks) 題", "Then spell \(profile.spellChecks) and answer \(profile.examChecks)")
                                       : L.t("翻卡後寫 \(profile.spellChecks) 個、考 \(profile.examChecks) 題", "Then write \(profile.spellChecks) and answer \(profile.examChecks)"))
            row(model.settings.homeLead == .speaking ? "mic.fill" : "rectangle.on.rectangle.angled",
                model.settings.homeLead == .speaking ? L.t("每天先練口說", "Speaking first each day") : L.t("單字先，口說後", "Words first, then speaking"))
            if let days = memory.daysToExam, usesBuiltInWords, let examNew {
                let reach = PlacementTest.chaptersReached(from: startChapter, newWords: examNew,
                                                          levelSizes: PlacementTest.levelSizes(of: model.coreWords))
                row("graduationcap.fill", L.t("\(exam?.title ?? "考試")前讀到第 \(reach) 章", "Chapter \(reach) by the exam"),
                    L.t("還有 \(days) 天", "\(days) days left"))
                    .accessibilityIdentifier("plan-reach")
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { PremiumSurface(radius: 22) }
        .contentTransition(.numericText())
        .animation(reduceMotion ? nil : Motion.fill, value: model.progress.dailyTarget)
        .animation(reduceMotion ? nil : Motion.fill, value: examNew)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("plan-card")
    }

    /// Under the daily goal: how many of it are new words this month.
    private var dailyDetail: String? {
        guard let monthNew else { return nil }
        let perDay = max(1, (monthNew + 15) / 30)
        return L.t("約 \(perDay) 個新字，其餘複習", "About \(perDay) new, the rest reviews")
    }

    private func row(_ icon: String, _ title: String, _ detail: String? = nil) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.headline)
                .foregroundStyle(Palette.accentText)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).foregroundStyle(Palette.ink)
                if let detail { Text(detail).font(.subheadline).foregroundStyle(Palette.secondaryLabel) }
            }
        }
    }

    // MARK: Exam

    private var examSection: some View {
        Section {
            ChoiceRow(title: L.t("準備的考試", "Exam"), icon: "graduationcap.fill", tint: Palette.accent,
                      options: WelcomeExam.allCases.map { ChoiceOption(value: $0, title: $0.title, icon: $0.icon) },
                      selection: exam ?? WelcomeExam.none, equalWidths: false, identifier: "plan-exam") { choice in
                update { $0.exam = choice.rawValue }
                // The usual day of a school exam; an English test's day is
                // the learner's own to set below, so the old date goes.
                memory.examDate = choice.date(after: Date())
            }
            if (exam ?? .none) != .none {
                Button { examDateOpen = true } label: {
                    HStack {
                        SettingsLabel(L.t("考試日期", "Exam date"), icon: "calendar", tint: Palette.review)
                        Spacer(minLength: 8)
                        ValueChip(text: examDateLabel ?? L.t("選日期", "Pick a day"), icon: "calendar")
                    }
                }
                .accessibilityValue(examDateLabel ?? "")
                .accessibilityIdentifier("plan-exam-date")
            }
        } header: {
            Text(L.t("考試", "Exam"))
        }
    }

    /// "2027年1月16日", or nil before a day is set.
    private var examDateLabel: String? {
        memory.examDate.flatMap(Self.date(from:))?
            .formatted(Date.FormatStyle(date: .long, time: .omitted).locale(Locale(identifier: L.zh ? "zh_TW" : "en_US")))
    }

    private static func date(from day: String) -> Date? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return Calendar(identifier: .gregorian).date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    // MARK: Each day

    private var dailySection: some View {
        Section {
            ChoiceRow(title: L.dailyTargetTitle, icon: "target", tint: Palette.accent,
                      options: dailyTargetOptions.map { ChoiceOption(value: $0, title: L.t("\($0) 個", "\($0)")) },
                      selection: model.progress.dailyTarget, identifier: "plan-daily-target") { model.setDailyTarget($0) }
            ChoiceRow(title: L.t("每天先做", "Each day starts with"), icon: "arrow.right.circle.fill", tint: Palette.known,
                      options: [ChoiceOption(value: Pillar.words, title: L.t("先背單字", "Words first"), icon: "rectangle.on.rectangle.angled"),
                                ChoiceOption(value: Pillar.speaking, title: L.t("先練口說", "Speaking first"), icon: "mic.fill")],
                      selection: model.settings.homeLead ?? .words, identifier: "plan-lead") { model.settings.homeLead = $0 }
        } header: {
            Text(L.t("每一天", "Each day"))
        }
    }

    // MARK: What to get better at

    private static var focuses: [(focus: LearnerProfile.Focus, icon: String, title: String, detail: String)] { [
        (.vocabulary, "books.vertical.fill", L.t("單字量", "More words"), L.t("建議每天多背一點", "A bigger daily goal is suggested")),
        (.spelling, "pencil.line", L.t("拼字", "Writing"), L.t("翻卡後多抽幾個字拼", "More words to write after the cards")),
        (.exam, "checklist", L.t("考試題型", "Exam questions"), L.t("翻卡後多考幾題", "More questions after the cards")),
        (.speaking, "mic.fill", L.t("口說", "Speaking"), L.t("口說的比重高一點", "More weight on speaking")),
    ] }

    private var focusSection: some View {
        Section {
            ForEach(Self.focuses, id: \.focus) { item in
                let on = profile.focus.contains(item.focus)
                Button {
                    update { $0.toggle(item.focus) }
                    suggest(after: item.focus)
                } label: {
                    HStack(spacing: 12) {
                        SettingsLabel(item.title, icon: item.icon, tint: on ? Palette.accent : Palette.secondaryLabel)
                        Spacer(minLength: 8)
                        Image(systemName: on ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(on ? Palette.accentText : Palette.secondaryLabel)
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .contentShape(Rectangle())
                }
                // The press sinks and ticks: that tick is the row's one haptic.
                .buttonStyle(SoftPressStyle())
                .accessibilityValue(on ? L.t("已選", "Selected") : "")
                .accessibilityHint(item.detail)
                .accessibilityIdentifier("plan-focus-\(item.focus.rawValue)")
            }
            if let suggestion { suggestionRow(suggestion) }
        } header: {
            Text(L.t("想加強的（最多兩個）", "What to get better at (up to two)"))
        }
    }

    /// After a pick: what it suggests, when that differs from the plan now.
    private func suggest(after focus: LearnerProfile.Focus) {
        let picked = profile.focus.contains(focus)
        var next: Suggestion?
        switch focus {
        case .vocabulary:
            let wanted = profile.suggestedTarget
            if picked ? model.progress.dailyTarget < wanted : model.progress.dailyTarget > wanted { next = .target(wanted) }
        case .speaking:
            if profile.lead != (model.settings.homeLead ?? .words) { next = .lead(profile.lead) }
        case .spelling, .exam:
            next = nil
        }
        withAnimation(reduceMotion ? nil : Motion.reveal) { suggestion = next }
    }

    private func suggestionRow(_ suggestion: Suggestion) -> some View {
        let text: String
        switch suggestion {
        case .target(let count):
            text = L.t("建議每天 \(count) 個字（現在 \(model.progress.dailyTarget) 個）", "Suggested: \(count) words a day (now \(model.progress.dailyTarget))")
        case .lead(let lead):
            text = lead == .speaking ? L.t("建議每天先練口說", "Suggested: speaking first each day")
                                     : L.t("建議每天先背單字", "Suggested: words first each day")
        }
        return HStack(spacing: 10) {
            Image(systemName: "lightbulb.fill").foregroundStyle(Palette.reviewText)
            Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 6)
            Button(L.t("不用", "No")) {
                withAnimation(reduceMotion ? nil : Motion.reveal) { self.suggestion = nil }
            }
            .buttonStyle(.borderless)
            .foregroundStyle(Palette.secondaryLabel)
            .accessibilityIdentifier("plan-suggestion-dismiss")
            Button(L.t("套用", "Apply")) {
                switch suggestion {
                case .target(let count): model.setDailyTarget(count)
                case .lead(let lead): model.settings.homeLead = lead
                }
                model.scheduleSave()
                applied += 1
                withAnimation(reduceMotion ? nil : Motion.reveal) { self.suggestion = nil }
            }
            .buttonStyle(.borderless)
            .font(.subheadline.weight(.bold))
            .foregroundStyle(Palette.accentText)
            .accessibilityIdentifier("plan-suggestion-apply")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("plan-suggestion")
    }

    // MARK: Where new words start

    private var startSection: some View {
        Section {
            if usesBuiltInWords {
                HStack {
                    SettingsLabel(L.t("新字從第 \(startChapter) 章開始", "New words from chapter \(startChapter)"), icon: "book.fill", tint: Palette.chinese)
                    Spacer(minLength: 8)
                    WarmStepper(value: startChapter, range: 1...PlacementTest.topLevel) { chapter in
                        update {
                            $0.startChapter = min(PlacementTest.topLevel, max(1, chapter))
                        }
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L.t("新字從第 \(startChapter) 章開始", "New words from chapter \(startChapter)"))
                .accessibilityValue("\(startChapter)")
                .accessibilityAdjustableAction { direction in
                    let next = direction == .increment ? startChapter + 1 : startChapter - 1
                    update {
                        $0.startChapter = min(PlacementTest.topLevel, max(1, next))
                    }
                }
                .accessibilityIdentifier("plan-start-chapter")
            }
            Button { retestOpen = true } label: {
                SettingsLabel(L.t("重新測程度", "Take the level check again"), icon: "arrow.triangle.2.circlepath", tint: Palette.review)
            }
            .tint(.primary)
            .accessibilityIdentifier("plan-retest")
        } header: {
            Text(L.t("程度", "Level"))
        }
    }
}
