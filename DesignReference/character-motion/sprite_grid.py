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


def narrow_outline(image, inks, protect_face=False):
    """Pull local fill one pixel into heavy ink, keeping the silhouette and isolated lines."""
    rgba = np.asarray(image.convert("RGBA"))
    ink = np.zeros(rgba.shape[:2], dtype=bool)
    for color in inks:
        ink |= np.all(rgba == color, axis=2)
    fill = (rgba[:, :, 3] == 255) & ~ink
    padded = np.pad(ink, 1)
    height, width = ink.shape
    neighbors = sum(padded[y:y+height, x:x+width].astype(np.uint8)
                    for y in range(3) for x in range(3))
    # Adjacent transparent pixels define the outside rim, including the
    # inside of holes such as a bag handle. Keep that rim continuous.
    solid = np.pad(rgba[:, :, 3] != 0, 1)
    interior = np.logical_and.reduce([solid[y:y+height, x:x+width]
                                      for y, x in ((0, 1), (2, 1), (1, 0), (1, 2))])
    heavy = ink & interior & (neighbors >= 6)
    if protect_face:
        heavy[19:37, 42:83] = False
    result = rgba.copy()
    for dy, dx in ((0, 1), (1, 0), (0, -1), (-1, 0)):
        candidates = heavy & np.roll(fill, (dy, dx), axis=(0, 1))
        # On a two-pixel seam trim only the upper/left face. Its opposite
        # face still reads as a one-pixel continuous stitch.
        candidates &= np.roll(ink, (-dy, -dx), axis=(0, 1))
        if dy < 0 or dx < 0:
            candidates &= np.roll(ink, (-2*dy, -2*dx), axis=(0, 1))
        if dy == 1: candidates[0] = False
        if dy == -1: candidates[-1] = False
        if dx == 1: candidates[:, 0] = False
        if dx == -1: candidates[:, -1] = False
        result[candidates] = np.roll(rgba, (dy, dx), axis=(0, 1))[candidates]
        heavy &= ~candidates
    return Image.fromarray(result)
