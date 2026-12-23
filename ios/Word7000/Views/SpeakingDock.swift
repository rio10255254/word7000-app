import SwiftUI
import UIKit
import Word7000Core

// What every step of speaking shares: the bar at the bottom with the record
// key, who the learner is talking to, and hearing a line slowly. Repeating a
// line, answering a question and using one of today's words all keep the big
// key in the same place at the same size, Skip on its left, Next on its right.

/// One of the two keys beside the record key.
struct DockKey {
    var title: String
    var id: String
    var icon: String? = nil
    var tint: Color = Palette.accent
    var enabled = true
    /// Fills up while moving on by itself after this long.
    var countdown: Duration? = nil
    var action: () -> Void
}

/// The bar at the bottom of a speaking step: one line for what is going on
/// (listening, checking), the record key in the middle, Skip on the left until there is something to go
/// on with, and Next on the right. `corner` holds a small key on the big
/// one's shoulder (hearing one's take, typing instead).
struct SpeakingDock<Extra: View, Hint: View, Corner: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    let listener: LiveListener
    /// Something was said already: the key offers another take.
    var again: Bool
    var micID: String
    var micDisabled = false
    /// The record key has never been used here: once the line has been heard,
    /// a hand taps it.
    var invite = false
    /// The take ends by itself after this long a silence, drawn around the key.
    var endsAfter: TimeInterval? = nil
    var skip: DockKey
    var next: DockKey
    var onMic: () -> Void
    @ViewBuilder var extra: Extra
    @ViewBuilder var hint: Hint
    @ViewBuilder var corner: Corner

    @State private var handUp = false
    @State private var handPressed = false

    private var live: Bool { listener.listening }
    /// The learner's turn: nothing playing, nothing said yet.
    private var inviting: Bool {
        invite && !again && !listener.busy && !micDisabled && !voiceOver && AppRuntime.demos && Speaker.shared.activeText == nil
    }

    private func inviteTap() async {
        handPressed = false
        guard inviting else {
            withAnimation(.easeOut(duration: 0.15)) { handUp = false }
            return
        }
        try? await Task.sleep(for: .milliseconds(900))
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.3)) { handUp = true }
        guard !reduceMotion else { return }
        await TapDemo.play(times: 6) { handPressed = $0 }
    }

    var body: some View {
        VStack(spacing: 8) {
            extra
            hint
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(live ? Palette.miss : Palette.secondaryLabel)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.opacity)
                .frame(minHeight: 20)
            HStack(alignment: .center, spacing: 8) {
                skipKey
                mic
                nextKey
            }
            if let message = listener.message {
                VStack(spacing: 4) {
                    Text(message).font(.footnote).foregroundStyle(Palette.miss)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    // Only a permission is put right in Settings.
                    if listener.messageNeedsSettings {
                        Button(L.t("系統設定", "System Settings")) {
                            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                        }
                        .font(.footnote.weight(.semibold))
                        .buttonStyle(.borderless)
                    }
                }
                .transition(.opacity)
            }
        }
        .padding(.top, 6)
        .animation(reduceMotion ? nil : Motion.reveal, value: listener.message)
        .animation(reduceMotion ? nil : Motion.reveal, value: next.enabled)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("speaking-dock")
    }

    /// Steps aside once Next is on: there is nothing left to skip.
    private var skipKey: some View {
        Button(action: skip.action) {
            Text(skip.title).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: 50)
                .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressStyle())
        .foregroundStyle(Palette.secondaryLabel)
        .opacity(skip.enabled ? 1 : 0)
        .disabled(!skip.enabled)
        .accessibilityHidden(!skip.enabled)
        .accessibilityIdentifier(skip.id)
    }

    private var mic: some View {
        ZStack {
            if live && !reduceMotion { DockRing(listener: listener) }
            if live, let endsAfter { SilenceRing(listener: listener, limit: endsAfter) }
            Button(action: onMic) {
                Image(systemName: live ? "stop.fill" : again ? "arrow.counterclockwise" : "mic.fill")
                    .font(.system(size: 34, weight: .semibold))
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(MicKeyStyle(live: live, size: SpeakingDockMetrics.mic))
            .scaleEffect(handPressed ? 0.94 : 1)
            .disabled(micDisabled || listener.state == .requesting || listener.state == .finishing)
            .accessibilityLabel(live ? L.t("停止錄音", "Stop recording") : again ? L.t("再說一次", "Say it again") : L.t("開始說", "Start speaking"))
            .accessibilityHint(live ? L.t("說完會自動停", "It stops by itself when you're done") : "")
            .accessibilityIdentifier(micID)
        }
        .frame(width: SpeakingDockMetrics.mic + 28, height: SpeakingDockMetrics.mic + 24)
        .overlay(alignment: .bottomLeading) { corner.offset(x: -6, y: 4) }
        .overlay(alignment: .bottomTrailing) {
            if handUp, inviting {
                TapHand(pressed: handPressed, size: 34, tint: Palette.ink, label: L.t("按一下開始說", "Tap to speak"))
                    .offset(x: 2, y: 8)
                    .transition(.opacity)
            }
        }
        .task(id: inviting) { await inviteTap() }
    }

    private var nextKey: some View {
        Button(action: next.action) {
            HStack(spacing: 4) {
                Text(next.title).lineLimit(1).minimumScaleFactor(0.7)
                if let icon = next.icon { Image(systemName: icon) }
            }
            .font(.headline)
            .foregroundStyle(next.enabled ? .white : Palette.tertiaryLabel)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(next.enabled ? next.tint : Palette.fill, in: Capsule())
            .overlay(alignment: .leading) {
                if let countdown = next.countdown {
                    Rectangle().fill(.white.opacity(0.22))
                        .modifier(CountdownWipe(duration: countdown, reduceMotion: reduceMotion))
                        .clipShape(Capsule())
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressStyle())
        .disabled(!next.enabled)
        .accessibilityIdentifier(next.id)
    }
}

enum SpeakingDockMetrics {
    /// Big enough to find at once, small enough to leave the chat its room.
    static let mic: CGFloat = 88
}

/// How loud it is right now, around the key. A view of its own, so only the
/// ring is drawn again with every change of the microphone's level.
private struct DockRing: View {
    let listener: LiveListener

    var body: some View {
        Circle()
            .stroke(Palette.miss.opacity(0.3), lineWidth: 3)
            .frame(width: SpeakingDockMetrics.mic, height: SpeakingDockMetrics.mic)
            .scaleEffect(1.08 + CGFloat(listener.level) * 0.3)
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: listener.level)
            .accessibilityHidden(true)
    }
}

/// The silence so far, closing around the key: full, the take ends. Speaking
/// again empties it, so it shows without words that stopping is automatic.
private struct SilenceRing: View {
    let listener: LiveListener
    var limit: TimeInterval

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0 / 20)) { _ in
            // The pauses between words stay unmarked.
            let quiet = listener.silentFor - 0.35
            Circle()
                .trim(from: 0, to: min(1, max(0, quiet / max(0.1, limit - 0.35))))
                .stroke(Palette.miss, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: SpeakingDockMetrics.mic + 14, height: SpeakingDockMetrics.mic + 14)
        }
        .accessibilityHidden(true)
    }
}

/// A small round key on the record key's shoulder.
struct DockCornerKey: View {
    var icon: String
    var label: String
    var id: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.headline)
                .foregroundStyle(Palette.accent)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 38, height: 38)
                .background(Palette.surface, in: Circle())
                .overlay { Circle().strokeBorder(Palette.accent.opacity(0.35), lineWidth: 1.5) }
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(SoftPressStyle())
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
        .transition(.scale.combined(with: .opacity))
    }
}

/// The other person in a role-play: the first letter of who they are, the
/// same face in every step.
struct RoleAvatar: View {
    var name: String
    var size: CGFloat = 32
    /// The name is written beside it already.
    var named = false

    var body: some View {
        Text(String(name.prefix(1)))
            .font(.system(size: size * 0.42, weight: .heavy))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Circle().fill(LinearGradient(colors: [Palette.review.opacity(0.85), Palette.accent],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing)))
            .overlay(Circle().strokeBorder(.white.opacity(0.7), lineWidth: size > 34 ? 2 : 1.5))
            .accessibilityLabel(name)
            .accessibilityHidden(named || name.isEmpty)
    }
}

/// Hears a line at a learner's pace, whatever speed Settings has.
struct SlowSpeakButton: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var text: String
    var language: String

    var body: some View {
        let playing = Speaker.shared.activeText == text && Speaker.shared.activeLanguage == language && Speaker.shared.activeSlow
        Button {
            Speaker.shared.speak(text, language: language, preferences: model.settings.speech ?? SpeechPreferences(), slow: true)
        } label: {
            Image(systemName: playing ? "tortoise.fill" : "tortoise")
                .font(.title3)
                .foregroundStyle(Palette.accent)
                .symbolEffect(.pulse, options: .repeating, isActive: playing && !reduceMotion)
                .frame(width: 44, height: 44)
                .background(Palette.accent.opacity(playing ? 0.14 : 0), in: Circle())
        }
        .buttonStyle(SoftPressStyle())
        .accessibilityLabel(playing ? L.t("停止播放", "Stop audio") : L.t("慢慢念一次", "Say it slowly"))
    }
}

/// The recording of an answer, shared by the record key in the bar at the
/// bottom and the chat bubble its words land in (SpeakingAnswerPanel).
@MainActor @Observable
final class AnswerComposer {
    enum Kind { case record, type }
    /// A key of the bar was pressed for the question `owner`; the panel of
    /// that question does it, since it holds the answer being written.
    struct Ask: Equatable {
        let kind: Kind
        let owner: UUID
        let number: Int
    }

    let listener = LiveListener()
    private(set) var ask: Ask?

    func request(_ kind: Kind, for owner: UUID) {
        ask = Ask(kind: kind, owner: owner, number: (ask?.number ?? 0) + 1)
    }
}
