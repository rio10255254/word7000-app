import SwiftUI
import WidgetKit
import Word7000Core

/// Today's progress, the streak and a word of the day on the home and lock
/// screens. The app writes a small snapshot whenever progress changes; the
/// timeline only adds entries for the coming midnights, so the day turns over
/// without the app, and for the hours at which the cat wants its dinner.
struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: HomeWidgetStore.kind, provider: TodayProvider()) { entry in
            TodayWidgetView(entry: entry)
                .containerBackground(for: .widget) { WidgetBackground() }
                .widgetURL(URL(string: "word7000://study"))
        }
        .configurationDisplayName("單字貓")
        .description("今天的學習進度、連續天數與每日一字。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct TodayEntry: TimelineEntry {
    let date: Date
    /// The calendar day this entry stands for (YYYY-MM-DD).
    let day: String
    let snapshot: HomeWidgetSnapshot?
    /// The cat's pictures, drawn by the app.
    var pictures = HomeWidgetStore()

    /// How the cat is at this hour, once its picture is there.
    var cat: (pose: CatGuise, image: UIImage)? {
        let clock = Calendar.current.dateComponents([.hour, .minute], from: date)
        guard let pose = snapshot?.catPose(on: day, minute: (clock.hour ?? 12) * 60 + (clock.minute ?? 0)),
              let path = pictures.catPicture(pose)?.path, let image = UIImage(contentsOfFile: path) else { return nil }
        return (pose, image)
    }

    var display: HomeWidgetSnapshot.Display? { snapshot?.display(on: day) }
    var chinese: Bool { snapshot?.chineseInterface ?? true }

    func t(_ zh: String, _ en: String) -> String { chinese ? zh : en }
}

struct TodayProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodayEntry {
        TodayEntry(date: Date(), day: DayMath.today(), snapshot: .sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (TodayEntry) -> Void) {
        let stored = HomeWidgetStore().load()
        completion(TodayEntry(date: Date(), day: DayMath.today(), snapshot: stored ?? (context.isPreview ? .sample : nil)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
        let snapshot = HomeWidgetStore().load()
        let calendar = Calendar.current
        let now = Date()
        var entries = [TodayEntry(date: now, day: DayMath.today(now), snapshot: snapshot)]
        var midnight = calendar.startOfDay(for: now)
        // The day turns over at midnight, and the cat has hours of its own.
        let turns = Set((snapshot?.cat?.turns ?? []) + [0]).sorted()
        for day in 0..<HomeWidgetSnapshot.daysAhead {
            guard let start = calendar.date(byAdding: .day, value: day, to: calendar.startOfDay(for: now)) else { break }
            midnight = start
            for turn in turns {
                guard let time = calendar.date(bySettingHour: turn / 60, minute: turn % 60, second: 0, of: start), time > now else { continue }
                entries.append(TodayEntry(date: time, day: DayMath.today(start), snapshot: snapshot))
            }
        }
        completion(Timeline(entries: entries, policy: .after(midnight)))
    }
}

/// The app's warm palette: terracotta, sage for a goal met, ochre for streaks.
private enum WidgetPalette {
    static let accent = Color(red: 0.81, green: 0.42, blue: 0.28)
    static let known = Color(red: 0.45, green: 0.6, blue: 0.38)
    static let streak = Color(red: 0.83, green: 0.58, blue: 0.2)
}

/// Warm paper, or warm charcoal in dark mode, like the app's pages.
struct WidgetBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        LinearGradient(colors: colorScheme == .dark
                       ? [Color(red: 0.18, green: 0.165, blue: 0.145), Color(red: 0.12, green: 0.11, blue: 0.1)]
                       : [Color(red: 0.97, green: 0.95, blue: 0.91), Color(red: 0.93, green: 0.89, blue: 0.83)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var ownFamily
    var entry: TodayEntry
    /// Set where it is shown outside a widget (CatFrames).
    var shownAs: WidgetFamily?
    private var family: WidgetFamily { shownAs ?? ownFamily }

    var body: some View {
        if let display = entry.display {
            switch family {
            case .accessoryCircular: circular(display)
            case .accessoryRectangular: rectangular(display)
            case .accessoryInline: inline(display)
            case .systemMedium: medium(display)
            default: small(display)
            }
        } else {
            empty
        }
    }

    private func color(_ display: HomeWidgetSnapshot.Display) -> Color {
        display.goalDone ? WidgetPalette.known : WidgetPalette.accent
    }

    private func goalLine(_ display: HomeWidgetSnapshot.Display) -> String {
        if display.goalDone { return entry.t("今天的目標完成了", "Goal done") }
        // Something the matter with the cat comes before the count.
        switch entry.cat?.pose {
        case .begging: return entry.t("傻貓在拍碗", "Banging its bowl")
        case .hungry: return entry.t("傻貓餓了", "Silly Cat is hungry")
        case .weak: return entry.t("傻貓沒力氣了", "Out of strength")
        case .faint: return entry.t("傻貓奄奄一息", "At death's door")
        case .hibernating: return entry.t("傻貓冬眠中", "Hibernating")
        default: break
        }
        let left = display.target - display.studied
        return entry.t("還差 \(left) 個字", left == 1 ? "1 word to go" : "\(left) words to go")
    }

    // MARK: Home screen

    private func small(_ display: HomeWidgetSnapshot.Display) -> some View {
        today(display)
    }

    private func medium(_ display: HomeWidgetSnapshot.Display) -> some View {
        HStack(spacing: 22) {
            today(display).frame(maxWidth: 130)
            wordOfTheDay(display.word)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// The day's count, and the cat sitting on how far it has come. How the
    /// cat is needs no words; they are there for VoiceOver.
    private func today(_ display: HomeWidgetSnapshot.Display) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                if entry.cat != nil { count(display) }
                Spacer(minLength: 4)
                if display.streak > 0 { streak(display) }
            }
            .zIndex(1)
            if let cat = entry.cat {
                // Its picture has room above its ears, and a little below its paws.
                picture(cat.image)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.top, -20)
                    .padding(.bottom, -4)
                    .zIndex(1)
                bar(display)
            } else {
                ring(display, size: 88, lineWidth: 10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.t("今天 \(display.studied) / \(display.target) 個", "\(display.studied) of \(display.target) today"))
        .accessibilityValue([goalLine(display), display.streak > 0 ? streakLine(display) : ""].filter { !$0.isEmpty }.joined(separator: entry.t("，", ", ")))
    }

    private func count(_ display: HomeWidgetSnapshot.Display) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text("\(display.studied)")
                .font(.system(size: 34, weight: .bold, design: .serif))
                .contentTransition(.numericText(value: Double(display.studied)))
            Text("/\(display.target)")
                .font(.system(size: 18, weight: .semibold, design: .serif))
                .foregroundStyle(.secondary)
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }

    private func bar(_ display: HomeWidgetSnapshot.Display) -> some View {
        Capsule()
            .fill(color(display).opacity(0.2))
            .frame(height: 10)
            .overlay {
                GeometryReader { place in
                    if display.fraction > 0 {
                        Capsule().fill(color(display))
                            .frame(width: max(10, place.size.width * CGFloat(display.fraction)))
                            .widgetAccentable()
                    }
                }
            }
    }

    @ViewBuilder
    private func wordOfTheDay(_ word: HomeWidgetSnapshot.Word?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let word {
                // Learners of Chinese see the meaning first, like on their cards.
                Text(entry.chinese ? word.word : word.meaning)
                    .font(.system(size: 32, weight: .bold, design: .serif))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                if entry.chinese, !word.pronunciation.isEmpty {
                    Text(word.pronunciation).font(.system(size: 16)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
                } else if !entry.chinese, let pinyin = word.meaningPinyin, !pinyin.isEmpty {
                    Text(pinyin).font(.system(size: 16)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
                }
                Text([PartOfSpeech.label(word.partOfSpeech), entry.chinese ? word.meaning : word.word].filter { !$0.isEmpty }.joined(separator: "  "))
                    .font(.system(size: 19, weight: .semibold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .padding(.top, 2)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// Itself on a tinted home screen too, not a silhouette.
    @ViewBuilder
    private func picture(_ image: UIImage) -> some View {
        if #available(iOS 18.0, *) {
            Image(uiImage: image).resizable().widgetAccentedRenderingMode(.desaturated).scaledToFit()
        } else {
            Image(uiImage: image).resizable().scaledToFit()
        }
    }

    private func ring(_ display: HomeWidgetSnapshot.Display, size: CGFloat, lineWidth: CGFloat) -> some View {
        ZStack {
            Circle().stroke(color(display).opacity(0.18), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: display.fraction)
                .stroke(color(display), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text("\(display.studied)")
                    .font(.system(size: size * 0.32, weight: .bold, design: .serif))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(display.studied)))
                Text("/ \(display.target)")
                    .font(.system(size: size * 0.15, weight: .semibold, design: .serif))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
    }

    private func streak(_ display: HomeWidgetSnapshot.Display) -> some View {
        HStack(spacing: 2) {
            Image(systemName: "flame.fill")
            Text("\(display.streak)").monospacedDigit()
                .contentTransition(.numericText(value: Double(display.streak)))
        }
        .font(.system(size: 18, weight: .bold, design: .serif))
        .foregroundStyle(WidgetPalette.streak)
        .accessibilityLabel(entry.t("連續 \(display.streak) 天", "\(display.streak)-day streak"))
    }

    // MARK: Lock screen

    private func circular(_ display: HomeWidgetSnapshot.Display) -> some View {
        Gauge(value: display.fraction) {
            Image(systemName: "book.closed.fill")
        } currentValueLabel: {
            Text("\(display.studied)").monospacedDigit()
                .contentTransition(.numericText(value: Double(display.studied)))
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .widgetAccentable()
    }

    private func rectangular(_ display: HomeWidgetSnapshot.Display) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: display.streak > 0 ? "flame.fill" : "flame")
                Text(streakLine(display))
            }
            .font(.system(size: 14, weight: .bold))
            .widgetAccentable()
            Text(entry.t("今天 \(display.studied)/\(display.target) 個", "Today \(display.studied) of \(display.target)"))
                .font(.system(size: 13, weight: .semibold))
            Gauge(value: display.fraction) { EmptyView() }
                .gaugeStyle(.accessoryLinearCapacity)
        }
    }

    private func inline(_ display: HomeWidgetSnapshot.Display) -> some View {
        Label(display.streak > 0
              ? entry.t("\(display.studied)/\(display.target) · 連續 \(display.streak) 天", "\(display.studied)/\(display.target) · \(display.streak)-day streak")
              : entry.t("今天 \(display.studied)/\(display.target) 個", "Today \(display.studied) of \(display.target)"),
              systemImage: display.streak > 0 ? "flame.fill" : "book.closed.fill")
    }

    /// Before the flame is lit there are no days to count.
    private func streakLine(_ display: HomeWidgetSnapshot.Display) -> String {
        display.streak > 0 ? entry.t("連續 \(display.streak) 天", "\(display.streak)-day streak")
            : entry.t("今天點亮火苗", "Light the flame")
    }

    private var empty: some View {
        VStack(spacing: 6) {
            Image(systemName: "book.closed.fill").font(.title2).foregroundStyle(WidgetPalette.accent)
            Text(entry.t("打開單字貓開始今天的學習", "Open WordCat to start today"))
                .font(.system(size: 14, weight: .semibold))
                .multilineTextAlignment(.center)
        }
    }
}

extension HomeWidgetSnapshot {
    /// Shown in the widget gallery before the app has written anything.
    static var sample: HomeWidgetSnapshot {
        let today = DayMath.today()
        var words: [String: Word] = [:]
        for offset in 0..<daysAhead {
            if let day = DayMath.addDays(today, offset) {
                words[day] = Word(word: "abandon", pronunciation: "/əˈbændən/", meaning: "遺棄", partOfSpeech: "vt")
            }
        }
        var sample = HomeWidgetSnapshot(date: today, studiedToday: 12, dailyTarget: 20, streak: 5, lastStudyDate: today,
                                        streakFreezeDate: nil, chineseInterface: true, words: words)
        sample.cat = CatGlance(getsHungry: true, mealtime: 720, life: CatLife(bites: 12, words: 12))
        return sample
    }
}
