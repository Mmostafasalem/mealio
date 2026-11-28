import SwiftUI

/// Example phrases per voice language: three on the listening screen, and the
/// fuller list behind "What can I say?". Written to show what voice can do, in
/// words the rule book reads without a model. Not yet checked by native
/// speakers (the same caveat as the lexicons).
enum VoiceExamples {

    struct Group: Identifiable {
        let title: String
        let symbol: String
        let phrases: [String]
        var id: String { title }
    }

    static func short(for language: VoiceLanguage) -> [String] {
        let all = groups(for: language)
        return [all[0].phrases[0], all[2].phrases[0], all[3].phrases[0]]
    }

    /// Food, corrections, questions, shopping and stock, training, the rest.
    static func groups(for language: VoiceLanguage) -> [Group] {
        let phrases = table[language] ?? table[.english] ?? []
        let heads: [(String, String)] = [
            ("Log food and drink", "fork.knife"), ("Fix or undo", "arrow.uturn.backward"), ("Ask about today", "questionmark.bubble"),
            ("Shopping and My Stock", "cart"), ("Training", "figure.run"), ("Water, weight and more", "sparkles"),
        ]
        return zip(heads, phrases).map { Group(title: $0.0, symbol: $0.1, phrases: $1) }
    }

    private static let table: [VoiceLanguage: [[String]]] = [
        .english: [
            ["Two eggs, toast with butter and a coffee with milk for breakfast", "I just had 200 grams of chicken with rice", "A bowl of lentil soup and a slice of bread"],
            ["No, make that three", "Delete the last thing I logged"],
            ["How many calories do I have left?", "How much protein today?", "What's for dinner?"],
            ["Add milk and eggs to my cart", "Remove bread from my shopping list", "I bought a kilo of rice", "What do I have in stock?"],
            ["Start a 20 minute run", "Leg day", "How do I do a deadlift?"],
            ["I drank two glasses of water", "I weigh 82 kilos", "Remind me to log dinner at 7", "Log a banana and add milk to my cart"],
        ],
        .german: [
            ["Zwei Eier, Toast mit Butter und einen Kaffee mit Milch zum Frühstück", "Ich habe gerade 200 Gramm Hähnchen mit Reis gegessen", "Eine Schüssel Linsensuppe und eine Scheibe Brot"],
            ["Nein, mach daraus drei", "Lösch den letzten Eintrag"],
            ["Wie viele Kalorien habe ich noch übrig?", "Wie viel Eiweiß hatte ich heute?", "Was gibt es zum Abendessen?"],
            ["Leg Milch und Eier in den Warenkorb", "Nimm Brot von der Einkaufsliste", "Ich habe ein Kilo Reis gekauft", "Was habe ich im Vorrat?"],
            ["Starte einen 20 Minuten Lauf", "Beintag", "Wie mache ich Kreuzheben?"],
            ["Ich habe zwei Gläser Wasser getrunken", "Ich wiege 82 Kilo", "Erinnere mich um 7 ans Abendessen", "Trag eine Banane ein und leg Milch in den Warenkorb"],
        ],
        .spanish: [
            ["Dos huevos, tostada con mantequilla y un café con leche para desayunar", "Acabo de comer 200 gramos de pollo con arroz", "Un plato de sopa de lentejas y una rebanada de pan"],
            ["No, que sean tres", "Borra lo último que registré"],
            ["¿Cuántas calorías me quedan?", "¿Cuánta proteína llevo hoy?", "¿Qué hay para cenar?"],
            ["Añade leche y huevos al carrito", "Quita el pan de la lista de la compra", "He comprado un kilo de arroz", "¿Qué tengo en la despensa?"],
            ["Empieza una carrera de 20 minutos", "Día de pierna", "¿Cómo se hace el peso muerto?"],
            ["He bebido dos vasos de agua", "Peso 82 kilos", "Recuérdame registrar la cena a las 9", "Apunta un plátano y añade leche al carrito"],
        ],
        .french: [
            ["Deux œufs, du pain grillé avec du beurre et un café au lait au petit-déjeuner", "Je viens de manger 200 grammes de poulet avec du riz", "Un bol de soupe de lentilles et une tranche de pain"],
            ["Non, mets plutôt trois", "Supprime le dernier aliment"],
            ["Combien de calories il me reste ?", "Combien de protéines aujourd'hui ?", "Qu'est-ce qu'on mange ce soir ?"],
            ["Ajoute du lait et des œufs au panier", "Enlève le pain de la liste de courses", "J'ai acheté un kilo de riz", "Qu'est-ce que j'ai en stock ?"],
            ["Lance une course de 20 minutes", "Séance jambes", "Comment faire un soulevé de terre ?"],
            ["J'ai bu deux verres d'eau", "Je pèse 82 kilos", "Rappelle-moi de noter le dîner à 19 heures", "Note une banane et ajoute du lait au panier"],
        ],
        .russian: [
            ["Два яйца, тост с маслом и кофе с молоком на завтрак", "Я только что съел 200 грамм курицы с рисом", "Тарелка чечевичного супа и кусок хлеба"],
            ["Нет, пусть будет три", "Удали последнюю запись"],
            ["Сколько калорий у меня осталось?", "Сколько белка я съел сегодня?", "Что на ужин?"],
            ["Добавь молоко и яйца в корзину", "Убери хлеб из списка покупок", "Я купил килограмм риса", "Что у меня в запасах?"],
            ["Начни пробежку на 20 минут", "День ног", "Как делать становую тягу?"],
            ["Я выпил два стакана воды", "Я вешу 82 килограмма", "Напомни записать ужин в 7", "Запиши банан и добавь молоко в корзину"],
        ],
        .lithuanian: [
            ["Du kiaušiniai, skrebutis su sviestu ir kava su pienu pusryčiams", "Ką tik suvalgiau 200 gramų vištienos su ryžiais", "Dubuo lęšių sriubos ir riekė duonos"],
            ["Ne, tegul būna trys", "Ištrink paskutinį įrašą"],
            ["Kiek kalorijų man liko?", "Kiek baltymų šiandien suvalgiau?", "Kas vakarienei?"],
            ["Įdėk pieno ir kiaušinių į krepšelį", "Išbrauk duoną iš pirkinių sąrašo", "Nupirkau kilogramą ryžių", "Ką turiu atsargose?"],
            ["Pradėk 20 minučių bėgimą", "Kojų diena", "Kaip daryti mirties trauką?"],
            ["Išgėriau dvi stiklines vandens", "Sveriu 82 kilogramus", "Primink užrašyti vakarienę septintą", "Užrašyk bananą ir įdėk pieno į krepšelį"],
        ],
        .arabic: [
            ["بيضتين وتوست بالزبدة وقهوة بالحليب على الفطور", "أكلت للتو 200 غرام دجاج مع أرز", "صحن شوربة عدس وشريحة خبز"],
            ["لا، خليها ثلاثة", "احذف آخر شيء سجلته"],
            ["كم سعرة حرارية باقي لي؟", "كم بروتين أكلت اليوم؟", "ماذا على العشاء؟"],
            ["أضف حليب وبيض إلى السلة", "احذف الخبز من قائمة التسوق", "اشتريت كيلو أرز", "ماذا عندي في المخزون؟"],
            ["ابدأ جري 20 دقيقة", "يوم الأرجل", "كيف أعمل تمرين الرفعة الميتة؟"],
            ["شربت كاستين ماء", "وزني 82 كيلو", "ذكرني بتسجيل العشاء الساعة 7", "سجل موزة وأضف حليب إلى السلة"],
        ],
        .chinese: [
            ["早餐吃了两个鸡蛋、黄油吐司和一杯牛奶咖啡", "我刚吃了200克鸡肉和米饭", "一碗扁豆汤和一片面包"],
            ["不对，改成三个", "删除刚才记录的"],
            ["我还剩多少卡路里", "今天吃了多少蛋白质", "晚饭吃什么"],
            ["把牛奶和鸡蛋加到购物车", "把面包从购物清单里删掉", "我买了一公斤大米", "我的库存里有什么"],
            ["开始20分钟跑步", "练腿日", "硬拉怎么做"],
            ["我喝了两杯水", "我体重82公斤", "提醒我晚上7点记录晚餐", "记录一根香蕉，再把牛奶加到购物车"],
        ],
        .japanese: [
            ["朝ごはんに卵2個とバタートーストとカフェオレ", "さっき鶏肉200グラムとご飯を食べた", "レンズ豆のスープ一杯とパン一枚"],
            ["違う、3個にして", "最後の記録を消して"],
            ["あと何カロリー食べられる？", "今日のたんぱく質はどれくらい？", "晩ごはんは何？"],
            ["牛乳と卵をカートに入れて", "買い物リストからパンを消して", "お米を1キロ買った", "ストックに何がある？"],
            ["20分のランニングを始めて", "脚の日", "デッドリフトのやり方を教えて"],
            ["水を2杯飲んだ", "体重は82キロ", "7時に夕食の記録をリマインドして", "バナナを記録して、牛乳をカートに入れて"],
        ],
    ]
}

/// "What can I say?": the things voice does, with a phrase or two for each, in the chosen language.
struct VoiceHelpSheet: View {
    let language: VoiceLanguage
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(VoiceExamples.groups(for: language)) { group in
                    Section {
                        ForEach(group.phrases, id: \.self) { phrase in
                            Text("\u{201C}\(phrase)\u{201D}" as String)
                                .font(.subheadline)
                                .foregroundStyle(Color.labelPrimary)
                                .environment(\.layoutDirection, language == .arabic ? .rightToLeft : .leftToRight)
                        }
                    } header: {
                        Label(group.title, systemImage: group.symbol)
                    }
                }
                Section {
                    Text("Say several things in one go, with amounts the way you'd say them: grams, cups, spoons, slices, a handful, half. Food and list changes are shown for you to check first; anything else can be undone.")
                        .font(.footnote)
                        .foregroundStyle(Color.labelSecondary)
                }
            }
            .navigationTitle("What can I say?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("voice.help.done")
                }
            }
        }
        .presentationDetents([.large])
        .accessibilityIdentifier("voice.help.sheet")
    }
}
