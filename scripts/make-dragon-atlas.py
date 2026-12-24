#!/usr/bin/env python3
"""Builds the mascot's sprite atlases (Resources/Dragon) from the dragon of "Knight, Princess and Dragon 2" by
akylrum (CC0 1.0), recoloured blue.

The originals are not in the repo. Download KnightPrincessAndDragon2.zip (60 MB, free) from
https://akylrum.itch.io/kdp2, unzip it, then:

    python3 scripts/make-dragon-atlas.py "<folder>/MaximumBounds/Dragon"

Needs Pillow. Every animation is cut to the same box (so the dragon stands on the same spot in all of them),
scaled to 2x the largest size it is shown at (48 pt), recoloured (red scales to blue, the brown bracers to steel;
eyes, horns, belly and claws keep their colour) and packed into one grid per animation. The hops of "alert" and
"sleep" are lowered to fit the box. "done" and "flourish" are wider than the rest: the punch reaches out on the
right. dragon.json describes the grids.
"""
import json
import os
import sys

from PIL import Image, ImageChops

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Resources", "Dragon")
# One box around the dragon (source pixels of the 521 x 364 frames), measured over the frames that are used.
LEFT, TOP, RIGHT, BOTTOM = 0, 68, 330, 328
WIDE_RIGHT = 466  # the punch of the two attacks
HEIGHT = 96  # pixels: 2x the tallest the dragon is shown (48 pt)
# name: (source animation, fps, loops, wide)
ANIMATIONS = {
    "idle": ("Idle", 24, True, False),
    "working": ("Walk", 24, True, False),
    "alert": ("Jump", 24, True, False),       # hops for your attention
    "done": ("Attack2", 20, False, True),     # lunges and punches the air, once
    "flourish": ("Attack", 20, False, True),  # a jab now and then while idle
    "sleep": ("Die", 24, False, False),       # flops over and lies there; played backwards to wake
}
# Pillow's HSV hues run 0-255. Reds sit at the two ends; the bracers are orange-brown.
RED = lambda h: h >= 235 or h <= 14
BROWN = lambda h: 15 <= h <= 42
BLUE_HUE, BLUE_SAT = 150, 0.82    # about 212 degrees: a clear, slightly soft blue
STEEL_HUE, STEEL_SAT = 155, 0.38  # the bracers: a greyed navy
BLUE_GAIN = 1.06                  # blue reads darker than red at the same value


def mask(channel, test):
    return channel.point([255 if test(i) else 0 for i in range(256)])


def recolour(image):
    alpha = image.getchannel("A")
    h, s, v = image.convert("RGB").convert("HSV").split()
    saturated = s.point([255 if i > 70 else 0 for i in range(256)])
    red = ImageChops.multiply(mask(h, RED), saturated)
    brown = ImageChops.multiply(mask(h, BROWN), saturated)
    h = Image.composite(h.point(lambda _: BLUE_HUE), h, red)
    h = Image.composite(h.point(lambda _: STEEL_HUE), h, brown)
    s = Image.composite(s.point(lambda i: int(i * BLUE_SAT)), s, red)
    s = Image.composite(s.point(lambda i: int(i * STEEL_SAT)), s, brown)
    v = Image.composite(v.point(lambda i: min(255, int(i * BLUE_GAIN))), v, red)
    out = Image.merge("HSV", (h, s, v)).convert("RGB").convert("RGBA")
    out.putalpha(alpha)
    return out


def frames_of(source, animation):
    names = sorted(f for f in os.listdir(source) if f.startswith(f"Dragon-{animation}_") and f.endswith(".png"))
    return [Image.open(os.path.join(source, name)).convert("RGBA") for name in names]


def lowered(frame):
    """A frame whose top leaves the box (the dragon in the air) moved down until it fits, as far as the ground
    allows: the hop gets smaller instead of losing its head."""
    box = frame.getchannel("A").point(lambda a: 255 if a > 8 else 0).getbbox()
    if not box or box[1] >= TOP:
        return frame
    shift = min(TOP - box[1], max(0, BOTTOM - box[3]))
    moved = Image.new("RGBA", frame.size, (0, 0, 0, 0))
    moved.alpha_composite(frame, (0, shift))
    return moved


def main(source):
    os.makedirs(OUT, exist_ok=True)
    scale = HEIGHT / (BOTTOM - TOP)
    width = round((RIGHT - LEFT) * scale)
    manifest = {"frameWidth": width, "frameHeight": HEIGHT, "scale": 2, "animations": {}}
    for name, (animation, fps, loop, wide) in ANIMATIONS.items():
        right = WIDE_RIGHT if wide else RIGHT
        cell = round((right - LEFT) * scale)
        frames = []
        for frame in frames_of(source, animation):
            frame = lowered(frame).crop((LEFT, TOP, right, BOTTOM)).resize((cell, HEIGHT), Image.LANCZOS)
            frames.append(recolour(frame))
        columns = 1
        while columns * columns < len(frames):
            columns += 1
        rows = (len(frames) + columns - 1) // columns
        atlas = Image.new("RGBA", (columns * cell, rows * HEIGHT), (0, 0, 0, 0))
        for index, frame in enumerate(frames):
            atlas.paste(frame, ((index % columns) * cell, (index // columns) * HEIGHT))
        atlas = atlas.quantize(colors=256, method=Image.FASTOCTREE, dither=Image.NONE)
        file = f"{name}.png"
        atlas.save(os.path.join(OUT, file), optimize=True)
        manifest["animations"][name] = {"file": file, "columns": columns, "rows": rows, "frames": len(frames),
                                        "fps": fps, "loop": loop}
        if cell != width:
            manifest["animations"][name]["frameWidth"] = cell
        print(name, len(frames), "frames", f"{columns}x{rows}", os.path.getsize(os.path.join(OUT, file)) // 1024, "KB")
    with open(os.path.join(OUT, "dragon.json"), "w") as out:
        json.dump(manifest, out, indent=2)
        out.write("\n")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
