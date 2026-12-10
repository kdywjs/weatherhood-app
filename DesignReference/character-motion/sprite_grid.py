"""Rasterize the 36-unit pose grid on the DY character's 100-pixel canvas."""
import numpy as np
from PIL import Image

ART_SIZE = 100
RIG_SIZE = 36


def double_contours(pixels):
    """Round matching diagonal neighbors while retaining the painted palette (Scale2x)."""
    padded = np.pad(pixels, 1, mode="edge")
    top, bottom = padded[:-2, 1:-1], padded[2:, 1:-1]
    left, right = padded[1:-1, :-2], padded[1:-1, 2:]
    corner = (top != bottom) & (left != right)
    result = np.empty((pixels.shape[0] * 2, pixels.shape[1] * 2), dtype=pixels.dtype)
    for row, vertical in enumerate((top, bottom)):
        for col, horizontal in enumerate((left, right)):
            result[row::2, col::2] = np.where(corner & (vertical == horizontal), vertical, pixels)
    return result


def render_pose(source):
    # Treat each RGBA sample as one label. Corners never blend into a new color.
    pixels = np.asarray(source.convert("RGBA")).view(np.uint32).reshape(RIG_SIZE, RIG_SIZE)
    refined = double_contours(double_contours(pixels))
    rgba = refined.view(np.uint8).reshape(*refined.shape, 4)
    return Image.fromarray(rgba).resize((ART_SIZE, ART_SIZE), Image.Resampling.NEAREST)
