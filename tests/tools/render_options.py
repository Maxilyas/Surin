#!/usr/bin/env python3
"""Draws scenes of the options window as images, without the game.

Usage: python3 tests/tools/render_options.py OUT_DIR [scene ...]
       (scenes: welcome welcome-new welcome-combat off far hud util order items tiles combo energy stealth look more)

Needs Pillow and lua5.1. It is a check of the layout (places, overlaps, texts
too long), close to the game but not the game: the font is only similar.
SURIN_ICONS can name a folder of pictures called <spell or item id>.png, or by the
name of the file for the game's other pictures; the other icons are plain squares.
SURIN_LOCALE=enUS draws in English.
"""
import hashlib
import json
import os
import subprocess
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
ICONS = os.environ.get("SURIN_ICONS", "")
SCALE = 2
FONTS = ["/usr/share/fonts/truetype/liberation/LiberationSansNarrow-Regular.ttf",
         "/usr/share/fonts/truetype/liberation2/LiberationSansNarrow-Regular.ttf",
         "/usr/share/fonts/truetype/dejavu/DejaVuSansCondensed.ttf",
         "/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf"]
FONT = next((f for f in FONTS if os.path.exists(f)), None)
fonts, media = {}, {}


def font(size):
    size = max(6, round(size))
    if size not in fonts:
        fonts[size] = ImageFont.truetype(FONT, size) if FONT else ImageFont.load_default()
    return fonts[size]


def texture(name):
    if name in media:
        return media[name]
    image = None
    if "\\Media\\" in name:
        image = Image.open(os.path.join(ROOT, "Media", name.split("\\")[-1] + ".tga")).convert("RGBA")
    elif ":" in name:
        path = os.path.join(ICONS, name.split(":")[1] + ".png")
        if ICONS and os.path.exists(path):
            image = Image.open(path).convert("RGBA")
        else:
            h = hashlib.md5(name.encode()).digest()
            image = Image.new("RGBA", (64, 64), (60 + h[0] // 2, 50 + h[1] // 2, 60 + h[2] // 2, 255))
    elif "QuestionMark" in name:
        image = Image.new("RGBA", (64, 64), (120, 60, 60, 255))
    else:                                       # one of the game's own pictures, by its name
        path = os.path.join(ICONS, name.split("\\")[-1].lower() + ".png")
        if ICONS and os.path.exists(path):
            image = Image.open(path).convert("RGBA")
    media[name] = image
    return image


def lines_of(text, face, width, wrap):
    if not wrap or width <= 0:
        return [text]
    lines, current = [], ""
    for word in text.split(" "):
        trial = (current + " " + word) if current else word
        if current and face.getlength(trial) > width + 2:
            lines.append(current)
            current = word
        else:
            current = trial
    return lines + [current]


def draw(scene, target):
    env = dict(os.environ)
    out = subprocess.run(["lua5.1", os.path.join(HERE, "render_options.lua"), os.path.dirname(HERE), ROOT, scene],
                         capture_output=True, text=True, env=env)
    if out.stderr.strip():
        print(scene + ":", out.stderr.strip()[:1500])
    data = json.loads(out.stdout)
    left, bottom, width, height = data["window"]
    margin = 16
    size = (int((width + 2 * margin) * SCALE), int((height + 2 * margin) * SCALE))
    canvas = Image.new("RGBA", size, (92, 74, 58, 255))
    for p in data["pieces"]:
        if "line" in p:                        # drawn four times as large, for soft edges
            x1, y1, x2, y2, thick = p["line"]
            ends = [((x - left + margin) * SCALE * 4, (bottom + height - y + margin) * SCALE * 4) for x, y in ((x1, y1), (x2, y2))]
            x, y = min(ends[0][0], ends[1][0]) // 4 - 8, min(ends[0][1], ends[1][1]) // 4 - 8
            side = int(max(abs(ends[0][0] - ends[1][0]), abs(ends[0][1] - ends[1][1])) // 4 + 16)
            layer = Image.new("L", (side * 4, side * 4), 0)
            ImageDraw.Draw(layer).line([(a - x * 4, b - y * 4) for a, b in ends], fill=round(255 * p["alpha"]), width=round(thick * SCALE * 4))
            color = tuple(round(c * 255) for c in p["color"][:3])
            canvas.paste(Image.new("RGBA", (side, side), color + (255,)), (int(x), int(y)), layer.resize((side, side), Image.BOX))
            continue
        x0 = (p["x"] - left + margin) * SCALE
        y0 = (bottom + height - p["y"] - p["h"] + margin) * SCALE
        w, h = p["w"] * SCALE, p["h"] * SCALE
        color = (p["color"] + [1])[:4]
        alpha = p["alpha"] * (color[3] if color[3] is not None else 1)
        rgb = tuple(max(0, min(255, round(c * 255))) for c in color[:3])
        layer = Image.new("RGBA", size, (0, 0, 0, 0))
        if p["text"] is not None:
            if not p["text"]:
                continue
            face = font(p["size"] * p["scale"] * SCALE)
            lines = lines_of(p["text"], face, w, p["wrap"])
            step = p["size"] * p["scale"] * SCALE * 1.22
            pen = ImageDraw.Draw(layer)
            y = y0 + (h - step * len(lines)) / 2 + p["size"] * p["scale"] * SCALE * 0.07
            for line in lines:
                length = face.getlength(line)
                if not p["wrap"] and p["fixed"] and length > w + 2:
                    while line and face.getlength(line + "...") > w:
                        line = line[:-1]
                    line += "..."
                    length = face.getlength(line)
                x = x0 if p["justify"] == "LEFT" else (x0 + w - length if p["justify"] == "RIGHT" else x0 + (w - length) / 2)
                pen.text((x, y), line, font=face, fill=rgb + (round(255 * alpha),),
                         stroke_width=2 if p["outline"] else 0, stroke_fill=(0, 0, 0, round(255 * alpha)))
                y += step
        else:
            if w <= 0 or h <= 0:
                continue
            box = (round(x0), round(y0), max(round(x0) + 1, round(x0 + w)), max(round(y0) + 1, round(y0 + h)))
            name = p["texture"]
            image = None if name == "flat" or "WHITE8x8" in name else texture(name)
            if name and name != "flat" and "WHITE8x8" not in name and image is None:
                continue
            if not name:
                continue
            if image is None:
                part = Image.new("RGBA", (box[2] - box[0], box[3] - box[1]), rgb + (round(255 * alpha),))
            else:
                c, (iw, ih) = p["coord"], image.size
                part = image.crop((round(c[0] * iw), round(c[2] * ih), max(round(c[0] * iw) + 1, round(c[1] * iw)),
                                   max(round(c[2] * ih) + 1, round(c[3] * ih))))
                part = part.resize((box[2] - box[0], box[3] - box[1]), Image.BILINEAR)
                if p["gray"]:
                    part = Image.merge("RGBA", (part.convert("L"),) * 3 + (part.getchannel("A"),))
                tint = Image.new("RGBA", part.size, rgb + (round(255 * alpha),))
                part = ImageChops.multiply(part, tint)
            layer.paste(part, box[:2])
        if p["clip"]:
            cx, cy, cw, ch = p["clip"]
            mask = Image.new("L", size, 0)
            ImageDraw.Draw(mask).rectangle(((cx - left + margin) * SCALE, (bottom + height - cy - ch + margin) * SCALE,
                                            (cx + cw - left + margin) * SCALE, (bottom + height - cy + margin) * SCALE), fill=255)
            layer.putalpha(ImageChops.multiply(layer.getchannel("A"), mask))
        canvas = Image.alpha_composite(canvas, layer)
    canvas.convert("RGB").save(target)


if __name__ == "__main__":
    folder = sys.argv[1]
    os.makedirs(folder, exist_ok=True)
    for name in sys.argv[2:] or "welcome welcome-new welcome-combat off far hud util order items tiles combo energy stealth look more".split():
        draw(name, os.path.join(folder, name + ".png"))
        print(name)
