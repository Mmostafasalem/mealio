import Foundation

// MARK: - Subgroups inside a catalogue category
//
// Favourite foods are listed by category (Meat & Poultry, Dairy …) and, inside each,
// by a subgroup that says what the food is (Chicken, Pork, Beef …), so related foods sit
// together and can be picked all at once. A subgroup is found from words in the item's
// name, first rule that matches wins; anything else goes to "Other".

extension CatalogItem {
    /// The subgroup this item is listed under inside its category.
    var subgroup: String { CatalogSubgroups.byID[id] ?? computedSubgroup }

    /// The subgroup from the rules (looked up once per food by `CatalogSubgroups.byID`).
    fileprivate var computedSubgroup: String {
        let name = self.name.lowercased().folding(options: .diacriticInsensitive, locale: nil)
        for rule in CatalogSubgroups.rules[category] ?? []
        where rule.words.contains(where: { name.contains($0) }) && !rule.except.contains(where: { name.contains($0) }) {
            return rule.title
        }
        return CatalogSubgroups.fallback[category] ?? "Other"
    }
}

enum CatalogSubgroups {
    /// Every catalogue food's subgroup, worked out once (the picker asks for all of them on every change).
    static let byID: [String: String] = Dictionary(CatalogItem.all.map { ($0.id, $0.computedSubgroup) }, uniquingKeysWith: { first, _ in first })

    struct Rule {
        let title: String
        let words: [String]
        /// Names with one of these words don't belong here ("pineapple" isn't an apple).
        var except: [String] = []
    }

    /// The items of one category, grouped and in the order of its rules ("Other" last).
    static func groups(of items: [CatalogItem], in category: CatalogCategory) -> [(title: String, items: [CatalogItem])] {
        var order = (rules[category] ?? []).map(\.title)
        let last = fallback[category] ?? "Other"
        if !order.contains(last) { order.append(last) }
        let byGroup = Dictionary(grouping: items, by: \.subgroup)
        return order.compactMap { title in
            guard let list = byGroup[title], !list.isEmpty else { return nil }
            return (title, list)
        }
    }

    /// What an item that matches no rule is called, per category.
    static let fallback: [CatalogCategory: String] = [
        .seafood: "Fish", .bread: "Loaves", .vegetables: "Other vegetables", .fruits: "Other fruit",
        .grains: "Other grains", .legumes: "Peas and chickpeas", .canned: "Other tins and jars",
        .frozen: "Other frozen", .oils: "Oils", .condiments: "Sauces", .spices: "Spices",
        .nuts: "Nuts", .snacks: "Other snacks", .beverages: "Other drinks", .baking: "Other baking",
        .eggs: "Eggs", .dairy: "Other dairy", .meat: "Other meat",
    ]

    /// Names are matched lowercased with accents folded ("Gruyère" is "gruyere").
    static let rules: [CatalogCategory: [Rule]] = [
        .meat: [
            Rule(title: "Chicken", words: ["chicken"]),
            Rule(title: "Pork", words: ["pork"]),
            Rule(title: "Beef", words: ["beef", "veal", "ribeye", "pastrami"]),
            Rule(title: "Lamb", words: ["lamb"]),
            Rule(title: "Turkey and duck", words: ["turkey", "duck", "goose"]),
            Rule(title: "Cured meat and sausages", words: ["bacon", "ham", "salami", "sausage", "hot dog", "prosciutto", "pancetta",
                                                           "chorizo", "pepperoni", "mortadella", "bratwurst", "pate", "meatball"]),
        ],
        .seafood: [
            Rule(title: "Shellfish", words: ["shrimp", "prawn", "mussel", "crab", "squid", "calamari", "octopus", "scallop", "clam",
                                             "oyster", "lobster", "crayfish", "seafood", "surimi"]),
            Rule(title: "Tinned and smoked", words: ["canned", "smoked", "anchov", "sprats", "salted", "in olive oil", "roe"]),
            Rule(title: "Breaded and ready", words: ["finger", "cake", "burger"]),
            Rule(title: "Fish", words: ["fillet", "pollock", "tilapia", "bass", "tuna", "herring", "mackerel"]),
        ],
        .dairy: [
            Rule(title: "Plant-based", words: ["oat ", "almond", "soy", "rice milk", "coconut", "cashew", "hazelnut", "pea milk", "vegan", "plant-based"],
                 except: ["goat"]),
            Rule(title: "Curd and cottage cheese", words: ["cottage", "curd", "quark"]),
            Rule(title: "Cheese", words: ["cheese", "ricotta", "gouda", "edam", "cheddar", "mozzarella", "feta", "parmesan", "brie", "dziugas",
                                          "halloumi", "paneer", "camembert", "emmental", "gruyere", "provolone", "pecorino", "manchego",
                                          "mascarpone", "burrata"]),
            Rule(title: "Yogurt and kefir", words: ["yogurt", "kefir", "skyr", "ayran", "labneh", "ryazhenka"]),
            Rule(title: "Puddings", words: ["pudding"]),
            Rule(title: "Milk", words: ["milk"]),
            Rule(title: "Cream", words: ["cream", "creme"]),
            Rule(title: "Butter and ghee", words: ["butter", "ghee"]),
        ],
        .bread: [
            Rule(title: "Flatbreads and wraps", words: ["pita", "tortilla", "flatbread", "naan", "lavash", "chapati", "taco", "focaccia"]),
            Rule(title: "Rolls and buns", words: ["bagel", "english muffin", "roll", "bun", "crispbread", "rusk", "breadstick", "crumpet"],
                 except: ["cinnamon"]),
            Rule(title: "Sweet bakes", words: ["croissant", "cinnamon", "danish", "chocolat", "doughnut", "muffin", "pancake", "waffle",
                                               "scone", "brioche"]),
            Rule(title: "Pastry and bases", words: ["pastry", "pizza", "kibinai"]),
            Rule(title: "Loaves", words: ["bread", "baguette", "ciabatta", "pumpernickel"]),
        ],
        .vegetables: [
            Rule(title: "Fresh herbs", words: ["parsley", "fresh dill", "basil", "coriander", "mint", "thyme", "rosemary", "lemongrass", "chives"]),
            Rule(title: "Potatoes and roots", words: ["potato", "beetroot", "parsnip", "radish", "carrot", "turnip", "swede", "celeriac",
                                                      "kohlrabi", "daikon", "jerusalem", "cassava", "yam", "plantain", "taro", "ginger"]),
            Rule(title: "Onions and garlic", words: ["onion", "leek", "garlic", "shallot"]),
            Rule(title: "Cabbage and broccoli", words: ["cabbage", "sauerkraut", "broccoli", "cauliflower", "sprout", "bok choy", "kimchi",
                                                        "romanesco", "coleslaw"], except: ["bean sprouts", "alfalfa"]),
            Rule(title: "Leafy greens", words: ["spinach", "kale", "lettuce", "arugula", "salad", "chard", "collard", "watercress", "endive",
                                                "radicchio", "sorrel", "greens", "molokhia", "vine leaves"]),
            Rule(title: "Mushrooms", words: ["mushroom", "champignon", "chanterelle", "porcini"]),
            Rule(title: "Peas, beans and corn", words: ["peas", "beans", "corn", "okra", "sprouts"], except: ["acorn"]),
            Rule(title: "Tomatoes, peppers and squash", words: ["tomato", "pepper", "cucumber", "zucchini", "eggplant", "pumpkin", "squash",
                                                                "jalapeno", "chayote", "bitter melon"]),
        ],
        .fruits: [
            Rule(title: "Dried fruit", words: ["dried", "raisin", "sultana", "prune", "banana chips", "goji", "dates"]),
            Rule(title: "Tinned and prepared", words: ["canned", "applesauce", "compote", "fruit salad"]),
            Rule(title: "Apples and pears", words: ["apple", "pear", "quince"], except: ["pineapple"]),
            Rule(title: "Citrus", words: ["orange", "mandarin", "grapefruit", "lemon", "lime", "clementine", "tangerine", "pomelo", "kumquat"]),
            Rule(title: "Berries and grapes", words: ["berr", "grape", "cherr", "currant", "physalis"]),
            Rule(title: "Stone fruit", words: ["peach", "nectarine", "plum", "apricot"]),
            Rule(title: "Melons", words: ["melon", "cantaloupe"]),
            Rule(title: "Tropical and other", words: ["banana", "mango", "pineapple", "kiwi", "avocado", "pomegranate", "fig", "papaya",
                                                      "passion", "dragon", "lychee", "guava", "persimmon", "coconut", "starfruit",
                                                      "jackfruit", "tamarind"]),
        ],
        .grains: [
            Rule(title: "Breakfast cereals", words: ["cereal", "muesli", "granola", "cornflakes", "bran flakes", "porridge"]),
            Rule(title: "Pasta and noodles", words: ["spaghetti", "penne", "fusilli", "rigatoni", "tagliatelle", "lasagna", "orzo", "noodle",
                                                     "pasta", "linguine", "fettuccine", "macaroni", "farfalle", "conchiglie", "vermicelli",
                                                     "cannelloni", "gnocchi", "tortellini", "ravioli", "rice paper"]),
            Rule(title: "Rice", words: ["rice"]),
            Rule(title: "Oats", words: ["oat"]),
        ],
        .legumes: [
            Rule(title: "Tofu and meat alternatives", words: ["tofu", "tempeh", "seitan", "soy mince", "veggie", "vegan", "falafel", "hummus"]),
            Rule(title: "Lentils", words: ["lentil", " dal"]),
            Rule(title: "Beans", words: ["bean", "edamame"]),
        ],
        .canned: [
            Rule(title: "Soups, stock and coconut milk", words: ["soup", "broth", "bouillon", "stock", "borscht", "miso", "saltibarsciai", "coconut"]),
            Rule(title: "Ready meals", words: ["ravioli", "chili", "stew", "luncheon", "mashed"]),
            Rule(title: "Jams", words: ["jam", "marmalade", "chestnut pur"]),
            Rule(title: "Tomatoes", words: ["tomato", "passata"]),
            Rule(title: "Pickles and olives", words: ["pickle", "olive", "caper", "artichoke", "pepper", "gherkin", "jalapeno", "vine leaves",
                                                      "hearts of palm"]),
        ],
        .frozen: [
            Rule(title: "Ready meals", words: ["pizza", "dumpling", "gyoza", "spring roll", "samosa", "falafel", "lasagne", "paella", "curry",
                                               "burrito", "pancake", "waffle", "garlic bread", "pastry"]),
            Rule(title: "Ice cream and desserts", words: ["ice cream", "sorbet", "frozen yogurt", "lollies"]),
            Rule(title: "Fish and seafood", words: ["fish", "shrimp", "salmon", "cod", "calamari", "mussel"]),
            Rule(title: "Meat", words: ["chicken", "burger", "meatball"]),
            Rule(title: "Fruit", words: ["berr", "mango", "cherr", "fruit"]),
            Rule(title: "Vegetables and potatoes", words: ["pea", "corn", "spinach", "broccoli", "vegetable", "edamame", "fries", "beans",
                                                           "cauliflower", "sprouts", "carrot", "hash", "wedges", "onion"]),
        ],
        .oils: [
            Rule(title: "Fats", words: ["margarine", "lard", "fat", "tallow", "shortening", "spread"]),
            Rule(title: "Oils", words: ["oil", "spray"]),
        ],
        .condiments: [
            Rule(title: "Dips and salsas", words: ["hummus", "guacamole", "tzatziki", "baba", "salsa", "ajvar", "toum", "zhug", "chimichurri"]),
            Rule(title: "Mayonnaise and dressings", words: ["dressing", "vinaigrette", "mayonnaise", "aioli"]),
            Rule(title: "Cooking sauces", words: ["pasta sauce", "arrabbiata", "bolognese", "alfredo", "carbonara", "pesto", "curry", "tikka",
                                                  "korma", "enchilada", "gravy"]),
            Rule(title: "Mustard and vinegar", words: ["mustard", "vinegar", "lemon juice", "lime juice", "balsamic"]),
            Rule(title: "Spreads and sweeteners", words: ["honey", "syrup", "butter", "tahini", "molasses", "spread", "halva", "stevia"]),
            Rule(title: "Sauces", words: ["sauce", "ketchup", "tamari", "sriracha", "chutney", "mirin", "sambal", "gochujang", "harissa",
                                          "chipotle", "tabasco"]),
        ],
        .spices: [
            Rule(title: "Salt and pepper", words: ["salt", "black pepper", "white pepper", "peppercorn"]),
            Rule(title: "Spice blends", words: ["seasoning", "masala", "curry powder", "five spice", "provence", "ras el", "baharat",
                                                "berbere", "za'atar", "rub"]),
            Rule(title: "Dried herbs", words: ["oregano", "basil", "thyme", "rosemary", "bay", "dill", "parsley", "mint", "sage", "tarragon",
                                               "marjoram", "chives"]),
        ],
        .nuts: [
            Rule(title: "Nut mixes", words: ["mix", "trail", "candied"]),
            Rule(title: "Seeds", words: ["seed", "linseed"]),
            Rule(title: "Coconut", words: ["coconut"]),
            Rule(title: "Nuts", words: ["nut", "almond", "pecan", "pistachio", "cashew"]),
        ],
        .snacks: [
            Rule(title: "Chips and crackers", words: ["chips", "crisps", "cracker", "pretzel", "popcorn", "rice cake", "nachos", "puffs",
                                                      "oatcake", "sticks", "seaweed", "corn", "bombay", "wasabi", "crouton", "scratchings",
                                                      "olive"]),
            Rule(title: "Biscuits and cakes", words: ["biscuit", "cookie", "shortbread", "wafer", "gingerbread", "cake", "brownie", "baklava"]),
            Rule(title: "Chocolate and sweets", words: ["chocolate", "dried fruit", "candy", "gummy", "marshmallow", "toffee", "liquorice",
                                                        "gum", "delight", "halva", "sesame snaps", "mousse", "custard", "jelly"]),
            Rule(title: "Bars and jerky", words: ["bar", "jerky"]),
        ],
        .beverages: [
            Rule(title: "Soft drinks", words: ["cola", "soda", "lemonade", "tonic", "ginger ale", "iced tea", "energy", "sports",
                                               "electrolyte", "kvass"]),
            Rule(title: "Water", words: ["water"]),
            Rule(title: "Juices and smoothies", words: ["juice", "nectar", "smoothie"]),
            Rule(title: "Shakes and mixes", words: ["protein", "shake", "malted", "hot chocolate", "horchata", "lassi"]),
            Rule(title: "Tea and coffee", words: ["tea", "coffee", "matcha", "chai"]),
            Rule(title: "Beer, wine and spirits", words: ["beer", "wine", "cider", "vodka", "whisky", "gin", "rum"]),
        ],
        .baking: [
            Rule(title: "Flour and starch", words: ["flour", "starch", "breadcrumb"]),
            Rule(title: "Baking mixes", words: [" mix"]),
            Rule(title: "Sugar and sweeteners", words: ["sugar", "xylitol"]),
            Rule(title: "Raising and setting", words: ["baking powder", "baking soda", "yeast", "tartar", "gelatin", "agar"]),
            Rule(title: "Chocolate and vanilla", words: ["cocoa", "chocolate", "vanilla"]),
        ],
    ]
}
