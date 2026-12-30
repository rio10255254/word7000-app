import SwiftUI
import Word7000Core

/// Draws the cat for the home screen widget, which cannot run it: one picture
/// for each way it can look, wearing what it wears, put where the widget finds
/// them. Drawn again only for a new version of the app or another collar.
@MainActor
enum CatPictures {
    /// Room about the cat for its ears, its breath and, lying down, its tail.
    static let size: CGFloat = 120
    static let canvas = CGSize(width: 184, height: 150)
    /// Its eyes are open at this moment, and it looks straight out.
    private static let instant = 820_000_000.0

    private static var drawing: Task<Void, Never>?

    static func refresh(_ store: HomeWidgetStore, collar: String?, then done: @escaping @MainActor () -> Void) {
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        let key = "\(build)|\(collar ?? "")"
        guard store.directory != nil, store.catPicturesKey != key else { return }
        drawing?.cancel()
        drawing = Task {
            var pictures: [CatGuise: Data] = [:]
            for pose in CatGuise.allCases {
                guard !Task.isCancelled else { return }
                pictures[pose] = draw(pose, collar: collar)?.pngData()
                // One at a time, between frames of whatever is on screen.
                try? await Task.sleep(for: .milliseconds(60))
            }
            guard !Task.isCancelled, pictures.count == CatGuise.allCases.count else { return }
            if store.saveCatPictures(pictures, key: key) { done() }
        }
    }

    static func draw(_ pose: CatGuise, collar: String?) -> UIImage? {
        let look = CatLook(moment(pose, collar: collar), base: .smug)
        let renderer = ImageRenderer(content:
            Mascot(build: look.build, mood: look.mood, size: size, frozenAt: instant)
                .frame(width: canvas.width, height: canvas.height, alignment: .bottom)
                .environment(\.colorScheme, .light)
        )
        renderer.scale = 2
        return renderer.uiImage
    }

    private static func moment(_ pose: CatGuise, collar: String?) -> CatMoment {
        var moment = CatMoment(life: CatLife(bites: 1, words: 1), collar: collar)
        switch pose {
        case .well: break
        case .full:
            moment.life = CatLife(bites: 20, words: 20)
            moment.day.activity = .stretching
        case .asleep:
            moment.life = CatLife(bites: 20, words: 20)
            moment.asleep = true
        case .peckish, .begging:
            moment.life = CatLife()
            moment.appetite = pose == .begging ? .hungry : .peckish
        case .hungry: moment.life = CatLife(condition: .hungry)
        case .weak: moment.life = CatLife(condition: .weak)
        case .faint: moment.life = CatLife(condition: .faint)
        case .hibernating: moment.life = CatLife(condition: .hibernating)
        }
        return moment
    }
}
