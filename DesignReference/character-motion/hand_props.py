"""Portable props on the 100px duck canvas. Neutral grip is (72, 70)."""
import math
from PIL import Image, ImageDraw

INK = "#493547"
CREAM = "#ffedc9"
MINT = "#a9d8cf"


def portable_prop(model, detail, bob, fabric):
    image = Image.new("RGBA", (100, 100))
    d = ImageDraw.Draw(image)
    main, shade, highlight, accent = ["#" + s for s in fabric]
    if model in (0, 1):
        # Low cocoa mug with open handle; flared teacup with tea bag and string.
        d.rounded_rectangle((84, 57, 98, 72), radius=6, outline=INK, width=4)
        d.rounded_rectangle((86, 59, 96, 70), radius=4, outline=highlight, width=2)
        if model == 0:
            d.rounded_rectangle((65, 54, 89, 78), radius=5, fill=main, outline=INK, width=2)
            d.ellipse((65, 52, 89, 58), fill="#77432e", outline=INK)
            d.rectangle((72, 53, 76, 55), fill=CREAM)
            d.rectangle((80, 54, 83, 56), fill=CREAM)
        else:
            d.polygon([(64,54),(91,54),(87,72),(81,77),(73,77),(68,71)],fill=highlight,outline=INK)
            d.ellipse((64,52,91,58),fill="#aa703d",outline=INK)
            d.line([(84,55),(88,58),(86,64)],fill=INK)
            d.rectangle((83,63,88,68),fill=accent,outline=INK)
        d.line([(70,62),(71,67)], fill=CREAM, width=2)
    elif model == 2:
        # The bent straw ends beyond the right edge of the bill even in profile.
        d.line([(83,60),(91,51),(97,51)], fill=INK,width=4)
        d.line([(83,59),(91,50),(97,50)], fill=MINT,width=2)
        d.polygon([(66,57),(91,57),(87,81),(72,81)],fill=MINT,outline=INK,width=2)
        d.polygon([(69,64),(88,63),(85,78),(74,78)],fill="#825039")
        for x,y in [(71,62),(80,64)]:
            d.polygon([(x,y),(x+5,y-1),(x+6,y+3),(x+1,y+5)], fill="#edcb92")
        d.rounded_rectangle((65,55,92,60),radius=2,fill="#d8e9df",outline=INK)
        d.line((69,56,84,56),fill=CREAM)
    elif model in (3, 9):
        # A blue transparent sports bottle and a tall metal vacuum flask with a spout.
        water = model == 3
        d.rounded_rectangle((68,56,86 if water else 89,82),radius=5 if water else 3,
                            fill="#b3e3e8" if water else main,outline=INK,width=2)
        d.rectangle((72,51,82,57),fill=MINT if water else "#babac2",outline=INK)
        d.rectangle((73,49,80,52),fill="#6390ae" if water else shade,outline=INK)
        if water:
            d.polygon([(70,65),(76,66),(84,63),(84,76),(82,79),(72,79)],fill="#74aecb")
            d.line((71,59,71,64),fill="#f4fcf4",width=2)
        else:
            d.rectangle((70,61,87,73),fill=shade)
            d.line((72,58,72,78),fill=highlight,width=2)
            d.line((72,77,86,77),fill=CREAM)
    elif model == 4:
        d.polygon([(74,73),(59,56),(64,49),(73,45),(85,46),(95,52),(98,58)],fill=accent,outline=INK,width=2)
        for x,y in [(62,56),(67,51),(74,48),(83,49),(90,52),(95,57)]:
            d.line((74,72,x,y),fill=shade)
        d.line((74,72,70,79),fill=INK,width=4)
        d.line((74,71,70,78),fill="#cea26e",width=2)
    elif model == 5:
        d.polygon([(78,60),(85,61),(80,80),(77,82),(71,79),(72,76)],fill=MINT,outline=INK,width=2)
        d.ellipse((70,40,96,66),fill=MINT,outline=INK,width=2)
        d.ellipse((73,43,93,63),fill="#e1f1da")
        for i in range(3):
            a = i * math.tau / 3
            blade = [(1,-1),(-3,-5),(-2,-8),(1,-9),(5,-6),(3,-3)]
            d.polygon([(round(83+x*math.cos(a)-y*math.sin(a)),round(53+x*math.sin(a)+y*math.cos(a))) for x,y in blade],fill="#427f88")
        d.ellipse((81,51,85,55),fill=accent,outline=INK)
    elif model == 7:
        d.rounded_rectangle((64,59,91,77),radius=8,fill=main,outline=INK,width=2)
        d.line((68,62,86,62),fill=highlight)
        for x in (74,78,82):
            d.line([(x,70),(x+1,68),(x,66)],fill=CREAM)
    else:
        raise ValueError(model)
    # Five individually shaped marks, placed on the material without obscuring its silhouette.
    patterns = [[(0,0),(3,0)],[(0,0),(0,2),(2,2)],[(0,1),(2,0),(4,1)],
                [(0,0),(2,2),(4,0)],[(0,2),(1,0),(3,0),(4,2)]]
    x,y = {4:(71,53),5:(76,70),7:(68,72)}.get(model,(74,73))
    d.line([(x+dx,y+dy) for dx,dy in patterns[detail]],fill=CREAM if model == 4 else accent)
    if bob:
        raised = Image.new("RGBA", image.size)
        raised.paste(image,(0,round(bob*100/36)))
        return raised
    return image
