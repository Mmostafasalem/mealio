import Foundation

/// Number words the hand lexicons leave out, so every language reads 0–999:
/// the hundreds as single words ("doscientos", "двести", "ثلاثمئه"), German's
/// numbers written as one word ("zweihundertfünfzig"), case forms, and the
/// everyday vague amounts. A lexicon's own entry wins over one here.
enum VoiceNumbers {

    static func words(for language: VoiceLanguage) -> [String: Double] {
        switch language {
        case .english: return ["dozen": 12]
        case .german: return german
        case .spanish:
            var table: [String: Double] = [:]
            for (word, value) in [("doscient", 200.0), ("trescient", 300), ("cuatrocient", 400), ("quinient", 500), ("seiscient", 600),
                                  ("setecient", 700), ("ochocient", 800), ("novecient", 900)] {
                table[word + "os"] = value
                table[word + "as"] = value
            }
            return table
        case .french: return [:]
        case .russian:
            return [
                "двести": 200, "двухсот": 200, "триста": 300, "четыреста": 400, "пятьсот": 500, "шестьсот": 600,
                "семьсот": 700, "восемьсот": 800, "девятьсот": 900, "полтора": 1.5, "полторы": 1.5, "полтораста": 150,
                "двое": 2, "трое": 3, "четверо": 4, "шести": 6, "семи": 7, "восьми": 8, "девяти": 9, "десяти": 10,
                "двадцати": 20, "тридцати": 30, "сорока": 40, "пятидесяти": 50, "десяток": 10, "дюжину": 12, "дюжина": 12,
            ]
        case .lithuanian:
            return [
                "sesi": 6, "septyniu": 7, "astuoniu": 8, "devyniu": 9, "desimties": 10,
                "pusantro": 1.5, "pusantros": 1.5, "tuzinas": 12, "tuzina": 12,
            ]
        case .arabic:
            return [
                "تلات": 3, "تلت": 3, "اربعه": 4, "خمسه": 5, "سته": 6, "سبعه": 7, "تمن": 8, "تمانيه": 8, "تسعه": 9, "عشره": 10,
                "حداشر": 11, "اتناشر": 12, "اثناعشر": 12, "تلاتاشر": 13, "اربعتاشر": 14, "خمستاشر": 15, "ستاشر": 16, "سبعتاشر": 17,
                "تمنتاشر": 18, "تسعتاشر": 19, "تلاتين": 30, "تمانين": 80, "ستمئه": 600, "ستميه": 600, "سبعمئه": 700, "سبعميه": 700,
                "ثمانمئه": 800, "تمنميه": 800, "تسعمئه": 900, "تسعميه": 900, "تلتميه": 300, "ربعميه": 400, "اربعميه": 400,
                "خمسمايه": 500, "نص": 0.5, "نصف": 0.5, "ربع": 0.25,
            ]
        case .chinese, .japanese:
            return [:]
        }
    }

    /// 21–999 written as one word, the way German writes them.
    private static let german: [String: Double] = {
        let small: [(String, Double)] = [
            ("ein", 1), ("eins", 1), ("zwei", 2), ("drei", 3), ("vier", 4), ("fünf", 5), ("sechs", 6), ("sieben", 7), ("acht", 8), ("neun", 9),
            ("zehn", 10), ("elf", 11), ("zwölf", 12), ("dreizehn", 13), ("vierzehn", 14), ("fünfzehn", 15), ("sechzehn", 16),
            ("siebzehn", 17), ("achtzehn", 18), ("neunzehn", 19),
        ]
        let tens: [(String, Double)] = [("zwanzig", 20), ("dreißig", 30), ("dreissig", 30), ("vierzig", 40), ("fünfzig", 50),
                                        ("sechzig", 60), ("siebzig", 70), ("achtzig", 80), ("neunzig", 90)]
        let units: [(String, Double)] = [("ein", 1), ("zwei", 2), ("drei", 3), ("vier", 4), ("fünf", 5), ("sechs", 6),
                                         ("sieben", 7), ("acht", 8), ("neun", 9)]
        var below: [(String, Double)] = small
        for (ten, value) in tens {
            below.append((ten, value))
            for (unit, one) in units { below.append((unit + "und" + ten, value + one)) }
        }
        var table: [String: Double] = ["dreissig": 30, "hundert": 100]
        for (ten, value) in tens where ten == "dreissig" {
            for (unit, one) in units { table[unit + "und" + ten] = value + one }
        }
        let hundreds: [(String, Double)] = [("", 100.0), ("ein", 100)] + units.dropFirst().map { ($0.0, $0.1 * 100) }
        for (prefix, hundred) in hundreds {
            for (word, value) in below where word != "ein" {
                table[prefix + "hundert" + word] = hundred + value
                table[prefix + "hundertund" + word] = hundred + value
            }
        }
        table.removeValue(forKey: "hundert")
        return table
    }()
}
