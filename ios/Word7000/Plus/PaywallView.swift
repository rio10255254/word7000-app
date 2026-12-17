import StoreKit
import SwiftUI
import Word7000Core

/// The Plus paywall: what it adds (the feature that brought the learner here
/// first), the two plans with the yearly one preselected, and one button.
/// Price, period and auto-renewal are always on screen, as the App Store asks.
struct PaywallView: View {
    @Environment(PlusModel.self) private var plus
    @Environment(AppModel.self) private var model
    @Environment(AccountModel.self) private var account
    @Environment(\.dismiss) private var dismiss
    @Environment(\.purchase) private var purchase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var reason: PaywallReason

    @State private var selectedID: String?
    @State private var busy = false
    @State private var purchased = false
    /// Plus belongs to an Apple ID: a guest signs in first.
    @State private var signInOpen = false
    @State private var afterSignIn: (() -> Void)?
    @State private var notice: String?
    @State private var appeared = false
    /// Bumped when a purchase or restore fails, so the button gives a small shake.
    @State private var failures = 0
    /// The cat's goodbye: asked once a day, when the paywall is closed unbought.

    private var selected: PlusPlan? { plus.plans.first { $0.id == selectedID } ?? plus.plans.first }

    var body: some View {
        ZStack {
            if purchased {
                PlusWelcomeView { dismiss() }
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            } else {
                offer
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : Motion.reveal, value: purchased)
        .sensoryFeedback(.success, trigger: purchased) { _, now in now && (model.settings.hapticsEnabled ?? true) }
        .sensoryFeedback(.error, trigger: failures) { _, _ in model.settings.hapticsEnabled ?? true }
        .interactiveDismissDisabled(busy)
        .task {
            if plus.plansState != .loaded { await plus.loadPlans() }
            if selectedID == nil { selectedID = plus.plans.first(where: \.yearly)?.id ?? plus.plans.first?.id }
        }
        .onAppear {
            plus.paywallOpened()
            withAnimation(reduceMotion ? nil : Animation.smooth(duration: 0.6)) { appeared = true }
            Usage.log("paywall_view", reason.usageSource)
        }
        .onDisappear { plus.paywallClosed() }
        .onChange(of: plus.subscribed) { _, subscribed in
            if subscribed { purchased = true }
        }
    }

    // MARK: The offer

    private var offer: some View {
        ScrollView {
            VStack(spacing: 18) {
                hero
                // What it is worth first, then what it costs and how the trial goes.
                benefits
                if let days = selected?.freeTrialDays, let plan = selected {
                    TrialTimeline(days: days, price: plan.displayPrice, yearly: plan.yearly)
                }
                plans
                    .disabled(busy)
                // Testers asked why an app about words charges at all: the AI does.
                // Said right under the prices, where the question comes up.
                VStack(alignment: .leading, spacing: 6) {
                    Label(P.whyTitle, systemImage: "heart.text.square")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Palette.review)
                    Text(P.whyBody)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .card()
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("paywall-why")
                PlusComparison()
                    .padding(14)
                    .card()
                Text(P.freeForever)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 8)
                if !plus.subscribed {
                    // The cat's word for anyone about to close, right where they look last.
                    HStack(alignment: .center, spacing: 8) {
                        Mascot(mood: .smug, size: 40)
                        MascotBubble(text: P.goodbyeText(mastered: model.stats.mastered, trialDays: selected?.freeTrialDays), pointing: .leading)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("paywall-cat-goodbye")
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 12)
        }
        .scrollIndicators(.hidden)
        .background(alignment: .top) { PlusGlow().frame(height: 360).ignoresSafeArea() }
        .background { AmbientBackground(tint: Palette.review) }
        .safeAreaInset(edge: .bottom, spacing: 0) { purchaseBar }
        .sheet(isPresented: $signInOpen, onDismiss: {
            let action = afterSignIn
            afterSignIn = nil
            if account.isPermanent { action?() }
        }) {
            SignInSheet(reason: .plus)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack {
                Spacer()
                Button { close() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 32)
                        .background(Palette.fill, in: Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(L.close)
                .accessibilityIdentifier("paywall-close")
                .disabled(busy)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background { PaperBarBackground(edge: .top) }
        }
    }

    /// Closing never asks twice: the cat has its word on the page instead
    /// (a dialog in the way of leaving is the kind of pressure App Review rejects).
    private func close() {
        dismiss()
    }

    private var hero: some View {
        VStack(spacing: 10) {
            PlusIcon(size: 56, shimmer: true)
                .symbolEffect(.bounce, options: .nonRepeating, value: appeared)
                .scaleEffect(appeared || reduceMotion ? 1 : 0.6)
                .opacity(appeared ? 1 : 0)
                .modifier(GentleFloat(active: !reduceMotion))
                // The companion cheering beside the Plus mark.
                .overlay(alignment: .bottomTrailing) {
                    Mascot(mood: .cheer, size: 42, hop: appeared ? 1 : 0)
                        .offset(x: 40, y: 10)
                        .opacity(appeared ? 1 : 0)
                }
            Text(L.t("單字貓 Premium", "WordCat Premium"))
                .font(.display(.title, weight: .heavy))
            Text(P.headline(reason))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            // With an exam coming: the days left, the most honest urgency there is.
            if let days = CatMemory.shared.daysToExam, days <= 180 {
                Label(P.examCountdown(days), systemImage: "timer")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Palette.miss)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Palette.miss.opacity(0.12), in: Capsule())
                    .popIn(delay: 0.25)
                    .accessibilityIdentifier("paywall-exam-countdown")
            }
            if let line = P.progressLine(mastered: model.stats.mastered, streak: model.progress.streak) {
                Label(line, systemImage: "flame.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.review)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Palette.review.opacity(0.12), in: Capsule())
                    .popIn(delay: 0.35)
            }
        }
    }

    private var benefits: some View {
        VStack(spacing: 0) {
            ForEach(Array(PlusBenefit.ordered(for: reason).enumerated()), id: \.element.feature) { index, benefit in
                if index > 0 { Divider().padding(.leading, 58) }
                PlusBenefitRow(benefit: benefit, highlighted: benefit.feature == reason.feature)
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared || reduceMotion ? 0 : 14)
                    .animation(reduceMotion ? nil : Animation.smooth(duration: 0.5).delay(0.12 + Double(index) * 0.07), value: appeared)
            }
        }
        .padding(.vertical, 4)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
    }

    @ViewBuilder
    private var plans: some View {
        switch plus.plansState {
        case .loaded:
            VStack(spacing: 10) {
                ForEach(Array(plus.plans.enumerated()), id: \.element.id) { offset, plan in
                    PlanCard(plan: plan, selected: plan.id == selected?.id) {
                        withAnimation(reduceMotion ? nil : Motion.pop) { selectedID = plan.id }
                    }
                    .entrance(offset + 1, distance: 12)
                }
            }
            .sensoryFeedback(.selection, trigger: selectedID) { _, _ in model.settings.hapticsEnabled ?? true }
        case .loading:
            VStack(spacing: 10) {
                ForEach(PlusPlan.samples) { plan in
                    PlanCard(plan: plan, selected: plan.yearly) {}
                }
            }
            .redacted(reason: .placeholder)
            .phaseAnimator(reduceMotion ? [1.0] : [0.45, 1.0]) { content, opacity in content.opacity(opacity) } animation: { _ in .easeInOut(duration: 0.8) }
            .allowsHitTesting(false)
        case .unavailable:
            VStack(spacing: 10) {
                Image(systemName: "wifi.exclamationmark").font(.title2).foregroundStyle(.secondary)
                Text(P.plansUnavailable).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button(P.retry) { Task { await plus.loadPlans(); selectedID = plus.plans.first(where: \.yearly)?.id } }
                    .font(.subheadline.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .card()
        }
    }

    // MARK: Purchase

    private var purchaseBar: some View {
        VStack(spacing: 10) {
            if let notice {
                Text(notice)
                    .font(.footnote)
                    .foregroundStyle(Palette.review)
                    .multilineTextAlignment(.center)
                    .transition(.opacity)
            }
            if plus.needsSignIn {
                Text(P.signInForTrialNote)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            Button { buy() } label: {
                ZStack {
                    Text(plus.needsSignIn ? P.signInForTrial : P.cta(selected)).font(.headline).opacity(busy ? 0 : 1)
                    if busy { ProgressView().tint(.white) }
                }
                .frame(maxWidth: .infinity)
                .animation(reduceMotion ? nil : Motion.reveal, value: busy)
            }
            .prominentAction()
            .disabled((selected == nil && !plus.needsSignIn) || busy)
            .shake(trigger: failures, enabled: !reduceMotion)
            .accessibilityIdentifier("paywall-subscribe")
            Text(P.renewalTerms(selected))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            HStack(spacing: 14) {
                Button(P.restore) { restore() }
                Link(L.privacyPolicy, destination: URL(string: "https://word7000-app.rio10255254.workers.dev/privacy.html")!)
                Link(P.terms, destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
            }
            .font(.caption.weight(.medium))
            .disabled(busy)
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background { PaperBarBackground() }
        .animation(reduceMotion ? nil : Motion.reveal, value: notice)
    }

    /// A guest signs in with Apple first, so the subscription belongs to an
    /// account that keeps their progress; then the purchase goes on.
    private func withAccount(_ action: @escaping () -> Void) {
        guard plus.needsSignIn, account.configured else { action(); return }
        afterSignIn = action
        signInOpen = true
    }

    private func buy() {
        withAccount {
            if plus.subscribed { purchased = true; return }
            purchaseSelected()
        }
    }

    private func purchaseSelected() {
        guard let plan = selected else { return }
        notice = nil
        busy = true
        Task {
            let outcome = await plus.purchase(plan, with: purchase)
            busy = false
            switch outcome {
            case .purchased: purchased = true
            case .pending: notice = P.pending
            case .failed: notice = P.failed; failures += 1
            case .cancelled: break
            }
        }
    }

    private func restore() {
        withAccount { restoreNow() }
    }

    private func restoreNow() {
        notice = nil
        busy = true
        Task {
            let result = await plus.restore()
            busy = false
            switch result {
            case .restored: purchased = true
            case .noneFound: notice = P.nothingToRestore
            case .failed: notice = P.restoreFailed; failures += 1
            case .cancelled: break
            }
        }
    }
}

// MARK: - Pieces

/// The Plus mark: sparkles on the accent gradient.
struct PlusIcon: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var size: CGFloat = 30
    /// A slow band of light passes over the icon now and then (the paywall's hero).
    var shimmer = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
        Image(systemName: "sparkles")
            .font(.system(size: size * 0.48, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(PlusStyle.gradient, in: shape)
            .overlay {
                if shimmer && !reduceMotion {
                    ShimmerBand().clipShape(shape).allowsHitTesting(false)
                }
            }
            .shadow(color: Palette.accent.opacity(size > 40 ? 0.35 : 0), radius: 16, y: 8)
    }
}

/// A diagonal glint that sweeps across, rests, and sweeps again.
private struct ShimmerBand: View {
    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            LinearGradient(colors: [.white.opacity(0), .white.opacity(0.55), .white.opacity(0)],
                           startPoint: .leading, endPoint: .trailing)
                .frame(width: width * 0.45)
                .rotationEffect(.degrees(20))
                .phaseAnimator([false, true]) { content, across in
                    content.offset(x: across ? width * 1.3 : -width * 0.8)
                } animation: { across in
                    across ? Animation.easeInOut(duration: 0.9).delay(1.6) : Animation.linear(duration: 0.01).delay(0.2)
                }
        }
    }
}

/// Bobs gently up and down, for a hero mark that should feel alive.
private struct GentleFloat: ViewModifier {
    var active: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if active {
            content.phaseAnimator([false, true]) { view, up in
                view.offset(y: up ? -4 : 2)
            } animation: { _ in Animation.easeInOut(duration: 2.2) }
        } else {
            content
        }
    }
}

enum PlusStyle {
    /// Ochre warming into terracotta, like polished copper.
    static let gradient = LinearGradient(colors: [Palette.review, Palette.accent], startPoint: .topLeading, endPoint: .bottomTrailing)
}

/// A soft, slowly drifting wash of the Plus colors behind the header.
struct PlusGlow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// It drifts for a little while, then rests: a blur this size redrawn
    /// for as long as the page is open costs battery for nothing.
    @State private var resting = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion || resting)) { context in
            let t = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate
            ZStack {
                Circle().fill(Palette.accent.opacity(0.28))
                    .frame(width: 260).offset(x: -70 + sin(t / 3) * 30, y: -60 + cos(t / 4) * 20)
                Circle().fill(Palette.chinese.opacity(0.24))
                    .frame(width: 240).offset(x: 90 + cos(t / 3.5) * 30, y: -30 + sin(t / 2.5) * 20)
            }
            .blur(radius: 60)
            .frame(maxWidth: .infinity)
        }
        .mask(LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom))
        .accessibilityHidden(true)
        .task {
            try? await Task.sleep(for: .seconds(12))
            resting = true
        }
    }
}

struct PlusBenefit {
    var feature: PlusFeature
    var icon: String
    var title: String
    var detail: String

    static var all: [PlusBenefit] {
        [
            PlusBenefit(feature: .smartAI, icon: "sparkles", title: P.benefitSmartAI, detail: P.benefitSmartAIDetail),
            PlusBenefit(feature: .scan, icon: "doc.text.viewfinder", title: P.benefitScan, detail: P.benefitScanDetail),
            PlusBenefit(feature: .history, icon: "chart.line.uptrend.xyaxis", title: P.benefitHistory, detail: P.benefitHistoryDetail),
            PlusBenefit(feature: .examPractice, icon: "timer", title: P.benefitExam, detail: P.benefitExamDetail),
        ]
    }

    /// The feature the learner just reached for goes first.
    static func ordered(for reason: PaywallReason) -> [PlusBenefit] {
        guard let feature = reason.feature else { return all }
        return all.filter { $0.feature == feature } + all.filter { $0.feature != feature }
    }
}

struct PlusBenefitRow: View {
    var benefit: PlusBenefit
    var highlighted = false

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: benefit.icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(highlighted ? .white : Palette.accent)
                .frame(width: 32, height: 32)
                .background(highlighted ? AnyShapeStyle(PlusStyle.gradient) : AnyShapeStyle(Palette.accent.opacity(0.12)), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(benefit.title).font(.subheadline.weight(.semibold))
                Text(benefit.detail).font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}

/// One plan: radio, name, what it comes to per month, and the price.
struct PlanCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var plan: PlusPlan
    var selected: Bool
    var choose: () -> Void

    var body: some View {
        Button(action: choose) {
            HStack(spacing: 14) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(selected ? Palette.accent : Palette.tertiaryLabel)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: reduceMotion ? false : selected)
                VStack(alignment: .leading, spacing: 3) {
                    Text(plan.yearly ? P.yearly : P.monthly).font(.headline)
                    Text(plan.perMonth.map { month in plan.perDay.map { P.perMonthAndDay(month, $0) } ?? P.perMonth(month) } ?? P.monthlyDetail)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 3) {
                    Text(plan.displayPrice).font(.display(.title3, weight: .bold)).monospacedDigit()
                    Text(plan.yearly ? P.perYear : P.perMonthUnit).font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(16)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(selected ? Palette.accent : Palette.separator.opacity(0.5), lineWidth: selected ? 2 : 1)
            }
            .overlay(alignment: .topTrailing) {
                if plan.monthsSaved > 0 {
                    Text(P.saveMonths(plan.monthsSaved))
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Palette.surface)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Palette.review, in: Capsule())
                        .shadow(color: Palette.review.opacity(0.35), radius: 4, y: 2)
                        .offset(x: -14, y: -10)
                }
            }
            .shadow(color: Palette.accent.opacity(selected ? 0.22 : 0), radius: 12, y: 6)
            .scaleEffect(selected ? 1 : 0.98)
            .animation(reduceMotion ? nil : Motion.pop, value: selected)
        }
        .buttonStyle(SoftPressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(plan.yearly ? "plan-yearly" : "plan-monthly")
    }
}

/// A free trial step by step, as the best paywalls show it, so starting one
/// feels safe: everything today, a reminder of when it ends, and the day
/// the first payment would come (nothing if cancelled before).
struct TrialTimeline: View {
    var days: Int
    var price: String
    var yearly: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            step(icon: "lock.open.fill", tint: Palette.known, title: P.timelineToday, detail: P.timelineTodayDetail, last: false)
            step(icon: "calendar.badge.clock", tint: Palette.review, title: P.timelineBefore(days), detail: P.timelineBeforeDetail, last: false)
            step(icon: "creditcard.fill", tint: Palette.accent, title: P.timelineCharge(days), detail: P.timelineChargeDetail(price, yearly: yearly), last: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { PremiumSurface(radius: Metrics.cardRadius) }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("paywall-trial-timeline")
    }

    private func step(icon: String, tint: Color, title: String, detail: String, last: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Palette.surface)
                    .frame(width: 30, height: 30)
                    .background(tint, in: Circle())
                if !last {
                    Rectangle().fill(tint.opacity(0.35)).frame(width: 3).frame(minHeight: 18)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.bold)).foregroundStyle(Palette.ink)
                Text(detail).font(.footnote).foregroundStyle(Palette.secondaryLabel)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.bottom, last ? 0 : 10)
        }
    }
}

/// After a purchase: a short celebration and what is now unlocked.
struct PlusWelcomeView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var done: () -> Void
    @State private var shown = false
    /// Settled when the view appears: the online AI has not been agreed to yet.
    @State private var asksCloud = false

    var body: some View {
        VStack(spacing: 22) {
            Spacer()
            ZStack {
                PlusBurst()
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 84))
                    .foregroundStyle(PlusStyle.gradient)
                    .symbolEffect(.bounce, value: shown)
                    .popIn()
            }
            VStack(spacing: 8) {
                Text(P.welcomeTitle).font(.display(.largeTitle, weight: .heavy))
                Text(P.welcomeText).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .entrance(2)
            VStack(alignment: .leading, spacing: 12) {
                // Each unlocked feature ticks in, one after another.
                ForEach(Array(PlusBenefit.all.enumerated()), id: \.element.feature) { offset, benefit in
                    Label(benefit.title, systemImage: "checkmark.circle.fill")
                        .symbolRenderingMode(.multicolor)
                        .font(.body.weight(.medium))
                        .entrance(offset + 4, distance: 10)
                }
            }
            .padding(.top, 4)
            Spacer()
            if asksCloud {
                // Premium's AI is online first, on the iPhone as a fallback.
                // Apple asks for an explicit yes before anything goes to a
                // third-party AI, so it is asked here, once, instead of in
                // the middle of a scan or a chat later.
                Text(L.cloudConsentMessage)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("plus-welcome-cloud-note")
            }
            Button {
                if asksCloud { CloudConsent.allow() }
                done()
            } label: {
                Text(asksCloud ? L.cloudConsentStart : P.welcomeStart).font(.headline).frame(maxWidth: .infinity)
            }
            .prominentAction()
            .accessibilityIdentifier("plus-welcome-start")
            if asksCloud {
                Button(L.cloudConsentDecline) {
                    CloudConsent.decline()
                    done()
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(minHeight: 44)
                .accessibilityIdentifier("plus-welcome-cloud-decline")
            }
            Color.clear.frame(height: 12)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { AmbientBackground(tint: Palette.review) }
        .overlay(alignment: .top) {
            if !reduceMotion { ConfettiBurst().allowsHitTesting(false) }
        }
        .onAppear {
            shown = true
            let settings = IntelligenceSettings.shared
            asksCloud = settings.enabled && settings.cloudEnabled
                && (settings.cloudConsent == nil || (settings.cloudConsent == true && settings.cloudPhotoConsent == nil))
        }
    }
}

/// Dots that fly out once, like a small burst of confetti.
struct PlusBurst: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var fired = false
    private let colors: [Color] = [Palette.accent, Palette.chinese, Palette.review, Palette.known]

    var body: some View {
        ZStack {
            ForEach(0..<18, id: \.self) { index in
                let angle = Double(index) / 18 * 2 * .pi
                let distance: CGFloat = index.isMultiple(of: 2) ? 120 : 92
                RoundedRectangle(cornerRadius: 2)
                    .fill(colors[index % colors.count])
                    .frame(width: index.isMultiple(of: 3) ? 6 : 9, height: index.isMultiple(of: 3) ? 12 : 9)
                    .rotationEffect(.degrees(fired ? Double(index) * 40 : 0))
                    .offset(x: fired ? cos(angle) * distance : 0, y: fired ? sin(angle) * distance : 0)
                    .opacity(fired ? 0 : 1)
            }
        }
        .accessibilityHidden(true)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 1.1).delay(0.1)) { fired = true }
        }
    }
}
