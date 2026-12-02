#!/usr/bin/env python3
"""App Store search results asset (3840 x 2560 and 1920 x 1280): the same world as the header
(soft cream-to-pink, the mascot, "nourlo" in Fredoka) laid out for a small card. The name and
the mascot sit on the left at a size that reads in search results; three app screens, larger
than in the header, fill the right.

    python3 scripts/make-store-search.py ~/Desktop/nourlo-store-screenshots/new-2-dec
"""
import importlib.util
import os
import sys

from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("header", os.path.join(HERE, "make-store-header.py"))
H = importlib.util.module_from_spec(spec)
spec.loader.exec_module(H)

SCREENS = ["store-3-meals", "store-1-home", "store-6-train"]   # back left, front, back right
LINES = ["Meals, groceries and", "workouts in one app"]


def make(base, W, Ht, out):
    canvas = Image.new("RGB", (W, Ht))
    d = ImageDraw.Draw(canvas)
    for y in range(Ht):
        t = y / (Ht - 1)
        d.line([(0, y), (W, y)], fill=tuple(round(a + (b - a) * t) for a, b in zip(H.TOP, H.BOTTOM)))

    # Three phones on the right: the middle one in front and a little larger.
    ph = round(Ht * 0.86)
    shots = [Image.open(os.path.join(base, "iphone-6.9", s + ".png")).convert("RGB") for s in SCREENS]
    back = [H.phone(shots[0], round(ph * 0.9)), H.phone(shots[2], round(ph * 0.9))]
    front = H.phone(shots[1], ph)
    cx = W * 0.70
    spots = [(round(cx - front.width * 0.95), round(Ht * 0.12)), (round(cx - front.width * 0.05), round(Ht * 0.12))]
    fx, fy = round(cx - front.width / 2), round(Ht * 0.07)
    shadow = Image.new("L", (W, Ht), 0)
    sd = ImageDraw.Draw(shadow)
    for img, (x, y) in zip(back, spots):
        sd.rounded_rectangle([x, y + round(Ht * 0.02), x + img.width, y + img.height], radius=round(img.width * 0.16), fill=70)
    sd.rounded_rectangle([fx, fy + round(Ht * 0.025), fx + front.width, fy + front.height], radius=round(front.width * 0.16), fill=95)
    shadow = shadow.filter(ImageFilter.GaussianBlur(round(Ht * 0.03)))
    canvas.paste(Image.new("RGB", (W, Ht), (120, 70, 90)), (0, 0), shadow)
    for img, (x, y) in zip(back, spots):
        canvas.paste(img, (x, y), img)
    canvas.paste(front, (fx, fy), front)

    # The left column: mascot, name, two short lines, centred in the column.
    col_left, col_right = W * 0.05, W * 0.40
    col_w = col_right - col_left
    mascot = Image.open(H.MASCOT).convert("RGBA")
    scale = Ht * 0.34 / max(mascot.size)
    mascot = mascot.resize((round(mascot.width * scale), round(mascot.height * scale)), Image.LANCZOS)
    title = H.font(round(Ht * 0.17), "Title")
    tag = H.font(round(Ht * 0.052), "Regular")
    title_h = title.getbbox(H.TITLE)[3]
    line_h = round(tag.size * 1.28)
    block = mascot.height + round(Ht * 0.01) + title_h + round(Ht * 0.04) + len(LINES) * line_h
    y = (Ht - block) / 2
    mid = col_left + col_w / 2
    canvas.paste(mascot, (round(mid - mascot.width / 2), round(y)), mascot)
    y += mascot.height + round(Ht * 0.01)
    d.text((mid - d.textlength(H.TITLE, font=title) / 2, y), H.TITLE, font=title, fill=H.INK)
    y += title_h + round(Ht * 0.04)
    for line in LINES:
        d.text((mid - d.textlength(line, font=tag) / 2, y), line, font=tag, fill=H.SUB)
        y += line_h
    canvas.save(out, "PNG", optimize=True)
    print(os.path.basename(out), "%d x %d" % canvas.size)


def main():
    base = os.path.expanduser(sys.argv[1] if len(sys.argv) > 1 else "~/Desktop/nourlo-store-screenshots")
    out_dir = os.path.join(base, "final")
    os.makedirs(out_dir, exist_ok=True)
    for W, Ht in ((3840, 2560), (1920, 1280)):
        make(base, W, Ht, os.path.join(out_dir, "search-%dx%d.png" % (W, Ht)))


if __name__ == "__main__":
    main()
