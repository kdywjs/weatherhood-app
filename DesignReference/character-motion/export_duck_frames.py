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
            directory = SETS / f"Platypus{name}.imageset"
            manifest = json.loads((directory / "Contents.json").read_text())
            frame.save(directory / manifest["images"][0]["filename"], optimize=True)


if __name__ == "__main__":
    export_frames()
