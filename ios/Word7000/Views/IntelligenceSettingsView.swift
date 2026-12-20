import SwiftUI
import AVFoundation
import Speech
import Word7000Core

struct IntelligenceSettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var speech = SpeakingRecorder()
    @State private var permissionsRevision = 0
    @State private var askCloud = false
    @State private var paywall: PaywallReason?
    private var settings: IntelligenceSettings { .shared }

    var body: some View {
        Form {
            Group {
                Section {
                    Toggle(L.t("AI 建議", "AI suggestions"), isOn: Binding(
                        get: { settings.enabled }, set: { settings.enabled = $0; AppleSpeakingCoach.shared.refreshAvailability() }))
                        .accessibilityIdentifier("settings-ai-toggle")
                    Toggle(L.t("線上 AI（Claude）", "Online AI (Claude)"), isOn: Binding(
                        // On only once the learner has allowed it: before that nothing is sent.
                        get: { settings.cloudEnabled && settings.cloudConsent == true },
                        set: { on in
                            if on, settings.cloudConsent != true { settings.cloudEnabled = true; askCloud = true }
                            else { settings.cloudEnabled = on }
                            AppleSpeakingCoach.shared.refreshAvailability()
                        }))
                        .disabled(!settings.enabled)
                        .accessibilityIdentifier("settings-cloud-ai-toggle")
                    LabeledContent(L.t("線上 AI", "Online AI"), value: CloudAssistant.shared.statusText)
                        .accessibilityIdentifier("settings-cloud-ai-status")
                    LabeledContent(L.t("口說教練", "Speaking coach"), value: coachStatus)
                        .accessibilityIdentifier("settings-ai-status")
                    LabeledContent(L.t("掃描整理", "Scan assistance"), value: SmartScan.canOrganize ? L.t("可使用", "Available") : L.t("未啟用", "Unavailable"))
                } footer: {
                    Text(L.t("線上 AI 由 Anthropic 的 Claude 回答（Premium）。掃描整理連不上時改用裝置內 AI。關掉也不影響單字與練習。",
                             "Online AI is Anthropic's Claude (Premium). Scan assistance uses on-device AI when it can't connect. Turning it off leaves words and practice as they are."))
                }
                if CloudAssistant.shared.offered { plan }
                Section {
                    LabeledContent(L.t("麥克風", "Microphone"), value: microphoneStatus)
                    LabeledContent(L.t("離線語音辨識", "Offline transcription"), value: speechStatus)
                    Button { Task { await settings.refreshPolicy(force: true); await refresh() } } label: {
                        Label {
                            Text(L.t("重新檢查", "Check again"))
                        } icon: {
                            RefreshIcon(spinning: settings.checking && !reduceMotion)
                        }
                    }
                    .disabled(settings.checking)
                    if settings.checking { ProgressView() }
                    Button(L.t("開啟系統設定", "Open System Settings")) {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }
                Section {
                    Text(L.t("錄音不會上傳，離開練習頁即刪除。口說回答和 AI 建議不會存入帳號，回答在離開這題後清除。", "Recordings are never uploaded and are deleted when you leave the practice sheet. Speaking answers and AI suggestions are not saved to your account; answers are cleared when you leave the question."))
                    Text(L.t("只有在你允許線上 AI 後，使用時才會把你的文字回答、掃描的單字表照片或辨識出的文字、查詢的單字與你對它的提問，或你要求分析時的學習次數與常忘記的字，傳送到第三方 AI 服務 Anthropic, PBC（美國）的 Claude 產生建議，不包含錄音、姓名、Email 或帳號資料。不允許或只用裝置內 AI 時，這些內容都留在 iPhone 上。", "Only after you allow online AI, using it sends your typed or spoken answer text, the photo of a word list you scan or the text read from it, the word you look up and any question you ask about it, or, when you ask for an analysis, your practice counts and most-forgotten words to a third-party AI service, Claude by Anthropic, PBC (USA), to produce suggestions, without recordings, your name, email or account details. If you don't allow it, or use on-device AI only, all of it stays on this iPhone."))
                    Text(L.t("AI 的單字解說、提問回答和測驗講解會保存在這支 iPhone 上，再看時不必重新產生，也不會上傳到帳號。", "AI word explanations, answers to your questions and quiz explanations are kept on this iPhone so they open again without being regenerated; they are not uploaded to your account."))
                    Text(L.t("為了公平分配線上 AI，伺服器只記錄每個帳號每天的使用次數，不記錄內容。", "To share online AI fairly, the server counts requests per account per day, without their content."))
                    Text(L.t("登入與學習同步仍依原本的隱私權政策處理。", "Sign-in and learning sync still follow the existing privacy policy."))
                } header: { Text(L.t("隱私", "Privacy")) }
            }
            .listRowBackground(StyledRowBackground())
        }
        .warmList()
        .cloudConsentAlert(isPresented: $askCloud) { AppleSpeakingCoach.shared.refreshAvailability() }
        .sheet(item: $paywall) { reason in PaywallView(reason: reason) }
        .navigationTitle(L.t("AI 與錄音", "AI and recording"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await refresh() }
        .onChange(of: phase) { _, value in if value == .active { Task { await refresh() } } }
        .animation(reduceMotion ? nil : Motion.reveal, value: settings.checking)
        .sensoryFeedback(.selection, trigger: settings.enabled) { _, _ in model.settings.hapticsEnabled ?? true }
        .sensoryFeedback(.selection, trigger: settings.cloudEnabled) { _, _ in model.settings.hapticsEnabled ?? true }
    }

    /// Free and Plus side by side, with the learner's own plan marked.
    private var plan: some View {
        let tier = CloudAssistant.shared.tier
        let known = CloudAssistant.shared.tierKnown
        return Section {
            // The online AI is a Plus feature; without it the app uses what
            // the iPhone itself can do.
            PlanRow(title: "Premium",
                    model: L.t("Claude · 口說、解說與分析深度思考", "Claude · Deeper reasoning for coaching, explanations and insights"),
                    daily: PlusAI.plusDaily, current: known && tier != .free)
            if let remaining = CloudAssistant.shared.remainingText {
                LabeledContent(L.t("今天", "Today"), value: remaining)
                    .accessibilityIdentifier("settings-ai-remaining")
            }
            if tier != .plus {
                Button { paywall = .locked(.smartAI) } label: {
                    Label(L.t("訂閱 Premium，解鎖傻貓 AI 老師", "Subscribe to Premium for Silly Cat's AI tutor"), systemImage: "sparkles")
                }
                .accessibilityIdentifier("settings-ai-upgrade")
            }
        } header: {
            Text(L.t("AI 方案", "AI plan"))
        } footer: {
            Text(L.t("前 7 天免費用 Premium 等級 AI，次數每天重置。",
                     "Premium-level AI free for your first 7 days; resets daily."))
        }
    }

    private func refresh() async {
        permissionsRevision += 1
        AppleSpeakingCoach.shared.refreshAvailability()
        await speech.refresh(language: L.zh ? "en-US" : "zh-TW")
    }
    private var microphoneStatus: String {
        _ = permissionsRevision
        switch AVAudioApplication.shared.recordPermission {
        case .granted: return L.t("已允許", "Allowed")
        case .denied: return L.t("未允許", "Not allowed")
        default: return L.t("尚未要求", "Not requested")
        }
    }
    private var speechStatus: String {
        switch speech.support {
        case .checking: L.t("檢查中", "Checking")
        case .modern: L.t("此語言可使用", "Available for this language")
        case .legacy:
            SFSpeechRecognizer.authorizationStatus() == .denied || SFSpeechRecognizer.authorizationStatus() == .restricted
                ? L.t("尚未允許辨識", "Recognition not allowed")
                : L.t("此語言可使用", "Available for this language")
        case .download:
            speech.preparing ? L.t("正在自動下載", "Downloading automatically")
                : L.t("連上網路後會自動下載", "Downloads automatically when online")
        case .unavailable: L.t("此裝置或語言未支援", "Device or language unsupported")
        }
    }
    private var coachStatus: String {
        switch AppleSpeakingCoach.shared.availability {
        case .ready: L.t("可使用", "Available")
        case .unsupported: L.t("Premium 功能", "Premium feature")
        case .disabled, .preparing, .unsupportedLanguage: L.t("暫時無法使用", "Temporarily unavailable")
        case .paused: L.t("目前已關閉", "Currently off")
        case .unavailable: L.t("暫時無法使用", "Temporarily unavailable")
        }
    }
}

/// "Check again"'s arrow turns while the check runs (it pulses before iOS 18).
private struct RefreshIcon: View {
    var spinning: Bool

    var body: some View {
        if #available(iOS 18.0, *) {
            Image(systemName: "arrow.clockwise")
                .symbolEffect(.rotate, options: .repeating, isActive: spinning)
        } else {
            Image(systemName: "arrow.clockwise")
                .symbolEffect(.pulse, options: .repeating, isActive: spinning)
        }
    }
}

private struct PlanRow: View {
    let title: String
    let model: String
    let daily: Int
    let current: Bool

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.semibold))
                Text(model).font(.caption).foregroundStyle(.secondary)
                Text(L.t("每天 \(daily) 次", "\(daily) a day")).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if current {
                Text(L.t("目前方案", "Current")).font(.caption.weight(.semibold))
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Palette.accent.opacity(0.15), in: Capsule())
                    .foregroundStyle(Palette.accent)
                    .popIn(delay: 0.2)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
