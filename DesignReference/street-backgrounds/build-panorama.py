"""Compose the right-hand street plates from the original facades and new shop sprites.

Run with Python 3, Pillow and NumPy. Original plates and masks are read-only inputs.
The new facade art in panorama-facades is shared between day and night so its
windows, door, roof and foundations remain registered across lighting changes.
"""
import json
from pathlib import Path

from build_duck_world import master, street_plate

import numpy as np
from PIL import Image, ImageDraw, ImageOps

HERE = Path(__file__).resolve().parent
ASSETS = HERE.parents[1] / "Weatherhood/Assets.xcassets"
NEAREST = Image.Resampling.NEAREST

# Floor height in the source 720px grid, horizontal center of the annex, its
# height, and the practical lights in local sprite coordinates.
PLACES = {
    "CornerShop": (553, 202, 339, [(0.44, .73), (.71, .69)]),
    "LampAlley": (551, 209, 354, [(.43, .29), (.78, .4)]),
    "HanokLane": (552, 202, 298, [(.55, .64)]),
    "JejuLane": (542, 222, 271, [(.56, .64)]),
    "Bakery": (537, 207, 305, [(.48, .65), (.75, .61)]),
    "Bookshop": (538, 209, 289, [(.54, .62)]),
    "Myeongdong": (533, 204, 354, [(.5, .27), (.65, .66)]),
    "Seongsu": (544, 202, 310, [(.46, .64), (.71, .67)]),
    "Florist": (571, 207, 301, [(.53, .62)]),
    "RecordShop": (585, 211, 337, [(.72, .7), (.42, .64)]),
    "Laundromat": (576, 210, 310, [(.40, .30), (.6, .73)]),
    "Bathhouse": (575, 206, 334, [(.35, .7), (.7, .72)]),
    "Cinema": (587, 196, 316, [(.5, .66), (.53, .36)]),
    "PostOffice": (561, 208, 304, [(.50, .36), (.4, .76)]),
    "PotteryStudio": (569, 204, 315, [(.43, .72), (.63, .35)]),
    "HarborTackle": (571, 210, 298, [(.54, .71), (.23, .76)]),
    "RangerLodge": (553, 204, 276, [(.55, .69)]),
    "SeasideCafe": (557, 210, 300, [(.43, .67), (.68, .66)]),
    "StationOffice": (565, 201, 294, [(.53, .72)]),
    "CycleWorkshop": (593, 208, 337, [(.48, .69), (.68, .75)]),
}


def source(name):
    return master(name, None)


def save(name, image):
    folder = ASSETS / (name + ".imageset")
    folder.mkdir(exist_ok=True)
    filename = "mask.png" if name.endswith("Mask") else "background.png"
    if name.endswith("Extension"):
        image = street_plate(image)
        # Street and annex are graded on independent half-resolution grids.
        # Share one final column so the transition stays exact after grading.
        home = Image.open(ASSETS / (name.removesuffix("Extension") + ".imageset") / "background.png")
        image.paste(home.crop((home.width - 1, 0, home.width, home.height)), (0, 0))
    image.save(folder / filename, optimize=True)
    manifest = {"images": [{"filename": filename, "idiom": "universal"}], "info": {"author": "xcode", "version": 1}}
    (folder / "Contents.json").write_text(json.dumps(manifest, separators=(",", ":")) + "\n")


def facade(name, height, lights, night):
    original = Image.open(HERE / "panorama-facades" / (name + ".png")).convert("RGBA")
    # Match the native pixel pitch of the painted houses.
    width = min(301, round(height * original.width / original.height))
    height = round(width * original.height / original.width)
    coarse = original.resize((round(width / 1.5), round(height / 1.5)), NEAREST)
    if night:
        pixels = np.asarray(coarse).copy()
        rgb = pixels[:, :, :3].astype(float)
        y, x = np.mgrid[0:coarse.height, 0:coarse.width]
        x, y = x / coarse.width, y / coarse.height
        light = np.zeros_like(x)
        for cx, cy in lights:
            light = np.maximum(light, np.exp(-((x-cx)/.28)**2 - ((y-cy)/.17)**2))
        # Warm panes and lamps remain luminous. Cool trim, roofing and unlit
        # upper stories share one indigo night grade across the entire block.
        warm = np.clip((rgb[:,:,0] - rgb[:,:,2] - 15) / 54, 0, 1)
        bright = np.clip((rgb.max(axis=2) - 36) / 145, 0, 1)
        glow = (light * warm * bright)[:, :, None]
        shade = rgb * (.27, .28, .49) + (9, 9, 15)
        lit = rgb * (1.16, .98, .65) + (19, 8, 2)
        pixels[:, :, :3] = np.clip(shade + glow * (lit-shade), 0, 255)
        coarse = Image.fromarray(pixels)
    return coarse.resize((width, height), NEAREST)



# Skyline and mid-distance architecture are sampled from another painted lot
# in the same setting. The annex covers its foreground storefront. Choosing
# another lot avoids reflecting the home location and duplicating landmarks.
NEIGHBORS = {
    "CornerShop":"Florist", "LampAlley":"Bakery", "HanokLane":"PotteryStudio",
    "JejuLane":"SeasideCafe", "Bakery":"PostOffice", "Bookshop":"RangerLodge",
    "Myeongdong":"RecordShop", "Seongsu":"CycleWorkshop", "Florist":"StationOffice",
    "RecordShop":"Laundromat", "Laundromat":"RecordShop", "Bathhouse":"PotteryStudio",
    "Cinema":"Seongsu", "PostOffice":"RangerLodge", "PotteryStudio":"HanokLane",
    "HarborTackle":"SeasideCafe", "RangerLodge":"HanokLane", "SeasideCafe":"HarborTackle",
    "StationOffice":"PostOffice", "CycleWorkshop":"Seongsu"
}


def minimum_cut(cost):
    """Pick a connected stitch through like-colored pixels in an overlap."""
    previous = cost[0].copy()
    parents = np.empty(cost.shape, dtype=np.int8)
    for row in range(1,len(cost)):
        padded = np.pad(previous,1,constant_values=1e7)
        options = np.stack((padded[:-2]+1.5,padded[1:-1],padded[2:]+1.5))
        parents[row] = np.argmin(options,axis=0)-1
        previous = cost[row]+options.min(axis=0)
    edge = np.empty(len(cost), dtype=int)
    edge[-1] = previous.argmin()
    for row in range(len(cost)-1,0,-1):
        edge[row-1] = edge[row]+parents[row,edge[row]]
    return edge


def mismatch(left, right):
    return np.abs(left.astype(np.int16)-right.astype(np.int16)).mean(axis=2)


def without_second_moon(plate, mask):
    # Some night plates contain a painted moon in the upper right; it already
    # appears on the home half. Fill the disc and halo with adjacent sky.
    rgb = np.array(plate)
    alpha = np.array(mask)
    region = rgb[:134, 215:354]
    bright = (region[:,:,0] > 139) & (region[:,:,1] > 119) & (region[:,:,2] > 65)
    if bright.sum() < 65:
        return plate, mask
    rows, columns = np.nonzero(bright)
    cx, cy = int(np.median(columns))+215, int(np.median(rows))
    yy, xx = np.mgrid[0:rgb.shape[0],0:rgb.shape[1]]
    weight = np.clip((44 - np.hypot(xx-cx, yy-cy)) / 12, 0, 1)
    sample = np.maximum(xx-66,0)
    result = rgb*(1-weight[:,:,None]) + rgb[yy,sample]*weight[:,:,None]
    alpha[weight>.5] = alpha[yy,sample][weight>.5]
    return Image.fromarray(result.round().astype(np.uint8)), Image.fromarray(alpha)


def extension(name, phase, plan):
    base_name = "Home" + name + phase
    left = source(base_name).convert("RGB")
    left_mask = source(base_name + "SkyMask").convert("RGBA").getchannel("A")
    w,h = left.size
    floor,center,height,lights = plan
    donor = NEIGHBORS[name]
    donor_name = "Home" + donor + phase
    plate = source(donor_name).convert("RGB")
    mask = source(donor_name + "SkyMask").convert("RGBA").getchannel("A")
    if phase == "Night":
        plate, mask = without_second_moon(plate, mask)
    if donor in {"Florist","PostOffice","CycleWorkshop","StationOffice","HanokLane","RangerLodge","SeasideCafe"}:
        # Keep branches entering from the outer side attached to their source.
        plate, mask = ImageOps.mirror(plate), ImageOps.mirror(mask)
    # Register the donor sidewalk with the source sidewalk. Use an isotropic
    # scale above the sidewalk so all background architecture keeps its shape.
    scale = floor / PLACES[donor][0]
    indexes = np.arange(w)
    xs = np.rint(indexes / scale).astype(int)
    xs = np.minimum(xs,2*plate.width-1-xs)
    ys = np.clip(np.rint(np.arange(h)/scale).astype(int),0,plate.height-1)
    rgb = np.asarray(plate)[ys[:,None],xs].copy()
    alpha = np.asarray(mask)[ys[:,None],xs].copy()
    edge_plate, edge_mask = without_second_moon(left, left_mask) if phase == "Night" else (left, left_mask)
    fringe = np.array(ImageOps.mirror(edge_plate))
    fringe_mask = np.array(ImageOps.mirror(edge_mask))
    # Grade the clear sky of the annex to the sky of the home side, keeping
    # the painted distant ridges and clouds. This is done before seam selection.
    left_pixels = fringe[:h//6][fringe_mask[:h//6]>127]
    right_pixels = rgb[:h//6][alpha[:h//6]>127]
    if len(left_pixels) and len(right_pixels):
        delta = np.median(left_pixels,axis=0) - np.median(right_pixels,axis=0)
        strength = (alpha/255)[:,:,None]
        rgb = np.clip(rgb + strength*delta,0,255).astype(np.uint8)
    # First join the two pavements, then find a vertical seam for the whole
    # block. The edges wander along real brickwork and foliage rather than
    # cutting a rectangular strip through the source.
    top = floor-9
    span = 26
    street = mismatch(fringe[top:top+span],rgb[top:top+span])
    edge = top + minimum_cut(street.T)
    road = np.arange(h)[:,None] >= edge[None,:]
    rgb[road] = fringe[road]
    alpha[road] = fringe_mask[road]
    span = 66
    boundary = minimum_cut(mismatch(fringe[:,2:span],rgb[:,2:span]) + np.linspace(0,15,span-2))
    from_left = indexes[None,:] < boundary[:,None]+2
    rgb[from_left] = fringe[from_left]
    alpha[from_left] = fringe_mask[from_left]
    # Clouds and the large clear sky have no hard join. Blend only pixels
    # labeled sky on both sides; silhouettes, trim and branches stay sharp.
    mix = np.clip(1 - indexes / 118, 0, 1)[None,:] * (fringe_mask/255) * (alpha/255)
    rgb = np.rint(rgb + mix[:,:,None] * (fringe.astype(float)-rgb)).astype(np.uint8)
    canvas = Image.fromarray(rgb)
    sky = Image.fromarray(alpha)
    building = facade(name,height,lights,phase=="Night")
    x,y = center-building.width//2-17, floor-building.height
    canvas.paste(building,(x,y),building)
    sky.paste(0,(x,y,x+building.width,floor),building.getchannel("A"))
    canvas.paste(left.crop((w-1,0,w,h)),(0,0))
    sky.paste(left_mask.crop((w-1,0,w,h)),(0,0))
    assert canvas.crop((0,0,1,h)).tobytes()==left.crop((w-1,0,w,h)).tobytes()
    rgba=Image.new("RGBA",(w,h),"white")
    rgba.putalpha(sky)
    save(base_name+"Extension",canvas)
    save(base_name+"ExtensionSkyMask",rgba)


if __name__ == "__main__":
    for place, spec in PLACES.items():
        for phase in ("Day","Night"):
            extension(place,phase,spec)
