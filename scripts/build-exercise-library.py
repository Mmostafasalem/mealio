#!/usr/bin/env python3
"""Build the exercise library from RepDB's free tier (https://github.com/RepDB/exercise-dataset).

Writes smartmarket/Resources/ExerciseLibrary.json:
  "pictures":  our catalogue id -> RepDB id, for our exercises RepDB draws exactly (same movement,
               same equipment; scripts/exercise-repdb-map.tsv, checked by hand). They keep their
               own id, name and text, so saved workouts, history, programmes, voice and Siri still
               find them; only the picture changes.
  "exercises": every other RepDB exercise, as a new library entry with RepDB's name, muscles,
               equipment and instructions in the app's own terms (muscle names, kinds, groups).
The licence (RepDB LICENSE-DATA.md) allows this in-app use with the credit "Exercise data by RepDB
(repdb.co)"; the data is not redistributed as a dataset.

  scripts/build-exercise-library.py /tmp/repdb-src/repo
"""
import csv, json, re, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "smartmarket" / "Resources" / "ExerciseLibrary.json"
MAP = ROOT / "scripts" / "exercise-repdb-map.tsv"

MUSCLE = {
    "quadriceps": "Quads", "gluteus_maximus": "Glutes", "gluteus_medius": "Glutes", "hamstrings": "Hamstrings",
    "gastrocnemius": "Calves", "soleus": "Calves", "tibialis_anterior": "Shins", "pectoralis_major": "Chest",
    "latissimus_dorsi": "Lats", "trapezius": "Traps", "rhomboids": "Mid-back", "erector_spinae": "Lower back",
    "quadratus_lumborum": "Lower back", "anterior_deltoid": "Front delts", "lateral_deltoid": "Side delts",
    "posterior_deltoid": "Rear delts", "supraspinatus": "Rotator cuff", "infraspinatus_teres_minor": "Rotator cuff",
    "biceps_brachii": "Biceps", "brachialis": "Biceps", "brachioradialis": "Forearms", "forearm_flexors": "Forearms",
    "forearm_extensors": "Forearms", "forearms": "Forearms", "triceps_brachii": "Triceps", "rectus_abdominis": "Abs",
    "transverse_abdominis": "Deep abs", "obliques": "Obliques", "serratus_anterior": "Serratus",
    "hip_flexors": "Hip flexors", "adductors": "Adductors", "abductors": "Outer hips",
}
EQUIPMENT = {
    "dumbbell": "Dumbbells", "barbell": "Barbell", "kettlebell": "Kettlebell", "cable": "Cable machine",
    "pull_up_bar": "Pull-up bar", "ez_bar": "EZ bar", "resistance_band": "Resistance band", "loop_band": "Loop band",
    "smith_machine": "Smith machine", "flat_bench": "Bench", "suspension_trainer": "Suspension trainer",
    "rings": "Gymnastic rings", "bosu_ball": "Balance dome", "stability_ball": "Stability ball", "plates": "Weight plate",
    "dip_station": "Dip bars", "plyo_box": "Box", "battle_rope": "Battle ropes", "sled": "Sled", "jump_rope": "Rope",
    "medicine_ball": "Medicine ball", "slam_ball": "Slam ball", "sandbag": "Sandbag", "rower": "Rower",
    "bicycle": "Bike", "leg_press": "Leg press machine", "hack_squat": "Hack squat machine",
    "leg_extension": "Leg extension machine", "leg_curl": "Leg curl machine", "air_bike": "Air bike", "trap_bar": "Trap bar", "ab_wheel": "Ab wheel", "climbing_rope": "Climbing rope",
}
# Words in a name that say what is needed, for entries without an equipment field.
NAME_KIT = [("barbell", "Barbell"), ("dumbbell", "Dumbbells"), ("db", "Dumbbells"), ("kettlebell", "Kettlebell"),
            ("cable", "Cable machine"), ("band", "Resistance band"), ("banded", "Resistance band"), ("smith", "Smith machine"),
            ("ez", "EZ bar"), ("trx", "Suspension trainer"), ("ring", "Gymnastic rings"), ("rings", "Gymnastic rings"),
            ("landmine", "Barbell, landmine"), ("bench", "Bench"), ("machine", "Machine"), ("plate", "Weight plate"),
            ("sled", "Sled"), ("treadmill", "Treadmill"), ("bike", "Bike"), ("box", "Box"), ("ball", "Stability ball"),
            ("dome", "Balance dome"), ("rope", "Rope"), ("dips", "Dip bars"), ("chair", "Chair"), ("bar", "Pull-up bar")]
PROPER = {"romanian", "bulgarian", "russian", "turkish", "copenhagen", "arnold", "zottman", "svend", "jefferson",
          "pallof", "nordic", "spoto", "zercher", "cossack", "pendlay", "hindu", "superman", "spiderman", "pilates",
          "meadows", "kroc", "yates", "jm"}
CAPS = {"ez", "trx", "db", "rdl", "ohp", "l", "t", "y", "v", "i", "ii", "iii"}
FOCUS = {"upper_legs": "lower", "lower_legs": "lower", "chest": "upper", "back": "upper", "shoulders": "upper",
         "upper_arms": "upper", "lower_arms": "upper", "core": "core", "full_body": "fullBody"}

def sentence(name):
    """RepDB's title case in the catalogue's sentence case ("Bent-Over EZ-Bar Row" -> "Bent-over EZ-bar row")."""
    out = []
    for k, word in enumerate(name.split(" ")):
        parts = []
        for j, part in enumerate(word.split("-")):
            low = part.lower()
            if low in CAPS and (len(low) > 1 or j > 0 or k > 0): parts.append(part.upper() if low != "db" else "dumbbell")
            elif low in PROPER: parts.append(low.capitalize())
            elif k == 0 and j == 0: parts.append(part[:1].upper() + part[1:].lower())
            else: parts.append(low)
        out.append("-".join(parts))
    text = " ".join(out)
    return text[:1].upper() + text[1:]

def muscles(e):
    names = []
    for m in e.get("primary_muscles", []) + e.get("secondary_muscles", [])[:2]:
        n = MUSCLE.get(m)
        if n and n not in names: names.append(n)
    # The catalogue's style: "Quads, glutes" (only the first word capitalised).
    return ", ".join([names[0]] + [n.lower() for n in names[1:]]) if names else "Whole body"

def equipment(e):
    kit = e.get("equipment")
    if isinstance(kit, list): kit = kit[0] if kit else None
    if kit: return EQUIPMENT.get(kit, kit.replace("_", " ").capitalize())
    # No equipment field: the name says what is needed ("Bench leg pull-in", "TRX row"); bodyweight
    # entries can still need something to lie on, hang from or stand on.
    words = re.findall(r"[a-z]+", e["name_en"].lower())
    for word, text in NAME_KIT:
        if word in words: return text
    return "None"

def kind(e, kit):
    if e["id"].startswith("pilates-"): return "home"
    if e["category"] == "stretching": return "mobility"
    if e["category"] == "cardio": return "cardio"
    return "home" if kit == "None" else "gym"

def prescription(e):
    side = " each side" if e.get("is_unilateral") else ""
    if e["category"] == "stretching": return f"2 × 30 sec{side}"
    if e["category"] == "cardio": return "20 min"
    if e.get("force_type") == "static": return f"3 × 30 sec{side}"
    if e["category"] == "olympic": return "5 × 3"
    if e["category"] == "plyometrics": return "3 × 8"
    return f"3 × 10{side}"

# RepDB entries whose pictures show a different exercise (found on the one-by-one check):
# left out rather than shown wrong.
WRONG_PICTURE = {
    "decline-bench-press-barbell": "drawn with dumbbells",
    "decline-bench-press-ez-bar": "drawn with dumbbells",
    "floor-ez-bar-press": "drawn with dumbbells",
    "incline-bench-ez-bar-press": "drawn with dumbbells",
    "ring-muscle-up": "the finish shows him standing under the rings, not above them",
    "floor-press": "a barbell floor press drawn with dumbbells (the dumbbell floor press is in the library)",
}

def build(repo):
    data = json.load(open(Path(repo) / "exercises.json"))["exercises"]
    byid = {e["id"]: e for e in data}
    rows = list(csv.DictReader(open(MAP), delimiter="\t"))
    pictures = {r["our id"]: r["RepDB id"] for r in rows if r["match"] == "exact"}
    ours = {r["our id"] for r in rows}
    our_names = {r["our name"].lower() for r in rows}
    used = set(pictures.values())
    added, renamed = [], []
    for e in data:
        if e["id"] in used or e["id"] in WRONG_PICTURE: continue
        kit = equipment(e)
        name = sentence(e["name_en"])
        ident = e["id"] if e["id"] not in ours else "repdb-" + e["id"]
        if name.lower() in our_names:
            renamed.append(name)
            first = kit.split(",")[0].rstrip("s") if kit != "None" else "Bodyweight"
            name = f"{first} {name[:1].lower()}{name[1:]}"
        focus = None if e["category"] in ("stretching", "cardio") else FOCUS.get(e.get("body_part"))
        added.append({
            "id": ident, "name": name, "kind": kind(e, kit), "focus": focus, "muscles": muscles(e),
            "equipment": kit, "level": e.get("difficulty", "beginner"), "prescription": prescription(e),
            "howTo": " ".join(s.strip() for s in e.get("instructions_en", [])), "picture": e["id"],
        })
    names = [a["name"].lower() for a in added] + list(our_names)
    dupes = {n for n in names if names.count(n) > 1}
    assert not dupes, dupes
    # RepDB's names for our pictured exercises, so a workout written with them ("Push-Up",
    # "Burpees") finds our entry.
    aliases = {}
    for ours_id, rid in pictures.items():
        alias = byid[rid]["name_en"].lower()
        if alias not in our_names: aliases.setdefault(alias, ours_id)
    out = {"credit": "Exercise data by RepDB (repdb.co)", "link": "https://repdb.co", "pictures": pictures,
           "aliases": aliases, "exercises": added}
    OUT.write_text(json.dumps(out, ensure_ascii=False, separators=(",", ":")))
    print(f"{OUT.relative_to(ROOT)}: {len(pictures)} of ours pictured, {len(added)} added, {OUT.stat().st_size // 1024} KB; renamed: {renamed}")

if __name__ == "__main__":
    if len(sys.argv) < 2: sys.exit(__doc__)
    build(sys.argv[1])
