import Foundation
import Observation

/// Every price in Nourlo is an average estimate in euros. `Money` shows it in
/// the person's currency (Profile › Currency & prices), converted at a fixed
/// rate table with its date, and turns amounts the person types back into euros.
/// Nothing is fetched: the rates are a fixed table (`MoneyRates`, every currency),
/// so the same cart always shows the same numbers.
enum Money {

    struct Currency: Identifiable, Hashable, Sendable {
        let code: String
        let name: String
        /// How many of this currency one euro buys.
        let perEUR: Double
        var id: String { code }
    }

    /// When the rate table (`MoneyRates`, written by `scripts/build-currency-rates.py`)
    /// was set. Shown with every "About prices" note.
    static let ratesDate: Date = {
        var c = DateComponents()
        c.year = MoneyRates.year; c.month = MoneyRates.month; c.day = MoneyRates.day; c.hour = 12
        return Calendar(identifier: .gregorian).date(from: c) ?? Date(timeIntervalSince1970: 0)
    }()

    static var ratesDateText: String {
        ratesDate.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "en_GB")))
    }

    /// The most used ones, listed first; every other currency follows by name.
    static let commonCodes = ["EUR", "USD", "GBP", "CAD", "AUD", "NZD", "CHF", "SEK", "NOK", "DKK", "PLN", "CZK",
                              "JPY", "CNY", "INR", "AED", "SAR", "EGP", "TRY", "MXN", "BRL", "ZAR"]

    private static let english = Locale(identifier: "en_GB")

    /// Every currency the rate table has and iOS can name, at a fixed rate per euro.
    static let currencies: [Currency] = {
        func make(_ code: String) -> Currency? {
            guard let rate = MoneyRates.perEUR[code], rate > 0,
                  let name = english.localizedString(forCurrencyCode: code), name != code else { return nil }
            return Currency(code: code, name: name, perEUR: rate)
        }
        let common = commonCodes.compactMap(make)
        let rest = MoneyRates.perEUR.keys.filter { !commonCodes.contains($0) }.compactMap(make)
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return common + rest
    }()

    private static let byCode: [String: Currency] = Dictionary(uniqueKeysWithValues: currencies.map { ($0.code, $0) })

    /// The countries and regions that use each currency ("CAD": ["Canada"]), by name.
    static let regions: [String: [String]] = {
        var found: [String: [String]] = [:]
        for region in Locale.Region.isoRegions where region.subRegions.isEmpty {
            guard let code = Locale(identifier: "en_" + region.identifier).currency?.identifier,
                  byCode[code] != nil,
                  let name = english.localizedString(forRegionCode: region.identifier) else { continue }
            found[code, default: []].append(name)
        }
        return found.mapValues { $0.sorted() }
    }()

    /// Currencies whose name, code or a country using them matches what was typed.
    static func search(_ text: String) -> [Currency] {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return currencies }
        return currencies.filter { currency in
            currency.name.localizedCaseInsensitiveContains(query)
                || currency.code.localizedCaseInsensitiveContains(query)
                || (regions[currency.code] ?? []).contains { $0.localizedCaseInsensitiveContains(query) }
        }
    }

    static let storageKey = "currencyCode_v1"

    static func currency(code: String) -> Currency? { byCode[code] }

    /// The phone's region's currency when the table has it (CAD in Canada), else euros.
    static func regionalDefault(locale: Locale = .current) -> Currency {
        if let code = locale.currency?.identifier, let found = currency(code: code) { return found }
        return currencies[0]
    }

    /// The chosen currency; until one is chosen, the region's. Read through an
    /// observable store, so every price on screen redraws when it changes.
    static var current: Currency {
        if let code = CurrencyStore.shared.code, let found = currency(code: code) { return found }
        return regionalDefault()
    }

    /// True while the region's currency is used because none was chosen.
    static var followsRegion: Bool {
        guard let code = CurrencyStore.shared.code else { return true }
        return currency(code: code) == nil
    }

    /// `nil` goes back to the region's currency.
    static func setCurrent(_ code: String?) {
        if let code, currency(code: code) != nil {
            CurrencyStore.shared.code = code
        } else {
            CurrencyStore.shared.code = nil
        }
        NotificationCenter.default.post(name: .currencyDidChange, object: nil)
    }

    // MARK: - Converting

    static func local(fromEUR eur: Double, in currency: Currency = current) -> Double { eur * currency.perEUR }
    static func eur(fromLocal amount: Double, in currency: Currency = current) -> Double { amount / currency.perEUR }

    // MARK: - Formatting

    /// English number style (the app is in English) with the phone's region, so a
    /// Canadian sees "$4.20" for CAD and someone elsewhere "CA$4.20".
    static var formattingLocale: Locale {
        Locale(identifier: "en_" + (Locale.current.region?.identifier ?? "US"))
    }

    /// "€4.20", "$4.20", "¥740": a euro amount shown in the currency.
    static func format(eur: Double, in currency: Currency = current, locale: Locale = formattingLocale) -> String {
        formatLocal(local(fromEUR: eur, in: currency), in: currency, locale: locale)
    }

    /// An amount already in the currency.
    static func formatLocal(_ amount: Double, in currency: Currency = current, locale: Locale = formattingLocale) -> String {
        amount.formatted(.currency(code: currency.code).locale(locale))
    }

    /// Whole units only ("$96", "€60"), for ruler ticks and short budget labels.
    /// What is left of a budget (or how far over it is), worked out from the two amounts as they
    /// are shown, so budget − spent = left adds up on screen in every currency (also ones without
    /// cents). Always positive; the caller says "left" or "over".
    static func formatRemaining(budgetEUR: Double, spentEUR: Double, in currency: Currency = current,
                                locale: Locale = formattingLocale) -> String {
        let digits: Int = {
            let f = NumberFormatter(); f.numberStyle = .currency; f.currencyCode = currency.code
            return f.maximumFractionDigits
        }()
        let scale = pow(10, Double(digits))
        func shown(_ eur: Double) -> Double { (local(fromEUR: eur, in: currency) * scale).rounded() / scale }
        return formatLocal(abs(shown(budgetEUR) - shown(spentEUR)), in: currency, locale: locale)
    }

    static func formatWhole(eur: Double, in currency: Currency = current, locale: Locale = formattingLocale) -> String {
        formatLocalWhole(local(fromEUR: eur, in: currency), in: currency, locale: locale)
    }

    static func formatLocalWhole(_ amount: Double, in currency: Currency = current, locale: Locale = formattingLocale) -> String {
        amount.rounded().formatted(.currency(code: currency.code).precision(.fractionLength(0)).locale(locale))
    }

    /// The symbol shown before a typed amount ("€", "$", "CA$", "£").
    static func symbol(in currency: Currency = current, locale: Locale = formattingLocale) -> String {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.locale = locale
        f.currencyCode = currency.code
        return f.currencySymbol ?? currency.code
    }

    /// Spoken by VoiceOver: "4.20 Canadian dollars".
    static func spoken(eur: Double, in currency: Currency = current) -> String {
        let amount = local(fromEUR: eur, in: currency)
        return amount.formatted(.number.precision(.fractionLength(currency.code == "JPY" ? 0 : 2))) + " " + currency.code
    }

    /// Typical whole-number steps for typed and ruler amounts: 5 for euros or
    /// dollars, 500 for yen, so a ruler never has thousands of ticks.
    static func niceStep(base: Double = 5, in currency: Currency = current) -> Double {
        guard currency.perEUR >= 10 else { return base }
        let magnitude = pow(10, floor(log10(currency.perEUR)))
        return base * magnitude
    }

    // MARK: - Typed amounts

    /// Reads an amount typed in the currency ("4.20", "4,20", "$4.20", "CA$ 4"),
    /// with the same rules as `EuroInput.parse`. Returns the amount in the currency.
    static func parseLocal(_ text: String, in currency: Currency = current) -> Double? {
        var body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for mark in [symbol(in: currency), currency.code, "€", "$", "£", "¥"] where !mark.isEmpty {
            if body.hasPrefix(mark) { body.removeFirst(mark.count) }
            if body.hasSuffix(mark) { body.removeLast(mark.count) }
            body = body.trimmingCharacters(in: .whitespaces)
        }
        return EuroInput.parse(body)
    }

    /// A euro range (budget, price) in the currency, for checking typed amounts.
    static func localRange(_ eurRange: ClosedRange<Double>, in currency: Currency = current) -> ClosedRange<Double> {
        let lo = (local(fromEUR: eurRange.lowerBound, in: currency) * 100).rounded(.up) / 100
        let hi = (local(fromEUR: eurRange.upperBound, in: currency) * 100).rounded(.down) / 100
        return lo...max(hi, lo)
    }

    enum Problem: Error, Equatable { case unreadable, outOfRange(ClosedRange<Double>) }

    /// Checks a typed amount in the currency against a euro range; gives euros back.
    static func validateLocal(_ text: String, eurRange: ClosedRange<Double>,
                              in currency: Currency = current) -> Result<Double, Problem> {
        guard let amount = parseLocal(text, in: currency) else { return .failure(.unreadable) }
        let range = localRange(eurRange, in: currency)
        guard range.contains(amount) else { return .failure(.outOfRange(range)) }
        return .success(eur(fromLocal: amount, in: currency))
    }

    static func message(for problem: Problem, example: String, in currency: Currency = current) -> String {
        switch problem {
        case .unreadable:
            return String(localized: "Enter an amount like \(example).", bundle: .app)
        case .outOfRange(let range):
            return String(localized: "Enter an amount from \(formatLocal(range.lowerBound, in: currency)) to \(formatLocal(range.upperBound, in: currency)).", bundle: .app)
        }
    }

    /// Plain text for typed fields: "60", "4.20" (no symbol, no grouping).
    static func inputText(eur: Double, in currency: Currency = current) -> String {
        let amount = (local(fromEUR: eur, in: currency) * 100).rounded() / 100
        return amount == amount.rounded() ? String(format: "%.0f", amount) : String(format: "%.2f", amount)
    }

    // MARK: - About prices

    /// Said in Shop and in the currency setting.
    static var aboutPricesText: String {
        let c = current
        let conversion = c.code == "EUR"
            ? String(localized: "They are set in euros (rates fixed on \(ratesDateText) for other currencies).", bundle: .app)
            : String(localized: "They are set in euros and converted at a fixed rate on \(ratesDateText): 1 EUR = \(c.perEUR.formatted(.number.precision(.fractionLength(0...2)))) \(c.code).", bundle: .app)
        return String(localized: "These are average estimated prices, not live store prices. \(conversion) What you pay in your shop will differ; tap a price to enter your own.", bundle: .app)
    }
}

/// Where the chosen currency code lives (UserDefaults, this iPhone only).
@Observable
final class CurrencyStore {
    static let shared = CurrencyStore()
    var code: String? {
        didSet {
            if let code { UserDefaults.standard.set(code, forKey: Money.storageKey) }
            else { UserDefaults.standard.removeObject(forKey: Money.storageKey) }
        }
    }
    init(defaults: UserDefaults = .standard) {
        code = defaults.string(forKey: Money.storageKey)
    }
    /// Re-reads storage (after Delete All Data).
    func reload() { code = UserDefaults.standard.string(forKey: Money.storageKey) }
}

extension Notification.Name {
    /// The person chose another currency in Profile.
    static let currencyDidChange = Notification.Name("currencyDidChange")
}
