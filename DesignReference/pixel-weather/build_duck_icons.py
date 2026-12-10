"""Render DY's weather symbols, native controls and app icon on their original pixel grids.

Run with Pillow from any directory. The weekly atlas and the unframed timeline
markers use the same glyph drawing so the forecast keeps its meaning at both sizes.
"""
from pathlib import Path

from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
ASSETS = HERE.parents[1] / "Weatherhood/Assets.xcassets"
STUDY = HERE.parent / "character-motion/duck-study"
NEAREST = Image.Resampling.NEAREST

INK = "#302139"
INDIGO = "#292944"
PLUM = "#695072"
LAVENDER = "#aa80b4"
GOLD = "#f3b63f"
AMBER = "#b76e39"
CREAM = "#fff0bf"
SKY = "#92c1d0"
BLUE = "#5376a0"
ICE = "#d7eef0"
WHITE = "#fff8e4"


def empty(size):
    return Image.new("RGBA", size)


def sun(image, x, y, radius, frame=0):
    draw = ImageDraw.Draw(image)
    for dx, dy in [(0, -1), (1, 0), (0, 1), (-1, 0), (-1, -1), (1, 1), (-1, 1), (1, -1)]:
        length = radius + (4 if dx == 0 or dy == 0 else 1)
        if frame in (2, 3, 4) and (dx + dy) % 2:
            length += 1
        xx, yy = x + dx * length, y + dy * length
        draw.rectangle((xx, yy, xx + 1, yy + 1), fill=GOLD)
    box = (x-radius, y-radius, x+radius, y+radius)
    draw.ellipse(box, fill=AMBER, outline=INK)
    draw.ellipse((box[0]+1, box[1]+1, box[2]-1, box[3]-3), fill=GOLD)
    draw.rectangle((x-radius+3, y-radius+2, x-1, y-radius+3), fill=CREAM)


def moon(image, x, y, frame):
    draw = ImageDraw.Draw(image)
    draw.polygon([(x-2,y-10),(x+2,y-10),(x+1,y-7),(x,y-6),(x,y-1),
                  (x+3,y+2),(x+8,y+2),(x+10,y),(x+9,y+5),(x+6,y+8),
                  (x+2,y+10),(x-4,y+10),(x-8,y+7),(x-10,y+3),(x-10,y-3),
                  (x-7,y-7)], fill=GOLD, outline=INK)
    draw.line([(x-7,y+2),(x-6,y+5),(x-3,y+7),(x+2,y+7)], fill=CREAM, width=2)
    star_x, star_y = x+6, y-6
    draw.point((star_x, star_y), fill=WHITE)
    if frame in (0, 1, 6, 7):
        draw.line((star_x-1,star_y,star_x+1,star_y), fill=CREAM)
        draw.line((star_x,star_y-2,star_x,star_y+2), fill=CREAM)


def cloud(image, y, storm=False, drift=0):
    draw = ImageDraw.Draw(image)
    shape = [(2,9),(3,9),(3,7),(5,7),(5,5),(9,5),(9,3),(12,3),(12,1),(18,1),
             (18,2),(21,2),(21,4),(23,4),(23,6),(27,6),(27,7),(29,7),(29,9),
             (29,9),(29,12),(28,12),(28,13),(4,13),(4,12),(2,12)]
    draw.polygon([(x+drift, yy+y) for x, yy in shape], fill=BLUE if storm else SKY, outline=INK)
    draw.polygon([(5+drift,9+y),(7+drift,6+y),(11+drift,6+y),(13+drift,3+y),
                  (17+drift,2+y),(20+drift,4+y),(20+drift,6+y),(24+drift,8+y),
                  (23+drift,10+y),(11+drift,10+y),(10+drift,9+y)],
                 fill="#b1c6d5" if storm else WHITE)
    draw.line((6+drift,y+11,12+drift,y+11), fill=SKY if storm else ICE)
    draw.line((24+drift,y+8,26+drift,y+8),fill=SKY if storm else ICE)


def weather(row, frame):
    image = empty((32,32))
    if row == 0:
        sun(image,15,15,7,frame)
    elif row == 1:
        moon(image,15,15,frame)
    elif row in (2,3):
        if row == 2:
            sun(image,20,11,5,frame)
        else:
            moon(image,18,13,frame)
        cloud(image,13,drift=-int(2 <= frame < 6))
    elif row < 8:
        precip = row >= 5
        cloud(image,5 if precip else 9,storm=True,drift=-int(3 <= frame < 6))
        if precip:
            draw = ImageDraw.Draw(image)
            for i,x in enumerate((7,16,25)):
                y = 20 + (frame+i*2)%5
                if row == 6 or (row == 7 and i == 1):
                    draw.line((x-2,y+1,x+2,y+1),fill=BLUE)
                    draw.line((x,y-1,x,y+3),fill=BLUE)
                    draw.line((x-1,y,x+1,y),fill=WHITE)
                    draw.line((x,y-2,x,y+1),fill=ICE)
                else:
                    draw.line((x,y,x-2,y+4),fill=INDIGO,width=3)
                    draw.line((x,y,x-2,y+3),fill=SKY,width=2)
    else:
        draw = ImageDraw.Draw(image)
        draw.rectangle((11,15,20,17),fill=PLUM)
    return image


def save_asset(name, filename, image):
    image.save(ASSETS / (name+".imageset") / filename)


def forecast_atlases():
    atlas = empty((256,288))
    glyphs = empty((28,224))
    for row in range(9):
        for frame in range(8):
            icon = weather(row,frame)
            atlas.paste(icon, (frame*32,row*32))
            if row < 8 and frame == 0:
                glyphs.paste(icon.crop((2,2,30,30)),(0,row*28))
    save_asset("WeeklyForecastSprites","forecast.png",atlas)
    save_asset("PlaybackWeatherGlyphs","glyphs.png",glyphs)


def portrait_assets():
    default = Image.open(STUDY/"Default.png").convert("RGBA")
    portrait = default.crop(default.getbbox())
    for name, filename in [("PixelPlanetCharacter","character.png"),("PlanetCharacter","character.png"),
                           ("WeatherhoodVioletLight02","WeatherhoodVioletLight02.png")]:
        save_asset(name,filename,portrait)
    # Solid 64-pixel icon: the crown and eyes peek up from the foreground.
    icon = Image.new("RGB",(64,64),"#b4dbe1")
    draw = ImageDraw.Draw(icon)
    draw.rectangle((0,0,63,12),fill="#94c1d3")
    draw.rectangle((0,32,63,63),fill="#d1e4df")
    small_cloud = empty((32,32))
    cloud(small_cloud,0)
    icon.paste(small_cloud,(-11,15),small_cloud)
    sun(icon,41,18,9)
    face = portrait.resize((round(portrait.width*1.65),round(portrait.height*1.65)),NEAREST)
    icon.paste(face,(-3,29),face)
    icon.resize((1024,1024),NEAREST).save(ASSETS/"AppIcon.appiconset/Weatherhood.png")


def save_vector(name, image):
    """Run-length encode each pixel row to retain a crisp scalable PDF in Xcode."""
    from itertools import groupby
    paths = {}
    for y in range(image.height):
        x = 0
        for color, run in groupby(image.getpixel((column,y)) for column in range(image.width)):
            length = sum(1 for _ in run)
            if color[3]:
                paths.setdefault(color,[]).append(f"M{x} {y}h{length}v1h-{length}z")
            x += length
    elements = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{image.width}" height="{image.height}" viewBox="0 0 {image.width} {image.height}" shape-rendering="crispEdges">']
    for (r,g,b,a),commands in paths.items():
        elements.append(f'<path fill="#{r:02x}{g:02x}{b:02x}" fill-opacity="{a/255:.3f}" d="{"".join(commands)}"/>')
    elements.append("</svg>")
    (ASSETS / (name+".imageset") / (name+".svg")).write_text("\n".join(elements)+"\n")


def controls():
    for name,row in [("Sun",0),("Cloud",4),("Rain",5),("RainSelected",5),("RainWindSelected",5),("TabWeather",2)]:
        icon = weather(row,0)
        if name.endswith("Selected"):
            badge = empty((36,36))
            ImageDraw.Draw(badge).rounded_rectangle((0,0,35,35),radius=4,fill=CREAM,outline=INDIGO,width=2)
            badge.alpha_composite(icon,(2,2))
            icon = badge
        if name == "RainWindSelected":
            ImageDraw.Draw(icon).line([(4,27),(11,27),(13,25),(17,25)],fill=BLUE,width=2)
        save_vector(name,icon)
    masks = {
        "LocationChevron":["K......K","KK....KK",".KK..KK.","..KKKK..","...KK..."],
        "Play":["KK.......","KGKK.....","KGGGKK...","KGGGGGKK.","KGGGGGGGK","KGGGGGKK.","KGGGKK...","KGKK.....","KK......."],
        "Reset":[".....KKKKK..",".K..KK...KK.",".KKKK.....KK",".KKK.......K",".KKKK.......","............","K.......KKK.","KK.....KKKK.","..KKKKKK..K."],
        "TabInformation":["..K....K..","KKKKKKKKKK","KGGGGGGGGK","KKKKKKKKKK","KWKKWKKWWK","KWWWWWWWWK","KWKKWKKWWK","KWWWWWWWWK","KKKKKKKKKK"],
        "TimelineThumb":["..KKKK..",".KGGWGK.","KGGGWGGK","KGGGGGGK","KGGGGGGK",".KGGGGK.","..KKKK.."],
        "CharacterShadow":["...KKKKKKKK...","KKKKKKKKKKKKKK",".KKKKKKKKKKKK."],
        "CharacterGround":[".KKKKKK.KKK..KKKKK."],
        "CharacterWeather":["..B........B.....",".B........B......","B........B.......",".....B.........B.","....B.........B..","...B.........B..."],
        "UmbrellaStem":[".K..",".K..",".K..",".K..",".K..",".K..",".K..",".K..",".K.K","..KK"],
        "UmbrellaCanopy":["........K........","......KKGKK......","....KKGGGGGKK....","...KAGGGWGGGGK...","..KAGGGGWGGGGGK..",".KAGGGGGGGGGGGGK.","KAKKKGGKKKGGKKKGK","KK...KK...KK...KK"],
    }
    colors = {"K":INK,"G":GOLD,"W":WHITE,"B":BLUE,"A":AMBER}
    for name,mask in masks.items():
        icon=empty((max(map(len,mask)),len(mask)))
        for y,row in enumerate(mask):
            for x,char in enumerate(row):
                if char in colors:
                    ImageDraw.Draw(icon).point((x,y),fill=colors[char])
        save_vector(name,icon)
    default=Image.open(STUDY/"Default.png").convert("RGBA")
    figure=default.crop(default.getbbox())
    # The vector rendition uses a compact print palette instead of one path per source tint.
    figure = figure.quantize(colors=20, dither=Image.Dither.NONE).convert("RGBA")
    save_vector("CharacterBody",figure)
    save_vector("TabProfile",figure.crop((4,0,figure.width,figure.height//2+2)))


if __name__ == "__main__":
    controls()
    forecast_atlases()
    portrait_assets()
