import SwiftUI
import Word7000Core

// Listening to a round of words on the way somewhere (ListenPlayer): a tape
// that turns while it plays. Only hearing a word is not studying it, so
// nothing here counts for today.

extension AppModel {
    /// The words to listen to now; empty before anything is learned.
    var listeningIds: [String] { ListeningSet.pick(words: bank.words, state: progress, today: today) }

    /// Asked each time a page with the headphones is drawn.
    var canListen: Bool {
        let key = "\(today)|\(studySourceKey)|\(progress.words.count)|\(progress.studiedToday)"
        if let known = canListenCache, known.key == key { return known.can }
        let can = !listeningIds.isEmpty
        canListenCache = (key, can)
        return can
    }

    func listenItem(_ word: WordEntry) -> ListenPlayer.Item {
        let face = self.face(word)
        return ListenPlayer.Item(id: word.id, prompt: face.prompt, promptLanguage: face.speakLanguage, answer: face.answer,
                                 answerLanguage: studyMode == .english ? "zh-TW" : "en-US",
                                 example: face.examplePrimary, exampleTranslation: face.exampleSecondary)
    }
}

/// The way in: headphones beside the main key once today's goal is met.
struct ListenKey: View {
    var compact = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            ViewThatFits(in: .horizontal) {
                Label(L.t("聽一遍", "Listen"), systemImage: "headphones")
                    .padding(.horizontal, 16)
                Image(systemName: "headphones")
                    .padding(.horizontal, 18)
            }
            .font(compact ? .headline : .title3.weight(.bold))
            .lineLimit(1)
            .foregroundStyle(Cassette.paper)
            .frame(maxHeight: .infinity)
            .overlay { Capsule().strokeBorder(Cassette.paper.opacity(0.65), lineWidth: 1.5) }
            .contentShape(Capsule())
        }
        .buttonStyle(SoftPressStyle())
        .accessibilityLabel(L.t("聽一遍", "Listen"))
        .accessibilityIdentifier("today-listen")
    }
}

struct ListenView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var player = ListenPlayer()
    /// Words marked "not sure" here, as they were before.
    @State private var flagged: [String: WordProgress] = [:]
    @State private var flags = 0

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                let short = proxy.size.height < 640
                // The keys stay put at the foot, however long the words above are.
                VStack(spacing: 0) {
                    ScrollView {
                        VStack(spacing: short ? 20 : 34) {
                            cassette(width: cassetteWidth(in: proxy.size, short: short))
                                .entrance(0)
                            words
                                .frame(maxWidth: .infinity, alignment: .top)
                        }
                        .padding(.top, short ? 4 : 24)
                        .padding(.bottom, 16)
                        .padding(.horizontal, Metrics.gutter + 4)
                    }
                    .scrollIndicators(.hidden)
                    .scrollBounceBehavior(.basedOnSize)
                    controls
                        .entrance(2)
                    unsureKey
                        .padding(.top, short ? 6 : 18)
                        .padding(.bottom, short ? 4 : 16)
                        .entrance(3)
                }
                .frame(maxWidth: .infinity)
            }
            .background { AmbientBackground(tint: Palette.accent) }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel(L.close)
                        .accessibilityIdentifier("listen-close")
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: flags) { _, _ in model.settings.hapticsEnabled ?? true }
        .task {
            guard player.items.isEmpty else { return }
            let items = model.listeningIds.compactMap(model.word(id:)).map(model.listenItem)
            guard !items.isEmpty else { return }
            let cover = ImageRenderer(content: Cassette(fraction: 0.3, turning: false, label: "").frame(width: 300)
                .frame(width: 400, height: 400).background(Cassette.shade))
            cover.scale = 2
            player.start(items, preferences: model.settings.speech ?? SpeechPreferences(), artwork: cover.uiImage)
            Usage.log("listen", model.studyMode.rawValue)
        }
        .onDisappear { player.close() }
    }

    /// As large as leaves room for a word whose example takes three lines and
    /// its translation two, above the keys.
    private func cassetteWidth(in size: CGSize, short: Bool) -> CGFloat {
        let widest = min(330, size.width - 64)
        if dynamicTypeSize.isAccessibilitySize { return widest * 0.72 }
        // With the cat on top it is 0.83 as high as wide.
        return max(170, min(widest, (size.height - (short ? 426 : 484)) / 0.83))
    }

    private func cassette(width: CGFloat) -> some View {
        Cassette(fraction: player.fraction, turning: player.playing,
                 label: player.items.isEmpty ? "" : "\(min(player.index + 1, player.items.count)) / \(player.items.count)")
            .frame(width: width)
            .overlay(alignment: .topTrailing) {
                Mascot(mood: player.finished ? .cheer : player.playing ? .happy : .sleepy, size: width * 0.24, hop: player.finished ? 1 : 0)
                    .offset(x: -width * 0.05, y: -width * 0.2)
                    .accessibilityHidden(true)
            }
            .padding(.top, width * 0.2)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L.t("第 \(player.index + 1) 個，共 \(player.items.count) 個", "Word \(player.index + 1) of \(player.items.count)"))
            .accessibilityIdentifier("listen-count")
    }

    /// The word at once; its meaning and example as they are said.
    @ViewBuilder
    private var words: some View {
        if player.finished {
            Text(L.t("聽完了", "That's all of them"))
                .font(.displaySize(38, weight: .bold))
                .transition(.opacity)
                .accessibilityIdentifier("listen-done")
        } else if let item = player.current {
            VStack(spacing: 14) {
                Text(item.prompt)
                    .font(.displaySize(46, weight: .bold))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                    .minimumScaleFactor(0.5)
                    .accessibilityIdentifier("listen-word")
                Text(item.answer)
                    .font(.display(.title, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                    .multilineTextAlignment(.center)
                    .opacity(player.stage.rawValue >= ListenPlayer.Stage.meaning.rawValue ? 1 : 0)
                    .accessibilityHidden(player.stage == .word)
                VStack(spacing: 6) {
                    Text(item.example).font(.title3).foregroundStyle(Palette.ink)
                    Text(item.exampleTranslation).font(.body).foregroundStyle(Palette.secondaryLabel)
                        .accessibilityIdentifier("listen-translation")
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .opacity(player.stage == .example ? 1 : 0)
                .accessibilityHidden(player.stage != .example)
            }
            .animation(reduceMotion ? nil : Motion.reveal, value: player.stage)
            .id(item.id)
            .transition(.opacity)
        }
    }

    private var controls: some View {
        HStack(spacing: 36) {
            skip("backward.end.fill", L.t("上一個", "Previous"), "listen-previous", off: player.index == 0 && !player.finished) { player.previous() }
            Button { player.toggle() } label: {
                Image(systemName: player.finished ? "arrow.counterclockwise" : player.playing ? "pause.fill" : "play.fill")
                    .font(.system(size: 34, weight: .bold))
                    .contentTransition(.symbolEffect(.replace))
                    .foregroundStyle(Cassette.shade)
                    .frame(width: 88, height: 88)
                    .background(Cassette.paper, in: Circle())
                    .shadow(color: .black.opacity(0.22), radius: 10, y: 5)
            }
            .buttonStyle(SoftPressStyle())
            .accessibilityLabel(player.finished ? L.t("再聽一遍", "Listen again") : player.playing ? L.t("暫停", "Pause") : L.t("播放", "Play"))
            .accessibilityIdentifier("listen-play")
            skip("forward.end.fill", L.t("下一個", "Next"), "listen-next", off: player.finished) { player.next() }
        }
    }

    private func skip(_ icon: String, _ label: String, _ id: String, off: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(Palette.ink)
                .frame(width: 60, height: 60)
                .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressStyle())
        .disabled(off)
        .opacity(off ? 0.3 : 1)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }

    /// Into the missed words; tapped again, out of them.
    @ViewBuilder
    private var unsureKey: some View {
        let id = player.finished ? nil : player.current?.id
        let marked = id.map { flagged[$0] != nil } ?? false
        // Already among them before listening: nothing to mark.
        let there = id.map { !marked && model.progress(for: $0).status == .review } ?? false
        Button {
            guard let id else { return }
            if let saved = flagged.removeValue(forKey: id) {
                model.unflag(id, to: saved)
            } else {
                flagged[id] = model.progress(for: id)
                model.flagUnsure(id)
                Usage.log("listen_unsure")
            }
            flags += 1
        } label: {
            Label(marked || there ? L.t("在錯題本了", "In your missed words") : L.t("這個不熟", "Not sure of this one"),
                  systemImage: marked || there ? "checkmark" : "xmark")
                .font(.title3.weight(.bold))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(marked || there ? Palette.secondaryLabel : Palette.missText)
                .padding(.horizontal, 18)
                .frame(minHeight: 48)
                .contentShape(Capsule())
        }
        .buttonStyle(SoftPressStyle())
        .disabled(id == nil || there)
        .opacity(id == nil ? 0 : 1)
        .accessibilityHint(marked ? L.t("再點一次拿掉", "Tap again to take it out") : "")
        .accessibilityIdentifier("listen-unsure")
    }
}

/// A cassette, its reels turning while it plays and the tape running from the
/// left one to the right: how far along the round is.
struct Cassette: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var fraction: Double
    var turning: Bool
    /// Written on the paper label.
    var label: String

    static let shell = Color(red: 0.72, green: 0.44, blue: 0.29)
    static let shade = Color(red: 0.36, green: 0.20, blue: 0.12)
    static let paper = Color(red: 1.0, green: 0.965, blue: 0.89)
    private static let dark = Color(red: 0.14, green: 0.12, blue: 0.11)

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !turning || reduceMotion)) { time in
            Canvas { context, size in
                draw(in: context, size: size, angle: time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 6) / 6 * 2 * .pi)
            }
        }
        .aspectRatio(1.58, contentMode: .fit)
        .overlay {
            GeometryReader { proxy in
                Text(label)
                    .font(.hand(proxy.size.height * 0.13))
                    .foregroundStyle(Self.shade)
                    .monospacedDigit()
                    .position(x: proxy.size.width / 2, y: proxy.size.height * 0.625)
            }
            .dynamicTypeSize(.large)
        }
        .shadow(color: .black.opacity(0.25), radius: 14, y: 8)
    }

    private func draw(in context: GraphicsContext, size: CGSize, angle: Double) {
        let w = size.width, h = size.height
        func box(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ radius: CGFloat) -> Path {
            Path(roundedRect: CGRect(x: w * x, y: h * y, width: w * width, height: h * height), cornerRadius: w * radius)
        }
        context.fill(box(0, 0, 1, 1, 0.045), with: .color(Self.shell))
        // The thick foot at the bottom, wider below.
        var foot = Path()
        foot.addLines([CGPoint(x: w * 0.27, y: h * 0.83), CGPoint(x: w * 0.73, y: h * 0.83), CGPoint(x: w * 0.78, y: h), CGPoint(x: w * 0.22, y: h)])
        foot.closeSubpath()
        context.fill(foot, with: .color(Self.shade.opacity(0.45)))
        context.fill(box(0.06, 0.085, 0.88, 0.67, 0.025), with: .color(Self.paper))
        for y in [0.155, 0.7] {
            var rule = Path()
            rule.move(to: CGPoint(x: w * 0.1, y: h * y))
            rule.addLine(to: CGPoint(x: w * 0.9, y: h * y))
            context.stroke(rule, with: .color(Color(red: 0.45, green: 0.6, blue: 0.75).opacity(0.45)), lineWidth: 1)
        }
        let window = box(0.2, 0.215, 0.6, 0.31, 0.098)
        context.fill(window, with: .color(Self.shade))
        var inside = context
        inside.clip(to: window)
        let y = h * 0.37, hub = h * 0.105
        for (x, share) in [(0.315, 1 - fraction), (0.685, fraction)] {
            let center = CGPoint(x: w * x, y: y)
            // The area of tape on a reel is what is wound on it.
            let roll = hub + (h * 0.27 - hub) * sqrt(max(0, min(1, share)))
            inside.fill(circle(center, roll), with: .color(Self.dark))
        }
        for x in [0.315, 0.685] {
            let center = CGPoint(x: w * x, y: y)
            context.fill(circle(center, hub), with: .color(Self.paper))
            for spoke in 0..<6 {
                let turn = angle + Double(spoke) * .pi / 3
                // Converted here: Xcode 26 cannot choose a `cos` when CGFloat and Double are mixed.
                let dx = CGFloat(cos(turn)) * hub, dy = CGFloat(sin(turn)) * hub
                var tooth = Path()
                tooth.move(to: CGPoint(x: center.x + dx * 0.55, y: center.y + dy * 0.55))
                tooth.addLine(to: CGPoint(x: center.x + dx * 0.86, y: center.y + dy * 0.86))
                context.stroke(tooth, with: .color(Self.dark), style: StrokeStyle(lineWidth: hub * 0.24, lineCap: .round))
            }
            context.fill(circle(center, hub * 0.3), with: .color(Self.dark))
        }
        for (x, y) in [(0.03, 0.05), (0.97, 0.05), (0.03, 0.95), (0.97, 0.95)] {
            context.fill(circle(CGPoint(x: w * x, y: h * y), w * 0.009), with: .color(Self.shade.opacity(0.7)))
        }
    }

    private func circle(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }
}
