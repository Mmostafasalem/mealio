#!/usr/bin/env python3
"""Builds the shop catalogue's additions (`smartmarket/Models/ProductCatalog+Additions.swift`).

The first 336 foods are typed in `ProductCatalog.swift` with their estimated prices in
`ShoppingCartService.swift` and their USDA records in `CartStockLink.swift`. Everything
added since lives in `scripts/catalogue-additions.txt`, one food a line:

    category | Name | price in EUR for a pack | pack in g or ml | USDA record

and this script turns that into Swift, the same three things per food:

  * an id (kebab-case of the name, checked unique against the whole catalogue),
  * an estimated price for one pack (hand-set, at the level of the first 336),
  * the pack size and the USDA record the food stands for in My Stock and the plan.

The USDA column is either `=An exact record name` or a few search words; the script
finds the record in `NutritionCatalog.json` (all words must be in the name; raw, dry
and plain records first), and writes the exact name it found as the pin. `-` means no
record (a spice mix, a sauce nobody weighs). Nothing nutritional is typed in by hand.

    python3 scripts/build-catalogue-additions.py            # rebuild the Swift file
    python3 scripts/build-catalogue-additions.py --table    # show every food and its record
    python3 scripts/build-catalogue-additions.py --find tofu firm
"""
import json
import re
import sys
import unicodedata
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "scripts" / "catalogue-additions.txt"
BASE = ROOT / "smartmarket" / "Models" / "ProductCatalog.swift"
OUT = ROOT / "smartmarket" / "Models" / "ProductCatalog+Additions.swift"
NUTRITION = ROOT / "smartmarket" / "Resources" / "NutritionCatalog.json"

CATEGORIES = ["meat", "seafood", "dairy", "eggs", "bread", "vegetables", "fruits", "grains", "legumes",
              "canned", "frozen", "oils", "condiments", "spices", "nuts", "snacks", "beverages", "baking"]


def words(text):
    return re.findall(r"[a-z0-9%]+", text.lower())


def load_foods():
    return json.loads(NUTRITION.read_text())["foods"]


def candidates(foods, hint):
    wanted = words(hint)
    out = []
    for food in foods:
        name = food["name"]
        have = words(name)
        if not all(any(h == w or h.startswith(w) for h in have) for w in wanted):
            continue
        lead = words(name.split(",")[0])
        score = 0
        score += 0 if wanted and any(h == wanted[0] or h == wanted[0] + "s" or h + "s" == wanted[0] for h in lead) else 40
        score -= 15 if set(have) & {"raw", "dry", "uncooked", "unprepared", "plain"} else 0
        score += 60 if set(have) & {"babyfood", "restaurant", "fast", "school", "infant", "toddler"} else 0
        score += 30 if re.search(r"[A-Z]{3,}", name) else 0          # branded records
        score += 10 if food.get("dataset") == "survey" else 0
        score += len(have) * 3 - len(set(have) & set(wanted)) * 3
        out.append((score, name))
    return [name for _, name in sorted(out)]


def kebab(name):
    name = unicodedata.normalize("NFKD", name).encode("ascii", "ignore").decode()
    return re.sub(r"-+", "-", re.sub(r"[^a-z0-9]+", "-", name.lower().replace("%", " percent").replace("&", " and "))).strip("-")


def read_additions(foods):
    names = {f["name"] for f in foods}
    base_ids = set(re.findall(r'CatalogItem\(id: "([^"]+)"', BASE.read_text()))
    base_names = {n.lower() for n in re.findall(r'CatalogItem\(id: "[^"]+",\s*name: "([^"]+)"', BASE.read_text())}
    items, problems, seen = [], [], set()
    for number, raw in enumerate(DATA.read_text().splitlines(), start=1):
        line = raw.split("#")[0].strip()
        if not line:
            continue
        parts = [p.strip() for p in line.split("|")]
        if len(parts) != 5:
            problems.append(f"line {number}: expected 5 columns: {raw}")
            continue
        category, name, price, pack, hint = parts
        ident = kebab(name)
        if category not in CATEGORIES:
            problems.append(f"line {number}: unknown category {category}")
        if ident in base_ids or ident in seen or name.lower() in base_names:
            problems.append(f"line {number}: {name} is already in the catalogue")
        seen.add(ident)
        try:
            price = float(price)
            assert 0.2 <= price <= 40
        except (ValueError, AssertionError):
            problems.append(f"line {number}: bad price for {name}")
            price = 0
        pack = float(pack) if pack else None
        record = None
        if hint.startswith("="):
            record = hint[1:].strip()
            if record not in names:
                problems.append(f"line {number}: no USDA record named {record!r} ({name})")
        elif hint != "-":
            found = candidates(foods, hint)
            if found:
                record = found[0]
            else:
                problems.append(f"line {number}: nothing in the USDA foods for {hint!r} ({name})")
        items.append({"id": ident, "name": name, "category": category, "price": price, "pack": pack, "record": record})
    return items, problems


def swift_string(text):
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"'


def write_swift(items):
    lines = ["// Generated by scripts/build-catalogue-additions.py from scripts/catalogue-additions.txt.",
             "// Don't edit by hand: change the text file and run the script.",
             "",
             "extension CatalogItem {",
             "",
             f"    /// The foods added to the first catalogue ({len(items)} of them), in category order.",
             "    static let additions: [CatalogItem] = ["]
    for category in CATEGORIES:
        group = [i for i in items if i["category"] == category]
        if not group:
            continue
        lines.append(f"        // {category} ({len(group)})")
        for i in group:
            lines.append(f"        CatalogItem(id: {swift_string(i['id'])}, name: {swift_string(i['name'])}, category: .{category}),")
    lines += ["    ]", "",
              "    /// Estimated price in EUR for one pack, like `itemBasePrices`.",
              "    static let additionPrices: [String: Double] = ["]
    for i in items:
        lines.append(f"        {swift_string(i['id'])}: {i['price']:.2f},")
    lines += ["    ]", "",
              "    /// Pack sizes (g or ml) where the category's usual pack is wrong.",
              "    static let additionPacks: [String: Double] = ["]
    for i in items:
        if i["pack"]:
            lines.append(f"        {swift_string(i['id'])}: {i['pack']:g},")
    lines += ["    ]", "",
              "    /// The USDA record each added food stands for (exact names in NutritionCatalog.json).",
              "    static let additionRecords: [String: String] = ["]
    for i in items:
        if i["record"]:
            lines.append(f"        {swift_string(i['id'])}: {swift_string(i['record'])},")
    lines += ["    ]", "",
              "    /// Added foods with no USDA record (a spice mix, a paste): they get no made-up nutrition.",
              "    static let additionsWithoutRecord: Set<String> = ["]
    for i in items:
        if not i["record"]:
            lines.append(f"        {swift_string(i['id'])},")
    lines += ["    ]", "}", ""]
    OUT.write_text("\n".join(lines))


def main():
    foods = load_foods()
    if "--find" in sys.argv:
        hint = " ".join(sys.argv[sys.argv.index("--find") + 1:])
        for name in candidates(foods, hint)[:25]:
            print(name)
        return
    items, problems = read_additions(foods)
    if "--table" in sys.argv:
        for i in items:
            print(f"{i['category']:11} {i['name']:34} {i['price']:5.2f} {str(i['pack'] or ''):6} {i['record'] or '-'}")
    for p in problems:
        print("PROBLEM", p, file=sys.stderr)
    if problems:
        sys.exit(1)
    write_swift(items)
    counts = {c: sum(1 for i in items if i["category"] == c) for c in CATEGORIES}
    print(f"{len(items)} foods written to {OUT.relative_to(ROOT)}")
    print(", ".join(f"{c} {n}" for c, n in counts.items()))


if __name__ == "__main__":
    main()
