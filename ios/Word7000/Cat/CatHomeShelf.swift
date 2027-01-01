import SwiftUI
import Word7000Core

// Doing up the cat's home, under the room itself: what it gave you on one
// shelf, what dried fish buy on the other, and each place in the room its own
// column. A tap puts a thing out or away. What is not yours yet is tried out
// in the room first, and paid for with the key below.

struct CatHomeShelf: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Being tried out: shown in the room, not paid for.
    @Binding var trying: CatItem?
    /// A present still to come, asked about.
    @State private var asked: CatItem?
    /// What the cat has to say, if anything; the thing it is about, for it to
    /// try; and whether it is pleased.
    var say: (_ text: String?, _ item: CatItem?, _ pleased: Bool) -> Void
    var close: () -> Void

    var body: some View {
        let bond = model.catBond
        let shows = model.catShows(bond)
        let owned = Set(model.catOwned(bond).map(\.id))
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                Text(L.t("佈置牠的家", "Decorate its home"))
                    .font(.display(.title2, weight: .heavy))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                purse
            }
            ForEach(Array(CatGoods.shelves(model.catStock).enumerated()), id: \.offset) { _, row in
                shelf(row, bond: bond, shows: shows, owned: owned)
            }
            key(bond)
                .frame(minHeight: 56)
                .padding(.top, 2)
        }
        .onAppear {
            model.noteCatHomeSeen()
            Usage.log("cat_home", "\(min(999, model.catFish))")
        }
        .sensoryFeedback(.selection, trigger: shows.mapValues(\.id)) { _, _ in model.settings.hapticsEnabled ?? true }
        .sensoryFeedback(.selection, trigger: trying) { _, new in new != nil && model.settings.hapticsEnabled ?? true }
    }

    private var purse: some View {
        HStack(spacing: 6) {
            Image(systemName: "fish.fill")
            Text(verbatim: "\(model.catFish)")
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(model.catFish)))
                .accessibilityIdentifier("cat-home-fish")
        }
        .font(.title3.weight(.heavy))
        .foregroundStyle(Palette.reviewText)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L.t("小魚乾 \(model.catFish) 條", "\(model.catFish) dried fish"))
    }

    private func shelf(_ items: [CatItem?], bond: CatBond, shows: [CatItem.Place: CatItem], owned: Set<String>) -> some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(items.indices, id: \.self) { column in
                if let item = items[column] {
                    tile(item, state(of: item, bond: bond, shows: shows, owned: owned))
                } else {
                    Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                }
            }
        }
    }

    private func tile(_ item: CatItem, _ state: CatHomeTile.Standing) -> some View {
        // What is still to come stays a surprise, to VoiceOver too.
        var name = item.name
        if case .coming = state { name = L.t("還沒拆的禮物", "A present to come") }
        return Button { tap(item, state) } label: {
            CatHomeTile(item: item, state: state, chosen: trying == item || asked == item)
        }
        .buttonStyle(SoftPressStyle())
        .accessibilityLabel(name)
        .accessibilityValue(state.spoken)
        .accessibilityAddTraits(state == .out || trying == item ? .isSelected : [])
        .accessibilityIdentifier("cat-item-\(item.id)")
    }

    private func state(of item: CatItem, bond: CatBond, shows: [CatItem.Place: CatItem], owned: Set<String>) -> CatHomeTile.Standing {
        if owned.contains(item.id) { return shows[item.place] == item ? .out : .away }
        switch item.source {
        case .gift(let days): return .coming(days: days - bond.days)
        case .fish(let price): return .price(price)
        case .product: return .away
        }
    }

    private func tap(_ item: CatItem, _ state: CatHomeTile.Standing) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) {
            switch state {
            case .out:
                // Under something being tried out, it comes back first.
                if trying?.place != item.place { model.placeCatItem(nil, in: item.place) }
                (trying, asked) = (nil, nil)
            case .away:
                (trying, asked) = (nil, nil)
                model.placeCatItem(item, in: item.place)
                say([L.t("放這裡。可以。", "There. That'll do."), L.t("左邊一點。騙你的。", "A bit to the left. Kidding."),
                     L.t("好久沒看到這個了。", "Haven't seen that in a while.")].randomElement(), item, false)
            case .coming:
                (trying, asked) = (nil, asked == item ? nil : item)
            case .price:
                let on = trying != item
                (trying, asked) = (on ? item : nil, nil)
                // It tries it out before anyone pays.
                if on { say(nil, item, false) }
            }
        }
    }

    /// Pays for what is being tried out, says what is missing, or goes back.
    @ViewBuilder
    private func key(_ bond: CatBond) -> some View {
        if let trying, case .fish(let price) = trying.source {
            if model.catFish >= price {
                Button { buy(trying) } label: {
                    HStack(spacing: 8) {
                        Text(L.t("用", "Get it for"))
                        HStack(spacing: 4) {
                            Image(systemName: "fish.fill")
                            Text(verbatim: "\(price)")
                        }
                        if !L.t("換", "").isEmpty { Text(L.t("換", "")) }
                    }
                    .font(.title3.weight(.bold))
                    .frame(maxWidth: .infinity)
                }
                .prominentAction(tint: Palette.known)
                .accessibilityLabel(L.t("用 \(price) 條小魚乾換\(trying.name)", "Swap \(price) dried fish for \(trying.name)"))
                .accessibilityIdentifier("cat-home-buy")
            } else {
                note(L.t("還差 \(price - model.catFish) 條，背字就會有", "\(price - model.catFish) more fish. Study to earn them"))
            }
        } else if let asked, case .gift(let days) = asked.source {
            note(L.t("再一起念 \(days - bond.days) 天，牠會送你", days - bond.days == 1 ? "Yours after 1 more day together" : "Yours in \(days - bond.days) more days together"))
        } else {
            Button(action: close) {
                Text(L.t("好了", "Done")).font(.title3.weight(.bold)).frame(maxWidth: .infinity)
            }
            .prominentAction()
            .accessibilityIdentifier("cat-home-done")
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.title3.weight(.semibold))
            .foregroundStyle(Palette.ink)
            .lineLimit(2)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, minHeight: 52)
            .accessibilityIdentifier("cat-home-note")
    }

    private func buy(_ item: CatItem) {
        guard withAnimation(reduceMotion ? nil : .snappy, { model.buyCatItem(item) }) else { return }
        trying = nil
        if model.soundEffectsOn { SoundBoard.play(.stamp) }
        Feel.tap(.heavy, intensity: 0.9)
        say(item.present, nil, true)
        UIAccessibility.post(notification: .announcement, argument: item.present)
    }
}

/// One thing on the shelf: a picture of it, and in a word what a tap does.
private struct CatHomeTile: View {
    enum Standing: Equatable {
        case out, away
        case coming(days: Int)
        case price(Int)

        var spoken: String {
            switch self {
            case .out: L.t("擺出來了", "On show")
            case .away: L.t("收起來了", "Put away")
            case .coming(let days): L.t("再 \(days) 天", days == 1 ? "In 1 day" : "In \(days) days")
            case .price(let fish): L.t("\(fish) 條小魚乾", "\(fish) dried fish")
            }
        }
    }

    var item: CatItem
    var state: Standing
    var chosen: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        VStack(spacing: 5) {
            ZStack {
                shape.fill(Palette.surface)
                if case .coming = state {
                    // What it will be stays a surprise.
                    Image(systemName: "gift.fill")
                        .font(.system(size: 24))
                        .foregroundStyle(Palette.khaki)
                } else {
                    CatItemPicture(item: item)
                        .opacity(state == .away ? 0.55 : 1)
                }
                shape.strokeBorder(state == .out ? Palette.known : chosen ? Palette.accent : Palette.separator.opacity(0.5),
                                   lineWidth: state == .out || chosen ? 2.5 : 1)
            }
            .frame(height: 66)
            .overlay(alignment: .topTrailing) {
                if state == .out {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Palette.surface, Palette.known)
                        .offset(x: 5, y: -5)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            label
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var label: some View {
        switch state {
        case .out, .away: Text(item.name).foregroundStyle(state == .out ? Palette.ink : Palette.secondaryLabel)
        case .coming(let days): Text(L.t("再 \(days) 天", days == 1 ? "1 day" : "\(days) days")).foregroundStyle(Palette.secondaryLabel)
        case .price(let fish):
            HStack(spacing: 3) {
                Image(systemName: "fish.fill").imageScale(.small)
                Text(verbatim: "\(fish)").monospacedDigit()
            }
            .foregroundStyle(Palette.reviewText)
        }
    }
}

/// A thing by itself, as big as fits on a tile.
struct CatItemPicture: View {
    var item: CatItem

    var body: some View {
        Group {
            if item.place == .collar {
                MascotCollar(item: item.id, size: 150, width: 46).frame(width: 46, height: 20, alignment: .top)
            } else {
                CatRoomItem(item: item, time: 0, night: false)
                    .scaleEffect(scale)
            }
        }
        .frame(width: 54, height: 58)
        .accessibilityHidden(true)
    }

    private var scale: CGFloat {
        switch item.place {
        case .sill: 1.12
        case .rug: 0.86
        case .corner: 0.8
        case .wall: 1.08
        case .collar: 1
        }
    }
}
