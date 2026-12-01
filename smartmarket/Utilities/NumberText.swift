import Foundation

/// One number format for the whole app (UX review N22): the app's locale (its digits and
/// grouping, so "2,003" and "1,995" look alike), and amounts to one decimal at most
/// ("22.7 g", never "22.727273 g"). Exact source values stay in nutrition details.
enum NumberText {
    /// Grams, millilitres, kilograms and other measured amounts: "22.7", "150", "1,500".
    static func amount(_ value: Double, locale: Locale = .current) -> String {
        guard value.isFinite else { return "0" }
        return value.formatted(.number.precision(.fractionLength(0...1)).locale(locale))
    }

    /// An amount with its unit: "22.7 g", "250 ml".
    static func amount(_ value: Double, unit: String, locale: Locale = .current) -> String {
        "\(amount(value, locale: locale)) \(unit)"
    }

    /// Whole numbers such as calories: "2,003".
    static func whole(_ value: Int, locale: Locale = .current) -> String {
        value.formatted(.number.locale(locale))
    }
}
