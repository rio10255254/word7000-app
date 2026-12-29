import SwiftUI
import Word7000Core

/// The word banks as a shelf, and the words of the chosen bank below.
struct WordsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appStyle) private var appStyle
    var scan: () -> Void
    var study: () -> Void
    var listen: () -> Void

    @Namespace private var papers
    @State private var query = ""
    private enum BankNameAction { case create, rename(String) }
    @State private var bankNameAction: BankNameAction = .create
    @State private var bankNamePrompt = false
    @State private var managingID: String?
    @State private var filtersOpen = false
    @State private var results: [WordEntry] = []
    @State private var searching = true
    @State private var newName = ""
    @State private var addingWord = false
    @State private var addMenuOpen = false
    /// Bumped by the swipe action so starring a word gives a light tap.
    @State private var favoriteToggles = 0
    /// Bumped when a bank is renamed, for the success haptic. (Creating or
    /// restoring one selects it, and the shelf already ticks for that.)
    @State private var bankRenames = 0

    var body: some View {
        let filter = model.settings.libraryFilter

        List {
            if query.isEmpty {
                Section {
                    BankShelf(scan: scan, manage: { managingID = $0.id }, rename: {
                        newName = $0.name
                        bankNameAction = .rename($0.id)
                        bankNamePrompt = true
                    })
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            }

            Section {
                if filter.isActive {
                    HStack(alignment: .top) {
                        Text(filterSummary).font(.subheadline).foregroundStyle(.secondary)
                        Spacer()
                        Button(L.t("清除", "Clear")) { clearFilters() }.font(.subheadline.weight(.semibold))
                    }
                }
                if results.isEmpty {
                    if searching {
                        // Only when the search takes a moment, so a quick one does not flash it.
                        DelayedProgress().frame(height: 20).padding(.vertical, 30)
                    } else {
                        ContentUnavailableView {
                            MascotLabel(mood: .thinking, title: L.noLibraryWords)
                        } description: {
                            Text(query.isEmpty ? model.bankName : query)
                        }
                            .entrance(0, distance: 10)
                        if filter.isActive {
                            Button(L.t("清除篩選", "Clear filters")) { clearFilters() }
                        } else if model.activeSet != nil, query.isEmpty {
                            Button(L.addWord) { addingWord = true }
                        }
                    }
                }
                ForEach(results) { word in
                    NavigationLink(value: word) {
                        WordRow(word: word, progress: model.progress(for: word.id), query: query)
                            .zoomSource(word.id)
                    }
                    .swipeActions(edge: .trailing) {
                        let favorite = model.progress(for: word.id).favorite
                        Button {
                            // Only this row changes, so animating it stays cheap.
                            withAnimation(reduceMotion ? nil : Motion.pop) { model.toggleFavorite(word.id) }
                            favoriteToggles += 1
                        } label: {
                            Label(favorite ? L.unfavoriteWord : L.favoriteWord, systemImage: favorite ? "star.slash" : "star.fill")
                        }
                        .tint(Palette.review)
                    }
                    // The notebook page draws its own rule under each word.
                    .listRowSeparator(appStyle == .collage ? .hidden : .automatic)
                }
            } header: {
                // The bank's card above has its name and count; here only what
                // a search or a filter found.
                if filter.isActive || !query.isEmpty {
                    // Only the count animates; the 7000-row list itself updates without animation.
                    Text(L.bankWordCount(results.count))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(results.count)))
                        .animation(reduceMotion ? nil : Motion.reveal, value: results.count)
                }
            }
            .listRowBackground(NotebookRowBackground())
        }
        .warmList()
        .navigationTitle(L.tabWords)
        // A large title, as on Practice, Language learning and Me.
        .navigationBarTitleDisplayMode(.large)
        .navigationDestination(for: WordEntry.self) { word in
            WordDetailView(word: word, among: results)
                .zooms(from: reduceMotion ? nil : word.id, in: papers)
        }
        .navigationDestination(item: $managingID) { BankManagementView(setId: $0) }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: L.searchPlaceholder)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: model.settings.activeBankId) { _, _ in query = "" }
        .task(id: SearchKey(query: query, bank: model.settings.activeBankId, filter: filter, revision: model.libraryRevision)) {
            await refreshResults()
        }
        .safeAreaInset(edge: .bottom) {
          VStack(spacing: 0) {
            if let deleted = model.deletedSetUndo {
                HStack {
                    Text(L.t("已刪除「\(deleted.name)」", "Deleted \(deleted.name)")).font(.subheadline).lineLimit(2)
                    Spacer()
                    Button(L.undoPlain) { model.restoreDeletedSet() }.fontWeight(.semibold)
                        .accessibilityIdentifier("bank-undo-delete")
                    Button { model.dismissDeletedSetUndo() } label: {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Palette.secondaryLabel)
                            .frame(width: 28, height: 28)
                            .background(Palette.fill, in: Circle())
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(L.close)
                }
                .padding(.horizontal, 16)
                .background { PaperBarBackground() }
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
          }
          .animation(reduceMotion ? nil : Motion.card, value: model.deletedSetUndo?.id)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: favoriteToggles) { _, _ in model.settings.hapticsEnabled ?? true }
        .sheet(isPresented: $filtersOpen) {
            NavigationStack {
                Form {
                    Group {
                        Section {
                            FilterControls(selection: Binding(get: { model.settings.libraryFilter }, set: { model.settings.libraryFilter = $0 }), includesSort: true)
                        }
                    }
                    .listRowBackground(StyledRowBackground())
                }
                .warmList()
                .navigationTitle(L.filters)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L.done) { filtersOpen = false } } }
                .compactSheet()
            }
        }
        .toolbar {
            if model.canListen {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: listen) { Image(systemName: "headphones") }
                        .accessibilityLabel(L.t("聽一遍", "Listen"))
                        .accessibilityIdentifier("words-listen")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                filterMenu
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { addMenuOpen = true } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(L.t("新增", "Add"))
                .accessibilityIdentifier("words-add")
            }
        }
        .warmActions(isPresented: $addMenuOpen, actions: addActions)
        .sheet(isPresented: $addingWord) {
            AddWordSheet()
        }
        .warmTextPrompt(isPresented: $bankNamePrompt, title: bankNameTitle, text: $newName, placeholder: L.bankName,
                        fieldIdentifier: "bank-name-input", saveIdentifier: "bank-name-save") {
            guard !newName.trimmed.isEmpty else { return }
            switch bankNameAction {
            case .create:
                let id = model.createSet(named: newName)
                model.selectBank(id)
            case let .rename(id):
                model.renameSet(id, to: newName)
                bankRenames += 1
            }
        }
        .sensoryFeedback(.success, trigger: bankRenames) { _, _ in model.settings.hapticsEnabled ?? true }
        .environment(\.zoomSpace, papers)
    }

    /// What the "+" offers: scan a sheet, a new bank, a word typed in.
    private var addActions: [WarmAction] {
        var actions: [WarmAction] = [
            WarmAction(title: L.scanSheet, icon: "doc.text.viewfinder", identifier: "words-add-scan") { scan() },
            WarmAction(title: L.newBank, icon: "folder.badge.plus", identifier: "words-new-bank") {
                newName = ""
                bankNameAction = .create
                bankNamePrompt = true
            },
        ]
        if model.activeSet != nil {
            actions.append(WarmAction(title: L.addWord, icon: "plus", identifier: "words-add-word") { addingWord = true })
        }
        return actions
    }

    private var bankNameTitle: String {
        switch bankNameAction {
        case .create: return L.newBank
        case .rename: return L.renameBank
        }
    }

    private var filterMenu: some View {
        Button { filtersOpen = true } label: {
            Image(systemName: model.settings.libraryFilter.isActive
                  ? "line.3.horizontal.decrease.circle.fill"
                  : "line.3.horizontal.decrease.circle")
                .contentTransition(.symbolEffect(.replace))
        }
        .accessibilityLabel(L.filters)
        .accessibilityIdentifier("words-filter")
    }

    private struct SearchKey: Equatable {
        var query: String
        var bank: String
        var filter: FilterSelection
        var revision: Int
    }

    @MainActor private func refreshResults() async {
        searching = true
        if !query.trimmed.isEmpty {
            do { try await Task.sleep(for: .milliseconds(120)) } catch { return }
        }
        let vocabulary = model.bank, state = model.progress, filter = model.settings.libraryFilter, text = query
        let pinyin = model.studyMode == .chinese
        let matches = await Task.detached(priority: .userInitiated) {
            vocabulary.filter(state: state, query: text, filter: filter.status, options: filter.options, rankedSearch: true, pinyinSearch: pinyin)
        }.value
        guard !Task.isCancelled else { return }
        if results != matches { results = matches }
        searching = false
    }

    private var filterSummary: String {
        let filter = model.settings.libraryFilter
        return [filter.status == .all ? nil : L.filterLabel(filter.status),
                filter.level == "all" ? nil : L.levelSummary(filter.levels),
                filter.initial == "all" ? nil : L.t("\(filter.initial) 開頭", "Starts with \(filter.initial)")]
            .compactMap { $0 }.joined(separator: " · ")
    }

    private func clearFilters() {
        model.settings.libraryFilter.status = .all
        model.settings.libraryFilter.level = "all"
        model.settings.libraryFilter.initial = "all"
    }

    private func binding<T>(_ keyPath: WritableKeyPath<FilterSelection, T>) -> Binding<T> {
        Binding(
            get: { model.settings.libraryFilter[keyPath: keyPath] },
            set: { model.settings.libraryFilter[keyPath: keyPath] = $0 }
        )
    }
}

/// Horizontally scrolling banks; the last card scans a new sheet.
struct BankShelf: View {
    @Environment(AppModel.self) private var model
    @Environment(PlusModel.self) private var plus
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appStyle) private var appStyle
    var scan: () -> Void
    var manage: (CustomVocabSet) -> Void
    var rename: (CustomVocabSet) -> Void
    @State private var deleting: CustomVocabSet?
    @State private var confirmingDelete = false
    /// The bank whose actions are showing (kept while the sheet closes).
    @State private var actionsSet: CustomVocabSet?
    @State private var bankActionsOpen = false
    @State private var paywall: PaywallReason?
    @ScaledMetric(relativeTo: .body) private var shelfWidth = 158.0
    @ScaledMetric(relativeTo: .body) private var shelfHeight = 132.0

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                card(id: WordBanks.coreBankId, name: L.coreBankName, count: model.vocabularyWords.count, icon: "character.book.closed.fill", color: Palette.accent)
                // The developer's official banks, published without an app update.
                ForEach(model.officialBanks) { bank in
                    let locked = bank.premium && !plus.subscribed
                    card(id: bank.selectionId, name: bank.localizedName, count: bank.words.count, icon: bank.icon,
                         color: Color(hex: bank.color) ?? Palette.accent,
                         locked: locked ? { paywall = .officialBank(name: bank.localizedName) } : nil)
                        .overlay(alignment: .topTrailing) {
                            if bank.premium { PlusBadge().padding(10).allowsHitTesting(false) }
                        }
                        .accessibilityHint(bank.localizedDescription)
                }
                ForEach(model.customSets.sets) { set in
                    let scanned = set.wordIds.contains(where: WordBanks.isScannedWordId)
                    card(id: set.id, name: set.name, count: model.words(of: set).count,
                         icon: scanned ? "doc.text.viewfinder" : "folder.fill", color: Color(hex: set.color) ?? Palette.accent)
                        .overlay(alignment: .topTrailing) {
                            // Everything to do with a bank, in one place: manage its words,
                            // rename it or delete it (a long press on the card offers the same).
                            Button { openActions(for: set) } label: {
                                Image(systemName: "ellipsis.circle")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(model.settings.activeBankId == set.id && appStyle != .collage ? .white : Palette.accentText)
                                    .frame(width: 44, height: 44)
                                    .contentShape(Rectangle())
                            }
                            // Its own tap target inside the list row, apart from the card under it.
                            .buttonStyle(.borderless)
                            .accessibilityLabel(L.t("管理 \(set.name)", "Manage \(set.name)"))
                            .accessibilityIdentifier("bank-menu-\(set.id)")
                        }
                        .simultaneousGesture(LongPressGesture(minimumDuration: 0.5).onEnded { _ in
                            openActions(for: set)
                        })
                }
                Button(action: scan) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .top) {
                            Image(systemName: "plus.viewfinder")
                                .font(.title2.weight(.semibold))
                                .foregroundStyle(Palette.accentText)
                            Spacer(minLength: 0)
                            scanAllowance
                        }
                        Spacer(minLength: 0)
                        Text(L.scanSheet)
                            .font(.display(.title3, weight: .bold))
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                            .foregroundStyle(Palette.accentText)
                    }
                    .padding(14)
                    .frame(width: shelfWidth, height: shelfHeight, alignment: .leading)
                    .background {
                        if appStyle == .collage {
                            // A scrap of graph paper waiting to be filled, edged with a dashed cut line.
                            PaperSurface(kind: .graph)
                                .overlay {
                                    Rectangle().strokeBorder(Palette.accent.opacity(0.55), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                                }
                                .rotationEffect(.degrees(1.2))
                        } else {
                            RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Palette.accent.opacity(0.1))
                        }
                    }
                }
                .buttonStyle(SoftPressStyle())
                .accessibilityIdentifier("words-scan")
            }
            .padding(.horizontal, 0)
            .padding(.vertical, 4)
        }
        // Lets the chosen card's coloured shadow show above and below the shelf.
        .scrollClipDisabled()
        .sheet(item: $paywall) { reason in PaywallView(reason: reason) }
        .sensoryFeedback(.selection, trigger: model.settings.activeBankId) { _, _ in model.settings.hapticsEnabled ?? true }
        .warmActions(isPresented: $bankActionsOpen, title: actionsSet?.name, actions: bankActions)
        .warmConfirm(isPresented: $confirmingDelete,
                     title: L.t("刪除「\(deleting?.name ?? "")」？", "Delete \u{201C}\(deleting?.name ?? "")\u{201D}?"),
                     message: L.t("學習紀錄會保留，刪除後可按「復原」找回字庫。", "Learning records are kept. You can undo this deletion in the word library."),
                     confirmTitle: L.deleteBank, destructive: true, confirmIdentifier: "bank-delete-confirm", mood: .thinking) {
            if let set = deleting { model.deleteSet(set.id) }
        }
    }

    private func openActions(for set: CustomVocabSet) {
        guard !bankActionsOpen, !confirmingDelete else { return }
        actionsSet = set
        bankActionsOpen = true
    }

    /// Manage, rename or delete the bank whose "…" was tapped (or card held).
    private var bankActions: [WarmAction] {
        guard let set = actionsSet else { return [] }
        return [
            WarmAction(title: L.t("管理單字", "Manage words"), icon: "slider.horizontal.3", identifier: "bank-manage") { manage(set) },
            WarmAction(title: L.renameBank, icon: "pencil", identifier: "bank-rename") { rename(set) },
            WarmAction(title: L.deleteBank, icon: "trash", destructive: true, identifier: "bank-delete") {
                deleting = set
                confirmingDelete = true
            },
        ]
    }

    /// Trial scans left, or the Plus badge once scanning is locked.
    @ViewBuilder
    private var scanAllowance: some View {
        switch plus.decide(.scan) {
        case .allowed:
            if case .trial = plus.access {
                Text("\(plus.policy.trialScansLeft)")
                    .font(.caption.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.accentText)
                    .frame(minWidth: 22, minHeight: 22)
                    .background(Palette.accent.opacity(0.16), in: Circle())
                    .accessibilityLabel(P.scansLeft(plus.policy.trialScansLeft))
            }
        case .needsPlus, .trialLimitReached:
            PlusBadge()
        }
    }

    /// `locked`: what tapping does instead of choosing the bank (a Premium bank without Premium).
    private func card(id: String, name: String, count: Int, icon: String, color: Color, locked: (() -> Void)? = nil) -> some View {
        let active = model.settings.activeBankId == id
        let collage = appStyle == .collage
        // Leather fills the chosen card with its colour; the collage tapes it down and stamps it.
        let filled = active && !collage
        return Button {
            // A long press opened the bank's actions: letting go does not choose it.
            if bankActionsOpen { return }
            if let locked { locked(); return }
            withAnimation(reduceMotion ? nil : Motion.reveal) { model.selectBank(id) }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Image(systemName: icon)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(filled ? .white : color.forText)
                        .symbolEffect(.bounce, value: reduceMotion ? false : active)
                    Spacer()
                }
                Spacer(minLength: 0)
                Text(name)
                    .font(.display(.title3, weight: .bold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(filled ? .white : collage ? Collage.ink : .primary)
                HStack {
                    Text(L.bankWordCount(count)).font(.body)
                        .foregroundStyle(filled ? .white.opacity(0.9) : collage ? PaperKind.mustard.softInk : Color.secondary)
                    Spacer(minLength: 4)
                    if filled { Image(systemName: "checkmark.circle.fill").foregroundStyle(.white).popIn(delay: 0.05) }
                }
            }
            .padding(14)
            .frame(width: shelfWidth, height: shelfHeight, alignment: .leading)
            .modifier(BankCardSurface(collage: collage, active: active, color: color, core: id == WordBanks.coreBankId, seed: collageSeed(id)))
        }
        .buttonStyle(SoftPressStyle())
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityIdentifier("bank-\(id)")
    }
}

/// A bank card's backing: rounded and filled with the bank's colour when
/// chosen (leather), or a scrap of paper with a torn foot, taped down and
/// stamped when chosen (collage).
private struct BankCardSurface: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var collage: Bool
    var active: Bool
    var color: Color
    /// The built-in bank is always on mustard paper.
    var core: Bool
    var seed: Int

    private static let papers: [PaperKind] = [.sage, .peach, .ivory, .graph]
    private static let tilts: [Double] = [-1.4, 1.1, -0.6, 1.6]

    @ViewBuilder
    func body(content: Content) -> some View {
        if collage {
            let paper = core ? PaperKind.mustard : Self.papers[seed % Self.papers.count]
            content
                .overlay(alignment: .leading) {
                    // The bank's colour as a marker stripe down the edge.
                    Rectangle().fill(color.opacity(0.85)).frame(width: 4).padding(.vertical, 10)
                }
                .paperCard(paper, tilt: Self.tilts[seed % Self.tilts.count], torn: [.bottom], tape: active, seed: seed)
                .overlay(alignment: .bottomTrailing) {
                    if active {
                        StampMark(size: 36, angle: -14) {
                            Image(systemName: "checkmark").font(.system(size: 13, weight: .heavy))
                        }
                        .offset(x: 6, y: 6)
                        .popIn(delay: 0.05)
                        .accessibilityHidden(true)
                    }
                }
                .animation(reduceMotion ? nil : Motion.pop, value: active)
        } else {
            content
                .background(active ? color : Palette.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .shadow(color: active ? color.opacity(0.35) : .clear, radius: 8, y: 4)
        }
    }
}

struct WordRow: View {
    @Environment(AppModel.self) private var model
    var word: WordEntry
    var progress: WordProgress
    var query = ""

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: progress.status == .mastered ? "checkmark.circle.fill" : progress.status == .review ? "arrow.counterclockwise" : "circle")
                .font(.subheadline.weight(.semibold))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(progress.status == .new ? Palette.secondaryLabel : color.forText)
                .frame(width: 20)
                .accessibilityLabel(L.statusLabel(progress.status))
            VStack(alignment: .leading, spacing: 2) {
                let face = model.face(word)
                SearchHighlightedText(text: face.prompt, query: query).font(.display(.title2, weight: .bold))
                SearchHighlightedText(text: face.answer, query: query)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            if progress.favorite {
                Image(systemName: "star.fill").font(.subheadline).foregroundStyle(Palette.reviewText)
                    .transition(.scale(scale: 0.3).combined(with: .opacity))
            }
        }
    }

    private var color: Color {
        switch progress.status {
        case .new: Palette.fill
        case .review: Palette.review
        case .mastered: Palette.known
        }
    }
}

struct SearchHighlightedText: View {
    var text: String
    var query: String

    var body: some View {
        var attributed = AttributedString(text)
        for term in query.split(whereSeparator: { $0.isWhitespace }) {
            if let range = attributed.range(of: String(term), options: [.caseInsensitive, .diacriticInsensitive]) {
                attributed[range].foregroundColor = Palette.accentText
            }
        }
        return Text(attributed)
    }
}

/// A word's page, turned like a dictionary's: a swipe goes to the word before
/// or after it in the list it was opened from, and the two stand at the foot
/// as guide words, to be tapped.
struct WordDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The pages, settled as it opens: starring a word may take it off the
    /// list behind, not off the page being read.
    @State private var pages: [WordEntry]
    @State private var current: String
    @State private var editing = false
    @State private var bankMenuOpen = false
    /// Bumped when the word joins a bank, for a short success tap.
    @State private var addedToBank = 0
    /// Pages scrolled past their word: the bar repeats it.
    @State private var scrolled: Set<String> = []

    /// How many words lie to either side; the list may hold seven thousand.
    private static let reach = 100

    init(word: WordEntry, among words: [WordEntry] = []) {
        var pages = [word]
        if let at = words.firstIndex(where: { $0.id == word.id }) {
            pages = Array(words[max(0, at - Self.reach)..<min(words.count, at + Self.reach + 1)])
        }
        _pages = State(initialValue: pages)
        _current = State(initialValue: word.id)
    }

    private var position: Int { pages.firstIndex { $0.id == current } ?? 0 }

    /// An edited word shows its new self.
    private func fresh(_ word: WordEntry) -> WordEntry {
        model.customSets.customWords.first { $0.id == word.id } ?? word
    }

    var body: some View {
        let word = fresh(pages[position])
        let progress = model.progress(for: word.id)
        let face = model.face(word)
        let headerVisible = !scrolled.contains(word.id)
        Group {
            if pages.count > 1 {
                TabView(selection: $current) {
                    ForEach(pages) { page in
                        sheet(page).tag(page.id)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                // The page runs out softly under the bar and above the guide
                // words: a page of the pager is cut off at both.
                .mask {
                    VStack(spacing: 0) {
                        LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 16)
                        Color.black
                        LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 28)
                    }
                    .ignoresSafeArea(edges: .horizontal)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) { guideWords }
            } else {
                sheet(word)
            }
        }
        .background { AmbientBackground() }
        .navigationTitle(face.prompt)
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.impact(weight: .light), trigger: progress.favorite) { _, _ in model.settings.hapticsEnabled ?? true }
        .sensoryFeedback(.success, trigger: addedToBank) { _, _ in model.settings.hapticsEnabled ?? true }
        .sensoryFeedback(.selection, trigger: current) { _, _ in model.settings.hapticsEnabled ?? true }
        .onChange(of: current) { _, _ in Speaker.shared.stop() }
        .onDisappear { Speaker.shared.stop() }
        .sheet(isPresented: $editing) {
            WordEditorSheet(word: word, setId: model.customSets.sets.first { $0.wordIds.contains(word.id) }?.id ?? model.settings.activeBankId)
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(face.prompt)
                    .font(.display(.headline, weight: .bold))
                    .lineLimit(1)
                    .opacity(headerVisible ? 0 : 1)
                    .accessibilityHidden(headerVisible)
            }
            if model.customSets.customWords.contains(where: { $0.id == word.id }) {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { editing = true } label: { Image(systemName: "pencil") }
                        .accessibilityLabel(L.t("編輯單字", "Edit word"))
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { bankMenuOpen = true } label: {
                    Image(systemName: "folder.badge.plus")
                }
                .accessibilityIdentifier("word-add-to-bank")
                .accessibilityLabel(L.addToBank)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { model.toggleFavorite(word.id) } label: {
                    Image(systemName: progress.favorite ? "star.fill" : "star")
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.bounce, value: reduceMotion ? false : progress.favorite)
                }
                .tint(Palette.review)
                .accessibilityLabel(progress.favorite ? L.unfavoriteWord : L.favoriteWord)
            }
        }
        .warmActions(isPresented: $bankMenuOpen, title: L.addToBank, actions: bankActions(word))
    }

    private func sheet(_ word: WordEntry) -> some View {
        WordSheet(word: fresh(word)) { visible in
            withAnimation(.easeOut(duration: 0.2)) {
                if visible { scrolled.remove(word.id) } else { scrolled.insert(word.id) }
            }
        }
    }

    /// The words either side, at the foot of the page.
    private var guideWords: some View {
        HStack(spacing: 16) {
            guideWord(position - 1, back: true)
            Spacer(minLength: 0)
            guideWord(position + 1, back: false)
        }
        .padding(.horizontal, Metrics.gutter)
        .frame(minHeight: 48)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    @ViewBuilder
    private func guideWord(_ at: Int, back: Bool) -> some View {
        if pages.indices.contains(at) {
            let prompt = model.face(fresh(pages[at])).prompt
            Button {
                withAnimation(reduceMotion ? nil : Motion.card) { current = pages[at].id }
            } label: {
                HStack(spacing: 6) {
                    if back { Image(systemName: "chevron.left").font(.subheadline.weight(.bold)) }
                    Text(prompt).font(.display(.title3, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                    if !back { Image(systemName: "chevron.right").font(.subheadline.weight(.bold)) }
                }
                .foregroundStyle(Palette.secondaryLabel)
                .frame(minHeight: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(SoftPressStyle())
            .accessibilityLabel(back ? L.t("上一個字：\(prompt)", "Previous word: \(prompt)") : L.t("下一個字：\(prompt)", "Next word: \(prompt)"))
            .accessibilityIdentifier(back ? "word-previous" : "word-next")
        }
    }

    /// Each bank to put the word in, a new one, or out of the bank it is in.
    private func bankActions(_ word: WordEntry) -> [WarmAction] {
        var actions: [WarmAction] = model.customSets.sets.map { (set: CustomVocabSet) -> WarmAction in
            let inside = set.wordIds.contains(word.id)
            return WarmAction(title: set.name, icon: inside ? "checkmark" : "folder",
                              detail: inside ? L.t("已在這個字庫", "Already in this bank") : nil,
                              identifier: "word-bank-\(set.id)", disabled: inside) {
                model.addWord(word.id, toSet: set.id)
                addedToBank += 1
            }
        }
        actions.append(WarmAction(title: L.newBank, icon: "folder.badge.plus", identifier: "word-bank-new") {
            let id = model.createSet(named: L.newBankDefault)
            model.addWord(word.id, toSet: id)
            addedToBank += 1
        })
        if let active = model.activeSet, active.wordIds.contains(word.id) {
            let activeId = active.id
            actions.append(WarmAction(title: L.removeFromBank, icon: "minus.circle", destructive: true, identifier: "word-bank-remove") {
                model.removeWord(word.id, fromSet: activeId)
            })
        }
        return actions
    }
}

/// One word's page: the word on its card, what it means, its sentence, and
/// how well it is known.
private struct WordSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appStyle) private var appStyle
    var word: WordEntry
    /// Whether the word at the top is on screen.
    var headerShown: (Bool) -> Void

    var body: some View {
        let progress = model.progress(for: word.id)
        let face = model.face(word)
        List {
            Section {
                VStack(spacing: 6) {
                    HeadWord(text: face.prompt, width: appStyle == .collage ? 235 : 270)
                        .textSelection(.enabled)
                    if !face.promptDetail.isEmpty {
                        Text(face.promptDetail).font(.title2).foregroundStyle(.secondary)
                    }
                    SpeakButton(text: face.speakText, language: face.speakLanguage)
                }
                .frame(maxWidth: .infinity)
                // In the collage the word sits on an index card taped to the page.
                .padding(.vertical, appStyle == .collage ? 22 : 0)
                // Clear of the card's red margin on the left.
                .padding(.leading, appStyle == .collage ? 36 : 0)
                .padding(.trailing, appStyle == .collage ? 18 : 0)
                .collagePaper(appStyle, .ruled, tilt: -0.8, tape: true, seed: 3)
                .overlay(alignment: .topTrailing) {
                    if appStyle == .collage, progress.status == .mastered {
                        StampMark(size: 50, angle: 12) {
                            Text(L.t("熟", "GOT IT")).font(.system(size: 13, weight: .heavy, design: .rounded))
                        }
                        .offset(x: 4, y: -4)
                        .accessibilityHidden(true)
                    }
                }
                .padding(.top, appStyle == .collage ? 12 : 0)
                .entrance(0)
                .onAppear { headerShown(true) }
                .onDisappear { headerShown(false) }
                .listRowBackground(Color.clear)
            }
            Group {
                Section {
                    // The pencil waits at the end of the meaning's own line;
                    // what is written with it goes underneath.
                    let layout = model.memo(for: word.id).isEmpty ? AnyLayout(HStackLayout(spacing: 12))
                        : AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                    layout {
                        WordMeaning(face: face).frame(maxWidth: .infinity, alignment: .leading)
                        MemoLine(word: word)
                    }
                    .padding(.vertical, 4)
                    .entrance(1, distance: 10)
                }
            }
            .listRowBackground(StyledRowBackground())
            if !face.examplePrimary.isEmpty {
                Group {
                    Section {
                        ExampleSentence(primary: face.examplePrimary, pinyin: face.examplePinyin, translation: face.exampleSecondary)
                        .padding(.vertical, 4)
                        .entrance(2, distance: 10)
                    }
                }
                .listRowBackground(StyledRowBackground(paper: .sage))
            }
            Group {
                if let note = WordNotes.note(for: word.word) {
                    Section(model.studyMode == .english ? L.t("易混字與搭配", "Usage and commonly confused words")
                            : L.t("補充例句", "More examples")) { WordNoteView(note: note) }
                }
                AIExplanationSection(word: word)
                AskAISection(word: word)
            }
            .listRowBackground(StyledRowBackground())
            Section {
                WordProgressCard(progress: progress, level: L.levelName(word.group))
            }
            .listRowBackground(StyledRowBackground(paper: .graph))
        }
        .warmList()
        // Set here: a page waiting beside the one shown worked out a narrower
        // left margin of its own.
        .contentMargins(.horizontal, Metrics.gutter, for: .scrollContent)
        // Scrolled to its end, the last card clears the fade.
        .contentMargins(.bottom, 32, for: .scrollContent)
        // The meaning, the sentence and the progress belong to one word: near each other.
        .listSectionSpacing(14)
    }
}

/// Type a word and its meaning into the current bank.
struct AddWordSheet: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        WordEditorSheet(setId: model.settings.activeBankId)
    }
}

/// Where a word stands in the review schedule: a short track that fills one
/// step per successful review, and when it comes back.
struct WordProgressCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var progress: WordProgress
    var level: String
    /// Steps drawn so far; they light up one by one when the card appears.
    @State private var lit = 0

    private var steps: Int { LearningEngine.reviewIntervalDays.count }
    private var filled: Int { progress.status == .new ? 0 : LearningEngine.reviewStage(progress) + 1 }
    private var tint: Color { progress.status == .review ? Palette.review : Palette.known }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                // The companion's take on this word: curious, rooting for it, or pleased.
                Mascot(mood: progress.status == .new ? .thinking : progress.status == .review ? .encourage : .happy, size: 40)
                Text(StatusRibbon.name(progress.status))
                    .font(.title2.weight(.bold))
                    .foregroundStyle(StatusRibbon.tint(progress.status).forText)
                Spacer()
                if !level.isEmpty {
                    Text(level).font(.title3).foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 4) {
                ForEach(0..<steps, id: \.self) { step in
                    let on = step < (reduceMotion ? filled : lit)
                    Capsule()
                        .fill(on ? tint : Palette.fill)
                        .frame(height: 10)
                        .scaleEffect(y: on || reduceMotion ? 1 : 0.6)
                        .animation(reduceMotion ? nil : Motion.pop.delay(0.15 + Double(step) * 0.08), value: lit)
                }
            }
            .accessibilityHidden(true)
            .onAppear { lit = filled }
            .onChange(of: filled) { _, value in lit = value }
            if let caption {
                Text(caption)
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("word-progress")
    }

    /// When it comes back; nothing for a new word, whose chip says it all.
    private var caption: String? {
        guard progress.status != .new else {
            return nil
        }
        guard let due = LearningEngine.reviewDueDate(progress),
              let dueDay = DayMath.dayNumber(due), let today = DayMath.dayNumber(DayMath.today()) else {
            return nil
        }
        let days = dueDay - today
        let when: String
        switch days {
        case ...0: when = L.t("今天", "today")
        case 1: when = L.t("明天", "tomorrow")
        default: when = L.t("\(days) 天後", "in \(days) days")
        }
        return L.t("\(L.nextReviewTitle)：\(when)", "\(L.nextReviewTitle): \(when)")
    }
}
