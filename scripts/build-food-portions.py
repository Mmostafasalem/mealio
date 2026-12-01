#!/usr/bin/env python3
"""Builds smartmarket/Resources/FoodPortions.json: household portions ("1 slice", "1 piece, large
pizza", "1 regular" hot dog, "1 patty" of falafel) with their gram weights, for the foods the app
ships.

No weight is typed in. They come unchanged from:
  - USDA FoodData Central, the same three archives the catalogue is built from
    (scripts/import-usda-nutrition.py, expand-usda-nutrition.py): SR Legacy food_portion.csv,
    the Foundation and Survey (FNDDS) foodPortions. Public domain.
  - Matvaretabellen 2026 (Mattilsynet, CC BY 4.0) for its foods in ReferenceFoods.json.

    python3 scripts/build-food-portions.py        # archives cached in ~/Library/Caches/nourlo-usda

Left out: "Quantity not specified" (a survey default, not a portion), zero weights, and
"surface inch" / "cubic inch" (no one logs pizza by the square inch). At most eight per food,
in the source's order, the same name once.
"""
import csv
import hashlib
import io
import json
import re
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CATALOG = ROOT / 'smartmarket/Resources/NutritionCatalog.json'
REFERENCE = ROOT / 'smartmarket/Resources/ReferenceFoods.json'
OUTPUT = ROOT / 'smartmarket/Resources/FoodPortions.json'
CACHE = Path.home() / 'Library/Caches/nourlo-usda'
NORWAY = Path.home() / 'Library/Caches/nourlo-food-tables/matvaretabellen-en.json'

ARCHIVES = {
    'FoodData_Central_sr_legacy_food_csv_2018-04.zip': 'b80817294b8850530aaedf2e515c02593b1824f763a0ff356e5c2081643e6fd0',
    'FoodData_Central_foundation_food_json_2026-10-29.zip': 'dd414cc9f1a132626bad354ef6655972c78b44aff14f16114dc899708663c579',
    'FoodData_Central_survey_food_json_2024-10-31.zip': 'dfb06ae7ddc397ccd570b91c14b75438ab2ba39f64f22d321f61d4a52a77f3eb',
}
SKIP = re.compile(r'quantity not specified|surface inch|cubic inch|^\s*$|racc', re.I)
LIMIT = 8


def clean(text):
    return re.sub(r'\s+', ' ', text).strip(' ,')


def amount(value):
    value = float(value)
    return str(int(value)) if value == int(value) else f'{value:g}'


def keep(out, food_id, name, grams):
    try:
        grams = float(grams)
    except (TypeError, ValueError):
        return
    name = clean(name)
    if not (0 < grams <= 5000) or SKIP.search(name) or len(name) > 70:
        return
    portions = out.setdefault(food_id, [])
    if len(portions) < LIMIT and all(p[0].lower() != name.lower() for p in portions):
        portions.append([name, round(grams, 1)])


def archive(name):
    path = CACHE / name
    if not path.exists():
        raise SystemExit(f'{path} is missing: download it from https://fdc.nal.usda.gov/fdc-datasets/{name}')
    if hashlib.sha256(path.read_bytes()).hexdigest() != ARCHIVES[name]:
        raise SystemExit(f'{name} is not the archive the catalogue was built from')
    return zipfile.ZipFile(path)


def build():
    wanted = {f['id'] for f in json.loads(CATALOG.read_text())['foods'] if f['basis'] == 'g'}
    out = {}

    legacy = archive('FoodData_Central_sr_legacy_food_csv_2018-04.zip')

    def rows(suffix):
        path = next(n for n in legacy.namelist() if n.endswith(suffix))
        return csv.DictReader(io.TextIOWrapper(legacy.open(path), encoding='utf-8-sig'))
    units = {r['id']: r['name'] for r in rows('measure_unit.csv')}
    for r in sorted(rows('food_portion.csv'), key=lambda r: (r['fdc_id'], int(r['seq_num'] or 0))):
        food_id = 'usda:' + r['fdc_id']
        if food_id not in wanted:
            continue
        unit = units.get(r['measure_unit_id'], '')
        words = r['portion_description'] or ' '.join(w for w in (unit if unit != 'undetermined' else '', r['modifier']) if w)
        keep(out, food_id, f"{amount(r['amount'] or 1)} {words}", r['gram_weight'])

    for name, key in (('FoodData_Central_foundation_food_json_2026-10-29.zip', 'FoundationFoods'),
                      ('FoodData_Central_survey_food_json_2024-10-31.zip', 'SurveyFoods')):
        z = archive(name)
        for food in json.load(z.open(z.namelist()[0]))[key]:
            food_id = f"usda:{food['fdcId']}"
            if food_id not in wanted:
                continue
            for p in sorted(food.get('foodPortions', []), key=lambda p: p.get('sequenceNumber', 0)):
                words = p.get('portionDescription')
                if not words:
                    unit = (p.get('measureUnit') or {}).get('name', '')
                    words = f"{amount(p.get('amount') or p.get('value') or 1)} {unit if unit != 'undetermined' else ''} {p.get('modifier', '')}"
                keep(out, food_id, words, p.get('gramWeight'))

    if NORWAY.exists() and REFERENCE.exists():
        shipped = {f['id'] for f in json.loads(REFERENCE.read_text(encoding='utf-8'))['foods']}
        for food in json.loads(NORWAY.read_text(encoding='utf-8'))['foods']:
            food_id = 'reference:matvaretabellen-' + food.get('foodId', '').replace('.', '-')
            if food_id not in shipped:
                continue
            for p in food.get('portions', []):
                if p.get('unit') == 'g':
                    keep(out, food_id, f"1 {p.get('portionName', '')}", p.get('quantity'))

    OUTPUT.write_text(json.dumps({
        'release': 'USDA FoodData Central portions (SR Legacy 2018-04, Foundation 2026-10, FNDDS 2021-2023); '
                   'Matvaretabellen 2026 portions (Mattilsynet, CC BY 4.0)',
        'portions': dict(sorted(out.items())),
    }, ensure_ascii=False, separators=(',', ':')) + '\n', encoding='utf-8')
    return out


if __name__ == '__main__':
    built = build()
    print(f'Wrote portions for {len(built)} foods to {OUTPUT.relative_to(ROOT)} ({OUTPUT.stat().st_size // 1024} KB)')
    for food_id in ('usda:2708615', 'usda:2707408', 'usda:2706166', 'usda:2705709'):
        print(' ', food_id, built.get(food_id))
