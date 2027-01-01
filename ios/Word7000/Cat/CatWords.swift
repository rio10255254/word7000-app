import SwiftUI
import Word7000Core

// Everything the cat says about itself, its day, its diary and the learner's
// words. Short, deadpan, and never a reproach: the worse things are, the more
// it is acting.

// MARK: How it is

extension CatMoment {
    /// In a few words, how it is or what it is doing.
    var title: String {
        switch life.condition {
        case .hungry: return life.bites > 0 ? L.t("好多了", "Much better") : L.t("餓了", "Hungry")
        case .weak: return life.bites > 0 ? L.t("活過來了", "Back from the dead") : L.t("沒力氣了", "Out of strength")
        case .faint: return L.t("奄奄一息", "At death's door")
        case .hibernating: return L.t("冬眠中", "Hibernating")
        case .well: break
        }
        guard atEase || asleep else {
            if life.bites > 0 { return L.t("還在吃", "Still eating") }
            if life.ateCan { return L.t("吃了你的罐頭", "Ate your Cat Can") }
            return appetite == .hungry ? L.t("拍碗抗議中", "Banging the bowl") : L.t("等你餵", "Waiting for dinner")
        }
        if life.isStuffed, !asleep { return L.t("吃太撐了", "Stuffed") }
        switch activity {
        case .stretching: return L.t("伸懶腰", "Stretching")
        case .watching: return L.t("看窗外", "Watching the birds")
        case .sunbathing: return L.t("曬太陽", "Sunbathing")
        case .listening: return L.t("聽雨", "Listening to the rain")
        case .playing: return toy == CatGoods.mouse.id ? L.t("抓老鼠", "Hunting its mouse") : L.t("玩毛線", "Playing with yarn")
        case .reading: return L.t("看書", "Reading")
        case .sleeping: return L.t("睡覺中", "Asleep")
        }
    }

    /// What it has to say about it: the first is its greeting. Short, so the
    /// bubble stays clear of the card on a small phone, and never a reproach:
    /// the worse it is, the more it is acting.
    var lines: [String] {
        let bites = life.bites
        switch life.condition {
        case .hungry:
            return bites > 0
                ? [L.t("好吃。我還可以再吃。", "Tasty. I could eat more."), L.t("繼續，不要停。", "Keep it coming.")]
                : [L.t("碗是空的。我只是提一下。", "The bowl is empty. Just saying."),
                   L.t("我瘦了。你摸摸看。", "I've lost weight. Look."),
                   L.t("一個字一口，很划算。", "One word, one bite. A bargain.")]
        case .weak:
            return bites > 0
                ? [L.t("有力氣罵你了。一點點。", "Strong enough to scold you. A bit."), L.t("再幾口就站得起來。", "A few more bites and I can stand.")]
                : [L.t("沒力氣罵你了……", "Too weak to scold you…"),
                   L.t("我趴著是為了省電。", "I'm lying down to save battery."),
                   L.t("一個字就好，我不挑。", "One word will do. I'm not picky.")]
        case .faint:
            return [L.t("我的遺言是……abandon。", "My last word is… abandon."),
                    L.t("我看到光了……喔，是你的螢幕。", "I see a light… oh. It's your screen."),
                    L.t("別管我……好啦，管一下。", "Go on without me… okay, don't.")]
        case .hibernating:
            return [L.t("Zzz……誰？", "Zzz… who's there?"),
                    L.t("Zzz……一個字就起床……", "Zzz… one word and I'll get up…")]
        case .well:
            break
        }
        guard atEase || asleep else {
            if bites > 0 { return [] }
            if life.ateCan { return [L.t("我開了你的罐頭。不客氣。", "I opened your Cat Can. You're welcome.")] }
            return appetite == .hungry
                ? [L.t("（拍碗）（看你）（拍碗）", "(bangs bowl) (looks at you) (bangs bowl)"), L.t("都這個時間了，碗還是亮的。", "This late, and the bowl is still shiny.")]
                : [L.t("碗在那邊。我只是說說。", "The bowl is over there. Just saying.")]
        }
        if life.isStuffed, !asleep { return [L.t("太撐了……扶我一下。", "Too full… help me up.")] }
        switch activity {
        case .stretching:
            return [life.isFull ? L.t("吃飽伸懶腰，貓生巔峰。", "Fed and stretching. Peak cat.") : L.t("先伸懶腰，再等你。", "Stretch first. Then you."),
                    L.t("前腳、後腳、尾巴。今天忙完了。", "Front paws, back paws, tail. Done for the day.")]
        case .watching:
            // It heard the learner practise, and does the same.
            return [practised.speakingCompleted > 0 ? L.t("你練口說，我也在練。跟鳥。", "You practised speaking. So am I. With a bird.")
                        : L.t("我在看鳥。牠沒在看我。", "I'm watching a bird. It isn't watching me."),
                    L.t("牠的發音比你好。一點點。", "Its pronunciation beats yours. Slightly.")]
        case .sunbathing:
            return [L.t("曬太陽中，別擋光。", "Sunbathing. You're in my light."),
                    L.t("我在充電。太陽能的。", "Charging. I'm solar-powered.")]
        case .listening:
            return [L.t("下雨天，適合背字，也適合裝睡。", "Rain. Good for words. Better for naps."),
                    L.t("雨聲很像有人在翻單字卡。", "Rain sounds like someone flipping word cards.")]
        case .playing:
            return [toy == CatGoods.mouse.id ? L.t("這隻老鼠很假。我照抓。", "This mouse is so fake. Still counts.")
                        : L.t("這顆毛線在挑釁我。", "This yarn started it."),
                    L.t("我沒有在玩。這是訓練。", "I'm not playing. This is training.")]
        case .reading:
            return [practised.quizCorrect + practised.quizWrong > 0 ? L.t("我在看你今天的考卷。嗯。", "I'm going over your quiz. Hm.")
                        : L.t("我在偷看你明天的字。", "I'm peeking at tomorrow's words."),
                    L.t("這本書沒有貓。給一顆星。", "No cats in this book. One star.")]
        case .sleeping:
            return [life.isFull ? L.t("吃飽了就睡。你也是。", "Fed, so asleep. You too.") : L.t("Zzz……很晚了……", "Zzz… it's late…"),
                    L.t("Zzz……罐頭……", "Zzz… tuna…")]
        }
    }

    /// What it says about a day that is kept.
    var occasion: String? {
        guard life.condition == .well, !asleep else { return nil }
        switch day.festival {
        case .newYear: return L.t("新年快樂。我的願望是你背單字。", "Happy New Year. My wish is you, studying.")
        case .lunarNewYear: return L.t("新年快樂。紅包可以用單字付。", "Happy Lunar New Year. I take red envelopes in words.")
        case .midAutumn: return L.t("中秋快樂。這頂柚子有點重。", "Happy Moon Festival. This pomelo is heavy.")
        case .halloween: return L.t("不給單字，就搗蛋。", "Trick or words.")
        case .christmas: return L.t("聖誕快樂。我不是禮物。", "Merry Christmas. I am not the present.")
        case .anniversary(let years):
            return L.t("我們認識滿 \(years) 年了。帽子是為你戴的。", years == 1 ? "We met a year ago today. The hat is for you."
                       : "We met \(years) years ago today. The hat is for you.")
        case nil: return nil
        }
    }

    /// About nothing much: the time of year, the hour, itself.
    private var smallTalk: [String] {
        guard life.condition == .well, !asleep else { return [] }
        var lines = [L.t("手有洗嗎？", "Did you wash your hands?"), L.t("我在忙。看不出來嗎？", "I'm busy. Can't you tell?"),
                     L.t("點掌印，可以偷看我的日記。", "Tap a paw print to peek at my diary.")]
        switch day.season {
        case .spring: lines.append(L.t("外面在開花。我打了三個噴嚏。", "Things are in bloom. I sneezed three times."))
        case .summer: lines.append(L.t("夏天。地板是我的冷氣。", "Summer. The floor is my air conditioning."))
        case .autumn: lines.append(L.t("葉子可以掉，字不要掉。", "Leaves may fall. Words may not."))
        case .winter: lines.append(day.weather == .cloudy ? L.t("下雪了。我踩過，不推薦。", "It's snowing. I stepped in it. Not recommended.")
                                       : L.t("冬天。你可以當我的暖爐。", "Winter. You may be my heater."))
        }
        switch day.part {
        case .morning: lines.append(L.t("早。我已經睡過一輪了。", "Morning. I've already had one nap."))
        case .evening: lines.append(L.t("晚上的字比較好吃。", "Words taste better in the evening."))
        default: break
        }
        return lines
    }

    /// Everything it may say when it is prodded.
    var chatter: [String] {
        [occasion].compactMap { $0 } + lines + fondness + smallTalk
            + (asleep || life.condition >= .faint ? [L.t("別吵。快夢到重點了。", "Shh. It's getting to the good part.")] : [])
    }

    /// How it talks to someone it has known this long.
    var fondness: [String] {
        guard life.condition == .well, !asleep else { return [] }
        switch bond.stage {
        case .stranger: return [L.t("我們很熟嗎？", "Do I know you?"), L.t("看可以，摸要預約。", "Look all you like. Petting is by appointment.")]
        case .familiar: return [L.t("喔，又是你。", "Oh. You again."), L.t("可以摸。三秒。", "You may pet me. Three seconds.")]
        case .friend: return [L.t("我沒有在等你。剛好坐在門口。", "I wasn't waiting. I just happen to sit by the door."),
                              L.t("你可以坐我旁邊。不要太近。", "You may sit by me. Not too close.")]
        case .close: return [L.t("你的膝蓋借我一下。", "I'll be needing your lap."), L.t("今天也來了。還行。", "You came again. Good.")]
        case .family: return [L.t("這裡是我家，你住這也可以。", "This is my home. You may live here."), L.t("我把你當自己貓。", "You're practically a cat to me.")]
        }
    }

    /// What it says as it eats what was just learned. `rescued`: words that
    /// left the missed words in that round.
    func thanks(after old: CatMoment, rescued: Int) -> String? {
        let life = life, before = old.life
        guard life.bites > before.bites else { return nil }
        if life.isFull, !before.isFull { return L.t("吃飽了。今天不罵你。", "I'm full. No scolding today.") }
        if life.condition < before.condition {
            return life.condition == .well ? L.t("活過來了。是你救的，勉強記住。", "I live. You did that. Noted.")
                : L.t("嗯……吃到東西了。再來。", "Mm… food. More.")
        }
        if rescued >= 3 { return L.t("老是忘的字，救回 \(rescued) 個。香。", "\(rescued) lost words rescued. Delicious.") }
        if practised.speakingCompleted > old.practised.speakingCompleted { return L.t("聽到你開口了。有點像人話。", "I heard you speak. Almost human.") }
        let right = practised.quizCorrect - old.practised.quizCorrect, wrong = practised.quizWrong - old.practised.quizWrong
        if right >= 5, wrong == 0 { return L.t("全對？你是不是偷看我。", "All right? Were you copying off me?") }
        guard !life.isFull else { return nil }
        return L.t("\(life.bites - before.bites) 口。還行。", "\(life.bites - before.bites) bites. Not bad.")
    }
}

// MARK: The learner's own words

extension CatFact {
    /// `word` gives a word as it is learned; nil for one that is gone.
    func line(_ word: (String) -> String?) -> String? {
        switch self {
        case .slipping(let id, let times):
            return word(id).map { L.t("\($0) 忘了 \(times) 次。我都會了。", "\($0), missed \(times) times. Even I know it by now.") }
        case .stuck(let id):
            return word(id).map { L.t("你現在記得 \($0) 了。以前不行。", "You know \($0) now. You never used to.") }
        case .tomorrow(let count):
            return L.t("明天有 \(count) 個字會回來。先睡飽。", count == 1 ? "1 word comes back tomorrow. Sleep well." : "\(count) words come back tomorrow. Sleep well.")
        case .moreThanYesterday(let count):
            return L.t("今天比昨天多 \(count) 個。我有在數。", "\(count) more than yesterday. I'm counting.")
        case .streakNear(let days, let left):
            return L.t("再 \(left) 天就連續 \(days) 天。我先準備驕傲。", left == 1 ? "1 more day makes \(days) in a row. Getting ready to be proud."
                       : "\(left) more days make \(days) in a row. Getting ready to be proud.")
        }
    }
}

// MARK: Its diary

extension CatDiaryPage {
    /// The day as it would look in its room.
    var moment: CatMoment {
        CatMoment(life: life, day: day, bond: CatBond(days: daysTogether), practised: practised, collar: room[.collar]?.id,
                  toy: room[.rug].map(\.id).flatMap { CatGoods.toys.contains($0) ? $0 : nil })
    }

    /// What it wrote that day. The same day always says the same, and no two
    /// days running do. Short enough for two lines, in English too.
    var entry: String {
        let options = entries
        return options[(DayMath.dayNumber(date) ?? 0) % options.count]
    }

    /// As written on the page: in two lines it breaks between sentences.
    var lines: String {
        guard !L.zh else { return CatRoom.lines(entry) }
        let entry = entry, line = 28
        guard entry.count > line else { return entry }
        // The stop nearest the middle, where both halves then fit a line.
        var best: (text: String, uneven: Int)?
        for stop in entry.ranges(of: ". ") {
            let first = String(entry[..<stop.lowerBound]) + ".", second = String(entry[stop.upperBound...])
            let uneven = abs(first.count - second.count)
            if first.count <= line, second.count <= line, uneven < (best?.uneven ?? .max) { best = (first + "\n" + second, uneven) }
        }
        return best?.text ?? entry
    }

    private var entries: [String] {
        // As counted on the page for today: a word is a bite, speaking is not.
        let bites = practised.goalActions
        switch event {
        case .met:
            return [L.t("今天家裡來了一個人類。說要背單字。先觀察。", "A human moved in. For the words. Observing.")]
        case .gave(let item):
            return [L.t("送了人類一個東西：\(item.name)。假裝沒什麼。", "Gave them this: \(item.name). Acted casual.")]
        case .festival(let festival):
            return festival.entries(date)
        case .feast:
            return [L.t("\(bites) 口。我今天用滾的回窩。", "\(bites) bites. I rolled home."),
                    L.t("人類今天很瘋。我的肚子也是。", "The human went wild. So did my belly."),
                    L.t("碗滿了兩次。我開始擔心人類。", "The bowl filled twice. I worry about them.")]
        case .perfect(let count):
            return [L.t("\(count) 題全對。我檢查了三次。", "\(count) out of \(count). I checked three times."),
                    L.t("\(count) 題全對。人類可能偷看我。", "\(count) out of \(count). They copied off me."),
                    L.t("\(count) 題全對。我假裝沒有很驕傲。", "\(count) out of \(count). I hid how proud I was.")]
        case .stumbled(let count):
            return [L.t("錯了 \(count) 題。我坐在旁邊陪，沒有笑。", "\(count) wrong. I sat with them. Did not laugh."),
                    L.t("錯了 \(count) 題，還是做完了。這種人類少見。", "\(count) wrong, still finished. A rare human."),
                    L.t("今天的題目很兇。人類沒有逃走。", "Tough questions today. They did not run.")]
        case .spoke(let count):
            return [L.t("人類開口練了 \(count) 句。我以為在跟我講話。", count == 1 ? "1 sentence, out loud. To me, I thought." : "\(count) sentences, out loud. To me, I thought."),
                    L.t("人類對著手機講話。鳥都停下來聽。", "They talked to the phone. Even birds listened."),
                    L.t("人類對空氣說了外語。我很欣賞。", "They spoke to thin air. I respect that.")]
        case .full:
            return [outside,
                    L.t("\(bites) 個字，碗滿了。人類今天不錯。", "\(bites) words, a full bowl. Good human."),
                    L.t("碗滿的。我對人類說了謝謝，在心裡。", "A full bowl. I said thanks, in my head."),
                    L.t("今天的字有點苦。我還是吃完了。", "Today's words were bitter. Ate them all."),
                    L.t("人類把今天的字背完了。我教得好。", "Every word done. I taught them well."),
                    L.t("飯後散步，從碗走到窗邊。很累。", "Walked from bowl to window. Exhausting.")]
        case .nibble:
            return [L.t("\(bites) 口。有總比沒有好。", bites == 1 ? "1 bite. Better than none." : "\(bites) bites. Better than none."),
                    L.t("人類很忙，還是餵了我 \(bites) 口。", "A busy day. They still fed me \(bites)."),
                    L.t("\(bites) 口，當點心。我很好養。", "\(bites), as a snack. I'm easy to keep."),
                    L.t("人類只待了一下。那一下很好。", "They stayed a moment. It was a good one.")]
        case .tin:
            return [L.t("人類沒來。我自己開了罐頭，顧著連續天數。", "No human. Opened a can. Minded the streak.")]
        case .missed(let days):
            return missed(days)
        case .waiting:
            return [L.t("今天還沒寫。在等你。", "Nothing yet today. Waiting for you.")]
        }
    }

    /// A good day, by what went on at the window.
    private var outside: String {
        switch day.weather {
        case .rain: L.t("外面下雨，碗裡是滿的。這樣很好。", "Raining. My bowl is full. This will do.")
        case .cloudy where day.season == .winter: L.t("外面下雪，碗裡是滿的。我贏了。", "Snow outside. My bowl is full. I win.")
        case .cloudy: L.t("雲很厚，碗很滿。可以。", "Thick clouds, full bowl. Acceptable.")
        case .sunny: L.t("吃飽，曬太陽，睡覺。今天沒有缺點。", "Dinner, sun, nap. No notes.")
        }
    }

    private func missed(_ days: Int) -> [String] {
        switch days {
        case ...1:
            [L.t("碗是空的。人類大概很忙。我沒有在等。", "An empty bowl. Not that I was waiting."),
             L.t("今天很安靜。我數了一下午的鳥。", "A quiet day. I counted birds until dark.")]
        case ..<7:
            [L.t("第 \(days) 天沒看到人類。我把碗推到門口了。", "Day \(days). Moved my bowl to the door."),
             L.t("第 \(days) 天。我練習了一下遺言。", "Day \(days). Rehearsed my last words."),
             L.t("第 \(days) 天。我又舔了一遍碗，很乾淨。", "Day \(days). Licked the bowl. Still clean.")]
        case ..<30:
            [L.t("第 \(days) 天。我躺著演，沒有觀眾。", "Day \(days). Dying on the floor. No audience."),
             L.t("第 \(days) 天。鳥來探病，我們聊了一下。", "Day \(days). A bird visited. We talked."),
             L.t("第 \(days) 天。地板很涼，我很投入。", "Day \(days). Cold floor. Staying in character.")]
        default:
            [L.t("冬眠。夢到人類在背單字。", "Hibernating. Dreamt they were studying."),
             L.t("冬眠。今天翻了一次身。", "Hibernating. Turned over once."),
             L.t("冬眠。夢到罐頭，是好夢。", "Hibernating. Dreamt of tuna. A good dream.")]
        }
    }

    /// What was done that day, for under the page; counted as on today's.
    func eaten(bowl: Bool) -> String {
        let words = practised.goalActions, spoken = practised.speakingCompleted
        let days = L.t("第 \(daysTogether) 天", "Day \(daysTogether)")
        if words == 0, spoken > 0 {
            return L.t("\(days)，練了 \(spoken) 句口說", "\(days), \(spoken) said out loud")
        }
        guard words > 0 else { return bowl ? L.t("沒吃", "Nothing eaten") : L.t("沒練習", "No practice") }
        return bowl ? L.t("\(days)，吃了 \(words) 口", "\(days), \(words) \(words == 1 ? "bite" : "bites")")
            : L.t("\(days)，背了 \(words) 個字", "\(days), \(words) \(words == 1 ? "word" : "words")")
    }

    /// "6 月 4 日 星期四".
    var title: String {
        let parts = date.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, let weekday = WeekStamps.weekdayIndex(date) else { return date }
        let months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
        let days = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
        return L.zh ? "\(parts[1]) 月 \(parts[2]) 日 星期\(WeekStamps.label(weekday))" : "\(days[weekday]), \(months[max(1, min(12, parts[1])) - 1]) \(parts[2])"
    }
}

private extension CatFestival {
    /// For the diary, on a day the learner came.
    func entries(_ date: String) -> [String] {
        switch self {
        case .newYear:
            [date.hasSuffix("12-31") ? L.t("跨年。人類倒數，我數罐頭。", "New Year's Eve. I counted down the cans.")
                : L.t("新年。人類許了願，我許了罐頭。", "New Year. They made a wish. I said tuna.")]
        case .lunarNewYear:
            [L.t("過年，人類還是來了。我很感動，沒有說。", "A holiday, and they came. Moved. Hid it."),
             L.t("紅包裡面是單字。我收了。", "Got a red envelope. Words in it. Fine."),
             L.t("人類吃年糕。我黏著人類。", "They ate sticky rice cake. I stuck to them.")]
        case .midAutumn: [L.t("中秋。人類吃月餅，我吃單字。", "Moon Festival. Cake for them, words for me.")]
        case .halloween: [L.t("我今天扮巫師。人類被嚇到去背字。", "I was a witch. Scared them into studying.")]
        case .christmas:
            [date.hasSuffix("12-24") ? L.t("平安夜。我把襪子換成碗了。", "Christmas Eve. I hung up my bowl instead.")
                : L.t("聖誕節。最好的禮物在碗裡。", "Christmas. Best gift: a full bowl.")]
        case .anniversary(let years):
            [L.t("和人類認識滿 \(years) 年。沒有換掉，表示可以。", years == 1 ? "One year with this human. Keeping them." : "\(years) years with this human. Keeping them.")]
        }
    }
}
