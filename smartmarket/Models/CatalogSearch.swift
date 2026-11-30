import Foundation

/// Search over the shop catalogue for the food picker, Profile › Favourite foods and Shop.
/// A name matches when it contains what was typed, ignoring case and accents, or when the
/// typed word is another name for one of its words ("courgette" finds Zucchini, "mince"
/// finds Ground Beef, "prawn" finds Shrimp), so nobody thinks a food is missing.
enum CatalogSearch {

    /// Other names → the word the catalogue uses.
    static let synonyms: [String: [String]] = [
        "courgette": ["zucchini"], "courgettes": ["zucchini"], "aubergine": ["eggplant"], "aubergines": ["eggplant"],
        "mince": ["ground", "mince"], "minced": ["ground", "mince"], "rocket": ["arugula"], "cilantro": ["coriander"],
        "prawn": ["prawn", "shrimp"], "prawns": ["prawn", "shrimp"], "shrimps": ["shrimp", "prawn"],
        "garbanzo": ["chickpea"], "garbanzos": ["chickpea"], "capsicum": ["pepper"], "scallion": ["spring onion"],
        "scallions": ["spring onion"], "yoghurt": ["yogurt"], "yoghurts": ["yogurt"], "beets": ["beet"],
        "sweetcorn": ["corn"], "maize": ["corn"], "porridge": ["oat", "porridge"], "oatmeal": ["oat"],
        "chips": ["fries", "chips"], "crisps": ["crisps", "chips"], "biscuit": ["biscuit", "cookie"], "biscuits": ["biscuit", "cookie"],
        "cookie": ["cookie", "biscuit"], "cookies": ["cookie", "biscuit"], "soya": ["soy"],
        "curd": ["curd", "quark", "cottage"], "tvp": ["tvp", "soy mince"], "spuds": ["potato"],
        "jam": ["jam", "marmalade"], "candy": ["candy", "sweets", "gummy"], "sweets": ["sweets", "gummy", "candy", "chocolate"],
        "soda": ["soda", "cola", "lemonade"], "pop": ["soda", "cola"], "coriander leaves": ["fresh coriander"],
        "spring greens": ["collard"], "rutabaga": ["swede"], 
        "whole meal": ["whole wheat"], "wholemeal": ["whole wheat"], "wholewheat": ["whole wheat"], "mangetout": ["snow peas"],
        "pak choi": ["bok choy"], "bok choi": ["bok choy"], "chinese cabbage": ["napa cabbage"], "minced meat": ["ground"],
    ]

    private static func fold(_ text: String) -> String {
        text.lowercased().folding(options: .diacriticInsensitive, locale: nil)
    }

    /// Every way the query can be read: as typed, and with a known other name swapped in.
    static func readings(of query: String) -> [String] {
        let q = fold(query).trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }
        var out = [q]
        if let whole = synonyms[q] { out += whole }
        // A synonym for one word of a longer query ("beef mince" → "beef ground").
        let words = q.split(separator: " ").map(String.init)
        if words.count > 1 {
            for (i, w) in words.enumerated() {
                for alt in synonyms[w] ?? [] where alt != w {
                    var swapped = words
                    swapped[i] = alt
                    out.append(swapped.joined(separator: " "))
                }
            }
        }
        return out
    }

    static func matches(_ item: CatalogItem, readings: [String]) -> Bool {
        guard !readings.isEmpty else { return true }
        let name = fold(item.name)
        // The name in the app's language too, so "Hähnchenbrust" finds Chicken breast.
        let shown = fold(item.name.localizedForApp)
        return readings.contains { reading in
            if name.contains(reading) || shown.contains(reading) { return true }
            // Every word somewhere in the name, in any order ("beef ground" finds Ground Beef).
            let words = reading.split(separator: " ")
            return words.count > 1 && words.allSatisfy { name.contains($0) }
        }
    }

    /// The items whose names match `query` (all of them for an empty one).
    static func filter(_ items: [CatalogItem], query: String) -> [CatalogItem] {
        let r = readings(of: query)
        return r.isEmpty ? items : items.filter { matches($0, readings: r) }
    }
}
