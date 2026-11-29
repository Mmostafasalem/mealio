#!/usr/bin/env python3
"""Write smartmarket/Localizable.xcstrings from the extracted keys and each language's file.

Usage: build_catalog.py keys.json <dir with de.json es.json …>
Translations already in the catalog are kept; a language file only needs the new keys
(or corrections). Keys the compiler doesn't see (strings that reach the screen as a String) are marked
"manual", so Xcode keeps them. Run check_translations.py on each file first.
"""
import json, os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
LANGS = ["de", "es", "fr", "ru", "lt", "ar", "zh-Hans", "ja"]

def main():
    keys = json.load(open(sys.argv[1]))
    folder = sys.argv[2]
    path = os.path.join(ROOT, "smartmarket", "Localizable.xcstrings")
    tables = {lang: {} for lang in LANGS}
    if os.path.exists(path):
        for key, entry in json.load(open(path)).get("strings", {}).items():
            for lang, loc in entry.get("localizations", {}).items():
                if lang in tables and "stringUnit" in loc:
                    tables[lang][key] = loc["stringUnit"]["value"]
    for lang in LANGS:
        extra = os.path.join(folder, f"{lang}.json")
        if os.path.exists(extra):
            tables[lang].update(json.load(open(extra)))
    # Keys that only exist in the language files (context keys such as "muscle::Back").
    keys = sorted(set(keys) | {k for table in tables.values() for k in table if "::" in k})
    strings = {}
    for key in keys:
        localizations = {}
        for lang in LANGS:
            value = tables[lang].get(key)
            if value:
                localizations[lang] = {"stringUnit": {"state": "translated", "value": value}}
        strings[key] = {"extractionState": "manual", "localizations": localizations}
    out = {"sourceLanguage": "en", "strings": dict(sorted(strings.items())), "version": "1.0"}
    with open(path, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=2, separators=(",", " : "))
        f.write("\n")
    print(f"{len(strings)} keys x {len(LANGS)} languages -> {path}")

if __name__ == "__main__":
    main()
