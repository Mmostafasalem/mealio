#!/usr/bin/env python3
"""Collect the English interface text to translate into keys.json.

Two sources:
1. what the compiler extracts from SwiftUI literals (`Text("…")`, with "%lld" / "%@" for
   interpolations): the .stringsdata files of a build (pass its derived data folder);
2. plain string literals in the app's Swift files that look like words on a screen. These
   reach the screen as a String (titles passed to components, enum names) and are looked
   up by `LocalizedStringOverloads.swift`.
Content that isn't interface text is left out: foods, exercises, voice word lists,
recipes, regional dishes.

Usage: extract_strings.py <derived-data> <out.json>
"""
import glob, json, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
APP = os.path.join(ROOT, "smartmarket")
SKIP_PARTS = ("/Features/Voice/VoiceLexicon", "/Features/Voice/VoiceIntentWords", "/Models/ProductCatalog",
              "/Models/ExerciseRetired.swift", "/Models/CatalogContents.swift",
              "/Models/CatalogSubgroup.swift", "/Models/CatalogSearch.swift", "/Features/Voice/VoiceStemmer",
              "/Features/Voice/VoiceSegmenter", "/Vendor/", "Tests/",
              # Data, not interface text: store and food names, USDA records, mock deals, the
              # per-language voice example phrases (their group titles are listed below).
              "/Services/FallbackData.swift", "/Services/CartStockLink.swift", "/Models/Food.swift",
              "/Models/MarketDeal.swift", "/Features/Voice/VoiceExamples.swift", "/Models/StoreRecipe.swift")
# Interface text in files skipped above.
EXTRA = ["Log food and drink", "Fix or undo", "Ask about today", "Shopping and My Stock", "Training",
         "Water, weight and more", "meals", "session", "sessions", "minutes"]

def compiler_keys(dd):
    keys = set()
    for f in glob.glob(os.path.join(dd, "Build/Intermediates.noindex/smartmarket.build/**/*.stringsdata"), recursive=True):
        try:
            d = json.load(open(f))
        except Exception:
            continue
        for table, entries in d.get("tables", {}).items():
            if table != "Localizable":
                continue
            for e in entries:
                keys.add(e["key"])
    return keys

LIT = re.compile(r'(?<![\\#])"((?:[^"\\\n]|\\.)*)"')

def looks_like_ui(s):
    if not s or len(s) > 400 or "\\(" in s or "\\u" in s:
        return False
    if re.search(r"[ąčęėįšųūžĄČĘĖĮŠŲŪŽ]", s):
        return False  # Lithuanian names of foods and dishes
    if re.fullmatch(r"[A-Z][a-z]+(, [a-z0-9%() -]+){2,}", s):
        return False  # USDA record names ("Fish, tuna, fresh, raw")
    if not re.search(r"[A-Za-z]", s):
        return False
    if re.match(r"^(https?:|mailto:|tel:|file:|[a-z]+://)", s):
        return False
    if " " not in s:
        # One word: a capitalised word ("Breakfast", "Done"), not an id, key or symbol name.
        return bool(re.fullmatch(r"[A-Z][a-z]+(?:[-'’][A-Za-z]+)?[.!?…:]?", s))
    if re.search(r"[a-z0-9]\.[a-z]", s) and not re.search(r"[.!?] ", s) and s.count(" ") < 2:
        return False  # "home.profile x", symbol names
    if re.search(r"[{}<>\[\]|^$=_]", s):
        return False  # regexes, code, keys
    if s.startswith(("(", "%", "-", "#")):
        return False
    return s[0].isupper() or s[0] in "“\"'‘"

def source_keys():
    keys = set()
    for path in glob.glob(os.path.join(APP, "**/*.swift"), recursive=True):
        rel = path.replace(ROOT, "")
        if any(p in rel for p in SKIP_PARTS):
            continue
        text = open(path, encoding="utf-8").read()
        # Drop comments so their quotes don't count.
        text = re.sub(r"//[^\n]*", "", text)
        for m in LIT.finditer(text):
            s = m.group(1)
            if looks_like_ui(s):
                keys.add(s.encode().decode("unicode_escape") if "\\" in s and "\\n" not in s else s.replace("\\n", "\n"))
    return keys

def main():
    dd, out = sys.argv[1], sys.argv[2]
    a = compiler_keys(dd)
    b = source_keys()
    keys = sorted(k for k in a | b | set(EXTRA) if k.strip())
    json.dump(keys, open(out, "w"), ensure_ascii=False, indent=0)
    words = sum(len(k.split()) for k in keys)
    print(f"{len(a)} from SwiftUI literals, {len(b)} from code, {len(keys)} keys, {words} words")

if __name__ == "__main__":
    main()
