#!/usr/bin/env python3
"""Check one language's translations against the keys.

Usage: check_translations.py keys.json <lang>.json
Fails (exit 1) and lists problems when a key is missing or empty, a format specifier
(%lld, %@, %1$@, %d, %%) differs, a line break count differs, or "Nourlo" was dropped.
"""
import json, re, sys

SPEC = re.compile(r"%(?:\d+\$)?(?:lld|ld|d|@|f|\.\d+f|%)")

def main():
    keys = json.load(open(sys.argv[1]))
    tr = json.load(open(sys.argv[2]))
    problems = []
    for k in keys:
        v = tr.get(k)
        if not isinstance(v, str) or not v.strip():
            problems.append(("missing", k)); continue
        if sorted(SPEC.findall(k)) != sorted(SPEC.findall(v)):
            problems.append(("specifiers", k, v)); continue
        if k.count("\n") != v.count("\n"):
            problems.append(("line breaks", k, v)); continue
        if "Nourlo" in k and "Nourlo" not in v:
            problems.append(("Nourlo", k, v))
    extra = [k for k in tr if k not in set(keys)]
    for p in problems[:40]:
        print(" | ".join(x.replace("\n", "\\n")[:90] for x in p))
    print(f"{len(keys)} keys, {len(problems)} problems, {len(extra)} extra keys")
    sys.exit(1 if problems else 0)

if __name__ == "__main__":
    main()
