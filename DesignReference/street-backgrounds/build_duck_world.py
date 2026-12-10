"""Build the DY indexed-color scene catalog from registered architecture and new duck-world art.

Run with Pillow and NumPy from any working directory. The pinned source plates are the
registered door/sky silhouettes. Give --plates a standalone original Assets.xcassets
directory to build from another set with matching geometry.
"""
import argparse
from io import BytesIO
import json
from pathlib import Path
import random
import subprocess

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
CATALOG = ROOT / "Weatherhood/Assets.xcassets"
ART = HERE / "duck-world"
MASTER_REV = "ddfedb8b4e55fc010c3fc618943dc89866417016"
NEAREST = Image.Resampling.NEAREST
BOX = Image.Resampling.BOX

# Plum outline and shadow ramps, subdued local colors, sunny brass and bone highlights.
SWATCHES = """
19152c 25203c 352941 483752 615168 7b677e 938297 b2a4ae d0c6c6 e5d9cf fff0d6
201e39 302d4d 423b61 5a5179 71658b 8d80a1 b0a1bb c9bacb e1cfe0
19243b 24324c 32435b 455777 5e7194 7a8ca6 97aac2 b7c6cf d7dfe0
2a263b 48304a 65415a 865266 aa6578 c77780 e59994 f3bab0 ffd7c0
322635 523445 73494e 905c55 ad7562 c29073 d9ad8a eccba2 ffe1b3
483044 77504a 986144 b87a45 d1974f e7b15d f2c577 ffdb8c ffeab5 fff3d9
222b37 303a3d 435043 586747 72814f 8d9959 acaf6a c8c783 e0daaa
1f2d3e 294047 3a5754 4f6d63 688678 85a192 a6b6a0 c6cdb5
24324e 324766 405f82 50789b 6797b8 7db2cc 9bc9d8 b6dbe1 d5e6dd
702b45 913249 b64853 d4575a e17469 f69983
432d51 65426a 855584 a46c99 c486a8 dba1b8 ecc5cb
"""
PALETTE = np.array([tuple(bytes.fromhex(color)) for color in SWATCHES.split()], dtype=np.uint8)
# Center X, top Y and size in native plate coordinates, in atlas order.
# Signs sit on the actual storefront trim and never cover a functioning door.
SIGNS = {
    "CornerShop": (139, 291, 37), "LampAlley": (163, 354, 29),
    "HanokLane": (113, 403, 32), "JejuLane": (245, 406, 31),
    "Bakery": (191, 403, 34), "Bookshop": (305, 370, 30),
    "Myeongdong": (132, 401, 28), "Seongsu": (130, 370, 34),
    "Florist": (63, 421, 31), "RecordShop": (278, 371, 30),
    "Laundromat": (57, 405, 30), "Bathhouse": (297, 405, 28),
    "Cinema": (178, 386, 37), "PostOffice": (312, 431, 34),
    "PotteryStudio": (198, 357, 33), "HarborTackle": (204, 410, 29),
    "RangerLodge": (206, 380, 31), "SeasideCafe": (312, 390, 34),
    "StationOffice": (222, 386, 30), "CycleWorkshop": (153, 380, 32),
}


def lookup():
    """One perceptually weighted nearest-color lookup shared by every place and lighting."""
    r, g, b = np.mgrid[0:32, 0:32, 0:32].astype(np.float32)
    colors = np.column_stack((r.ravel(), g.ravel(), b.ravel())) * (255 / 31)
    # A cool occlusion color ties every shadow to the character's ink, while sunlit
    # trim gets a little apricot. Leaves and signs keep their distinct local hues.
    y = colors @ np.array([.23, .67, .10])
    colors = colors * (.90, .86, .78) + (10, 9, 24)
    colors += (y / 255)[:, None] * (13, 8, -10)
    scale = np.array([.91, 1.11, .83])
    distances = ((colors[:, None] - PALETTE[None, :]) * scale) ** 2
    return distances.sum(axis=2).argmin(axis=1).reshape((32, 32, 32))


LUT = lookup()


def indexed(im):
    arr = np.asarray(im.convert("RGB")) // 8
    result = Image.fromarray(PALETTE[LUT[arr[:, :, 0], arr[:, :, 1], arr[:, :, 2]]])
    if im.mode == "RGBA":
        result.putalpha(im.getchannel("A"))
    return result


def asset_file(name):
    folder = CATALOG / (name + ".imageset")
    manifest = json.loads((folder / "Contents.json").read_text())
    return folder / next(row["filename"] for row in manifest["images"] if "filename" in row)


def master(name, directory):
    file = asset_file(name).relative_to(CATALOG)
    if directory:
        return Image.open(directory / file)
    source = str((CATALOG / file).relative_to(ROOT))
    data = subprocess.check_output(["git", "-C", str(ROOT), "show", MASTER_REV + ":" + source])
    return Image.open(BytesIO(data))


def write(name, image):
    image.save(asset_file(name), optimize=True)


def skies():
    atlas = Image.open(ART / "sky-atlas.png").convert("RGB")
    result = {}
    for row, phase in enumerate(("Day", "Night")):
        for col, sky in enumerate(("Clear", "Clouds", "Overcast")):
            tile = atlas.crop((col * 180 + 1, row * 180 + 1, (col + 1) * 180 - 1, (row + 1) * 180 - 1))
            # Local weather artwork keeps more cyan/indigo than the neutral stone palette.
            tile = tile.quantize(colors=24, dither=Image.Dither.NONE).convert("RGB")
            tile = tile.resize((180, 180), NEAREST)
            result[phase + sky] = tile
            world = Image.new("RGB", (180, 360))
            world.paste(tile)
            world.paste(tile.crop((0, 179, 180, 180)).resize((180, 180), NEAREST), (0, 180))
            write("StreetSky" + phase + sky, world)
    return result


def street_plate(base):
    small = base.convert("RGB").resize((base.width // 2, base.height // 2), BOX)
    # Merge isolated near-identical masonry and asphalt speckles while preserving
    # the harder ink edges, lantern highlights, sign borders and mortar lines.
    a = np.asarray(small).astype(np.int16)
    median = np.asarray(small.filter(ImageFilter.MedianFilter(3))).astype(np.int16)
    flat = np.max(np.abs(a - median), axis=2) < 18
    a[flat] = (a[flat] + 2 * median[flat]) // 3
    return indexed(Image.fromarray(a.astype(np.uint8))).resize(base.size, NEAREST)


def compose_streets(directory):
    sign_atlas = Image.open(ART / "street-signs.png").convert("RGBA")
    for idx, (place, (x, y, size)) in enumerate(SIGNS.items()):
        col, row = idx % 5, idx // 5
        cell = sign_atlas.crop((col * 40, row * 40, col * 40 + 40, row * 40 + 40))
        cell = cell.crop(cell.getbbox())
        for phase in ("Day", "Night"):
            front_name = "Home" + place + phase
            for extension in ("", "Extension"):
                name = front_name + extension
                base = master(name, directory).convert("RGB")
                # Two canvas pixels per world pixel matches the duck's contour weight.
                # Quantize both panorama halves on the same lattice and restore the seam.
                plate = street_plate(base)
                if extension:
                    plate.paste(seam, (0, 0))
                else:
                    sign = cell.copy()
                    sign.thumbnail((size // 2, size // 2), BOX)
                    sign = sign.resize((sign.width * 2, sign.height * 2), NEAREST)
                    if phase == "Night":
                        pixels = np.asarray(sign).copy()
                        pixels[:, :, :3] = pixels[:, :, :3] * (.91, .77, .70) + (3, 4, 14)
                        sign = Image.fromarray(pixels)
                    sign = indexed(sign)
                    alpha = sign.getchannel("A").point(lambda a: 255 if a > 125 else 0)
                    plate.paste(sign, (x - sign.width // 2, y), alpha)
                    seam = plate.crop((plate.width-1, 0, plate.width, plate.height))
                write(name, plate)


def planet(name, sky_tiles):
    phase = "Night" if "Night" in name else "Day"
    kind = "Clouds" if name.endswith("Clouds") else "Clear"
    if name.endswith(("Overcast", "Rain", "Snow", "Mixed")):
        kind = "Overcast"
    native = (180, 360)
    ground = Image.open(ART / "planet-horizon.png").convert("RGBA").resize((native[0], 124), NEAREST)
    rgb = np.asarray(ground).copy()
    if phase == "Night":
        rgb[:, :, :3] = rgb[:, :, :3] * (.44, .43, .59) + (11, 13, 24)
    elif kind == "Overcast":
        rgb[:, :, :3] = rgb[:, :, :3] * (.83, .85, .88) + (4, 7, 9)
    # Pigment changes belong to the ground. Falling snow and rain remain
    # independently animated by SpriteKit, including when motion is reduced.
    surface = rgb[:, :, :3].astype(np.float32)
    if name.endswith(("Snow", "Mixed")):
        value = surface.mean(axis=2)
        frost = np.clip((value - np.percentile(value[rgb[:, :, 3] > 0], 42)) / 50, 0, 1)
        tint = (203, 221, 229) if phase == "Day" else (136, 153, 186)
        amount = frost[:, :, None] * (.85 if name.endswith("Snow") else .44)
        surface += (tint - surface) * amount
    if name.endswith(("Rain", "Mixed")):
        surface = surface * (.74, .78, .89) + (9, 12, 19)
    rgb[:, :, :3] = np.clip(surface, 0, 255)
    ground = indexed(Image.fromarray(rgb))
    if name == "PlanetGround":
        world = Image.new("RGBA", native)
    else:
        sky = sky_tiles[phase + kind]
        if phase == "Night" and kind == "Clear":
            # The planet renderer supplies its own moving stars. Remove the four
            # painted pinpricks from this street tile before reusing the sky here.
            pix = np.asarray(sky).copy()
            stars = pix[:, :, 0] > 115
            ys, xs = np.nonzero(stars)
            pix[ys, xs] = pix[ys, np.maximum(xs - 4, 0)]
            sky = Image.fromarray(pix)
        world = sky.resize(native, NEAREST)
    world.paste(ground, (0, native[1]-ground.height), ground.getchannel("A"))
    return world


def weather_scene(name):
    """Legacy condition illustrations share the street style and contain scenery only."""
    places = {"Urban": "Myeongdong", "Weather": "Seongsu", "Scene": "JejuLane"}
    family = next(prefix for prefix in places if name.startswith(prefix))
    condition = name.removeprefix(family)
    night = "Night" in condition or condition == "Storm"
    snow = condition in {"Snow", "Cold"}
    rain = condition in {"Rain", "Wet", "Storm", "RainNight", "NightWet"}
    phase = "Night" if night else "Day"
    street = "Home" + places[family] + phase
    frame = Image.open(asset_file(street)).convert("RGB").resize((180, 360), NEAREST)
    mask = Image.open(asset_file(street + "SkyMask")).convert("RGBA").getchannel("A")
    sky = "Clouds"
    if rain or snow or condition in {"Cloudy", "Overcast", "NightOvercast"}:
        sky = "Overcast"
    elif condition in {"Sunny", "Hot", "NightClear", "Night", "Dawn", "Sunset"}:
        sky = "Clear"
    texture = Image.open(asset_file("StreetSky" + phase + sky))
    frame.paste(texture, mask=mask.resize(frame.size, NEAREST))
    weather_tints = {
        "Sunset": ((249, 145, 94), .27), "Dawn": ((248, 187, 167), .22),
        "Hot": ((255, 203, 105), .15), "Cold": ((173, 211, 231), .12),
        "Wind": ((173, 211, 231), .12),
    }
    if condition in weather_tints:
        tint, strength = weather_tints[condition]
        arr = np.asarray(frame).copy()
        arr[:] = arr * (1 - strength) + np.array(tint) * strength
        frame = Image.fromarray(arr)
    draw = ImageDraw.Draw(frame)
    rng = random.Random(57)
    if snow or rain or condition == "Wind":
        for i in range(110 if snow or rain else 18):
            x, y = rng.randrange(180), rng.randrange(360)
            if rain:
                draw.line((x, y, x-2, y+5), fill="#8899b9" if i % 2 else "#646a98")
            elif snow:
                draw.rectangle((x, y, x+1+(i % 3 == 0), y+1), fill="#f4eee0" if i % 2 else "#bfccde")
            else:
                draw.line((x, y, x+4, y-1), fill="#b1c9c0")
    if condition == "Storm":
        draw.line(((124, 23), (116, 37), (122, 37), (109, 56)), fill="#ffe5af", width=2)
    return frame


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--plates", type=Path)
    args = parser.parse_args()
    sky_tiles = skies()
    compose_streets(args.plates)
    for folder in CATALOG.glob("*.imageset"):
        name = folder.stem
        if "Planet" in name and "Character" not in name:
            artwork = planet(name, sky_tiles)
        elif name.startswith(("Urban", "Scene", "WeatherNight")) or name in ("WeatherWet", "WeatherOvercast", "WeatherPartlyCloudy"):
            artwork = weather_scene(name)
        else:
            continue
        with Image.open(asset_file(name)) as previous:
            size = previous.size
        write(name, artwork.resize(size, NEAREST))


if __name__ == "__main__":
    main()
