import SwiftUI
import UIKit
import VisionKit
import Word7000Core

/// Photograph (or paste) a vocabulary sheet, check what was read, and save it
/// as a word bank. The meaning saved is the one printed on the paper.
struct ScanView: View {
    @Environment(AppModel.self) private var model
    @Environment(PlusModel.self) private var plus
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var onStudy: () -> Void

    enum Phase: Equatable {
        case choose
        case loadingPhoto
        case reading
        case review
        case saved(count: Int, name: String)
    }

    struct Row: Identifiable, Equatable {
        let id: String
        var include = true
        var word: String
        var partOfSpeech: String
        var meaning: String
        /// What was read before it was matched to a dictionary word.
        var originalWord: String?
        var suggestedWord: String?
        var needsReview = false
        /// The page gave a part of speech (or the row is typed by hand). A
        /// scanned row without one shows no empty "Part" box.
        var showsPart = true
    }

    enum Target: Hashable {
        case new
        case existing(String)
    }

    @State private var phase: Phase = .choose
    @State private var rows: [Row] = []
    /// The row sliding aside to show it can be deleted.
    @State private var slidRow: Row.ID?
    @State private var pasted = (ProcessInfo.processInfo.arguments.contains("-uiTestingReset")
        || ProcessInfo.processInfo.arguments.contains("-uiTestingScanText"))
        ? ProcessInfo.processInfo.environment["WORD7000_SCAN_TEST_TEXT"] ?? "" : ""
    @State private var photoLibraryOpen = false
    /// Who is reading the page now, for the line under the scan.
    @State private var readingBy: SmartScan.Reader = .device
    @State private var pendingPhotos: [NSItemProvider] = []
    @State private var scanTask: Task<Void, Never>?
    @State private var cameraOpen = false
    @State private var documentScannerOpen = false
    @State private var suggester: WordSuggester?
    @State private var meanings: ScanDictionary?
    @State private var message: String?
    @State private var sourcePreviews: [UIImage] = []
    @State private var previewOpen = false
    @State private var pageCount = 0
    @State private var target: Target = .new
    /// The paywall, shown over the scanner when the allowance runs out here.
    @State private var paywall: PaywallReason?
    @State private var askCloud = false
    @State private var afterCloudAnswer: (() -> Void)?
    /// ✕ or Scan again with words read but not saved: asked once, then done.
    @State private var confirmingDiscard = false
    @State private var afterDiscard: (() -> Void)?
    @State private var newBankName = WordBanks.defaultScanBankName(chineseMode: L.mode == .chinese)

    private var destinationBanks: [CustomVocabSet] { model.customSets.sets }

    private var selectedRows: [Row] { rows.filter(\.include) }

    private var importPlan: ScanImportPlan {
        let existing: [WordEntry]
        if case let .existing(id) = target, let set = model.customSets.sets.first(where: { $0.id == id }) {
            existing = model.words(of: set)
        } else { existing = [] }
        return ScanImportPlan(rows: selectedRows.map {
            ReviewedScanWord(meaningZh: $0.meaning, partOfSpeech: $0.partOfSpeech, word: $0.word)
        }, existing: existing)
    }

    var body: some View {
        NavigationStack {
            Group {
                switch phase {
                case .choose: chooser.transition(.opacity)
                case .loadingPhoto:
                    ScanWorkingView(symbol: "photo.on.rectangle", text: S.loadingPhoto, sweeps: false)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .accessibilityIdentifier("scan-loading-photo")
                        .transition(.opacity)
                case .reading:
                    ScanWorkingView(symbol: "doc.text.viewfinder", text: S.readingLine(by: readingBy), sweeps: true)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .transition(.opacity)
                case .review: review.transition(.opacity)
                case let .saved(count, name): saved(count: count, name: name).transition(.opacity)
                }
            }
            .animation(reduceMotion ? nil : Motion.reveal, value: phase)
            .background { AmbientBackground() }
            .sensoryFeedback(.success, trigger: phase) { _, new in
                if case .saved = new { return model.settings.hapticsEnabled ?? true }
                return false
            }
            // The page has been read: a nod when words were found, a nudge when none were.
            .sensoryFeedback(trigger: phase) { (_: Phase, new: Phase) -> SensoryFeedback? in
                guard new == .review, model.settings.hapticsEnabled ?? true else { return nil }
                return rows.isEmpty ? .warning : .success
            }
            .soundEffect(trigger: phase) { (_: Phase, new: Phase) -> SoundEffect? in
                if case let .saved(count, _) = new, count > 0 { return .complete }
                return nil
            }
            .sensoryFeedback(.error, trigger: message) { _, new in new != nil && (model.settings.hapticsEnabled ?? true) }
            .navigationTitle(S.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    // A full screen closes with ✕, as every round does.
                    Button { discard { dismiss() } } label: { Image(systemName: "xmark") }
                        .accessibilityLabel(L.close)
                        .accessibilityIdentifier("scan-close")
                }
                if phase == .review {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(S.rescan) { discard { phase = .choose; rows = [] } }
                            .accessibilityIdentifier("scan-rescan")
                    }
                }
            }
        }
        .sheet(isPresented: $photoLibraryOpen, onDismiss: loadSelectedPhoto) {
            PhotoLibraryPicker { providers in
                pendingPhotos = providers
                photoLibraryOpen = false
            }
            .ignoresSafeArea()
        }
        .sheet(item: $paywall) { reason in PaywallView(reason: reason) }
        .cloudConsentAlert(isPresented: $askCloud) {
            let action = afterCloudAnswer
            afterCloudAnswer = nil
            action?()
        }
        .warmConfirm(isPresented: $confirmingDiscard,
                     title: L.t("這些單字還沒存", "These words aren't saved yet"),
                     message: L.t("離開後，這次讀到的 \(foundCount) 個單字不會保留。",
                                  foundCount == 1 ? "The word read this time will be lost." : "The \(foundCount) words read this time will be lost."),
                     confirmTitle: L.t("不存了", "Discard"), destructive: true, confirmIdentifier: "scan-discard-confirm",
                     cancelTitle: L.t("回去存", "Keep checking"), mood: .thinking) {
            afterDiscard?()
            afterDiscard = nil
        }
        .sheet(isPresented: $previewOpen) {
            NavigationStack {
                TabView {
                    ForEach(sourcePreviews.indices, id: \.self) { index in
                        ScanSourcePreview(image: sourcePreviews[index]).tag(index)
                    }
                }
                .tabViewStyle(.page)
                .background(Color.black)
                .navigationTitle(L.t("原始頁面", "Source pages"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L.closeSheet) { previewOpen = false } } }
            }
        }
        .fullScreenCover(isPresented: $cameraOpen) {
            CameraPicker { image in startReading([image]) }
                .ignoresSafeArea()
        }
        .fullScreenCover(isPresented: $documentScannerOpen) {
            DocumentScanner { scan in
                scanTask?.cancel()
                scanTask = Task { await readPages(count: scan.pageCount) { scan.imageOfPage(at: $0) } }
            }
                .ignoresSafeArea()
        }
        .onDisappear { scanTask?.cancel() }
        .onChange(of: model.customSets.sets.map(\.id)) { _, ids in
            if case let .existing(id) = target, !ids.contains(id) { target = .new }
        }
        .catTip(.scan)
    }

    // MARK: Choose a source

    private var chooser: some View {
        ScrollView {
            VStack(spacing: 20) {
                HStack(alignment: .center, spacing: 10) {
                    Mascot(mood: .idle, size: 46)
                    Text(S.intro)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                tools
                if case .trial = plus.access {
                    Label(P.scansLeft(plus.policy.trialScansLeft), systemImage: "sparkles")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(plus.policy.trialScansLeft <= 1 ? Palette.reviewText : Palette.accentText)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background((plus.policy.trialScansLeft <= 1 ? Palette.review : Palette.accent).opacity(0.12), in: Capsule())
                        .contentTransition(.numericText())
                }
                if let message {
                    Label {
                        Text(message)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").popIn(delay: 0.1)
                    }
                    .font(.subheadline)
                    .foregroundStyle(Palette.reviewText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("scan-message")
                }
                ScanNotepad(text: $pasted, askCloud: {
                    afterCloudAnswer = nil
                    askCloud = true
                }, read: { text in
                    pasted = text
                    sourcePreviews = []
                    pageCount = 0
                    let lines = ScanParser.lines(fromPlainText: text)
                    showReview(ScanGrounding.respelled(ScanParser.parsePage(lines), pageWords: ScanParser.latinWords(in: lines),
                                                       dictionary: meaningDictionary()))
                })
                .padding(.top, 4)
            }
            .padding(Metrics.gutter)
            .padding(.bottom, 12)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    /// The scanner and the photo pile, side by side (stacked at large text).
    @ViewBuilder
    private var tools: some View {
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 14)) : AnyLayout(HStackLayout(spacing: 14))
        layout {
            if DocumentScanner.isAvailable {
                ScanToolCard(title: S.scanTitle, paper: .graph, tilt: -0.8,
                             identifier: "scan-document", action: { allowScan { documentScannerOpen = true } }) {
                    ScannerArt()
                }
            } else if CameraPicker.isAvailable {
                ScanToolCard(title: S.takePhoto, paper: .graph, tilt: -0.8,
                             identifier: "scan-camera", action: { allowScan { cameraOpen = true } }) {
                    ScannerArt()
                }
            }
            ScanToolCard(title: S.choosePhoto, paper: .peach, tilt: 0.7,
                         identifier: "scan-choose-photo", action: { allowScan { photoLibraryOpen = true } }) {
                PhotoPileArt()
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Every read counts against the trial allowance, so check before each one.
    private func allowScan(_ action: @escaping () -> Void) {
        switch plus.decide(.scan) {
        case .allowed:
            // Ask about the online AI before the camera opens, not halfway through reading.
            if IntelligenceSettings.shared.scanAllowed, CloudAssistant.shared.needsConsent || CloudAssistant.shared.needsPhotoConsent {
                afterCloudAnswer = action
                askCloud = true
            } else {
                action()
            }
        case .needsPlus: paywall = .locked(.scan)
        case .trialLimitReached: paywall = .trialScansUsed
        }
    }

    private func read(_ images: [UIImage]) async {
        await readPages(count: images.count) { images[$0] }
    }

    private func readPages(count: Int, imageAt: (Int) -> UIImage) async {
        guard count > 0 else { return }
        guard plus.decide(.scan) == .allowed else {
            phase = .choose
            allowScan {}
            return
        }
        message = nil
        readingBy = SmartScan.reader
        phase = .reading
        sourcePreviews = []
        pageCount = count
        do {
            var found: [ScannedWordCandidate] = []
            var seen: [String: [ReviewedScanWord]] = [:]
            for index in 0..<count {
                try Task.checkCancellation()
                let image = imageAt(index)
                if index < 8, let thumbnail = await thumbnail(image) { sourcePreviews.append(thumbnail) }
                let candidates = try await TextRecognizer.candidates(in: [image], suggester: dictionary(), dictionary: meaningDictionary())
                for var candidate in candidates {
                    let key = ScanImportPlan.wordKey(candidate.word)
                    guard !(seen[key] ?? []).contains(where: { ScanImportPlan.sameEntry($0, candidate.reviewedWord) }) else { continue }
                    seen[key, default: []].append(candidate.reviewedWord)
                    candidate.key = "page\(index)-\(candidate.key)"
                    found.append(candidate)
                }
            }
            try Task.checkCancellation()
            showReview(found)
            if !found.isEmpty { plus.noteScanUsed() }
        } catch is CancellationError {
            return
        } catch {
            message = S.readFailed
            phase = .choose
        }
    }

    private func thumbnail(_ image: UIImage) async -> UIImage? {
        await withCheckedContinuation { continuation in
            image.prepareThumbnail(of: CGSize(width: 1200, height: 1600)) { result in
                continuation.resume(returning: result)
            }
        }
    }

    /// Leaves the words just read, asking first when there are any to lose.
    private func discard(_ action: @escaping () -> Void) {
        guard phase == .review, foundCount > 0 else { action(); return }
        afterDiscard = action
        confirmingDiscard = true
    }

    private func startReading(_ images: [UIImage]) {
        scanTask?.cancel()
        scanTask = Task { await read(images) }
    }

    private func loadSelectedPhoto() {
        guard let provider = pendingPhotos.first else { return }
        pendingPhotos = []
        scanTask?.cancel()
        message = nil
        phase = .loadingPhoto
        scanTask = Task {
            do {
                let image = try await ScanPhotoLoader.image(from: provider)
                await read([image])
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                message = S.photoLoadFailed
                phase = .choose
            }
        }
    }

    /// English spellings for suggestions. A scanned row's word is English in
    /// both modes; learning Chinese, the built-in list's words are English
    /// glosses ("I; me"), so the English list is used instead.
    private func dictionary() -> WordSuggester {
        if let suggester { return suggester }
        let words = model.studyMode == .chinese ? model.englishCoreWords : model.vocabularyWords
        let built = WordSuggester(words: words.map(\.word))
        suggester = built
        return built
    }

    /// The English list's meanings, to tell "daring" from "during" by the
    /// meaning printed beside it.
    private func meaningDictionary() -> ScanDictionary {
        if let meanings { return meanings }
        let built = ScanDictionary(words: model.englishCoreWords)
        meanings = built
        return built
    }

    private func showReview(_ candidates: [ScannedWordCandidate]) {
        let suggester = dictionary()
        rows = candidates.enumerated().map { index, candidate in
            Row(id: "\(candidate.key)-r\(index)", include: !candidate.needsReview, word: candidate.word, partOfSpeech: candidate.partOfSpeech, meaning: candidate.meaningZh,
                originalWord: candidate.originalWord, suggestedWord: candidate.suggestedWord ?? suggester.correction(for: candidate.word),
                needsReview: candidate.needsReview, showsPart: !candidate.partOfSpeech.trimmed.isEmpty)
        }
        target = .new
        phase = .review
    }

    // MARK: Review

    /// Rows with a word in them: a blank row added by hand is not a word found.
    private var foundCount: Int { rows.filter { !$0.word.trimmed.isEmpty }.count }

    /// The first word slides aside and back, twice at most in all.
    private func showSwipeToDelete() async {
        guard AppRuntime.demos, !reduceMotion, !voiceOver, !model.hintLearned(.swipeDelete) else { return }
        try? await Task.sleep(for: .milliseconds(1200))
        guard !Task.isCancelled, let first = rows.first?.id else { return }
        model.noteHintShown(.swipeDelete, limit: 2)
        withAnimation(.smooth(duration: 0.7)) { slidRow = first }
        try? await Task.sleep(for: AppRuntime.demoHold(1100))
        withAnimation(.smooth(duration: 0.7)) { slidRow = nil }
    }

    private var review: some View {
        let plan = importPlan
        let count = plan.additions.count
        let decisions = Dictionary(uniqueKeysWithValues: zip(selectedRows.map(\.id), plan.dispositions))
        return Form {
            if !sourcePreviews.isEmpty {
                Section {
                    Button { previewOpen = true } label: {
                        Label(L.t("對照原始頁面", "Compare with source"), systemImage: "doc.text.magnifyingglass")
                    }
                    .accessibilityIdentifier("scan-source-preview")
                    .listRowBackground(StyledRowBackground())
                    if pageCount > sourcePreviews.count {
                        Text(L.t("已辨識全部 \(pageCount) 頁，預覽顯示前 \(sourcePreviews.count) 頁。", "All \(pageCount) pages were read. Preview shows the first \(sourcePreviews.count)."))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
            Section {
                if rows.isEmpty {
                    Text(S.noneFound).foregroundStyle(.secondary)
                }
                ForEach($rows) { $row in
                    HStack(alignment: .top, spacing: 12) {
                        Button {
                            withAnimation(reduceMotion ? nil : Motion.pop) { row.include.toggle() }
                        } label: {
                            Image(systemName: row.include ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(row.include ? Palette.accentText : Palette.secondaryLabel)
                                .contentTransition(.symbolEffect(.replace))
                                .symbolEffect(.bounce, value: reduceMotion ? false : row.include)
                        }
                        .buttonStyle(.plain)
                        .sensoryFeedback(.selection, trigger: row.include) { _, _ in model.settings.hapticsEnabled ?? true }
                        .padding(.top, 4)
                        VStack(alignment: .leading, spacing: 6) {
                            if let decision = decisions[row.id] { importStatus(decision, id: row.id) }
                            if row.needsReview {
                                Label(L.t("相近拼字，請對照原圖後勾選", "Similar readings: compare with the source before selecting"), systemImage: "exclamationmark.circle")
                                    .font(.subheadline).foregroundStyle(Palette.reviewText)
                            }
                            entryFields($row)
                            if row.id.contains("-ai-") {
                                Label(S.organizedByAI, systemImage: "sparkles")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            if let original = row.originalWord {
                                Button {
                                    withAnimation(reduceMotion ? nil : Motion.reveal) {
                                        row.word = original
                                        row.originalWord = nil
                                    }
                                } label: {
                                    Label(S.corrected(original), systemImage: "wand.and.stars")
                                        .font(.subheadline)
                                        .foregroundStyle(Palette.reviewText)
                                }
                                .buttonStyle(SoftPressStyle())
                            }
                            if let suggestion = row.suggestedWord, suggestion != row.word {
                                Button {
                                    withAnimation(reduceMotion ? nil : Motion.reveal) {
                                        row.originalWord = row.word
                                        row.word = suggestion
                                        row.suggestedWord = nil
                                    }
                                } label: {
                                    Label(L.t("改用建議拼字「\(suggestion)」", "Use suggested spelling: \(suggestion)"), systemImage: "text.badge.checkmark")
                                        .font(.subheadline)
                                }
                                .buttonStyle(.borderless)
                                .accessibilityIdentifier("scan-suggestion-\(row.id)")
                            }
                        }
                    }
                    .opacity(row.include ? 1 : 0.5)
                    .animation(reduceMotion ? nil : Motion.reveal, value: row.include)
                    // The first word slides aside once, as a swipe would do it.
                    .offset(x: row.id == slidRow ? -68 : 0)
                    .background(alignment: .trailing) {
                        if row.id == slidRow {
                            Image(systemName: "trash.fill")
                                .foregroundStyle(.white)
                                .frame(width: 56)
                                .frame(maxHeight: .infinity)
                                .background(Palette.miss, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .transition(.move(edge: .trailing).combined(with: .opacity))
                                .accessibilityLabel(S.reviewHint)
                        }
                    }
                    // The words found, copied out on a notebook page.
                    .listRowBackground(NotebookRowBackground(margin: 48))
                }
                .onDelete {
                    model.noteHintLearned(.swipeDelete)
                    rows.remove(atOffsets: $0)
                }
                Button {
                    withAnimation(reduceMotion ? nil : Motion.reveal) {
                        rows.append(Row(id: "manual-\(UUID().uuidString)", word: "", partOfSpeech: "", meaning: ""))
                    }
                } label: {
                    Label(S.addRow, systemImage: "plus")
                }
                .listRowBackground(NotebookRowBackground(margin: 48))
            } header: {
                Text(S.found(foundCount))
                    .contentTransition(.numericText(value: Double(foundCount)))
            } footer: {
                // Without motion it is still said.
                if reduceMotion, !model.hintLearned(.swipeDelete) { Text(S.reviewHint) }
            }

            Section(S.saveTo) {
                // WordCat's own chips, as in Settings: no floating system menu.
                ChoiceChips(options: [ChoiceOption(value: Target.new, title: S.newBank, icon: "plus")]
                                + destinationBanks.map { ChoiceOption(value: Target.existing($0.id), title: $0.name, icon: "books.vertical") },
                            selection: target, equalWidths: false, identifier: "scan-destination") { target = $0 }
                    .padding(.vertical, 4)
                    .listRowBackground(StyledRowBackground())
                if target == .new {
                    TextField(S.bankName, text: $newBankName)
                        .accessibilityIdentifier("scan-bank-name")
                        .listRowBackground(StyledRowBackground())
                }
            }

            if plan.duplicateCount > 0 {
                Section {
                    Text(L.t("\(plan.duplicateCount) 筆相同拼字與意思不會再次加入；同字不同義會保留。", "\(plan.duplicateCount) identical entries will be skipped. Different meanings are kept."))
                        .font(.subheadline).foregroundStyle(.secondary)
                        .accessibilityIdentifier("scan-duplicates-summary")
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
            }
        }
        .task { await showSwipeToDelete() }
        .warmList()
        .scrollDismissesKeyboard(.interactively)
        // The save key on its own bar at the bottom, as on the other screens,
        // not the last row of the list (where it sat flush with the cards).
        .safeAreaInset(edge: .bottom) {
            Button {
                save()
            } label: {
                Text(S.save(count))
                    .font(.title3.weight(.bold))
                    .contentTransition(.numericText(value: Double(count)))
                    .frame(maxWidth: .infinity)
            }
            .prominentAction()
            .disabled(count == 0)
            .accessibilityIdentifier("scan-save")
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 6)
            .background { PaperBarBackground() }
        }
    }

    /// The word being learned on top, as on the cards: the English word for a
    /// learner of English, the Chinese with its pinyin for a learner of
    /// Chinese. Either way the English is saved as the word and the Chinese
    /// as its meaning, as in the built-in lists.
    @ViewBuilder
    private func entryFields(_ row: Binding<Row>) -> some View {
        if model.studyMode == .chinese {
            HStack(alignment: .firstTextBaseline) {
                TextField(S.chineseWord, text: row.meaning)
                    .font(.display(.headline))
                    .accessibilityIdentifier("scan-meaning-\(row.wrappedValue.id)")
                partField(row)
            }
            let pinyin = ChineseDisplay.pronunciationWithTones(ChineseDisplay.conciseMeaning(row.wrappedValue.meaning))
            if !pinyin.isEmpty {
                Text(pinyin)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            englishField(row, font: .subheadline)
        } else {
            HStack {
                englishField(row, font: .display(.headline))
                partField(row)
            }
            TextField(S.meaning, text: row.meaning)
                .font(.subheadline)
                .accessibilityIdentifier("scan-meaning-\(row.wrappedValue.id)")
        }
    }

    private func englishField(_ row: Binding<Row>, font: Font) -> some View {
        TextField(S.word, text: row.word)
            .font(font)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .accessibilityIdentifier("scan-word-\(row.wrappedValue.id)")
            .onChange(of: row.wrappedValue.word) { _, _ in row.wrappedValue.suggestedWord = nil }
    }

    /// The part of speech printed on the page. A scanned row without one
    /// shows nothing rather than an empty "Part" box.
    @ViewBuilder
    private func partField(_ row: Binding<Row>) -> some View {
        if row.wrappedValue.showsPart {
            TextField(S.pos, text: row.partOfSpeech)
                .font(.subheadline)
                .foregroundStyle(Palette.accentText)
                .frame(minWidth: 64, maxWidth: 100)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
    }

    @ViewBuilder
    private func importStatus(_ decision: ScanImportPlan.Disposition, id: String) -> some View {
        switch decision {
        case .duplicateInBank:
            Label(L.t("此字庫已有相同單字與意思，略過", "Already in this bank; will be skipped"), systemImage: "checkmark.circle")
                .font(.subheadline).foregroundStyle(.secondary).accessibilityIdentifier("scan-duplicate-\(id)")
        case .duplicateInScan:
            Label(L.t("與本次勾選的單字重複，略過", "Duplicate in this scan; will be skipped"), systemImage: "doc.on.doc")
                .font(.subheadline).foregroundStyle(.secondary).accessibilityIdentifier("scan-duplicate-\(id)")
        case .additionalMeaning:
            Label(L.t("同字不同義或詞性，保留為另一筆", "Different meaning or word class; kept separately"), systemImage: "text.badge.plus")
                .font(.subheadline).foregroundStyle(Palette.accentText).accessibilityIdentifier("scan-new-meaning-\(id)")
        case .newWord, .incomplete:
            EmptyView()
        }
    }

    private func save() {
        let reviewed = rows.filter(\.include).map {
            ReviewedScanWord(meaningZh: $0.meaning, partOfSpeech: $0.partOfSpeech, word: $0.word)
        }
        let result: (setId: String, added: Int, name: String)?
        switch target {
        case .new: result = model.saveScannedWords(reviewed, newBankName: newBankName)
        case let .existing(id): result = model.saveScannedWords(reviewed, intoSet: id)
        }
        if let result {
            phase = .saved(count: result.added, name: result.name)
        }
    }

    // MARK: Saved

    private func saved(count: Int, name: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 54))
                .foregroundStyle(Palette.knownText)
                .shadow(color: Palette.known.opacity(0.35), radius: 12, y: 4)
                .popIn(delay: 0.1)
            Text(S.savedTitle).font(.display(.title2, weight: .bold))
                .accessibilityIdentifier("scan-saved")
            Text(S.savedText(count, name))
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .entrance(1, distance: 8)
            if case .trial = plus.access {
                Button { paywall = .general } label: {
                    Label(P.scansLeft(plus.policy.trialScansLeft), systemImage: "sparkles")
                        .font(.subheadline.weight(.semibold))
                }
            }
            Button {
                onStudy()
            } label: {
                Label(S.startStudy, systemImage: "book.fill").font(.title3.weight(.bold)).frame(maxWidth: .infinity)
            }
            .prominentAction()
            .accessibilityIdentifier("scan-start-study")
            Button {
                rows = []
                pasted = ""
                phase = .choose
            } label: {
                Label(S.scanAnother, systemImage: "doc.text.viewfinder").font(.title3.weight(.bold)).frame(maxWidth: .infinity)
            }
            .secondaryAction()
        }
        .card(radius: Metrics.wordCardRadius, padding: 24)
        .padding(Metrics.gutter)
        .frame(maxHeight: .infinity, alignment: .top)
        .overlay(alignment: .top) {
            if count > 0, !reduceMotion { ConfettiBurst().allowsHitTesting(false) }
        }
    }
}

/// While a photo loads or a page is read: the source icon with a scan line
/// sweeping over it, and three dots that keep time.
private struct ScanWorkingView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var symbol: String
    var text: String
    var sweeps: Bool

    var body: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .fill(Palette.accent.opacity(0.12))
                    .frame(width: 96, height: 96)
                Image(systemName: symbol)
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(Palette.accentText)
                    .symbolEffect(.pulse, options: .repeating, isActive: !sweeps && !reduceMotion)
                if sweeps && !reduceMotion {
                    Capsule()
                        .fill(LinearGradient(colors: [Palette.accent.opacity(0), Palette.accent, Palette.accent.opacity(0)],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: 64, height: 3)
                        .shadow(color: Palette.accent.opacity(0.6), radius: 4)
                        .phaseAnimator([false, true]) { line, down in
                            line.offset(y: down ? 22 : -22)
                        } animation: { _ in Animation.easeInOut(duration: 1.1) }
                }
            }
            .popIn()
            HStack(spacing: 6) {
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                ScanDots()
            }
            .entrance(1, distance: 8)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct ScanDots: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
            let t = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 3) {
                ForEach(0..<3, id: \.self) { index in
                    let wave = max(0, sin(t * 5 - Double(index) * 0.8))
                    Circle()
                        .fill(Palette.accent)
                        .frame(width: 5, height: 5)
                        .opacity(reduceMotion ? 0.6 : 0.3 + 0.7 * wave)
                        .offset(y: reduceMotion ? 0 : -3 * wave)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Scan screen copy (English-word mode).
private enum S {
    static var title: String { L.t("掃描單字表", "Scan a word list") }
    static var intro: String { L.t("印刷的、手寫的單字表我都讀得懂。", "Printed or handwritten, I can read it.") }
    static var scanTitle: String { L.t("掃描單字表", "Scan a list") }
    static var takePhoto: String { L.t("拍照", "Take Photo") }
    /// The online AI or the iPhone's own did it, so neither is named.
    static var organizedByAI: String { L.t("由 AI 從頁面整理，請確認", "Organized from the page by AI; please check") }
    static func corrected(_ original: String) -> String { L.t("還原為「\(original)」", "Restore \u{201C}\(original)\u{201D}") }
    static var choosePhoto: String { L.t("從相簿選擇", "Choose Photo") }
    static var reading: String { L.t("正在手機上辨識…", "Reading on your iPhone…") }
    static var loadingPhoto: String { L.t("正在載入照片…", "Loading your photo…") }
    static var photoLoadFailed: String { L.t("無法載入這張照片。若照片在 iCloud，請確認網路連線後再試一次，或改選另一張照片。", "Could not load this photo. If it is in iCloud, check your connection and try again, or choose another photo.") }
    static var readingSmart: String { L.t("正在手機上辨識並整理…", "Reading and organizing on your iPhone…") }
    /// Says truly where the page is being read.
    static func readingLine(by reader: SmartScan.Reader) -> String {
        switch reader {
        case .onlinePhoto: L.t("線上 AI 正在讀這一頁…", "Online AI is reading the page…")
        case .deviceThenOnline: L.t("正在辨識，需要時交給線上 AI 整理…", "Reading the page; online AI tidies it if needed…")
        case .deviceOrganized: readingSmart
        case .device: reading
        }
    }
    static var readFailed: String { L.t("辨識失敗，請換一張更清楚的照片再試一次。", "Could not read that photo. Try a clearer one.") }
    static func found(_ count: Int) -> String { L.t("找到 \(count) 個單字", count == 1 ? "1 word found" : "\(count) words found") }
    static var reviewHint: String { L.t("左滑可以刪除。", "Swipe left to delete.") }
    static var noneFound: String { L.t("沒有找到成對的英文和中文意思。可以換一張更清楚的照片，或用「新增一列」手動加入。", "No word and meaning pairs were found. Try a clearer photo, or add rows by hand.") }
    static var word: String { L.t("英文", "English meaning") }
    static var meaning: String { L.t("中文意思", "Chinese meaning") }
    /// The Chinese word a learner of Chinese studies, shown first.
    static var chineseWord: String { L.t("中文", "Chinese") }
    static var pos: String { L.t("詞性", "Word class") }
    static var addRow: String { L.t("新增一列", "Add row") }
    static var saveTo: String { L.t("存到", "Save to") }
    static var newBank: String { L.t("新字庫", "New bank") }
    static var bankName: String { L.t("字庫名稱", "Bank name") }
    static func save(_ count: Int) -> String { L.t("存入字庫（\(count) 個）", count == 1 ? "Save 1 word" : "Save \(count) words") }
    static var rescan: String { L.t("重新掃描", "Scan again") }
    static var savedTitle: String { L.t("已存入字庫", "Saved") }
    static func savedText(_ count: Int, _ name: String) -> String { L.t("\(count) 個單字已加入「\(name)」，學習、測驗和字庫都已切換到這個字庫。", "\(count) words added to \u{201C}\(name)\u{201D}. Study, quizzes and Words now use this bank.") }
    static var startStudy: String { L.t("開始學習", "Start studying") }
    static var scanAnother: String { L.t("再掃一張", "Scan another") }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
