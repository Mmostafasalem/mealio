#!/usr/bin/env python3
"""Build the exercise pictures from RepDB's free tier (https://github.com/RepDB/exercise-dataset).

RepDB's licence (LICENSE-DATA.md) allows in-app use with the credit "Exercise data by RepDB
(repdb.co)", and resizing, cropping and recolouring; it forbids redistributing the data as a
dataset and any generative-AI use of the images. So this script uses plain image processing
only (colour thresholds, flood fills, blurs), and its output is an in-app asset pack, not a dataset.

For every frame (start and peak, or one "main" picture for a hold):
  - the pale backdrop becomes transparent: the part reaching in from the edges and any enclosed
    pocket of it (inside a bench frame, between an arm and the body); its colour is taken out of
    the edge pixels so no blue halo is left. The soft floor shadow becomes a neutral grey shadow.
  - the blue clothes become grey shading (the shorts darker than the top), and a separate mask
    says where they are, so the app tints them with the theme's accent at run time.
Both go into smartmarket/Resources/ExercisePictures.pack: "NXP1", a little-endian UInt32 index
length, the JSON index {exercise id: {frame: [offset, length, maskOffset, maskLength]}}, then the
WebP files.

  git clone --depth 1 https://github.com/RepDB/exercise-dataset /tmp/repdb-src/repo
  scripts/build-repdb-pictures.py /tmp/repdb-src/repo                 # writes the pack
  scripts/build-repdb-pictures.py /tmp/repdb-src/repo --preview DIR a b # before/after sheets

Needs numpy, opencv-python-headless and pillow.
"""
import io, json, struct, sys
from pathlib import Path
import numpy as np
import cv2
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "smartmarket" / "Resources" / "ExercisePictures.pack"
SIZE = 448          # under RepDB's 512; the How to card shows about 280 pt
QUALITY = 72

def hsv(rgb):
    h, s, v = cv2.split(cv2.cvtColor((rgb * 255).astype(np.uint8), cv2.COLOR_RGB2HSV_FULL).astype(np.float32))
    return h / 255, s / 255, v / 255

def chroma(rgb):
    return rgb / np.maximum(rgb.sum(-1, keepdims=True), 1e-4)

def backdrop(rgb):
    """Coverage of the backdrop (1 = backdrop) and of the floor shadow, and the backdrop colour."""
    n = rgb.shape[0]
    border = np.concatenate([rgb[:3].reshape(-1, 3), rgb[-3:].reshape(-1, 3), rgb[:, :3].reshape(-1, 3), rgb[:, -3:].reshape(-1, 3)])
    bg = np.median(border, 0)
    # The backdrop is a soft gradient: compare with a smooth estimate of it, not one colour.
    hue, s, v = hsv(rgb)
    dist = np.abs(chroma(rgb) - chroma(bg[None, None, :])).sum(-1)
    bright = v
    # Its brightness as a plane fitted to the border (the backdrop is a soft gradient).
    yy, xx = np.mgrid[0:n, 0:n] / n
    ring = np.zeros((n, n), bool); ring[:3] = ring[-3:] = True; ring[:, :3] = ring[:, -3:] = True
    A = np.c_[np.ones(ring.sum()), xx[ring], yy[ring]]
    coef = np.linalg.lstsq(A, v[ring], rcond=None)[0]
    local = coef[0] + coef[1] * xx + coef[2] * yy
    # Pale, slightly blue, as bright as the backdrop there. Light grey kit (a ball, a bench pad)
    # is near neutral, so the saturation floor keeps it.
    like = (dist < 0.035) & (s > 0.06) & (s < 0.36)
    clear = like & (bright > local - 0.05)
    # Reached from the edges...
    mask = clear.astype(np.uint8)
    count, lab, stats, _ = cv2.connectedComponentsWithStats(mask, connectivity=4)
    clothes = (hue > 0.52) & (hue < 0.72) & (s > 0.5) & (v > 0.12)
    edge = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) - {0}
    keep = np.zeros(count, bool)
    for k in range(1, count):
        if k in edge:
            keep[k] = True
        elif stats[k, cv2.CC_STAT_AREA] >= 25:
            # ...or an enclosed pocket of the same pale colour, unless it is a highlight on
            # the top: a pocket ringed mostly by the blue clothes is part of them.
            x, y, w, h = stats[k, :4]
            piece = lab[max(y - 3, 0):y + h + 3, max(x - 3, 0):x + w + 3] == k
            ring = cv2.dilate(piece.astype(np.uint8), np.ones((5, 5), np.uint8)).astype(bool) & ~piece
            around = clothes[max(y - 3, 0):y + h + 3, max(x - 3, 0):x + w + 3][ring]
            keep[k] = around.mean() < 0.5 if around.size else True
    back = keep[lab]
    # Floor shadow: a darker patch of the backdrop's own colour, touching it, in the lower part.
    near = cv2.dilate(back.astype(np.uint8), np.ones((5, 5), np.uint8)).astype(bool)
    rows = np.arange(n)[:, None] / n
    # (The shadow is the backdrop's blue, darker and more saturated; grey-blue metal is less saturated.)
    shade_like = (((dist < 0.05) & (s > 0.05)) | ((hue > 0.5) & (hue < 0.62) & (s > 0.2))) & (s < 0.45) & (bright <= local - 0.04) & (bright > local * 0.6) & (rows > 0.35)
    count2, lab2 = cv2.connectedComponents(shade_like.astype(np.uint8), connectivity=8)
    touching = set(np.unique(lab2[near & shade_like])) - {0}
    shadow = np.isin(lab2, list(touching)) if touching else np.zeros_like(back)
    return back, shadow, bg, local

def process(path):
    img = Image.open(path).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS)
    rgb = np.asarray(img).astype(np.float32) / 255
    back, shadow, bg, local = backdrop(rgb)
    # Soft edge: one pixel of blend, the backdrop's colour taken out of it.
    a = 1 - cv2.GaussianBlur(back.astype(np.float32), (0, 0), 0.7)
    a = np.where(back, 0, np.maximum(a, 0.0))
    fg = (rgb - bg[None, None, :] * (1 - a[..., None])) / np.maximum(a[..., None], 0.05)
    fg = np.clip(np.where(a[..., None] > 0.05, fg, rgb), 0, 1)
    # Shadow: neutral grey, as dark as it was.
    sh_alpha = np.clip((local - hsv(rgb)[2]) / np.maximum(local, 1e-3) * 1.6, 0, 0.45)
    sh_alpha = cv2.GaussianBlur(np.where(shadow, sh_alpha, 0).astype(np.float32), (0, 0), 1.0)
    a = np.where(shadow, sh_alpha, a)
    fg = np.where(shadow[..., None], 0.25, fg)
    # Clothes: saturated blue (top: bright, shorts: navy).
    h, s, v = hsv(fg)
    # (Blue mats are as blue but greyer, about 0.4 saturation; the clothes are 0.6 and up.)
    blue = (h > 0.52) & (h < 0.72) & (s > 0.5) & (v > 0.12) & (a > 0.5) & ~shadow
    blue = cv2.morphologyEx(blue.astype(np.uint8), cv2.MORPH_OPEN, np.ones((2, 2), np.uint8)).astype(bool)
    # A navy mat or floor patch is as blue as the shorts: leave out wide, flat pieces low in the picture.
    count, lab, stats, _ = cv2.connectedComponentsWithStats(blue.astype(np.uint8), connectivity=8)
    for k in range(1, count):
        x, y, w, h, area = stats[k]
        if w > 0.25 * SIZE and w > 3.2 * h and y + h > 0.6 * SIZE:
            blue[lab == k] = False
    top = blue & (v > 0.52)
    lum = 0.30 * fg[..., 0] + 0.59 * fg[..., 1] + 0.11 * fg[..., 2]
    grey = np.zeros_like(lum)
    if top.any():
        grey = np.where(top, np.clip(v / np.median(v[top]) * 0.96, 0, 1), grey)
    shorts = blue & ~top
    if shorts.any():
        grey = np.where(shorts, np.clip(v / max(np.median(v[top]) if top.any() else 0.8, 1e-3) * 0.96 * 1.0, 0, 1), grey)
        # Navy is about half as bright as the top: keep that, so the shorts come out a darker shade.
    m = cv2.GaussianBlur(blue.astype(np.float32), (0, 0), 0.6) * (a > 0.3)
    fg = fg * (1 - m[..., None]) + grey[..., None] * m[..., None]
    base = Image.fromarray((np.dstack([fg, a]) * 255).round().astype(np.uint8), "RGBA")
    mask = Image.fromarray((np.dstack([np.ones_like(m), np.ones_like(m), np.ones_like(m), m]) * 255).astype(np.uint8), "RGBA")
    return base, mask, blue

def webp(image, lossless=False):
    out = io.BytesIO()
    if lossless:
        image.save(out, "WEBP", lossless=True, quality=100, method=6)
    else:
        image.save(out, "WEBP", quality=QUALITY, method=6, alpha_quality=90)
    return out.getvalue()

def build(repo, ids=None):
    data = json.load(open(Path(repo) / "exercises.json"))["exercises"]
    index, blobs, offset = {}, [], 0
    for e in data:
        if ids and e["id"] not in ids: continue
        frames = {}
        for key, rel in e["images"]["flat"].items():
            base, mask, _ = process(Path(repo) / rel)
            b, mk = webp(base), webp(mask)
            frames[key] = [offset, len(b), offset + len(b), len(mk)]
            blobs += [b, mk]; offset += len(b) + len(mk)
        index[e["id"]] = frames
    head = json.dumps(index, separators=(",", ":")).encode()
    OUT.write_bytes(b"NXP1" + struct.pack("<I", len(head)) + head + b"".join(blobs))
    print(f"{OUT.name}: {len(index)} exercises, {OUT.stat().st_size / 1e6:.1f} MB")

def preview(repo, folder, ids, accent=(221, 140, 150), card=(255, 255, 255)):
    """Original | processed on the card, tinted with the accent, for each frame."""
    data = {e["id"]: e for e in json.load(open(Path(repo) / "exercises.json"))["exercises"]}
    folder = Path(folder); folder.mkdir(parents=True, exist_ok=True)
    tiles = []
    for i in ids:
        for key, rel in data[i]["images"]["flat"].items():
            orig = Image.open(Path(repo) / rel).convert("RGB").resize((256, 256))
            base, mask, _ = process(Path(repo) / rel)
            tiles.append((orig, compose(base, mask, accent, card).resize((256, 256), Image.LANCZOS)))
    sheet = Image.new("RGB", (4 * 256, ((len(tiles) + 1) // 2) * 256), "white")
    for k, (o, p) in enumerate(tiles):
        sheet.paste(o, ((k % 2) * 512, (k // 2) * 256)); sheet.paste(p, ((k % 2) * 512 + 256, (k // 2) * 256))
    sheet.save(folder / "preview.png")

def compose(base, mask, accent, card):
    """What the app draws: the base on the card, the accent multiplied over the clothes."""
    b = np.asarray(base).astype(np.float32) / 255
    m = np.asarray(mask.getchannel("A")).astype(np.float32)[..., None] / 255
    c = np.array(card, np.float32) / 255
    rgb = b[..., :3] * b[..., 3:] + c * (1 - b[..., 3:])
    acc = np.array(accent, np.float32) / 255
    rgb = rgb * (1 - m) + rgb * acc * m
    return Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8))

if __name__ == "__main__":
    if len(sys.argv) < 2: sys.exit(__doc__)
    if len(sys.argv) > 3 and sys.argv[2] == "--preview": preview(sys.argv[1], sys.argv[3], sys.argv[4:])
    else: build(sys.argv[1])
