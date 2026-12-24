#!/usr/bin/env python3
"""Makes the animation of the description: ../images/combat.gif.

Usage: SURIN_ICONS=<folder of icons> python3 publication/source/film.py
       SURIN_ICONS=... python3 publication/source/film.py --pvp FILE

"Try the real HUD" played from beginning to end by the addon itself, on the
simulated game of the tests, and drawn picture by picture: no player's name,
nothing to record. SURIN_ICONS holds the game's icons, <spell or item id>.png, and
portrait.png for the focus.
Needs Pillow, lua5.1 and ffmpeg.
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
from concurrent.futures import ProcessPoolExecutor

from PIL import Image, ImageChops, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(ROOT, "tests", "tools"))
import render_options as tool  # noqa: E402

FACE = os.path.join(HERE, "fonts", "barlow-condensed-latin-600-normal.woff2")
TARGET = os.path.join(os.path.dirname(HERE), "images", "combat.gif")
WIDTH, SCALE, FPS = 800, 2.15, 20
FOOT, GROUND, BAR = 68, (34, 25, 18, 255), (18, 21, 26, 255)
LIMIT = 2 * 1000 * 1000
# From this second on: what to look at.
WORDS = [(0, "Stealthed: your openers"), (2.5, "Energy, points, effects: all live"), (5.4, "They cast: Kick lights up"),
         (8.0, "Your focus casts too"), (11.0, "Your Sap, your Blind, their time left"), (14.0, "Grey: nothing can stop that one"),
         (17.0, "Every cooldown at a glance"), (20.5, "Between fights: what is missing")]


def blend(canvas, image, x, y):
    left, top = max(0, -x), max(0, -y)
    if left < image.width and top < image.height and x < canvas.width and y < canvas.height:
        canvas.alpha_composite(image, (max(0, x), max(0, y)), (left, top))


def sweep(w, h, share, reverse):
    """The dark part of a cooldown: what is left, or what is gone when reversed."""
    big = Image.new("L", (w * 2, h * 2), 0)
    box, turn = (-w * 2, -h * 2, w * 4, h * 4), share * 360 - 90
    ImageDraw.Draw(big).pieslice(box, -90 if reverse else turn, turn if reverse else 270, fill=184)
    image = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    image.putalpha(big.resize((w, h), Image.BILINEAR))
    return image


def picture(job):
    number, line, folder = job
    data = json.loads(line)
    left, bottom, width, height = data["window"]
    canvas = Image.new("RGBA", (WIDTH, round(height * SCALE) + FOOT), GROUND)
    shift = (WIDTH - width * SCALE) / 2
    for p in data["pieces"]:
        x, y = shift + (p["x"] - left) * SCALE, (bottom + height - p["y"] - p["h"]) * SCALE
        w, h = p["w"] * SCALE, p["h"] * SCALE
        color = (p["color"] + [1])[:4]
        alpha = p["alpha"] * (color[3] if color[3] is not None else 1)
        rgb = tuple(max(0, min(255, round(c * 255))) for c in color[:3])
        if alpha <= 0.01:
            continue
        if "sweep" in p:
            if w >= 2 and h >= 2:
                blend(canvas, sweep(round(w), round(h), p["sweep"], p["reverse"]), round(x), round(y))
            continue
        if p["text"] is not None:
            if not p["text"]:
                continue
            face = tool.font(p["size"] * p["scale"] * SCALE)
            length, size = face.getlength(p["text"]), p["size"] * p["scale"] * SCALE
            tx = x if p["justify"] == "LEFT" else x + w - length if p["justify"] == "RIGHT" else x + (w - length) / 2
            layer = Image.new("RGBA", (round(length) + 8, round(size * 1.5) + 6), (0, 0, 0, 0))
            ImageDraw.Draw(layer).text((4, 3), p["text"], font=face, fill=rgb + (round(255 * alpha),),
                                       stroke_width=max(2, round(SCALE)) if p["outline"] and SCALE > 3 else 2 if p["outline"] else 0, stroke_fill=(0, 0, 0, round(255 * alpha)))
            blend(canvas, layer, round(tx) - 4, round(y + (h - size * 1.22) / 2 + size * 0.07) - 3)
            continue
        name = p["texture"]
        if w <= 0 or h <= 0 or not name:
            continue
        box = (round(x), round(y), max(round(x) + 1, round(x + w)), max(round(y) + 1, round(y + h)))
        flat = name == "flat" or "WHITE8x8" in name
        image = None if flat else tool.texture(name)
        if flat:
            part = Image.new("RGBA", (box[2] - box[0], box[3] - box[1]), rgb + (round(255 * alpha),))
        elif image is None:
            continue
        else:
            c, (iw, ih) = p["coord"], image.size
            part = image.crop((round(c[0] * iw), round(c[2] * ih), max(round(c[0] * iw) + 1, round(c[1] * iw)), max(round(c[2] * ih) + 1, round(c[3] * ih))))
            part = part.resize((box[2] - box[0], box[3] - box[1]), Image.LANCZOS)
            if p["gray"]:
                part = Image.merge("RGBA", (part.convert("L"),) * 3 + (part.getchannel("A"),))
            part = ImageChops.multiply(part, Image.new("RGBA", part.size, rgb + (round(255 * alpha),)))
        blend(canvas, part, box[0], box[1])
    if not FOOT:
        canvas.convert("RGB").save(os.path.join(folder, "%04d.png" % number))
        return
    pen = ImageDraw.Draw(canvas)
    pen.rectangle((0, canvas.height - FOOT, WIDTH, canvas.height), fill=BAR)
    face = ImageFont.truetype(FACE, 36)
    words = [text for start, text in WORDS if number / FPS >= start][-1]
    pen.text((22, canvas.height - FOOT + 11), words, font=face, fill=(236, 238, 242, 255))
    pen.text((WIDTH - 22 - face.getlength("Surin"), canvas.height - FOOT + 11), "Surin", font=face, fill=(158, 235, 66, 255))
    canvas.convert("RGB").save(os.path.join(folder, "%04d.png" % number))


def play(scene="film"):
    env = dict(os.environ, SURIN_LOCALE="enUS")
    out = subprocess.run(["lua5.1", os.path.join(ROOT, "tests", "tools", "render_options.lua"), os.path.join(ROOT, "tests"), ROOT, scene],
                         capture_output=True, text=True, env=env, check=True)
    if out.stderr.strip():
        print(out.stderr.strip()[:1000])
    return out.stdout.splitlines()


def still(scene, target):
    """One picture, twice as large and without the words."""
    global WIDTH, SCALE, FOOT
    lines = play(scene)
    width = json.loads(lines[0])["window"][2]
    SCALE, FOOT = 4, 0
    WIDTH = round(width * SCALE)
    folder = tempfile.mkdtemp()
    picture((0, lines[0], folder))
    shutil.move(os.path.join(folder, "0000.png"), target)
    shutil.rmtree(folder)


def main():
    if sys.argv[1:2] == ["--pvp"]:
        return still("film-pvp", sys.argv[2])
    lines = play()
    folder = tempfile.mkdtemp()
    with ProcessPoolExecutor() as pool:
        list(pool.map(picture, [(i, line, folder) for i, line in enumerate(lines)], chunksize=8))
    if len(sys.argv) > 1:                       # keep the pictures there, to look at them
        shutil.copytree(folder, sys.argv[1], dirs_exist_ok=True)
    for colors in (128, 96, 64, 48):
        chain = "split[a][b];[a]palettegen=max_colors=%d:stats_mode=full[p];[b][p]paletteuse=dither=none:diff_mode=rectangle" % colors
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-framerate", str(FPS), "-i", os.path.join(folder, "%04d.png"),
                        "-filter_complex", chain, "-loop", "0", TARGET], check=True)
        size = os.path.getsize(TARGET)
        print(len(lines), "pictures,", colors, "colours,", round(size / 1e6, 2), "MB")
        if size < LIMIT:
            break
    shutil.rmtree(folder)


if __name__ == "__main__":
    main()
