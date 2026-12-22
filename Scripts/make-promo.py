#!/usr/bin/env python3
"""Cuts the promo recording into adverts: 1920x1080 and 1080x1920.

Called by capture-promo.sh. Needs Pillow, ffmpeg and Chrome (which sets the
titles in the website's own fonts).

Usage: make-promo.py <capture dir> <music file> <output dir> wide|vertical [full|approve]

`approve` stops once the agent is back at work: a short clip about that alone.
"""
import math
import os
import re
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
WORK, MUSIC, OUT = Path(sys.argv[1]), sys.argv[2], Path(sys.argv[3])
CHROME = os.environ.get("CHROME", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
NAME = sys.argv[5] if len(sys.argv) > 5 else "full"
GROUND = (198, 13, 23)  # the red the demo stage and the website stand on
FPS, CUT = 30, {"full": 16.0, "approve": 8.4}[NAME]
LENGTH = CUT + 4
HIT = 16.0  # the final hit in the music, which lands on the closing card

# Times follow DemoScript.promo.
TITLES = [
    (0.0, "Claude is<br>waiting for you."),
    (2.4, "Read the command.<br>Answer right here."),
    (6.0, "And it gets<br>back to work."),
    (8.4, "See what is left<br>of every limit."),
    (11.4, "Clock, music, files.<br>Same place."),
]
# Pointer: time, position on the 860x352 stage; a click lands at each * time.
POINTER = [
    (0.9, 600, 330), (2.2, 452, 18), (2.4, 452, 18, "*"), (3.2, 470, 120), (4.6, 470, 120), (5.7, 402, 204),
    (6.0, 402, 204, "*"), (7.3, 402, 214), (8.2, 364, 239), (8.4, 364, 239, "*"), (10.2, 330, 200),
    (11.2, 173, 239), (11.4, 173, 239, "*"), (12.2, 173, 239), (12.8, 505, 239), (13.0, 505, 239, "*"),
    (13.4, 505, 239), (14.0, 312, 239), (14.2, 312, 239, "*"), (14.9, 312, 239), (15.5, 640, 330), (15.6, 640, 330, "*"),
]
# Camera: time, left, top, width in stage points. The wide cut only leans in on
# the folded notch; the tall one stays close and pans.
WIDE = [(0.0, 215, 0, 430), (2.3, 215, 0, 430), (3.0, 0, 0, 860)]
TALL = [
    (0.0, 215, 0, 430), (2.3, 215, 0, 430), (3.0, 125, 0, 520), (6.2, 125, 0, 520),
    (6.8, 75, 0, 520), (7.2, 75, 0, 520), (8.1, 265, 0, 520), (8.4, 265, 0, 520), (8.8, 75, 0, 520), (9.4, 75, 0, 520),
    (10.4, 268, 0, 520), (10.7, 268, 0, 520), (11.2, 75, 0, 520), (11.7, 75, 0, 520), (12.7, 268, 0, 520),
    (13.3, 268, 0, 520), (13.9, 190, 0, 520),
]


def ease(x):
    x = max(0.0, min(1.0, x))
    return x * x * (3 - 2 * x)


def track(keys, t):
    if t <= keys[0][0]:
        return keys[0][1:4]
    for a, b in zip(keys, keys[1:]):
        if t < b[0]:
            k = ease((t - a[0]) / (b[0] - a[0]))
            return tuple(p + (q - p) * k for p, q in zip(a[1:4], b[1:4]) if not isinstance(p, str))
    return keys[-1][1:4]


def chrome(html, size, name):
    page, shot = WORK / (name + ".html"), WORK / (name + ".png")
    fonts = (ROOT / "site/fonts").as_uri()
    page.write_text(f"""<!doctype html><meta charset=utf-8><style>
@font-face{{font-family:M;src:url({fonts}/martian-mono-latin-wght-normal.woff2);font-weight:100 800}}
@font-face{{font-family:G;src:url({fonts}/geologica-latin-wght-normal.woff2);font-weight:100 900}}
*{{margin:0;box-sizing:border-box}}body{{color:#f4f4f5;font-family:G;width:{size[0]}px}}
.t{{font:700 1px/1.1 M;letter-spacing:-.05em;display:flex;align-items:center;justify-content:center;text-align:center;overflow:hidden}}
</style>{html}""")
    subprocess.run([CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--allow-file-access-from-files",
                    "--default-background-color=00000000", f"--window-size={size[0]},{size[1]}",
                    "--virtual-time-budget=1500", f"--screenshot={shot}", page.as_uri()],
                   check=True, stderr=subprocess.DEVNULL, stdout=subprocess.DEVNULL, timeout=60)
    return Image.open(shot).convert("RGBA")


def pointer_image():
    big = Image.new("RGBA", (240, 320))
    shape = [(20, 14), (20, 236), (72, 188), (106, 268), (146, 250), (112, 172), (184, 172)]
    draw = ImageDraw.Draw(big)
    draw.polygon(shape, fill="black")
    draw.line(shape + shape[:2], fill="white", width=14, joint="curve")
    return big.resize((48, 64), Image.LANCZOS)


def frames():
    """Capture frame for each video frame, by the recorded durations."""
    listing = (WORK / "promo.ffconcat").read_text()
    files = re.findall(r"file '(.+?)'\nduration ([\d.]+)", listing)
    starts, clock = [], 0.0
    for name, duration in files:
        starts.append((clock, name))
        clock += float(duration)
    index = 0
    for n in range(int(CUT * FPS)):
        while index + 1 < len(starts) and starts[index + 1][0] <= n / FPS + 1e-3:
            index += 1
        yield n / FPS, WORK / starts[index][1]


def fade_mask(size, start):
    mask = Image.new("L", (1, size[1]))
    for y in range(size[1]):
        mask.putpixel((0, y), int(255 * (1 - ease((y - start) / (size[1] - start)))))
    return mask.resize(size)


def render(vertical):
    W, H = (1080, 1920) if vertical else (1920, 1080)
    name = "vertical" if vertical else "wide"
    band = (1080, 620) if vertical else (1920, 786)
    at = (0, 760) if vertical else (0, 0)
    slot = (1080, 420) if vertical else (1920, 400)
    slot_y = 320 if vertical else 640
    size = 72 if vertical else 92
    rows = chrome("".join(f'<div class=t style="height:{slot[1]}px;font-size:{size}px">{text}</div>' for _, text in TITLES),
                  (W, slot[1] * len(TITLES)), "titles-" + name)
    titles = [(t, rows.crop((0, i * slot[1], W, (i + 1) * slot[1]))) for i, (t, _) in enumerate(TITLES)]
    media = (ROOT / "site/media").as_uri()
    eye = (ROOT / "docs/assets/src/eye.svg").as_uri()
    icon, big, small = (760, 150, 44) if vertical else (560, 150, 40)
    card = chrome(f"""<div style="height:{H}px;background:#c60d17;position:relative;display:flex;flex-direction:column;align-items:center;
justify-content:center;gap:34px;text-align:center">
<i style="position:absolute;top:0;width:{W * (.4 if vertical else .2):.0f}px;height:{H * (.03 if vertical else .055):.0f}px;background:#000;border-radius:0 0 26px 26px"></i>
<img src="{eye}" width={icon}><div style="font:700 {big}px/1 M;letter-spacing:-.06em">VoidBar</div>
<div style="font-size:{small}px;color:#fff">Free and open source for your Mac</div>
<div style="font:600 {small * .78:.0f}px M;letter-spacing:-.03em;color:#fff;background:#0e0204;padding:.8em 1.2em;border-radius:.7em">
github.com/xand0dev/VoidBar</div></div>""", (W, H), "card-" + name).convert("RGB")
    brand = chrome(f"""<div style="display:flex;align-items:center;justify-content:center;gap:20px;height:120px">
<img src="{media}/icon-small.png" width=84><div style="font:700 46px M;letter-spacing:-.05em">VoidBar</div></div>""", (W, 120), "brand")
    arrow = pointer_image()
    mask = fade_mask(band, band[1] * (.88 if vertical else .76))

    OUT.mkdir(parents=True, exist_ok=True)
    target = OUT / f"voidbar-{NAME}-{name}-{W}x{H}.mp4"
    encoder = subprocess.Popen(
        ["ffmpeg", "-nostdin", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS), "-i", "-",
         "-ss", str(HIT - CUT), "-i", MUSIC, "-map", "0:v", "-map", "1:a", "-t", str(LENGTH), "-c:v", "libx264", "-preset", "fast", "-crf", "17",
         "-pix_fmt", "yuv420p", "-color_primaries", "bt709", "-color_trc", "bt709", "-colorspace", "bt709",
         "-c:a", "aac", "-b:a", "192k", "-af", f"volume=4dB,alimiter=limit=0.79:level=false,afade=t=in:d=0.05,afade=t=out:st={LENGTH - 1.2}:d=1.2", "-movflags", "+faststart", str(target)],
        stdin=subprocess.PIPE)
    frame = None
    for t, path in frames():
        shot = Image.open(path).convert("RGB")
        left, top, width = track(TALL if vertical else WIDE, t)
        scale = band[0] / width
        unit = shot.width / 860
        box = (left * unit, top * unit, (left + width) * unit, (top + band[1] / scale) * unit)
        if box[3] > shot.height:
            taller = Image.new("RGB", (shot.width, math.ceil(box[3])), shot.getpixel((4, shot.height - 4)))
            taller.paste(shot, (0, 0))
            shot = taller
        view = shot.resize(band, Image.LANCZOS, box=box)
        x, y = track(POINTER, t)[:2]
        clicked = min((abs(t - key[0]) for key in POINTER if len(key) > 3), default=9)
        if t > 0.9:
            press = 1 - .16 * max(0, 1 - clicked / .13)
            px, py = (x - left) * scale, (y - top) * scale
            cursor = arrow.resize((round(48 * press), round(64 * press)), Image.LANCZOS)
            view.paste(cursor, (round(px - 4), round(py - 3)), cursor)
        frame = Image.new("RGB", (W, H), GROUND)
        frame.paste(view, at, mask)
        for i, (start, title) in enumerate(titles):
            end = titles[i + 1][0] if i + 1 < len(titles) else CUT
            if start <= t < end:
                # On screen from the first frame; later titles slide in.
                k = 1 if start == 0 else ease((t - start) / .28)
                alpha = title.getchannel("A").point(lambda v, k=k: int(v * k))
                frame.paste(title.convert("RGB"), (0, slot_y + round(26 * (1 - k))), alpha)
        if vertical:
            frame.paste(brand, (0, 1500), brand)
        if abs(t - 5) < .5 / FPS:
            frame.save(OUT / f"voidbar-{NAME}-{name}-cover.png")
        encoder.stdin.write(frame.tobytes())
    for n in range(int((LENGTH - CUT) * FPS)):
        k = ease(n / 10)
        encoder.stdin.write((Image.blend(frame, card, k) if k < 1 else card).tobytes())
    encoder.stdin.close()
    if encoder.wait():
        sys.exit("ffmpeg failed")
    print(target.name)


render(sys.argv[4] == "vertical")
