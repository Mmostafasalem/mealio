import AVFoundation
import Foundation
import UIKit

// MARK: - Water

/// Water drunk today, in millilitres. Kept on the phone only (UserDefaults),
/// one total per calendar day; voice commands add to it and answer "how much
/// water did I drink".
@MainActor
final class WaterStore {
    static let shared = WaterStore()

    private let defaults: UserDefaults
    private let key = "waterByDay_v1"

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    private static func day(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    private var days: [String: Double] {
        get { (defaults.dictionary(forKey: key) as? [String: Double]) ?? [:] }
        set {
            // Two weeks is plenty for "today"; older days go.
            let kept = newValue.keys.sorted().suffix(14)
            defaults.set(newValue.filter { kept.contains($0.key) }, forKey: key)
        }
    }

    func millilitres(on date: Date = Date()) -> Double { days[Self.day(date)] ?? 0 }

    /// Adds (or, with a negative amount, takes back) water for the day.
    func add(_ millilitres: Double, on date: Date = Date()) {
        var all = days
        all[Self.day(date)] = max(0, (all[Self.day(date)] ?? 0) + millilitres)
        days = all
    }

    /// A glass counted for "3 glasses".
    static let glass = 250.0
    /// What most guidance calls a day's worth; only used to say how far along today is.
    static let dailyGoal = 2000.0
}

// MARK: - An answer

/// What Nourlo says back to a question: shown as a card, and read aloud.
struct VoiceAnswer: Equatable {
    var symbol: String
    /// "Protein today".
    var title: String
    /// The number that answers it: "86 g".
    var value: String
    /// One line of context: "of 140 g · 54 g to go".
    var detail: String
    /// The answer as a sentence, in the voice language, for reading aloud.
    var spoken: String

    /// The card's text as one sentence (VoiceOver, tests, the done screen).
    var text: String { [title + ": " + value, detail].filter { !$0.isEmpty }.joined(separator: ". ") }
}

@MainActor
enum VoiceAnswers {

    static func answer(_ question: VoiceQuestion, language: VoiceLanguage, now: Date = Date()) -> VoiceAnswer {
        let words = VoiceAnswerWords.words(for: language)
        let log = FoodLogStore.shared
        let entries = log.entries(on: now)
        switch question {
        case .caloriesLeft:
            let summary = CaloriesLeftSummary.current(now: now)
            guard summary.hasGoal else {
                return VoiceAnswer(symbol: "flame.fill", title: "Calories today", value: "\(summary.eaten) kcal",
                                   detail: "Finish setting up Nourlo to get a daily goal.", spoken: words.eaten(summary.eaten))
            }
            if summary.eaten > summary.goal {
                return VoiceAnswer(symbol: "flame.fill", title: "Calories over today", value: "\(summary.over) kcal",
                                   detail: "\(summary.eaten) of \(summary.goal) kcal eaten", spoken: words.over(summary.over))
            }
            return VoiceAnswer(symbol: "flame.fill", title: "Calories left today", value: "\(summary.left) kcal",
                               detail: "\(summary.eaten) of \(summary.goal) kcal eaten", spoken: words.left(summary.left))
        case .caloriesEaten:
            let summary = CaloriesLeftSummary.current(now: now)
            return VoiceAnswer(symbol: "flame.fill", title: "Calories eaten today", value: "\(summary.eaten) kcal",
                               detail: summary.hasGoal ? "of \(summary.goal) kcal · \(entries.count) food\(entries.count == 1 ? "" : "s") logged" : "",
                               spoken: words.eaten(summary.eaten))
        case .protein, .carbs, .fat:
            let goal = CaloriesLeftSummary.current(now: now).goal
            let targets = BMRCalculator.macroTargets(calories: goal, isKeto: Set<DietaryPreference>.load().contains(.keto))
            let eaten: Double, target: Int, name: String, spokenName: String
            switch question {
            case .protein: (eaten, target, name, spokenName) = (entries.reduce(0) { $0 + $1.proteinG }, targets.proteinG, "Protein", words.protein)
            case .carbs: (eaten, target, name, spokenName) = (entries.reduce(0) { $0 + $1.carbsG }, targets.carbsG, "Carbs", words.carbs)
            default: (eaten, target, name, spokenName) = (entries.reduce(0) { $0 + $1.fatG }, targets.fatG, "Fat", words.fat)
            }
            let grams = Int(eaten.rounded())
            var detail = ""
            if goal > 0, target > 0 {
                detail = grams >= target ? "of \(target) g · goal reached" : "of \(target) g · \(target - grams) g to go"
            }
            return VoiceAnswer(symbol: "chart.bar.fill", title: "\(name) today", value: "\(grams) g", detail: detail,
                               spoken: words.macro(spokenName, grams, goal > 0 ? target : nil))
        case .water:
            let total = Int(WaterStore.shared.millilitres(on: now).rounded())
            let glasses = (Double(total) / WaterStore.glass * 10).rounded() / 10
            return VoiceAnswer(symbol: "drop.fill", title: "Water today", value: total >= 1000 ? litres(Double(total)) : "\(total) ml",
                               detail: total == 0 ? "Say \u{201C}I drank a glass of water\u{201D} to count it."
                                   : "about \(glasses.formatted(.number.precision(.fractionLength(0...1)))) glasses",
                               spoken: words.water(total))
        case .weight:
            let weight = AppState.shared.userProfile.weight
            let value = weight.formatted(.number.precision(.fractionLength(0...1)))
            return VoiceAnswer(symbol: "scalemass.fill", title: "Your weight", value: "\(value) kg",
                               detail: "From your profile. Say \u{201C}I weigh 80 kilos\u{201D} to update it.", spoken: words.weight(value))
        case .streak:
            DailyLoopStore.shared.refresh(now: now)
            let state = DailyLoopStore.shared.state
            return VoiceAnswer(symbol: "flame", title: "Your streak", value: "\(state.streak) day\(state.streak == 1 ? "" : "s")",
                               detail: state.longest > state.streak ? "Longest: \(state.longest) days" : (state.todayKept ? "Today is counted." : "Log something today to keep it."),
                               spoken: words.streak(state.streak))
        case .cartTotal:
            let cart = ShoppingCartService.shared
            let count = cart.cartItems.reduce(0) { $0 + $1.quantity }
            let total = Money.format(eur: cart.total)
            return VoiceAnswer(symbol: "cart.fill", title: "Your cart", value: total,
                               detail: count == 0 ? "Your cart is empty." : "\(count) item\(count == 1 ? "" : "s") · \(Money.format(eur: max(cart.budgetRemaining, 0))) of your budget left",
                               spoken: words.cart(total, count))
        case .budgetLeft:
            let cart = ShoppingCartService.shared
            let left = cart.budgetRemaining
            let budget = Money.format(eur: cart.weeklyBudget)
            if left < 0 {
                return VoiceAnswer(symbol: "eurosign.circle.fill", title: "Over your budget", value: Money.format(eur: -left),
                                   detail: "Cart \(Money.format(eur: cart.total)) of \(budget) a week", spoken: words.overBudget(Money.format(eur: -left)))
            }
            return VoiceAnswer(symbol: "eurosign.circle.fill", title: "Budget left this week", value: Money.format(eur: left),
                               detail: "Cart \(Money.format(eur: cart.total)) of \(budget) a week", spoken: words.budget(Money.format(eur: left)))
        case .stock:
            let items = StockStore.shared.items
            let names = items.map { displayName($0.food.name) }
            var seen = Set<String>()
            let unique = names.filter { seen.insert($0).inserted }
            let listed = unique.prefix(6).joined(separator: ", ") + (unique.count > 6 ? " and \(unique.count - 6) more" : "")
            return VoiceAnswer(symbol: "refrigerator.fill", title: "In My Stock", value: "\(unique.count) food\(unique.count == 1 ? "" : "s")",
                               detail: unique.isEmpty ? "Nothing yet. Say \u{201C}add rice to my stock\u{201D}." : listed,
                               spoken: words.stock(unique.count, Array(unique.prefix(4))))
        case .planned(let asked):
            let slot = asked ?? nextSlot(now: now)
            let plan = AppState.shared.weeklyMealPlan.flatMap { MealPlan.from(weekly: $0, date: now) }
            let meals: [MealEntry]
            switch slot {
            case .breakfast: meals = plan?.breakfast ?? []
            case .lunch: meals = plan?.lunch ?? []
            case .dinner: meals = plan?.dinner ?? []
            case .snack: meals = plan?.snacks ?? []
            }
            guard let meal = meals.first else {
                return VoiceAnswer(symbol: "fork.knife", title: "\(slot.title) today", value: "Nothing planned",
                                   detail: "Open Meals to build a plan.", spoken: words.nothingPlanned)
            }
            return VoiceAnswer(symbol: "fork.knife", title: "\(slot.title) today", value: meal.foodName,
                               detail: meal.calories > 0 ? "\(meal.calories) kcal" : "", spoken: words.planned(meal.foodName))
        }
    }

    /// The meal the day has got to.
    static func nextSlot(now: Date) -> MealSlot {
        let hour = Calendar.current.component(.hour, from: now)
        return hour < 10 ? .breakfast : hour < 15 ? .lunch : .dinner
    }

    /// "Chicken, breast, raw" → "Chicken".
    static func displayName(_ name: String) -> String {
        let lead = name.split(separator: ",").first.map(String.init) ?? name
        return lead.trimmingCharacters(in: .whitespaces)
    }

    static func litres(_ millilitres: Double) -> String {
        (millilitres / 1000).formatted(.number.precision(.fractionLength(0...2))) + " l"
    }
}

// MARK: - Saying it

/// The sentences answers are read aloud with, per voice language. Short on
/// purpose: a number and what it counts. Not yet checked by native speakers
/// (the same caveat as the lexicons).
struct VoiceAnswerWords {
    var left: (Int) -> String
    var over: (Int) -> String
    var eaten: (Int) -> String
    var protein: String
    var carbs: String
    var fat: String
    /// (name, grams eaten, target or nil)
    var macro: (String, Int, Int?) -> String
    var water: (Int) -> String
    var weight: (String) -> String
    var streak: (Int) -> String
    var cart: (String, Int) -> String
    var budget: (String) -> String
    var overBudget: (String) -> String
    var stock: (Int, [String]) -> String
    var planned: (String) -> String
    var nothingPlanned: String

    static func words(for language: VoiceLanguage) -> VoiceAnswerWords {
        switch language {
        case .english:
            return VoiceAnswerWords(
                left: { "You have \($0) calories left today." }, over: { "You're \($0) calories over today." },
                eaten: { "You've eaten \($0) calories today." }, protein: "protein", carbs: "carbs", fat: "fat",
                macro: { name, grams, target in target.map { "\(grams) grams of \(name) today, out of \($0)." } ?? "\(grams) grams of \(name) today." },
                water: { "You've had \($0) millilitres of water today." }, weight: { "Your weight is \($0) kilos." },
                streak: { $0 == 1 ? "Your streak is 1 day." : "Your streak is \($0) days." },
                cart: { total, count in count == 0 ? "Your cart is empty." : "Your cart comes to \(total), for \(count) items." },
                budget: { "You have \($0) of your budget left." }, overBudget: { "You're \($0) over your budget." },
                stock: { count, names in count == 0 ? "Your stock is empty." : "You have \(count) foods in stock, including \(names.joined(separator: ", "))." },
                planned: { "The plan says: \($0)." }, nothingPlanned: "Nothing is planned for that meal.")
        case .german:
            return VoiceAnswerWords(
                left: { "Du hast heute noch \($0) Kalorien übrig." }, over: { "Du bist heute \($0) Kalorien drüber." },
                eaten: { "Du hast heute \($0) Kalorien gegessen." }, protein: "Eiweiß", carbs: "Kohlenhydrate", fat: "Fett",
                macro: { name, grams, target in target.map { "Heute \(grams) Gramm \(name), von \($0)." } ?? "Heute \(grams) Gramm \(name)." },
                water: { "Du hast heute \($0) Milliliter Wasser getrunken." }, weight: { "Dein Gewicht ist \($0) Kilo." },
                streak: { $0 == 1 ? "Deine Serie ist 1 Tag." : "Deine Serie ist \($0) Tage." },
                cart: { total, count in count == 0 ? "Dein Warenkorb ist leer." : "Dein Warenkorb kostet \(total), mit \(count) Artikeln." },
                budget: { "Du hast noch \($0) von deinem Budget." }, overBudget: { "Du bist \($0) über deinem Budget." },
                stock: { count, names in count == 0 ? "Dein Vorrat ist leer." : "Du hast \(count) Lebensmittel im Vorrat, darunter \(names.joined(separator: ", "))." },
                planned: { "Im Plan steht: \($0)." }, nothingPlanned: "Für diese Mahlzeit ist nichts geplant.")
        case .spanish:
            return VoiceAnswerWords(
                left: { "Te quedan \($0) calorías hoy." }, over: { "Te has pasado \($0) calorías hoy." },
                eaten: { "Has comido \($0) calorías hoy." }, protein: "proteína", carbs: "carbohidratos", fat: "grasa",
                macro: { name, grams, target in target.map { "Hoy llevas \(grams) gramos de \(name), de \($0)." } ?? "Hoy llevas \(grams) gramos de \(name)." },
                water: { "Hoy has bebido \($0) mililitros de agua." }, weight: { "Tu peso es \($0) kilos." },
                streak: { $0 == 1 ? "Tu racha es de 1 día." : "Tu racha es de \($0) días." },
                cart: { total, count in count == 0 ? "Tu carrito está vacío." : "Tu carrito suma \(total), con \(count) artículos." },
                budget: { "Te quedan \($0) de tu presupuesto." }, overBudget: { "Te has pasado \($0) del presupuesto." },
                stock: { count, names in count == 0 ? "Tu despensa está vacía." : "Tienes \(count) alimentos en la despensa, entre ellos \(names.joined(separator: ", "))." },
                planned: { "En el plan hay: \($0)." }, nothingPlanned: "No hay nada planeado para esa comida.")
        case .french:
            return VoiceAnswerWords(
                left: { "Il vous reste \($0) calories aujourd'hui." }, over: { "Vous avez dépassé de \($0) calories aujourd'hui." },
                eaten: { "Vous avez mangé \($0) calories aujourd'hui." }, protein: "protéines", carbs: "glucides", fat: "lipides",
                macro: { name, grams, target in target.map { "\(grams) grammes de \(name) aujourd'hui, sur \($0)." } ?? "\(grams) grammes de \(name) aujourd'hui." },
                water: { "Vous avez bu \($0) millilitres d'eau aujourd'hui." }, weight: { "Votre poids est de \($0) kilos." },
                streak: { $0 <= 1 ? "Votre série est de \($0) jour." : "Votre série est de \($0) jours." },
                cart: { total, count in count == 0 ? "Votre panier est vide." : "Votre panier fait \(total), pour \(count) articles." },
                budget: { "Il vous reste \($0) de votre budget." }, overBudget: { "Vous dépassez votre budget de \($0)." },
                stock: { count, names in count == 0 ? "Votre stock est vide." : "Vous avez \(count) aliments en stock, dont \(names.joined(separator: ", "))." },
                planned: { "Au programme : \($0)." }, nothingPlanned: "Rien n'est prévu pour ce repas.")
        case .russian:
            return VoiceAnswerWords(
                left: { "На сегодня осталось \($0) калорий." }, over: { "Сегодня перебор на \($0) калорий." },
                eaten: { "Сегодня съедено \($0) калорий." }, protein: "белка", carbs: "углеводов", fat: "жиров",
                macro: { name, grams, target in target.map { "Сегодня \(grams) граммов \(name) из \($0)." } ?? "Сегодня \(grams) граммов \(name)." },
                water: { "Сегодня выпито \($0) миллилитров воды." }, weight: { "Ваш вес \($0) килограммов." },
                streak: { "Ваша серия: \($0) дней." },
                cart: { total, count in count == 0 ? "Корзина пуста." : "В корзине товаров: \(count), на сумму \(total)." },
                budget: { "От бюджета осталось \($0)." }, overBudget: { "Бюджет превышен на \($0)." },
                stock: { count, names in count == 0 ? "В запасах пусто." : "В запасах продуктов: \(count), например \(names.joined(separator: ", "))." },
                planned: { "По плану: \($0)." }, nothingPlanned: "На этот приём пищи ничего не запланировано.")
        case .lithuanian:
            return VoiceAnswerWords(
                left: { "Šiandien liko \($0) kalorijų." }, over: { "Šiandien viršijote \($0) kalorijų." },
                eaten: { "Šiandien suvalgėte \($0) kalorijų." }, protein: "baltymų", carbs: "angliavandenių", fat: "riebalų",
                macro: { name, grams, target in target.map { "Šiandien \(grams) gramų \(name) iš \($0)." } ?? "Šiandien \(grams) gramų \(name)." },
                water: { "Šiandien išgėrėte \($0) mililitrų vandens." }, weight: { "Jūsų svoris \($0) kilogramų." },
                streak: { "Jūsų serija: \($0) dienų." },
                cart: { total, count in count == 0 ? "Krepšelis tuščias." : "Krepšelyje prekių: \(count), suma \(total)." },
                budget: { "Iš biudžeto liko \($0)." }, overBudget: { "Biudžetas viršytas \($0)." },
                stock: { count, names in count == 0 ? "Atsargų nėra." : "Atsargose produktų: \(count), tarp jų \(names.joined(separator: ", "))." },
                planned: { "Plane: \($0)." }, nothingPlanned: "Šiam valgiui nieko nesuplanuota.")
        case .arabic:
            return VoiceAnswerWords(
                left: { "بقي لك \($0) سعرة حرارية اليوم." }, over: { "تجاوزت اليوم بمقدار \($0) سعرة حرارية." },
                eaten: { "أكلت اليوم \($0) سعرة حرارية." }, protein: "بروتين", carbs: "كربوهيدرات", fat: "دهون",
                macro: { name, grams, target in target.map { "اليوم \(grams) غرام \(name) من \($0)." } ?? "اليوم \(grams) غرام \(name)." },
                water: { "شربت اليوم \($0) مليلتر من الماء." }, weight: { "وزنك \($0) كيلوغرام." },
                streak: { "سلسلتك \($0) يوم." },
                cart: { total, count in count == 0 ? "سلة التسوق فارغة." : "مجموع السلة \(total) لعدد \(count) من المنتجات." },
                budget: { "بقي من ميزانيتك \($0)." }, overBudget: { "تجاوزت ميزانيتك بمقدار \($0)." },
                stock: { count, names in count == 0 ? "مخزونك فارغ." : "لديك \(count) أطعمة في المخزون، منها \(names.joined(separator: "، "))." },
                planned: { "في الخطة: \($0)." }, nothingPlanned: "لا شيء مخطط لهذه الوجبة.")
        case .chinese:
            return VoiceAnswerWords(
                left: { "今天还剩\($0)大卡。" }, over: { "今天超出了\($0)大卡。" },
                eaten: { "今天已经吃了\($0)大卡。" }, protein: "蛋白质", carbs: "碳水", fat: "脂肪",
                macro: { name, grams, target in target.map { "今天\(name)\(grams)克，目标\($0)克。" } ?? "今天\(name)\(grams)克。" },
                water: { "今天喝了\($0)毫升水。" }, weight: { "你的体重是\($0)公斤。" },
                streak: { "已连续\($0)天。" },
                cart: { total, count in count == 0 ? "购物车是空的。" : "购物车共\(count)件，合计\(total)。" },
                budget: { "预算还剩\($0)。" }, overBudget: { "超出预算\($0)。" },
                stock: { count, names in count == 0 ? "库存是空的。" : "库存里有\(count)种食物，包括\(names.joined(separator: "、"))。" },
                planned: { "计划是：\($0)。" }, nothingPlanned: "这一餐没有计划。")
        case .japanese:
            return VoiceAnswerWords(
                left: { "今日はあと\($0)キロカロリーです。" }, over: { "今日は\($0)キロカロリーオーバーです。" },
                eaten: { "今日は\($0)キロカロリー食べました。" }, protein: "たんぱく質", carbs: "炭水化物", fat: "脂質",
                macro: { name, grams, target in target.map { "今日の\(name)は\(grams)グラム、目標は\($0)グラムです。" } ?? "今日の\(name)は\(grams)グラムです。" },
                water: { "今日は水を\($0)ミリリットル飲みました。" }, weight: { "体重は\($0)キロです。" },
                streak: { "連続\($0)日です。" },
                cart: { total, count in count == 0 ? "カートは空です。" : "カートは\(count)点で、合計\(total)です。" },
                budget: { "予算の残りは\($0)です。" }, overBudget: { "予算を\($0)オーバーしています。" },
                stock: { count, names in count == 0 ? "ストックは空です。" : "ストックには\(count)種類あります。\(names.joined(separator: "、"))など。" },
                planned: { "予定は\($0)です。" }, nothingPlanned: "この食事の予定はありません。")
        }
    }
}

/// Reads answers aloud, in the voice language, on the phone (`AVSpeechSynthesizer`).
/// Off while VoiceOver runs (it reads the card itself) and under UI tests; a
/// switch in Profile › Voice turns it off for good.
@MainActor
final class VoiceSpeaker: NSObject, AVSpeechSynthesizerDelegate {
    static let shared = VoiceSpeaker()
    static let storageKey = "voiceSpeaksAnswers_v1"

    private let synthesizer = AVSpeechSynthesizer()
    /// What was last handed to the synthesizer (tests read it).
    private(set) var lastSpoken: String?
    /// True while the audio session is active because of an answer being read.
    private(set) var holdsAudioSession = false

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    /// On unless the person turned it off.
    static var isOn: Bool {
        get { UserDefaults.standard.object(forKey: storageKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: storageKey) }
    }

    static var shouldSpeak: Bool {
        isOn && !UIAccessibility.isVoiceOverRunning && !NourloTips.isUITesting()
    }

    func speak(_ text: String, language: VoiceLanguage) {
        guard Self.shouldSpeak, !text.isEmpty else { return }
        lastSpoken = text
        synthesizer.stopSpeaking(at: .immediate)
        // Over whatever is playing, quietly ducking it, and without taking the microphone.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        holdsAudioSession = true
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: language.locale.identifier) ?? AVSpeechSynthesisVoice(language: language.rawValue)
        synthesizer.speak(utterance)
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        releaseAudioSession()
    }

    /// Gives the audio back once the answer is read, so music or a podcast the
    /// person was playing comes back to full volume. Left alone when listening has
    /// taken the session over since (it sets its own recording category).
    func releaseAudioSession() {
        guard holdsAudioSession, !synthesizer.isSpeaking else { return }
        holdsAudioSession = false
        let session = AVAudioSession.sharedInstance()
        guard session.category == .playback else { return }
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.releaseAudioSession() }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in self.releaseAudioSession() }
    }
}
