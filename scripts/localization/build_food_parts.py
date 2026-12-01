#!/usr/bin/env python3
"""Write smartmarket/Resources/FoodNameParts.json from per-language part translations.

Usage: build_food_parts.py <dir with foodparts-de.json foodparts-ar.json …>
Each file maps an English part of a food-list name ("broilers or fryers") to its translation.
Languages already in the resource and missing from the folder are kept. A translation with a
comma is dropped (the app splits names at commas).
"""
import json, os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "smartmarket", "Resources", "FoodNameParts.json")
LANGS = ["de", "es", "fr", "ru", "lt", "ar", "zh-Hans", "ja"]

def main():
    folder = sys.argv[1]
    data = json.load(open(OUT)) if os.path.exists(OUT) else {}
    for lang in LANGS:
        path = os.path.join(folder, f"foodparts-{lang}.json")
        if not os.path.exists(path):
            continue
        table = json.load(open(path))
        clean = {k: v.strip() for k, v in table.items()
                 if isinstance(v, str) and v.strip() and not any(c in v for c in ",،，、")}
        data[lang] = dict(sorted(clean.items()))
        print(f"{lang}: {len(clean)} of {len(table)} parts")
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, separators=(",", ":"))
    print(f"-> {OUT} ({os.path.getsize(OUT) // 1024} KB)")

if __name__ == "__main__":
    main()
