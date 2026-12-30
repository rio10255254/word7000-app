#if DEBUG
import SwiftUI
import Word7000Core

/// The cat's movements frame by frame, to look over (CatFramesTests):
/// `-uiTestingCatFrames groom` lays out one habit from start to end,
/// `room-watching` a stretch of time in its room.
struct CatFrames: View {
    static let asked: String? = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let at = arguments.firstIndex(of: "-uiTestingCatFrames"), at + 1 < arguments.count else { return nil }
        return arguments[at + 1]
    }()

    var name: String
    /// Any moment will do; from 18 seconds on, the bird comes and goes.
    private static let start = 820_000_000.0

    var body: some View {
        ZStack {
            Color(red: 0.93, green: 0.88, blue: 0.79).ignoresSafeArea()
            if name.hasPrefix("room-") { rooms } else { cats }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("WordCat")
        .accessibilityIdentifier("cat-frames")
        .environment(\.colorScheme, .light)
        .statusBarHidden(true)
    }

    // MARK: Habits

    private var antic: MascotAntic? {
        MascotAntic.allCases.first { "\($0)" == name }
    }

    private var look: CatLook {
        var life = CatLife(words: 20)
        var activity = CatActivity.stretching
        switch name {
        case "beg": life = CatLife(condition: .hungry)
        case "turnPage", "nod": activity = .reading
        case "knead": activity = .sunbathing
        case "peek", "asleep": activity = .sleeping
        case "chatter", "pounce", "awake": activity = .watching
        case "weak": life = CatLife(condition: .weak)
        case "faint": life = CatLife(condition: .faint)
        default: break
        }
        return CatLook(life: life, activity: activity, base: .smug)
    }

    private var cats: some View {
        let count = 32
        let seconds = antic?.duration ?? 8
        let look = look
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 4), spacing: 0) {
            ForEach(0..<count, id: \.self) { index in
                let at = Self.start + seconds * (Double(index) + 0.5) / Double(count)
                ZStack(alignment: .bottomLeading) {
                    Mascot(build: look.build, mood: name == "groom" || name == "scratch" ? .smug : look.mood, size: 62,
                           antic: antic, anticStart: Self.start, frozenAt: at)
                        .offset(x: 28)
                    CatBowl(fraction: name == "beg" || name == "weak" || name == "faint" ? 0 : 0.6, width: 27)
                        .offset(x: 0, y: -3)
                }
                .frame(width: 98, height: 92, alignment: .bottomLeading)
            }
        }
    }

    // MARK: The room

    private var rooms: some View {
        let activity = CatActivity.allCases.first { name.hasSuffix($0.rawValue) }
        let life = activity == nil ? CatLife(condition: name.hasSuffix("weak") ? .weak : .hungry) : CatLife(words: 20)
        return VStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { index in
                CatRoom(life: life, activity: activity ?? .sunbathing, dream: "serendipity", frozenAt: Self.start + 18 + [0.5, 7.2, 9.6][index])
                    .padding(.horizontal, 20)
            }
        }
    }
}
#endif
