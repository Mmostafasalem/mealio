#!/usr/bin/env python3
"""Builds smartmarket/Resources/ReferenceFoods.json: foods from other countries' official
food composition tables that the bundled USDA catalogue doesn't have.

    python3 scripts/build-reference-foods.py --download    # fetch the official files into the cache
    python3 scripts/build-reference-foods.py               # rebuild from the cache

Sources (each is credited in the app, Profile > Acknowledgements, and on every food):
  ciqual  Anses. 2025. Table de composition nutritionnelle des aliments Ciqual. Licence Ouverte / Etalab 2.0.
  cofid   McCance and Widdowson's Composition of Foods Integrated Dataset 2021 (UK). Open Government Licence v3.0.
  mext    Standard Tables of Food Composition in Japan, 8th revised edition, 2023 supplement (MEXT).
          English names from the 2015 (7th) edition's English table, joined by item number.
  bls     Bundeslebensmittelschlüssel (BLS) 4.0, Max Rubner-Institut, 2025 (Germany). CC BY 4.0.
          DOI 10.25826/Data20251217-134202-0. The download link on blsdb.de carries a token, so
          --download can't fetch it: save BLS_4_0_Daten_2025_DE.xlsx from https://www.blsdb.de/download
          into the cache as bls4.xlsx.
  frida   Frida, version 5.5, DTU National Food Institute (Denmark). CC BY 4.0. DOI 10.11583/DTU.29500682.
  matvaretabellen  Matvaretabellen 2026. Mattilsynet. www.matvaretabellen.no (Norway). CC BY 4.0.
  livsmedelsverket The Swedish Food Agency food database (Sweden). CC BY 4.0. Its API gives one food
          per request; --download collects them into livsmedelsverket.json.

No value is typed in, estimated or converted. A food is kept only when the table states energy,
protein, carbohydrate and fat. "Traces" is read as 0, and so is "< x" for x up to 0.5 g (what a
label rounds to nothing); a value the table marks as missing or not measured drops the food.
Carbohydrate is whatever the table reports: available carbohydrate in Ciqual, available
carbohydrate as monosaccharide equivalents in CoFID (about 5-10% above label values for starchy
foods), carbohydrate by difference in the Japanese tables (like USDA), available carbohydrate in the German,
Danish, Norwegian and Swedish tables. The app says so per source.

A food is left out when the USDA catalogue, or a table read earlier, already has a food made of
the same words (see `key`), so search doesn't fill with five versions of one food.
"""
import hashlib
import json
import re
import sys
import urllib.request
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CATALOG = ROOT / 'smartmarket/Resources/NutritionCatalog.json'
OUTPUT = ROOT / 'smartmarket/Resources/ReferenceFoods.json'
CACHE = Path.home() / 'Library/Caches/nourlo-food-tables'

# file name in the cache -> (official URL, SHA-256 of the file this script was written against)
FILES = {
    'ciqual2025.xlsx': ('https://entrepot.recherche.data.gouv.fr/api/access/datafile/666260',
                        '5555c572fa3735991298d832d0427788fa69a11b4fd20a5d580d58942369fbb0'),
    'ciqual-alim-2025.xml': ('https://entrepot.recherche.data.gouv.fr/api/access/datafile/666252',
                             'e0b1de25b3039028205e9d54a96892e403e1b313c2efeb41180fabe132627478'),
    'cofid2021.xlsx': ('https://assets.publishing.service.gov.uk/media/60538b91e90e07527df82ae4/'
                       'McCance_Widdowsons_Composition_of_Foods_Integrated_Dataset_2021..xlsx',
                       '436e9445ef2adb2a75f3d7edd51302de3adad25385f9795fc94ba58bd030e97d'),
    'mext2023.xlsx': ('https://www.mext.go.jp/content/20260327-mxt_kagsei-mext-000029402_02.xlsx',
                      '0d5a77077dd6cd91cbc2e6e317b8b218a38728c409eed452f1c10635a0d3099c'),
    'bls4.xlsx': (None, '524bbefe25b691f5cb3de7a9f3e27fa2967aebfeabf217d99414ba7806e78c60'),
    'frida55.xlsx': ('https://ndownloader.figshare.com/files/60901603', '6b1952a35df3c0d4d7b2699ae0a3e377add42b231108309329b40256ef600e5e'),
    'matvaretabellen-en.json': ('https://www.matvaretabellen.no/api/en/foods.json', '89b8f5f494a79731bf7d8d98065ee66c55263ccdbb519e7c87941218be6c948d'),
    'livsmedelsverket.json': ('https://dataportal.livsmedelsverket.se/livsmedel/api/v1/', '76b50f94ac33f4dc1664eaff64ace7e2ca1d647e25ea3a479f21b80d54ffc0c4'),
    'mext2015-en.xlsx': ('https://www.mext.go.jp/component/english/__icsFiles/afieldfile/2017/12/25/1374049_1r12_1.xlsx',
                         '5c968f1801f706b2970d51599ab2dce6f9e09ff3901fcf1990922960761885fb'),
}

M = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main'
REL = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships'


def sheet_rows(path, sheet):
    """Rows of one sheet of an .xlsx file as lists of strings (None for an empty cell)."""
    archive = zipfile.ZipFile(path)
    workbook = ET.fromstring(archive.read('xl/workbook.xml'))
    targets = {r.get('Id'): r.get('Target') for r in ET.fromstring(archive.read('xl/_rels/workbook.xml.rels'))}
    paths = {s.get('name'): 'xl/' + targets[s.get('{%s}id' % REL)].lstrip('/').replace('xl/', '')
             for s in workbook.find('{%s}sheets' % M)}
    shared = []
    if 'xl/sharedStrings.xml' in archive.namelist():
        for item in ET.fromstring(archive.read('xl/sharedStrings.xml')):
            # Phonetic runs (rPh, in the Japanese file) are readings, not text.
            shared.append(''.join(t.text or '' for run in item if not run.tag.endswith('}rPh')
                                  for t in ([run] if run.tag.endswith('}t') else run.iter('{%s}t' % M))))
    for _, element in ET.iterparse(archive.open(paths[sheet])):
        if element.tag != '{%s}row' % M:
            continue
        row = []
        for cell in element:
            letters = re.match(r'[A-Z]+', cell.get('r')).group()
            index = 0
            for letter in letters:
                index = index * 26 + ord(letter) - 64
            value = cell.find('{%s}v' % M)
            kind = cell.get('t')
            if kind == 'inlineStr':
                text = ''.join(t.text or '' for t in cell.iter('{%s}t' % M))
            elif value is None:
                text = None
            elif kind == 's':
                text = shared[int(value.text)]
            else:
                text = value.text
            while len(row) < index - 1:
                row.append(None)
            row.append(text)
        yield row
        element.clear()


def number(raw):
    """A table cell as a number, or None when the table doesn't state the value."""
    if raw is None:
        return None
    text = str(raw).strip().replace('　', '').replace(',', '.')
    if text.startswith('(') and text.endswith(')'):  # an estimate by the table's compilers
        text = text[1:-1].strip()
    if text.lower() in ('tr', 'traces', 'trace'):
        return 0.0
    if text.startswith('<'):
        try:
            return 0.0 if float(text[1:]) <= 0.5 else None
        except ValueError:
            return None
    try:
        value = float(text)
    except ValueError:
        return None  # '-', 'N', '*', empty
    return value if value >= 0 and value == value else None


STOP = {'a', 'an', 'and', 'or', 'of', 'the', 'with', 'in', 'to', 'for', 'from', 'as', 'by', 'ns', 'nfs', 'not', 'further', 'specified',
        'type', 'types', 'all', 'average', 'unspecified', 'any', 'e', 'g', 'eg', 'etc', 'includes', 'including', 'kind', 'kinds'}


def stem(word):
    for ending in ('ies', 'es', 's'):
        if len(word) > 3 and word.endswith(ending) and not word.endswith('ss'):
            return word[:-len(ending)] + ('y' if ending == 'ies' else '')
    return word


def key(name):
    """The words of a name, order and plurals aside: two foods with the same key are one food."""
    words = re.findall(r'[a-z0-9%]+', name.lower().replace("'", ''))
    return frozenset(stem(w) for w in words if w not in STOP)


def clean(name):
    return re.sub(r'\s+', ' ', name.replace('\n', ' ')).strip(' ,;')


def ciqual():
    english = {}
    text = (CACHE / 'ciqual-alim-2025.xml').read_text(encoding='utf-8-sig')
    for food in ET.fromstring(text):
        code = (food.findtext('alim_code') or '').strip()
        english[code] = clean(food.findtext('alim_nom_eng') or '')
    rows = sheet_rows(CACHE / 'ciqual2025.xlsx', 'composition nutritionnelle')
    header = [re.sub(r'\s+', ' ', h or '') for h in next(rows)]

    def column(*parts):
        found = [i for i, h in enumerate(header) if all(p in h for p in parts)]
        if not found:
            raise SystemExit(f'Ciqual: no column with {parts}')
        return found[0]
    code_at, french_at = header.index('alim_code'), header.index('alim_nom_fr')
    kcal_at = column('Energie', '1169', 'kcal')
    protein_at = column('Protéines', 'Jones')
    carbs_at, fat_at = column('Glucides'), column('Lipides')
    for row in rows:
        row = row + [None] * (len(header) - len(row))
        code, french = (row[code_at] or '').strip(), clean(row[french_at] or '')
        name = english.get(code, '')
        if not code.isdigit() or not name or '(aliment moyen)' in french or 'average' in name.lower():
            continue
        yield ('ciqual', code, name, [french] if french and french.lower() != name.lower() else [],
               number(row[kcal_at]), number(row[protein_at]), number(row[carbs_at]), number(row[fat_at]))


def cofid():
    rows = sheet_rows(CACHE / 'cofid2021.xlsx', '1.3 Proximates')
    header = next(rows)
    at = {name: header.index(name) for name in
          ('Food Code', 'Food Name', 'Protein (g)', 'Fat (g)', 'Carbohydrate (g)', 'Energy (kcal) (kcal)')}
    for row in rows:
        row = row + [None] * (len(header) - len(row))
        code, name = (row[at['Food Code']] or '').strip(), clean(row[at['Food Name']] or '')
        if not re.fullmatch(r'\d+-\d+', code) or not name:
            continue
        yield ('cofid', code, name, [], number(row[at['Energy (kcal) (kcal)']]), number(row[at['Protein (g)']]),
               number(row[at['Carbohydrate (g)']]), number(row[at['Fat (g)']]))


def mext():
    names = {}
    for row in sheet_rows(CACHE / 'mext2015-en.xlsx', 'Table'):
        if len(row) > 3 and row[1] and re.fullmatch(r'\d{5}', row[1].strip()) and row[3]:
            names[row[1].strip()] = row[3]
    rows = sheet_rows(CACHE / 'mext2023.xlsx', '表全体')
    tags = None
    for row in rows:
        if 'ENERC_KCAL' in row:
            tags = {tag: i for i, tag in enumerate(row) if tag}
            break
    if not tags or any(t not in tags for t in ('ENERC_KCAL', 'PROT-', 'FAT-', 'CHOCDF-')):
        raise SystemExit('MEXT: the component identifiers row has changed')
    for row in rows:
        row = row + [None] * (max(tags.values()) + 1 - len(row))
        code = (row[1] or '').strip()
        if not re.fullmatch(r'\d{5}', code) or code not in names:
            continue
        japanese = clean((row[3] or '').replace('　', ' '))
        english = names[code].replace('*', '')
        other = [clean(s) for s in re.findall(r'Syn\.\s*([^］\]]+)', english)]
        english = clean(re.sub(r'[［\[][^］\]]*[］\]]', '', english))
        yield ('mext', code, english, [japanese] + other, number(row[tags['ENERC_KCAL']]), number(row[tags['PROT-']]),
               number(row[tags['CHOCDF-']]), number(row[tags['FAT-']]))


def bls():
    rows = sheet_rows(CACHE / 'bls4.xlsx', 'BLS_4_0_Daten_2025_DE')
    header = next(rows)

    def column(code):
        found = [i for i, h in enumerate(header) if h and h.startswith(code + ' ')
                 and not h.endswith(('Datenherkunft', 'Referenz'))]
        if len(found) != 1:
            raise SystemExit(f'BLS: column {code} not found once')
        return found[0]
    kcal_at, protein_at, fat_at, carbs_at = column('ENERCC'), column('PROT625'), column('FAT'), column('CHO')
    if header[:3] != ['BLS Code', 'Lebensmittelbezeichnung', 'Food name']:
        raise SystemExit('BLS: the first columns have changed')
    for row in rows:
        row = row + [None] * (len(header) - len(row))
        code, german, name = (row[0] or '').strip(), clean(row[1] or ''), clean(row[2] or '')
        if not re.fullmatch(r'[A-Z][0-9A-Z]{6}', code) or not name:
            continue
        yield ('bls', code, name, [german] if german and german.lower() != name.lower() else [],
               number(row[kcal_at]), number(row[protein_at]), number(row[carbs_at]), number(row[fat_at]))


def frida():
    rows = sheet_rows(CACHE / 'frida55.xlsx', 'Data_Table')
    next(rows)
    english = next(rows)
    at = {name: english.index(name) for name in ('Energy (kcal)', 'Protein', 'Available carbohydrates', 'Fat')}
    for row in rows:
        row = row + [None] * (len(english) - len(row))
        code, danish, name = (row[2] or '').strip(), clean(row[0] or ''), clean(row[1] or '')
        if not code.isdigit() or not name:
            continue
        values = [None if (row[at[k]] or '').strip().upper() == 'NULL' else number(row[at[k]])
                  for k in ('Energy (kcal)', 'Protein', 'Available carbohydrates', 'Fat')]
        yield ('frida', code, name, [danish] if danish and danish.lower() != name.lower() else [], *values)


def matvaretabellen():
    for food in json.loads((CACHE / 'matvaretabellen-en.json').read_text(encoding='utf-8'))['foods']:
        code, name = food.get('foodId', ''), clean(food.get('foodName', ''))
        if not re.fullmatch(r'\d+\.\d+', code) or not name:
            continue
        energy = food.get('calories', {})
        grams = {c['nutrientId']: c.get('quantity') for c in food.get('constituents', []) if c.get('unit') == 'g'}
        yield ('matvaretabellen', code.replace('.', '-'), name, [],
               number(energy.get('quantity')) if energy.get('unit') == 'kcal' else None,
               number(grams.get('Protein')), number(grams.get('Karbo')), number(grams.get('Fett')))


def livsmedelsverket():
    for food in json.loads((CACHE / 'livsmedelsverket.json').read_text(encoding='utf-8')):
        values = {}
        for entry in food['raw']:
            if entry.get('viktGram') != 100:
                continue
            code, unit = entry.get('euroFIRkod'), entry.get('enhet')
            if code == 'ENERC' and unit == 'kcal':
                values['kcal'] = entry.get('varde')
            elif code in ('PROT', 'CHO', 'FAT') and unit == 'g':
                values[code] = entry.get('varde')
        yield ('livsmedelsverket', str(food['nummer']), clean(food['namn']), [],
               number(values.get('kcal')), number(values.get('PROT')), number(values.get('CHO')), number(values.get('FAT')))


DATES = {'ciqual': '2025', 'cofid': '2021', 'mext': '2023', 'bls': '2025', 'frida': '2026',
         'matvaretabellen': '2026', 'livsmedelsverket': '2026'}


def build():
    for name, (_, checksum) in FILES.items():
        path = CACHE / name
        if not path.exists():
            raise SystemExit(f'{path} is missing: run with --download')
        if hashlib.sha256(path.read_bytes()).hexdigest() != checksum:
            raise SystemExit(f'{name} is not the file this script was written against; review the new release before changing its checksum')
    seen = {key(f['name']) for f in json.loads(CATALOG.read_text())['foods']}
    foods, counts = [], {}
    for dataset, read in (('cofid', cofid), ('ciqual', ciqual), ('mext', mext), ('frida', frida),
                          ('matvaretabellen', matvaretabellen), ('livsmedelsverket', livsmedelsverket), ('bls', bls)):
        read_count = kept = 0
        for _, code, name, other, kcal, protein, carbs, fat in read():
            read_count += 1
            if None in (kcal, protein, carbs, fat):
                continue
            if kcal > 1000 or max(protein, carbs, fat) > 100 or len(name) > 160:
                continue
            words = key(name)
            if not words or words in seen:
                continue
            seen.add(words)
            source_id = f'{dataset}-{code.lower()}'
            food = {'id': 'reference:' + source_id, 'sourceID': source_id, 'name': name, 'brand': None, 'basis': 'g',
                    'source': 'reference', 'sourceDate': DATES[dataset], 'dataset': dataset,
                    'kcal': round(kcal, 1), 'protein': round(protein, 2), 'carbs': round(carbs, 2), 'fat': round(fat, 2)}
            if other:
                food['searchNames'] = other
            foods.append(food)
            kept += 1
        counts[dataset] = (read_count, kept)
    foods.sort(key=lambda f: (f['name'].lower(), f['id']))
    OUTPUT.write_text(json.dumps({
        'release': 'Ciqual 2025 (Anses), CoFID 2021 (UK), Standard Tables of Food Composition in Japan 2023 (MEXT), '
                   'Frida 5.5 (DTU), Matvaretabellen 2026 (Mattilsynet), Swedish Food Agency food database 2026, BLS 4.0 (MRI)',
        'sources': {name: {'url': url, 'sha256': checksum} for name, (url, checksum) in FILES.items()},
        'foods': foods,
    }, ensure_ascii=False, separators=(',', ':')) + '\n', encoding='utf-8')
    return foods, counts


def swedish_foods():
    """Every food of the Swedish Food Agency's API with its energy, protein, carbohydrate and fat entries."""
    import time
    base = 'https://dataportal.livsmedelsverket.se/livsmedel/api/v1/'

    def get(path):
        request = urllib.request.Request(base + path, headers={'User-Agent': 'food-table-build/1.0'})
        return json.load(urllib.request.urlopen(request, timeout=60))
    foods, offset = [], 0
    while True:
        page = get(f'livsmedel?offset={offset}&limit=500&sprak=2')
        foods += page['livsmedel']
        offset += 500
        if offset >= page['_meta']['totalRecords']:
            break
    out = []
    for food in foods:
        entries = get(f"livsmedel/{food['nummer']}/naringsvarden?sprak=2")
        out.append({'nummer': food['nummer'], 'namn': food['namn'], 'typ': food.get('livsmedelsTyp'), 'version': food.get('version'),
                    'raw': [e for e in entries if e.get('euroFIRkod') in ('ENERC', 'PROT', 'CHO', 'FAT')]})
        time.sleep(0.12)  # about eight requests a second at most
    return out


def download():
    CACHE.mkdir(parents=True, exist_ok=True)
    for name, (url, checksum) in FILES.items():
        path = CACHE / name
        if path.exists() and hashlib.sha256(path.read_bytes()).hexdigest() == checksum:
            continue
        if name == 'livsmedelsverket.json':
            path.write_text(json.dumps(swedish_foods(), ensure_ascii=False), encoding='utf-8')
            continue
        if url is None:
            raise SystemExit(f'{name} has no direct link: see the note at the top of this script')
        print('Downloading', url)
        request = urllib.request.Request(url, headers={'User-Agent': 'food-table-build/1.0'})
        path.write_bytes(urllib.request.urlopen(request, timeout=120).read())


if __name__ == '__main__':
    if '--download' in sys.argv:
        download()
    built, totals = build()
    for dataset, (read_count, kept) in totals.items():
        print(f'{dataset}: {kept} of {read_count} foods kept')
    print(f'Wrote {len(built)} foods to {OUTPUT.relative_to(ROOT)} ({OUTPUT.stat().st_size // 1024} KB)')
