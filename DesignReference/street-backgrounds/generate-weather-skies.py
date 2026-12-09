"""Rebuild the shared limited-palette skies. Uses only the Python standard library."""
import json
import math
from pathlib import Path
import random
import struct
import zlib

ASSETS = Path(__file__).resolve().parents[2] / "Weatherhood" / "Assets.xcassets"
WIDTH, HEIGHT = 180, 360

# The cloud banks and their lighting share one world-pixel grid across all streets.
# Upper-left light, cool undersides, and a warmer horizon mirror the source paintings.
PALETTES = {
    "DayClear": ("4a99e6", "cae9f5", []),
    "DayClouds": ("568bc9", "cadfeb", ["819fbe", "98b2cc", "b4cadc", "cedee7", "e4edf0", "faf4e8"]),
    "DayOvercast": ("697b91", "b8c1c8", ["738399", "7c8ca0", "8695a7", "919faf", "9daab6", "aab6bf"]),
    "NightClear": ("182644", "465880", []),
    "NightClouds": ("222c4c", "525a7b", ["303750", "38445e", "424d69", "505b77", "5e6a87", "707a91"]),
    "NightOvercast": ("33394c", "595e6d", ["384052", "3e4658", "444c5e", "4b5365", "535b6c", "5a6272"]),
}


def rgb(code):
    return tuple(bytes.fromhex(code))


def gradient(top, bottom, weight):
    return tuple(round(a + (b - a) * weight) for a, b in zip(top, bottom))


def noise_lattice(seed):
    randomizer = random.Random(seed)
    return [[randomizer.random() for _ in range(64)] for _ in range(64)]


GRAIN = noise_lattice(4729)


def noise(x, y):
    col, row = math.floor(x), math.floor(y)
    u, v = x - col, y - row
    u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)
    a, b = GRAIN[row % 64], GRAIN[(row + 1) % 64]
    left = a[col % 64] * (1 - v) + b[col % 64] * v
    right = a[(col + 1) % 64] * (1 - v) + b[(col + 1) % 64] * v
    return left * (1 - u) + right * u


def billows(x, y):
    # Long windward bands contain smaller rounded, stepped lobes.
    return (0.46 * noise(x / 61 + 1.8, y / 26 + 0.6)
            + 0.31 * noise(x / 22, y / 12 + 2.1)
            + 0.16 * noise(x / 9 + 0.7, y / 6)
            + 0.07 * noise(x / 4, y / 3 + 1.6))


def cloud_tone(x, y, overcast):
    if overcast:
        # A low stratus deck reads as long, soft layers above the roofline.
        x, y = x * 0.46 + 9, y * 0.76 - 4
    density = billows(x, y)
    if not overcast and density < 0.52:
        return None
    # The directional difference lights the tops of cloud banks and deepens their bases.
    slope = density - billows(x - 3, y - 4)
    light = (0.46 if overcast else 0.50) + 3.35 * slope + (density - 0.5) * 0.70
    return min(5, max(0, int(light * 6)))


def render(name, palette):
    night, overcast = name.startswith("Night"), name.endswith("Overcast")
    top, bottom, cloud = rgb(palette[0]), rgb(palette[1]), list(map(rgb, palette[2]))
    gradient_steps = [gradient(top, bottom, i / 32) for i in range(33)]
    pixels = []
    for y in range(HEIGHT):
        row = []
        for x in range(WIDTH):
            # Restrict low-amplitude paper grain to color boundaries.
            weight = min(1, max(0, y / 180 + (GRAIN[y % 64][x % 64] - 0.5) / 70))
            color = gradient_steps[round(weight * 32)]
            tone = cloud_tone(x, y, overcast) if cloud else None
            row.append(cloud[tone] if tone is not None else color)
        pixels.append(row)
    if night and not overcast:
        randomizer = random.Random(1987)
        for index in range(53):
            x, y = randomizer.randrange(2, WIDTH - 2), randomizer.randrange(2, 150)
            if cloud and cloud_tone(x, y, False) is not None:
                continue
            # Stars sit behind the cloud artwork and the street's foreground mask.
            pixels[y][x] = rgb("dddcd5" if index % 9 == 0 else "8496b3")
            if index % 14 == 0 and not cloud:
                pixels[y][x - 1] = pixels[y][x + 1] = rgb("8193ad")
                pixels[y - 1][x] = pixels[y + 1][x] = rgb("8193ad")
    return pixels


def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))


def save(name, pixels):
    folder = ASSETS / f"StreetSky{name}.imageset"
    folder.mkdir(exist_ok=True)
    rows = b"".join(b"\x00" + bytes(v for color in row for v in color) for row in pixels)
    header = struct.pack(">2I5B", WIDTH, HEIGHT, 8, 2, 0, 0, 0)
    (folder / "sky.png").write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
                                     + chunk(b"IDAT", zlib.compress(rows, 9)) + chunk(b"IEND", b""))
    index = {"images": [{"filename": "sky.png", "idiom": "universal"}], "info": {"author": "xcode", "version": 1}}
    (folder / "Contents.json").write_text(json.dumps(index, separators=(",", ":")) + "\n")


if __name__ == "__main__":
    for name, palette in PALETTES.items():
        save(name, render(name, palette))
