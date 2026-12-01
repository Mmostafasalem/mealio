import Foundation
import CoreFoundation

/// A source record, not an AI estimate. Nutrients always describe 100 of `basis`.
nonisolated struct NutritionFood: Codable, Hashable, Identifiable, Sendable {
    enum Basis: String, Codable { case grams = "g", millilitres = "ml", serving = "serving" }
    /// `regional`: Nourlo's own dishes, calculated from typical recipes (`RegionalDishes.json`).
    /// `reference`: another country's official food table (`ReferenceFoods.json`); `dataset` says which.
    enum Source: String, Codable { case usda, openFoodFacts, recipe, menu, regional, cookbook, reference }
    let id: String
    let name: String
    let brand: String?
    let basis: Basis
    let kcal: Double
    let protein: Double
    let carbs: Double
    let fat: Double
    let source: Source
    let sourceID: String
    let sourceDate: String?
    var dataset: String? = nil
    var searchNames: [String]? = nil
    var recipeDetails: NutritionRecipe? = nil
    var menuURL: String? = nil
    var reportedRetailers: [String]? = nil
    /// For regional dishes: what the recipe is made with and how its weight was reached.
    var summary: String? = nil
    /// One piece (a slice, a can, a samosa), in `basis` units, when the food comes in pieces.
    var pieceAmount: Double? = nil
    /// What a piece is called, singular ("slice", "can").
    var pieceName: String? = nil
    /// The whole package, in `basis` units (Open Food Facts `product_quantity`, or typed).
    var packageAmount: Double? = nil
    /// The label's serving, in `basis` units (Open Food Facts `serving_quantity`).
    var servingAmount: Double? = nil
    /// The label's serving as written ("2 tbsp (24 g)").
    var servingLabel: String? = nil

    /// Pieces in a whole package, when both are known ("250 g, 10 slices").
    var piecesPerPackage: Double? {
        guard let piece = pieceAmount, piece > 0, let package = packageAmount, package > 0 else { return nil }
        return package / piece
    }

    /// This food, with `pieces` pieces in a package of `package` (typed when adding to stock).
    func withPieces(_ pieces: Double?, name: String?, package: Double?) -> NutritionFood {
        var food = self
        if let package, package.isFinite, package > 0 { food.packageAmount = package }
        if let pieces, pieces.isFinite, pieces >= 1, let whole = food.packageAmount {
            food.pieceAmount = whole / pieces
            let word = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            food.pieceName = word.isEmpty ? (food.pieceName ?? "piece") : word
        }
        return food
    }

    /// Nutrition numbers as a label prints them: at most one decimal ("22.7", never "22.727273").
    static func rounded(_ value: Double) -> Double { (value * 10).rounded() / 10 }

    var referenceAmount: Double { basis == .serving ? 1 : 100 }
    var defaultAmount: Double { referenceAmount }
    var minimumAmount: Double { basis == .serving ? 0.25 : 1 }
    var maximumAmount: Double { basis == .serving ? 20 : 5000 }
    var referenceLabel: String { basis == .serving ? "Per serving" : String(localized: "Per 100 \(basis.rawValue)", bundle: .app) }

    var sourceName: String {
        switch source {
        case .usda:
            switch dataset {
            case "foundation": return "USDA Foundation · October 2026 download"
            case "survey": return "USDA FNDDS · 2021–2023 reference"
            default: return "USDA SR Legacy · April 2018"
            }
        case .openFoodFacts: return "Open Food Facts · product data"
        case .recipe: return "Your recipe · calculated estimate"
        case .menu: return "Menu nutrition · entered by you"
        case .regional: return "Nourlo recipe estimate · USDA ingredients"
        case .cookbook: return "Wikibooks Cookbook recipe · USDA ingredients"
        case .reference:
            switch dataset {
            case "ciqual": return "Ciqual 2025 · Anses, France"
            case "cofid": return "CoFID 2021 · UK food tables"
            case "mext": return "Japan food tables 2023 · MEXT"
            case "bls": return "BLS 4.0 · Max Rubner-Institut, Germany"
            case "frida": return "Frida 5.5 · DTU, Denmark"
            case "matvaretabellen": return "Matvaretabellen 2026 · Mattilsynet, Norway"
            case "livsmedelsverket": return "Swedish Food Agency food database"
            default: return "National food table"
            }
        }
    }
    var sourceExplanation: String {
        switch source {
        case .usda: return "Choose the preparation that matches what you ate. These are dated reference averages, including restaurant-style foods, not verified nutrition for every current restaurant menu."
        case .openFoodFacts: return "Community-contributed product data, as sold. Check the brand and current package label; preparation can change the values."
        case .recipe: return "Calculated from the ingredient records and final cooked weight you entered. This is a recipe estimate; include oils, sauces and all edible ingredients."
        case .menu: return "Nutrition entered by you per restaurant serving. Nourlo has not verified the menu or portion; check current published figures and adjust for what you ate."
        case .regional:
            let method = "Calculated by Nourlo from a typical recipe: its ingredients' USDA values divided by the weight of the finished dish. Home and restaurant versions vary, so treat this as an estimate and weigh what you ate."
            return [summary, method].compactMap { $0 }.joined(separator: " ")
        case .cookbook:
            let method = "A recipe from the Wikibooks Cookbook (CC BY-SA 4.0). Nourlo read each ingredient into grams of a USDA food and divided the total by the servings, so treat this as an estimate."
            return [summary, method].compactMap { $0 }.joined(separator: " ")
        case .reference:
            switch dataset {
            case "ciqual": return "From Anses. 2025. Table de composition nutritionnelle des aliments Ciqual (France, Licence Ouverte 2.0), unchanged. Carbohydrate here leaves out fibre, like a European label. These are averages for foods sold in France; check the package label for the product you eat."
            case "cofid": return "From McCance and Widdowson's Composition of Foods Integrated Dataset 2021. Contains public sector information licensed under the Open Government Licence v3.0. Carbohydrate is given the UK tables' way and reads about 5–10% above label values for starchy foods. These are averages for foods sold in the UK."
            case "mext": return "From the Standard Tables of Food Composition in Japan, eighth revised edition, 2023 supplement (MEXT), with the English names of the 2015 edition. Selected by Nourlo, not made by the Japanese government. Carbohydrate includes fibre, like the USDA foods."
            case "bls": return "From the Bundeslebensmittelschlüssel (BLS) 4.0, Max Rubner-Institut, 2025 (Germany), licensed CC BY 4.0, unchanged. Carbohydrate here leaves out fibre, like a European label. These are averages for foods eaten in Germany; check the package label for the product you eat."
            case "frida": return "From Frida, version 5.5, National Food Institute, Technical University of Denmark, licensed CC BY 4.0, unchanged. Carbohydrate here leaves out fibre, like a European label. These are averages for foods eaten in Denmark; check the package label for the product you eat."
            case "matvaretabellen": return "From Matvaretabellen 2026. Mattilsynet. www.matvaretabellen.no (Norway), licensed CC BY 4.0, unchanged. Carbohydrate here leaves out fibre, like a European label. These are averages for foods eaten in Norway; check the package label for the product you eat."
            case "livsmedelsverket": return "From the Swedish Food Agency's food database (Livsmedelsverket, Sweden), licensed CC BY 4.0, unchanged. Carbohydrate here leaves out fibre, like a European label. These are averages for foods eaten in Sweden; check the package label for the product you eat."
            default: return "From an official national food composition table. These are averages; check the package label for the product you eat."
            }
        }
    }
    var sourceURL: URL? {
        switch source {
        case .usda: return URL(string: "https://fdc.nal.usda.gov/food-details/\(sourceID)/nutrients")
        case .openFoodFacts: return URL(string: "https://world.openfoodfacts.org/product/\(sourceID)")
        case .recipe: return nil
        case .menu: return menuURL.flatMap(URL.init(string:))
        case .regional: return nil
        case .cookbook: return menuURL.flatMap(URL.init(string:))
        case .reference:
            switch dataset {
            case "ciqual": return URL(string: "https://ciqual.anses.fr/")
            case "cofid": return URL(string: "https://www.gov.uk/government/publications/composition-of-foods-integrated-dataset-cofid")
            case "mext": return URL(string: "https://www.mext.go.jp/a_menu/syokuhinseibun/index.htm")
            case "bls": return URL(string: "https://www.blsdb.de/")
            case "frida": return URL(string: "https://frida.fooddata.dk/")
            case "matvaretabellen": return URL(string: "https://www.matvaretabellen.no/en/")
            case "livsmedelsverket": return URL(string: "https://www.livsmedelsverket.se/en/about-us/open-data/food-composition-data/")
            default: return nil
            }
        }
    }
    var subtitle: String { [brand, referenceLabel].compactMap { $0 }.joined(separator: " · ") }
    /// Where a `reference` food's table is from, for the search row ("French table").
    var referenceCountry: String {
        switch dataset {
        case "ciqual": return String(localized: "French table", bundle: .app)
        case "cofid": return String(localized: "UK table", bundle: .app)
        case "mext": return String(localized: "Japanese table", bundle: .app)
        case "bls": return String(localized: "German table", bundle: .app)
        case "frida": return String(localized: "Danish table", bundle: .app)
        case "matvaretabellen": return String(localized: "Norwegian table", bundle: .app)
        case "livsmedelsverket": return String(localized: "Swedish table", bundle: .app)
        default: return String(localized: "food table", bundle: .app)
        }
    }
    var isValid: Bool {
        let identifierValid: Bool
        if source == .recipe || source == .menu { identifierValid = UUID(uuidString: sourceID) != nil }
        else if source == .regional || source == .cookbook || source == .reference {
            identifierValid = !sourceID.isEmpty && sourceID.count <= 60 && id == source.rawValue + ":" + sourceID &&
                sourceID.allSatisfy { $0.isASCII && ($0.isLowercase || $0.isNumber || $0 == "-") }
        }
        else { identifierValid = !sourceID.isEmpty && sourceID.allSatisfy { $0.isASCII && $0.isNumber } }
        let energyLimit: Double = basis == .serving ? 10000 : 1000
        let macroLimit: Double = basis == .serving ? 1000 : 100
        return !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && identifierValid &&
            [kcal, protein, carbs, fat].allSatisfy { $0.isFinite && $0 >= 0 } &&
            kcal <= energyLimit && [protein, carbs, fat].allSatisfy { $0 <= macroLimit }
    }
    struct Portion {
        let kcal: Double
        let protein: Double
        let carbs: Double
        let fat: Double
    }
    func portion(_ amount: Double) -> Portion {
        let factor = amount / referenceAmount
        return Portion(kcal: kcal * factor, protein: protein * factor, carbs: carbs * factor, fat: fat * factor)
    }

    static func openFoodFacts(_ product: [String: Any], language: String = "en") -> NutritionFood? {
        guard let code = product["code"] as? String,
              [8, 12, 13, 14].contains(code.count),
              code.allSatisfy({ $0.isASCII && $0.isNumber }),
              let n = product["nutriments"] as? [String: Any] else { return nil }
        let name = ["product_name_" + language, "product_name", "product_name_en", "generic_name"].compactMap { product[$0] as? String }
            .first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ?? ""
        func unit(_ raw: Any?) -> Basis? {
            guard let text = (raw as? String)?.lowercased() else { return nil }
            if ["g", "kg", "mg", "oz", "lb"].contains(text) { return .grams }
            if ["ml", "l", "cl", "dl", "fl oz", "fl. oz"].contains(text) { return .millilitres }
            return nil
        }
        let quantity = (product["quantity"] as? String) ?? ""
        let quantityUnit = quantity.range(of: #"(?i)(?<=\d)\s*(kg|mg|ml|cl|dl|g|l|oz|lb)\s*$"#, options: .regularExpression)
            .map { String(quantity[$0]).trimmingCharacters(in: .whitespaces) }
        let packageBasis = unit(product["product_quantity_unit"]) ?? unit(quantityUnit)
        let servingBasis = unit(product["serving_quantity_unit"])
        if let packageBasis, let servingBasis, packageBasis != servingBasis { return nil }
        let explicitVolume = (product["nutrition_data_per"] as? String)?.lowercased() == "100ml"
        let establishedBasis = packageBasis ?? servingBasis
        if explicitVolume, establishedBasis == .grams { return nil }
        // OFF's historical "100g" field also covers 100ml. Never infer density from that default.
        guard let basis = establishedBasis ?? (explicitVolume ? .millilitres : nil),
              let values = OFFPackage.per100(n, servingAmount: OFFPackage.servingAmount(product, basis: basis)) else { return nil }
        let (kcal, protein, carbs, fat) = values
        let brand = (product["brands"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        var food = NutritionFood(id: "off:\(code)", name: name, brand: brand,
                                 basis: basis,
                                 kcal: kcal, protein: protein, carbs: carbs, fat: fat,
                                 source: .openFoodFacts, sourceID: code, sourceDate: String(ISO8601DateFormatter().string(from: Date()).prefix(10)))
        food.searchNames = ["product_name", "product_name_en", "product_name_ar", "product_name_lt", "generic_name"]
            .compactMap { product[$0] as? String }.filter { !$0.isEmpty }
        food.reportedRetailers = product["stores_tags"] as? [String]
        OFFPackage.apply(product, to: &food)
        return food.isValid ? food : nil
    }
}

/// Household portions with their weights ("1 slice", 21 g), from USDA and Matvaretabellen
/// (`Resources/FoodPortions.json`, built by `scripts/build-food-portions.py`; no weight typed in).
nonisolated enum FoodPortions {
    struct Portion: Hashable, Sendable { let name: String; let grams: Double }
    private struct File: Decodable { let portions: [String: [[PortionValue]]] }
    private enum PortionValue: Decodable {
        case text(String), number(Double)
        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let n = try? c.decode(Double.self) { self = .number(n) } else { self = .text(try c.decode(String.self)) }
        }
    }
    /// Read once, on first use (about a megabyte).
    private static let table: [String: [Portion]] = {
        guard let url = Bundle.main.url(forResource: "FoodPortions", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(File.self, from: data) else { return [:] }
        return file.portions.mapValues { rows in
            rows.compactMap { row -> Portion? in
                guard row.count == 2, case .text(let name) = row[0], case .number(let grams) = row[1], grams > 0 else { return nil }
                return Portion(name: name, grams: grams)
            }
        }
    }()
    static func portions(for id: String) -> [Portion] { table[id] ?? [] }
}

nonisolated enum NutritionDatabase {
    private struct Catalog: Decodable { let foods: [NutritionFood] }
    static func load(bundle: Bundle = .main) throws -> [NutritionFood] {
        guard let url = bundle.url(forResource: "NutritionCatalog", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        let catalog = try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: url))
        return catalog.foods.filter(\.isValid)
    }
    /// Nourlo's regional dishes (Lithuanian and Middle Eastern), built by
    /// `scripts/build-regional-dishes.py`. Missing or unreadable is not an error:
    /// the USDA foods still work.
    static func loadRegional(bundle: Bundle = .main) -> [NutritionFood] {
        guard let url = bundle.url(forResource: "RegionalDishes", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let catalog = try? JSONDecoder().decode(Catalog.self, from: data) else { return [] }
        return catalog.foods.filter { $0.source == .regional && $0.isValid }
    }
    /// Foods from other countries' official tables that the USDA list lacks (France's Ciqual,
    /// the UK's CoFID, Japan's standard tables), built by `scripts/build-reference-foods.py`.
    /// Missing or unreadable is not an error.
    static func loadReference(bundle: Bundle = .main) -> [NutritionFood] {
        guard let url = bundle.url(forResource: "ReferenceFoods", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let catalog = try? JSONDecoder().decode(Catalog.self, from: data) else { return [] }
        return catalog.foods.filter { $0.source == .reference && $0.isValid }
    }
    static func search(_ query: String, in foods: [NutritionFood], limit: Int = 60) -> [NutritionFood] {
        NutritionSearchIndex(foods: foods).search(query, limit: limit)
    }
}
