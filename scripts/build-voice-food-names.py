#!/usr/bin/env python3
"""Builds smartmarket/Resources/VoiceFoodNames.json.zlib: food names in the voice
languages, each mapped to the English name Nourlo's food catalogue is searched with.

Voice commands turn "du kiaušiniai", "pechuga de pollo" or "鸡胸肉" into English
before the catalogue (USDA, English) is searched. The hand-written lexicons
(`VoiceLexicon+*.swift`) hold the grammar and the commonest foods; this file adds
the long tail, and nothing in it is typed by hand:

  * Open Food Facts taxonomies (ingredients and categories): every entry's names in
    the eight languages, keyed to its English name. Open Database License (ODbL) 1.0,
    https://world.openfoodfacts.org/data  (credited in Profile > Acknowledgements).
  * Wikidata labels and aliases for the same English names, and for the catalogue's
    own leading names. CC0, https://www.wikidata.org/

An English name is kept only when the catalogue has a food whose name holds all of
its words, so every entry leads somewhere. The English names themselves are stored
too ("en"): the rule book uses them to tell "chicken breast rice" (two foods said
without a pause) from "chicken soup" (one).

    python3 scripts/build-voice-food-names.py --download   # fetch into ~/Library/Caches/nourlo-voice-names
    python3 scripts/build-voice-food-names.py              # rebuild from the cache
    python3 scripts/build-voice-food-names.py --check      # rebuild and compare with the bundled file
"""
import hashlib
import json
import os
import re
import sys
import time
import unicodedata
import urllib.parse
import urllib.request
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RESOURCES = os.path.join(ROOT, "smartmarket", "Resources")
OUTPUT = os.path.join(RESOURCES, "VoiceFoodNames.json.zlib")
CACHE = os.path.expanduser("~/Library/Caches/nourlo-voice-names")
LANGUAGES = ["de", "es", "fr", "ru", "lt", "ar", "zh", "ja"]
TAXONOMIES = {name: f"https://static.openfoodfacts.org/data/taxonomies/{name}.json" for name in ("ingredients", "categories")}
AGENT = {"User-Agent": "voice-food-names-build/1.0"}

# Wikidata classes a food item sits under (food, drink, dish, ingredient, fruit, vegetable,
# meat, spice, cereal, nut, dairy product), or it is a taxon (a plant or animal eaten as is).
FOOD_CLASSES = "wd:Q2095 wd:Q40050 wd:Q746549 wd:Q25403900 wd:Q3314483 wd:Q11004 wd:Q10990 wd:Q42527 wd:Q12117 wd:Q11009 wd:Q185217"

STOP = {"and", "with", "of", "the", "a", "an", "in", "or", "for", "to", "from", "style", "type", "made"}


def singular(word):
    if len(word) < 3 or not word.isalpha():
        return word
    if word.endswith("ies") and len(word) > 4:
        return word[:-3] + "y"
    if word.endswith("es"):
        stem = word[:-2]
        if stem.endswith(("s", "x", "z", "ch", "sh", "o")):
            return stem
    if word.endswith("s") and not word.endswith(("ss", "us")):
        return word[:-1]
    return word


def words(text):
    folded = unicodedata.normalize("NFKD", text.lower())
    folded = "".join(c for c in folded if not unicodedata.combining(c))
    return [singular(w) for w in re.split(r"[^a-z0-9]+", folded) if w]


def load_catalogue():
    """Every catalogue food as a set of words, and an index from word to foods."""
    foods = []
    for name in ("NutritionCatalog.json", "RegionalDishes.json"):
        data = json.load(open(os.path.join(RESOURCES, name), encoding="utf-8"))
        for food in data["foods"]:
            names = [food["name"]] + food.get("searchNames", [])
            foods.append((food["name"], set(w for n in names for w in words(n))))
    index = {}
    for position, (_, bag) in enumerate(foods):
        for word in bag:
            index.setdefault(word, set()).add(position)
    return foods, index


def in_catalogue(english, index):
    wanted = [w for w in words(english) if w not in STOP]
    if not wanted or len(wanted) > 4:
        return False
    hits = None
    for word in wanted:
        found = index.get(word)
        if not found:
            return False
        hits = found if hits is None else hits & found
        if not hits:
            return False
    return True


def lead_names(foods):
    """What the catalogue itself calls things: "Bananas, raw" -> banana; "Cheese, cheddar" -> cheddar cheese."""
    names = set()
    for name, _ in foods:
        if name.isupper():
            continue
        parts = [p.strip().lower() for p in name.split(",")]
        first = parts[0]
        if re.fullmatch(r"[a-z' -]{3,30}", first) and len(first.split()) <= 3:
            names.add(" ".join(singular(w) if i == len(first.split()) - 1 else w for i, w in enumerate(first.split())))
            if len(parts) > 1 and re.fullmatch(r"[a-z' -]{3,20}", parts[1]) and len(parts[1].split()) <= 2 and len(first.split()) == 1:
                names.add(parts[1] + " " + singular(first))
    return names


def clean_local(name, language):
    name = unicodedata.normalize("NFC", name).strip().lower()
    name = re.sub(r"\s+", " ", name.replace("-", " ").replace("’", "'"))
    if not name or len(name) > 40 or len(name.split()) > 4 or re.search(r"[()\[\]/:;,0-9%]", name):
        return None
    if language in ("zh", "ja"):
        name = name.replace(" ", "")
        # One character is too easily part of another word; the hand lexicons hold those.
        if len(name) < 2 or re.search(r"[a-z]", name):
            return None
    elif language in ("ru", "ar"):
        if re.search(r"[a-z]", name):
            return None
    elif len(name) < 3:
        return None
    return name


def english_of(name):
    """An Open Food Facts English name as a search phrase: "Chicken soups" -> "chicken soup"."""
    name = re.sub(r"\s+", " ", name.strip().lower().replace("-", " "))
    if not re.fullmatch(r"[a-z' ]{3,40}", name):
        return None
    parts = name.split()
    parts[-1] = singular(parts[-1])
    return " ".join(parts)


def fetch(url, path):
    request = urllib.request.Request(url, headers=AGENT)
    with urllib.request.urlopen(request, timeout=300) as response, open(path, "wb") as out:
        out.write(response.read())


def wikidata(names, download):
    """Labels and aliases for English names, from the cache (or the network with --download)."""
    folder = os.path.join(CACHE, "wikidata")
    os.makedirs(folder, exist_ok=True)
    wanted = ["zh-hans", "zh-cn", "zh"] + [l for l in LANGUAGES if l != "zh"]
    result = {}
    names = sorted(names)
    for start in range(0, len(names), 60):
        batch = names[start:start + 60]
        key = hashlib.sha1("\n".join(batch).encode()).hexdigest()[:16]
        path = os.path.join(folder, key + ".json")
        if not os.path.exists(path):
            if not download:
                continue
            values = " ".join(f'"{n}"@en "{n.capitalize()}"@en' for n in batch if '"' not in n)
            langs = ",".join(f'"{l}"' for l in wanted)
            query = f"""SELECT ?en ?item ?links ?isFood ?lang ?l ?kind WHERE {{
              VALUES ?en {{ {values} }} ?item rdfs:label ?en . ?item wikibase:sitelinks ?links . FILTER(?links > 8)
              BIND(EXISTS {{ ?item (wdt:P31|wdt:P279)/(wdt:P279*) ?c . VALUES ?c {{ {FOOD_CLASSES} }} }} AS ?isFood)
              FILTER(?isFood || EXISTS {{ ?item wdt:P31 wd:Q16521 }})
              {{ ?item rdfs:label ?l . BIND("label" AS ?kind) }} UNION {{ ?item skos:altLabel ?l . BIND("alias" AS ?kind) }}
              BIND(lang(?l) AS ?lang) FILTER(?lang IN ({langs}))
            }}"""
            url = "https://query.wikidata.org/sparql?" + urllib.parse.urlencode({"query": query, "format": "json"})
            for attempt in range(4):
                try:
                    fetch(url, path)
                    break
                except Exception as error:  # noqa: BLE001 - a slow endpoint is retried
                    print("  wikidata retry", start, error, file=sys.stderr)
                    time.sleep(5 * (attempt + 1))
            else:
                continue
            time.sleep(1)
        try:
            rows = json.load(open(path, encoding="utf-8"))["results"]["bindings"]
        except Exception:  # noqa: BLE001 - a broken cache file is skipped
            continue
        items = {}
        for row in rows:
            english = row["en"]["value"].lower()
            item = row["item"]["value"]
            rank = (1 if row.get("isFood", {}).get("value") == "true" else 0, int(row["links"]["value"]))
            entry = items.setdefault(english, {}).setdefault(item, {"rank": rank, "names": []})
            entry["names"].append((row["lang"]["value"], row["l"]["value"], row["kind"]["value"]))
        for english, candidates in items.items():
            best = max(candidates.values(), key=lambda c: c["rank"])
            result[english] = best["names"]
    return result


def build(download):
    os.makedirs(CACHE, exist_ok=True)
    for name, url in TAXONOMIES.items():
        path = os.path.join(CACHE, name + ".json")
        if download and not os.path.exists(path):
            fetch(url, path)
    foods, index = load_catalogue()
    table = {language: {} for language in LANGUAGES}
    sources = {language: {"openFoodFacts": 0, "wikidata": 0} for language in LANGUAGES}
    english_names = set()

    def add(language, local, english, source):
        local = clean_local(local, language)
        if not local or local == english and language not in ("de", "es", "fr", "lt"):
            return
        if local not in table[language]:
            table[language][local] = english
            sources[language][source] += 1

    # Open Food Facts: ingredients first (plain foods), then categories (dishes and products).
    for name in ("ingredients", "categories"):
        data = json.load(open(os.path.join(CACHE, name + ".json"), encoding="utf-8"))
        for key in sorted(data):
            names = data[key].get("name", {})
            english = english_of(names.get("en", ""))
            if not english or not in_catalogue(english, index):
                continue
            english_names.add(english)
            for language in LANGUAGES:
                if language in names:
                    add(language, names[language], english, "openFoodFacts")

    english_names |= {n for n in lead_names(foods) if in_catalogue(n, index)}
    for english, names in sorted(wikidata(english_names, download).items()):
        if english not in english_names:
            continue
        # Labels before aliases, simplified Chinese before the unmarked "zh".
        order = {"label": 0, "alias": 1}
        for lang, local, kind in sorted(names, key=lambda n: (order[n[2]], n[0] != "zh-hans", n[0] != "zh-cn")):
            language = "zh" if lang.startswith("zh") else lang
            if language in table:
                add(language, local, english, "wikidata")

    return {
        "version": 1,
        "licences": {
            "openFoodFacts": "Open Food Facts taxonomies, Open Database License (ODbL) 1.0, https://world.openfoodfacts.org/data",
            "wikidata": "Wikidata labels, CC0 1.0, https://www.wikidata.org/",
        },
        "counts": sources,
        "en": sorted(english_names),
        "names": {language: dict(sorted(table[language].items())) for language in LANGUAGES},
    }


def pack(data):
    raw = json.dumps(data, ensure_ascii=False, separators=(",", ":"), sort_keys=True).encode("utf-8")
    compressor = zlib.compressobj(9, zlib.DEFLATED, -15)   # raw deflate, as NSData reads it
    return compressor.compress(raw) + compressor.flush()


def main():
    data = build("--download" in sys.argv)
    packed = pack(data)
    for language in LANGUAGES:
        print(f"{language}: {len(data['names'][language]):5d} names  {data['counts'][language]}")
    print(f"en: {len(data['en']):5d} catalogue names; {len(packed) / 1024:.0f} KB packed")
    if "--check" in sys.argv:
        same = os.path.exists(OUTPUT) and open(OUTPUT, "rb").read() == packed
        print("bundled file is up to date" if same else "bundled file DIFFERS from a rebuild")
        sys.exit(0 if same else 1)
    with open(OUTPUT, "wb") as out:
        out.write(packed)
    print("wrote", OUTPUT)


if __name__ == "__main__":
    main()
