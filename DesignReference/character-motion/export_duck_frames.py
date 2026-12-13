"""Export the seven registered Pixelorama body poses into their app asset sets.

Run with Python 3, Pillow and NumPy after editing StreetPlatypus.pxo in Pixelorama.
"""
import json
from pathlib import Path
from zipfile import ZipFile

from PIL import Image, ImageDraw

from sprite_grid import render_pose, narrow_outline

HERE = Path(__file__).resolve().parent
SETS = HERE.parents[1] / "Weatherhood" / "Assets.xcassets"


def compact_body(frame, name):
    """Keep the walk's planted foot positions and lift the feather on alternate steps."""
    walk = name.startswith("Walk")
    bob = 3 if name in ("Walk1", "Walk3") else 0
    body = Image.new("RGBA", frame.size)
    draw = ImageDraw.Draw(body)
    ink, skin, shade = "#351a36", "#ab70aa", "#774678"
    # The original legs carry the timing of each planted / passing stride.
    body.paste(frame.crop((0, 86 + bob, 100, 100)), (0, 86 + bob))
    ankles = {"Walk0": (37, 62), "Walk1": (42, 54), "Walk2": (32, 64),
              "Walk3": (42, 59)}.get(name, (39, 58))
    for hip, ankle in zip((41, 58), ankles):
        leg = [(hip, 80 + bob), (ankle, 87 + bob)]
        draw.line(leg, fill=ink, width=9)
        draw.line(leg, fill=shade, width=6)
    x = 0 if walk else (-2 if name == "Turning" else -4)
    def polygon(points, color, outline=None):
        draw.polygon([(u + x, v + bob) for u, v in points], fill=color, outline=outline)
    tip = 66 - (2 if name in ("Walk1", "Walk3") else 0)
    polygon([(36,76),(32,73),(29,70),(29,tip),(26,tip+1),(23,70),(23,73),
             (20,71),(19,74),(21,78),(25,81),(30,83),(36,83)], skin, ink)
    polygon([(21,75),(25,78),(33,79),(34,82),(30,82),(25,80)], shade)
    polygon([(24,73),(24,70),(28,tip+2),(26,71),(26,74)], "#d49ac9")
    draw.ellipse((33, 51 + bob, 66, 85 + bob), fill=skin, outline=ink)
    head = frame.crop((0, 0, 100, 54 + bob))
    body.alpha_composite(head.resize((110, 60 + bob), Image.Resampling.NEAREST), (-5, 0))
    return body


def export_frames():
    idle = Image.open(HERE / "duck-study/Idle100.png").convert("RGBA")
    with ZipFile(HERE / "StreetPlatypus.pxo") as archive:
        project = json.loads(archive.read("data.json"))
        size = project["size_x"], project["size_y"]
        names = ["Idle", "Blink", "Turning", "Walk0", "Walk1", "Walk2", "Walk3"]
        if size != (36, 36) or len(project["frames"]) != len(names):
            raise ValueError("Keep the 36×36 tile and the seven registered poses.")
        for number, name in enumerate(names, start=1):
            frame = Image.new("RGBA", size)
            for index, layer in enumerate(project["layers"], start=1):
                if layer.get("visible", True):
                    raw = archive.read(f"image_data/frames/{number}/layer_{index}")
                    frame.alpha_composite(Image.frombytes("RGBA", size, raw))
            if name in ("Idle", "Blink"):
                frame = idle.copy()
                if name == "Blink":
                    # Close each eye in place on the approved portrait.
                    draw = ImageDraw.Draw(frame)
                    for left, right in [(50, 55), (67, 69)]:
                        skin = idle.getpixel((left - 1, 32))
                        ink = idle.getpixel((left, 32))
                        draw.rectangle((left, 27, right, 35), fill=skin)
                        draw.rectangle((left, 33, right + 1, 34), fill=ink)
            else:
                frame = render_pose(frame)
            frame = narrow_outline(frame, [(50, 21, 46, 255), (53, 21, 41, 255)], protect_face=True)
            frame = compact_body(frame, name)
            directory = SETS / f"Platypus{name}.imageset"
            manifest = json.loads((directory / "Contents.json").read_text())
            frame.save(directory / manifest["images"][0]["filename"], optimize=True)


if __name__ == "__main__":
    export_frames()
