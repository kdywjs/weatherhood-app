"""Export the seven registered Pixelorama body poses into their app asset sets.

Run with Python 3 and Pillow after editing StreetPlatypus.pxo in Pixelorama.
"""
import json
from pathlib import Path
from zipfile import ZipFile

from PIL import Image

HERE = Path(__file__).resolve().parent
SETS = HERE.parents[1] / "Weatherhood" / "Assets.xcassets"


def export_frames():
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
            directory = SETS / f"Platypus{name}.imageset"
            manifest = json.loads((directory / "Contents.json").read_text())
            frame.save(directory / manifest["images"][0]["filename"], optimize=True)


if __name__ == "__main__":
    export_frames()
