#!/usr/bin/env python3
"""Makes the images of the CurseForge description and the gallery again.

Usage: python3 publication/source/build.py      (needs Pillow, and Node with Playwright)

captures/   hero, al1c, al2c, lookc, models, move: parts of the game's screen,
            framed so that no player's name shows.
            win, icons, adding, look: the settings window, drawn without the game:
              SURIN_LOCALE=enUS SURIN_ICONS=<icons> python3 tests/tools/render_options.py OUT page-util page-over page-add page-look
            pvp-hud: SURIN_ICONS=<icons> python3 publication/source/film.py --pvp FILE
desc.html   images 840 px wide      -> ../images/
page.html   gallery, 1920 x 1080    -> ../gallery/
film.py     the animation           -> ../images/combat.gif
"""
import os
import subprocess
import tempfile

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.dirname(HERE)
DESC = ["top", "alerts", "look", "pvp", "builds"]
GALLERY = {"hero": "01-surin-hud", "alerts": "02-alerts", "pvp": "03-pvp", "models": "04-models", "click": "05-click-your-hud",
           "icons": "06-icons", "move": "07-rows-anywhere", "look": "08-size-and-colours"}
SHOOT = """
const {chromium} = require('playwright');
const [page, width, height, out, ...ids] = process.argv.slice(1);
(async () => {
  const browser = await chromium.launch();
  const p = await browser.newPage({viewport: {width: +width, height: +height}});
  await p.goto('file://' + page);
  await p.evaluate(() => document.fonts.ready);
  for (const id of ids) await p.locator('#' + id).screenshot({path: `${out}/${id}.png`});
  await browser.close();
})();
"""


def shoot(name, size, folder, ids):
    subprocess.run(["node", "-e", SHOOT, os.path.join(HERE, name), str(size[0]), str(size[1]), folder, *ids], check=True)


def save(image, path, width):
    image = image.convert("RGB")
    if image.width != width:
        image = image.resize((width, round(image.height * width / image.width)), Image.LANCZOS)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    image.save(path, quality=90, optimize=True)
    print(os.path.relpath(path, OUT), image.size)


with tempfile.TemporaryDirectory() as work:
    shoot("desc.html", (1600, 2600), work, DESC)
    for key in DESC:
        save(Image.open(os.path.join(work, key + ".png")), os.path.join(OUT, "images", key + ".jpg"), 840)
    save(Image.open(os.path.join(HERE, "captures", "win.png")), os.path.join(OUT, "images", "click.jpg"), 840)
    shoot("page.html", (1920, 1080), work, list(GALLERY))
    for key, name in GALLERY.items():
        save(Image.open(os.path.join(work, key + ".png")), os.path.join(OUT, "gallery", name + ".jpg"), 1920)
