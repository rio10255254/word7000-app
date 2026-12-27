import Foundation
import Observation
import SwiftUI
import Word7000Core

/// First choice for every AI feature: Anthropic's Claude through the `ai` service.
/// Callers fall back to the on-device model (or to no AI) whenever this throws.
@MainActor @Observable
final class CloudAssistant {
    static let shared = CloudAssistant()

    /// Set at launch; the session it holds signs each request.
    @ObservationIgnored weak var account: AccountModel?
    /// Set at launch; its signed subscription unlocks the Plus model on the server.
    @ObservationIgnored weak var plus: PlusModel?
    private(set) var lastFailure: CloudAI.Failure?
    /// The plan and today's allowance, as the server last reported them.
    private(set) var usage: CloudAI.Usage?
    /// After Claude was rate limited or overloaded, wait a moment before asking again
    /// so learners get the on-device answer quickly instead of another wait.
    @ObservationIgnored private var pausedUntil: Date?

    private init() {}

    private var reachable: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-uiTestingReset") { return false }
        #endif
        // The online AI is a Plus feature: signed in with Apple and subscribed.
        return account?.canUseCloudAI == true && plus?.subscribed == true
    }

    /// The online AI could be used once the learner agrees.
    var offered: Bool { reachable && IntelligenceSettings.shared.cloudOffered }
    var needsConsent: Bool { offered && IntelligenceSettings.shared.cloudConsent == nil }
    /// The same for having a spoken answer checked, which may be the free try.
    var needsCoachConsent: Bool { (offered || freeCheckLeft) && IntelligenceSettings.shared.cloudConsent == nil }

    /// Signed in without Plus: one spoken answer checked for free, once per
    /// account, to see what checking does. The server keeps the count; the
    /// phone remembers it too, so the key says what it will really do.
    var freeCheckLeft: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-uiTestingReset") { return false }
        #endif
        guard account?.canUseCloudAI == true, plus?.subscribed != true, let owner = account?.session?.user.id else { return false }
        return IntelligenceSettings.shared.freeCoachCheckOffered && !freeChecksUsed.contains(owner)
    }

    private static let freeChecksKey = "intelligence.freeCoachChecksUsed"
    private var freeChecksUsed = Set(UserDefaults.standard.stringArray(forKey: CloudAssistant.freeChecksKey) ?? [])

    private func noteFreeCheckUsed() {
        guard let owner = account?.session?.user.id else { return }
        freeChecksUsed.insert(owner)
        UserDefaults.standard.set(Array(freeChecksUsed), forKey: Self.freeChecksKey)
    }
    /// Agreed to text before photos were asked about: ask again before a scan.
    var needsPhotoConsent: Bool {
        offered && IntelligenceSettings.shared.cloudConsent == true && IntelligenceSettings.shared.cloudPhotoConsent == nil
    }
    /// The online AI will be tried for the next request.
    var ready: Bool {
        guard reachable, IntelligenceSettings.shared.cloudAllowed, lastFailure != .quota || !sameDay else { return false }
        return pausedUntil.map { Date() >= $0 } ?? true
    }

    /// Remarks in a role-play are an extra: they leave the last of the day's
    /// allowance to the answers and questions the learner asks about.
    var reactionsReady: Bool {
        ready && (usage == nil || usageDay != DayMath.today() || (usage?.remaining ?? 0) > 15)
    }

    @ObservationIgnored private var quotaDay = DayMath.today()
    private var sameDay: Bool { quotaDay == DayMath.today() }

    func run<Value: Decodable>(_ kind: CloudAI.Kind, _ input: [String: JSONValue], as type: Value.Type = Value.self) async throws -> Value {
        let free = kind == .coach && freeCheckLeft && IntelligenceSettings.shared.cloudConsent == true
        guard free || ready, let account else { throw CloudAI.Failure.unavailable }
        do {
            let reply = try await account.runAI(kind, input: input, entitlement: plus?.entitlementJWS, as: type)
            lastFailure = nil
            // The free check says nothing about a day's allowance.
            if free { noteFreeCheckUsed(); return reply.value }
            if let usage = reply.usage { self.usage = usage; usageDay = DayMath.today() }
            return reply.value
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            let failure = (error as? CloudAI.Failure) ?? .unavailable
            // A role-play's small remark that did not come holds nothing else up.
            if kind == .react, failure != .quota { throw failure }
            lastFailure = failure
            switch failure {
            case .busy: pausedUntil = Date().addingTimeInterval(45)
            case .quota:
                quotaDay = DayMath.today()
                if let usage { self.usage = CloudAI.Usage(tier: usage.tier, limit: usage.limit, remaining: 0) }
            case .unavailable: pausedUntil = Date().addingTimeInterval(20)
            // The server has the last word: used on another iPhone, say.
            case .plusRequired: if free { noteFreeCheckUsed() }
            case .invalidInput, .signInRequired: break
            }
            throw failure
        }
    }

    /// For the settings screen.
    var statusText: String {
        if !IntelligenceSettings.shared.enabled || !IntelligenceSettings.shared.cloudEnabled { return L.t("已關閉", "Off") }
        if IntelligenceSettings.shared.policy?.cloudEnabled == false { return L.t("暫停中", "Paused") }
        if !reachable { return L.t("連線後可使用", "Available when online") }
        switch IntelligenceSettings.shared.cloudConsent {
        case nil: return L.t("第一次使用時詢問", "Asks before first use")
        case false?: return L.t("只用裝置內 AI", "On-device only")
        case true?:
            if lastFailure == .quota, sameDay { return L.t("今日額度已用完", "Today's allowance used") }
            if lastFailure == .busy { return L.t("使用人數多，暫用裝置內 AI", "Busy, using on-device AI") }
            return planLabel
        }
    }

    @ObservationIgnored private var usageDay = DayMath.today()

    /// False until the server first answers, unless the learner subscribes.
    var tierKnown: Bool { plus?.subscribed == true || usage != nil }

    /// What the learner gets, for settings rows and answer footers.
    var tier: CloudAI.Tier {
        if plus?.subscribed == true { return .plus }
        return usage?.tier ?? .free
    }

    var planLabel: String {
        switch tier {
        case .plus: L.t("Premium · 深度思考", "Premium · Deeper reasoning")
        case .trial: L.t("試用 · 深度思考", "Trial · Deeper reasoning")
        case .free: L.t("免費版 · 快速回答", "Free · Quick answers")
        }
    }

    /// "12 left today", once the server has said.
    var remainingText: String? {
        guard let usage, usageDay == DayMath.today() else { return nil }
        return L.t("今天還剩 \(usage.remaining) / \(usage.limit) 次", "\(usage.remaining) of \(usage.limit) left today")
    }

    /// Free learners see a gentle nudge toward the Plus model.
    var showsUpgrade: Bool { offered && tierKnown && tier == .free }
}

/// Daily online AI answers for Plus (the server's AI_PLUS_LIMIT). Only
/// subscribers have the online AI.
enum PlusAI {
    static let plusDaily = 60
}

extension L {
    // Apple (guidelines 5.1.1 and 5.1.2) asks that the learner be told what is
    // sent, who it goes to, and be asked to allow it before anything goes to a
    // third-party AI. Each of those is said plainly, as a question with Allow
    // and Don't Allow, never as a notice with only "OK".
    static var cloudConsentTitle: String { t("允許把資料傳給 Anthropic 嗎？", "Allow sharing data with Anthropic?") }
    static var cloudConsentWho: String {
        t("Premium 的 AI 功能（口說教練與對話、單字解說與提問、測驗講解、掃描、單字建議、學習分析），以及免費的一次口說批改，使用第三方 AI 服務：Anthropic, PBC（美國）的 Claude。",
          "Premium's AI features (speaking coach and conversation, word explanations and questions, quiz explanations, scanning, word suggestions, learning insights) and the one free speaking check use a third-party AI service: Claude by Anthropic, PBC (USA).")
    }
    static var cloudConsentSentHeader: String { t("你允許後，使用這些功能時會傳送給 Anthropic：", "If you allow it, using these features sends to Anthropic:") }
    static var cloudConsentSent: [String] {
        [t("你輸入或說出的回答與問題（文字）", "The answers and questions you type or say (as text)"),
         t("相關的單字與題目", "The related words and questions"),
         t("掃描時拍的單字表照片", "Photos of word lists you scan"),
         t("要求學習分析時：最近 14 天的練習摘要", "For learning insights: a 14-day practice summary")]
    }
    static var cloudConsentNotSent: String { t("不會傳送：錄音、姓名、Email 或帳號資料。", "Never sent: recordings, your name, email or account details.") }
    static var cloudConsentAfter: String {
        t("不允許也能照常學習：不會傳送任何資料，AI 功能改用 iPhone 上的 AI 或暫停。隨時可以在「設定 → AI 與錄音」更改。",
          "If you don't allow it, nothing is sent and you can keep learning: AI features use your iPhone instead or pause. Change this anytime in Settings → AI and recording.")
    }
    static var cloudConsentAllow: String { t("允許", "Allow") }
    static var cloudConsentDecline: String { t("不允許", "Don't Allow") }
}

/// The learner's one answer about the online AI, from the question sheet or
/// from the Premium welcome.
@MainActor
enum CloudConsent {
    static func allow() {
        IntelligenceSettings.shared.cloudConsent = true
        IntelligenceSettings.shared.cloudPhotoConsent = true
    }

    static func decline() {
        // Asked again only for photos: "no" keeps the text agreement.
        if IntelligenceSettings.shared.cloudConsent != true { IntelligenceSettings.shared.cloudConsent = false }
        IntelligenceSettings.shared.cloudPhotoConsent = false
    }
}

/// Who gets what, and what never goes: the body of the question, in the
/// sheet and in the Premium welcome alike.
struct CloudConsentDetails: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L.cloudConsentWho)
            VStack(alignment: .leading, spacing: 6) {
                Text(L.cloudConsentSentHeader).fontWeight(.semibold)
                ForEach(L.cloudConsentSent, id: \.self) { item in
                    Label(item, systemImage: "arrow.up.circle")
                }
            }
            Label(L.cloudConsentNotSent, systemImage: "lock.fill")
            Text(L.cloudConsentAfter).foregroundStyle(Palette.secondaryLabel)
            Link(destination: URL(string: "https://word7000-app.rio10255254.workers.dev/privacy.html")!) {
                Label(L.privacyPolicy, systemImage: "arrow.up.right.square")
                    .foregroundStyle(Palette.accentText)
            }
            .font(.subheadline.weight(.semibold))
        }
        .font(.subheadline)
        .foregroundStyle(Palette.ink)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("cloud-consent-details")
    }
}

/// The one-time question before anything is sent to the online AI. It waits
/// for an answer: it cannot be swiped away.
private struct CloudConsentSheet: View {
    let answer: (Bool) -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Mascot(mood: .thinking, size: 60)
                    .accessibilityHidden(true)
                Text(L.cloudConsentTitle)
                    .font(.display(.title3, weight: .heavy))
                    .foregroundStyle(Palette.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                CloudConsentDetails()
                VStack(spacing: 10) {
                    Button { answer(true) } label: {
                        Text(L.cloudConsentAllow).font(.headline).frame(maxWidth: .infinity)
                    }
                    .prominentAction()
                    .accessibilityIdentifier("cloud-consent-allow")
                    Button { answer(false) } label: {
                        Text(L.cloudConsentDecline).font(.headline).frame(maxWidth: .infinity)
                    }
                    .secondaryAction()
                    .accessibilityIdentifier("cloud-consent-decline")
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, Metrics.gutter + 4)
            .padding(.top, 24)
            .padding(.bottom, 12)
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.large])
        .presentationCornerRadius(28)
        .presentationBackground(Palette.background)
        .interactiveDismissDisabled()
    }
}

private struct CloudConsentAlert: ViewModifier {
    @Binding var isPresented: Bool
    var then: () -> Void
    /// The answer, acted on once the sheet has gone.
    @State private var answered: Bool?

    func body(content: Content) -> some View {
        content.sheet(isPresented: $isPresented, onDismiss: {
            guard let allowed = answered else { return }
            answered = nil
            if allowed { CloudConsent.allow() } else { CloudConsent.decline() }
            then()
        }) {
            CloudConsentSheet { allowed in
                answered = allowed
                isPresented = false
            }
        }
    }
}

extension View {
    /// Shows the online AI question; `then` runs after either answer.
    func cloudConsentAlert(isPresented: Binding<Bool>, then: @escaping () -> Void) -> some View {
        modifier(CloudConsentAlert(isPresented: isPresented, then: then))
    }
}
