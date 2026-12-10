"""Export Weatherhood's original, integer-grid outfit layers (Pillow and NumPy).

Six poses per item are packed consecutively across 20 columns.
Pose 0 looks forward, poses 1..4 match the right-facing walk drawings, pose 5 is the three-quarter turn.
"""
import json
from pathlib import Path

from PIL import Image, ImageDraw

from sprite_grid import ART_SIZE, RIG_SIZE, render_pose, narrow_outline

HERE = Path(__file__).resolve().parent
ASSETS = HERE.parents[1] / "Weatherhood" / "Assets.xcassets"
SIZE = RIG_SIZE
COLUMNS = 20
ITEMS_PER_PAGE = 20
POSES = 6
CLEAR = bytes(4)
INK = bytes.fromhex("29162fff")
# Each ramp is midtone, shade, top light and hardware. The last three pose layers
# (boots, sleeves and hands) share these same colors when SwiftUI moves the arm.
SWATCHES = [
    ("a578b1","724e82","d4a6dc","f8c454"), ("758650","495134","a2ad77","ffe5a3"),
    ("4b6389","303b58","7d98bc","ffcb63"), ("d79b42","946338","ffe39c","6c4f44"),
    ("b17878","744f67","e8a3a0","ffdb94"), ("7b91a3","4e6079","adc6d6","e0ac62"),
    ("9693aa","605b7b","c5bbd2","e1b66c"), ("93806a","64505b","c6af87","eec361"),
    ("708c85","485f63","a1bbb0","ffc965"), ("9d7298","694764","cfa0c0","f4c879"),
]
SLICKERS = [
    ("435882","2d3457","829fc7","f5bc58"), ("4c6789","303d59","8caec9","e5b45b"),
    ("506789","323c5e","8daacd","ffce72"), ("405176","292e4f","778db4","ffc65c"),
    ("525f88","343955","9ba6c8","f6bf59"),
]
GOLD = [
    ("f4b632","ad732f","ffe5a2","fff2d4"), ("eeb449","a56b31","ffe397","fbefc9"),
    ("e6a948","986737","ffda86","fff0bb"), ("f7c75e","b57c37","fff0b5","fff7e1"),
    ("e9ad32","a27631","ffde85","ffeec1"),
]
OLIVE = [
    ("859351","525c36","b9c47a","e7ca78"), ("74874f","48583c","a6b976","eac077"),
    ("91a268","5b6646","cad696","e0bd76"), ("78885b","4a5640","afb88c","d9bd74"),
    ("93965b","5d603b","bfc581","edce86"),
]

def swatch_for(slot, model, detail):
    if slot == "Neck" and model == 0:
        return ("97abba","60768a","c8dce2","e9e2bd")
    if slot == "Raincoat": return SLICKERS[(model + detail) % len(SLICKERS)]
    if slot in ("Eyes", "Neck") or (slot == "Held" and model == 6):
        return GOLD[(model + detail) % len(GOLD)]
    if slot == "Back": return OLIVE[(model + detail) % len(OLIVE)]
    return SWATCHES[(detail + model * 3 + SLOTS.index(slot)) % len(SWATCHES)]

SLOTS = ["Tee","LongSleeve","Jacket","Puffer","Raincoat","Eyes","LowerFace","Neck","Hands","Back","Held"]

def rgba(code):
    return bytes.fromhex(code+"ff")

class Tile:
    def __init__(self, swatch):
        self.rows = [[CLEAR]*SIZE for _ in range(SIZE)]
        self.clip = None
        self.palette = dict(zip("bsha", map(rgba, swatch)))
        self.palette.update(k=INK, w=rgba("fff0bc"), p=rgba("a578b1"), d=rgba("724e82"),
                            c=rgba("975c39"), i=rgba("d3e4df"), u=rgba("68413f"),
                            l=rgba("263342"), g=rgba("647d89"), v=rgba("919eab"))

    def dot(self,x,y,c):
        if 0<=x<SIZE and 0<=y<SIZE and (self.clip is None or (x,y) in self.clip):
            self.rows[y][x] = self.palette[c]

    def bar(self,x,y,w,h,c):
        for dy in range(h):
            for dx in range(w):
                self.dot(x+dx,y+dy,c)

    def line(self,x,y,xx,yy,c):
        steps = max(abs(xx-x), abs(yy-y), 1)
        for i in range(steps+1):
            self.dot(round(x+(xx-x)*i/steps),round(y+(yy-y)*i/steps),c)

    def stamp(self,x,y,pattern):
        for dy,row in enumerate(pattern.split("/")):
            for dx,col in enumerate(row):
                if col != ".": self.dot(x+dx,y+dy,col)

    def panel(self,x,y,spans):
        for dy,(left,right) in enumerate(spans):
            for dx in range(left,right+1):
                for a,b in [(0,-1),(-1,0),(1,0),(0,1)]:
                    self.dot(x+dx+a,y+dy+b,"k")
        for dy,(left,right) in enumerate(spans):
            self.bar(x+left,y+dy,right-left+1,1,"s" if dy==len(spans)-1 else "b")

def clothing(t,slot,cut,detail,view,bob):
    # Fitted blocks share a neckline and sleeve head across poses. The outer shell gains ease at
    # shoulders, underarm and hem separately; the hand, feet and bill retain their body anchors.
    chest={"front":21,"turn":22,"side":23}[view]
    center={"front":18,"turn":19,"side":20}[view]
    left,right={"front":(10,25),"turn":(11,25),"side":(12,26)}[view]
    ease={"Tee":0,"LongSleeve":0,"Jacket":1,"Puffer":2,"Raincoat":2}[slot]
    left-=ease
    right+=ease
    hem={"Tee":8,"LongSleeve":9,"Jacket":10,"Puffer":10,"Raincoat":11}[slot]
    length=hem+[0,0,1,0,1,0,0,1,0,1][cut]
    y=19+bob
    shoulder = (left+1, right-2)
    hip = (left, right)
    silhouette = [(center-4, center+3), shoulder]
    for dy in range(2,length):
        if slot in ("Jacket","Raincoat") and dy >= length-3:
            silhouette.append((left-1, right+1 if dy < length-1 else right))
        elif dy == length-1:
            silhouette.append((left+2, right-1))
        else:
            silhouette.append(hip)
    t.panel(0,y,silhouette)
    # Embroidery, zip and quilting never poke through the cut edge, even on the three-quarter pose.
    t.clip={(x,y+dy) for dy,(first,last) in enumerate(silhouette) for x in range(first,last+1)}
    for dy,(first,last) in enumerate(silhouette[2:],start=2):
        if 2 <= dy <= 4: t.bar(first+1,y+dy,2,1,"h")
        if dy > 3: t.bar(last-1,y+dy,2,1,"s")
        if dy == length-2: t.bar(first+1,y+dy,3,1,"s")
        if dy==2: t.bar(first+2,y+dy,max(1,(chest-first)//2),1,"h")
        if slot in ("Puffer","Jacket","Raincoat") and dy==length-2: t.bar(first,y+dy,last-first+1,1,"s")
    width=right-left
    # Ten construction details shared by cut families (e.g. raglan vs. bib).
    if cut==0: t.stamp(chest-2,y,"h...h/.hah./..a..")
    elif cut==1: t.stamp(15,y,"h......h/.h....h./..h..h..")
    elif cut==2: t.stamp(chest-4,y,"..haaah../..sbbbs../..sbbbs../..sssss..")
    elif cut==3: t.stamp(chest-4,y,"h...h.../.h.h.hh./..h..hhh")
    elif cut==4: t.stamp(14,y+1,"aa....aa/aa....aa/aaaaaaaa/abbbbbaa")
    elif cut==5: t.stamp(15,y,"hhhhhhhh/hshsshsh/ssbssbss")
    elif cut==6: t.stamp(14,y+1,"....hhhh/...hh.../..hh..../.hh...../hh......")
    elif cut==7: t.stamp(chest-5,y,"ssssssss/.ahhhhsa/..ahhsa./...aha..")
    elif cut==8: t.stamp(15,y+1,"h.h.h.h./h.h.h.h./.h.h.h.h")
    else: t.stamp(chest-4,y,"..ahhah./.ahbbbh./.abbbbs./.ssssss.")
    if slot=="LongSleeve": t.stamp(13,y+3,"h../hs./hbs/.hs")
    elif slot=="Jacket":
        t.line(chest,y+1,chest,y+length-1,"s")
        t.stamp(chest-4,y+4,"hhh/.s.")
    elif slot=="Puffer":
        for dy in [3,6,9]:
            if dy<length: t.bar(left+1,y+dy,width-1,1,"s")
        t.stamp(chest-1,y,"haa/.sa")
    elif slot=="Raincoat":
        # The lowered hood leaves the purple crown and bill visible below the umbrella.
        t.stamp(center-7,y,"hhhhhhsssssss/.bbbbbhhsssss/..bssbbhssss./...sssbss....")
        pockets = ["hhh/hbs/.ss", "aha/bbs/sss", "hhha/ssbs", "s.h/sbh/sss", "ahh/s.a",
                   ".hh/hbs/hss", "a.h/hbb/.ss", "hh./bbh/ss.", "ha./sbh/.bs", ".hh/ahb/sss"]
        t.stamp(chest+1,y+5,pockets[cut])
        t.bar(right-2,y+2,1,2,"h")
    # Bottom band, side tab, pocket, piping, toggle, monogram, checker, cuff, zip, or vent.
    ornament=["aaahhh","h./a./a.","hhha/hbbh/.ss.","ahhhh","a.a/.h.","h.a/aha",
              "haha/ahah","hh./saa","ws/w./ws","a..a/.ss."]
    t.stamp(left+1+(detail%3),y+length-3,ornament[detail])
    if slot in ("Jacket","Raincoat"):
        t.line(chest,y+2,chest,y+length-2,"s")
        t.dot(chest,y+2,"h")
    t.clip=None

# The dark lens surface stays large enough to read between the mustard rim and its reflection.
LENSES = [
    "bbbbbbb/bwllllb/bvglllb/blllllb/.bbbbb.", "bbbbbbb/bvvgllb/blllllb/.blllb./..bbb..",
    ".bbbbbb/bvglllb/blllllb/bllllb./.bbbb..", "bbbbbbb/bvglllb/bllgllb/blllllb/bbbbbb.",
    "..bbbbb/.bvgllb/blllllb/bllllb./.bbbb..", "bbbbbb./bvgllb./bllllb./.bllb../..bb...",
    ".bbbbbb/bvvlllb/bllgllb/blllllb/..bbbbb", ".bbbbbb/bvglllb/blllllb/.blllb./..bbb..",
    "bbbbbbb/bvvgglb/blllllb/.blllb./.bbbbb.", "bbbbbbb/bvllglb/blllllb/blllllb/.bbbb..",
]
MASKS=[".kkkkkk./kbbbbbbk/kshhhbbk/.kssssk.","..kkkkk./.khbbbbk/kbbbbbbk/.ksssk..",
       ".kkkkkkk/khaabbbk/kbbbsssk/.kkkkkk.","..kkk.../.khbbkk./kbbbbbbk/.kksssk.",
       ".kkkkkkk/khbbabbk/ksbbabbk/.kkkkkk.",".kkkkkk./khhbbbbk/kbbbsssk/ksskk...",
       ".kkkkkkk/khbbshhk/kbbbsssk/.kkkkkk.","..kkkk../.khbbbk./kbbbssbk/.kksssk.",
       ".kkkkkk./khaahbbk/kbssbbsk/.ksbbsk.","..kkkkkk/.khbbhbk/kbbssbbk/.kkssssk"]
BAGS=[".kkkk./kbhhbk/kbbbbk/kahhak/kbssbk/.kkkk.","..kk../.kbbk./khbbbk/kabbbk/kssssk/.kkkk.",
      ".kkkkkk./khhhhhbk/kbbbbbbk/kbaaaabk/.kkkkkk.","..kk../.kbbk./kbbbsk/kbaaak/kbbssk/.kkkk.",
      ".kkkkkk/khaaabk/kbbssbk/kbbbbbk/.kkkkk.",".kkkkk./khbbhbk/kbssbbk/kbbbbbk/.kkkkk.",
      "..kkk../.khbbk./khbbbbk/kbbsbbk/.ksssk.","kkkkkk/kahhak/kbbbbk/kbaabk/kssssk/kkkkkk",
      "..kk../.khbk./.kbbk./kbbbbk/kbssbk/.kkkk.","..kkkk./.khbbbk/kbbbbbk/kbhhhbk/ksssbk./.kkkk.."]
def accents(t,x,y,index):
    t.stamp(x,y,["h","aa",".h/ha","h.a","a/h"][index])

def accessory(t,slot,model,detail,view,bob):
    front=view=="front"
    turn=view=="turn"
    if slot=="Eyes":
        y=9+bob
        near = {"front":13,"turn":15,"side":19}[view]
        far = {"front":21,"turn":23,"side":None}[view]
        # Amber frame, smoked lenses and a single cool reflection read at street scale.
        t.line(near-5,y+2,near,y+1,"b")
        lens = LENSES[model]
        t.stamp(near,y,lens)
        if far is not None:
            t.bar(near+4,y+1,far-near-2,1,"b")
            t.stamp(far,y,"/".join(row[:3]+row[-2:] for row in lens.split("/")))
        accents(t,near+1,y,detail)
        # A sun kerchief is part of the glasses look. A winter scarf replaces it in the renderer.
        x={"front":13,"turn":14,"side":15}[view]; y=19+bob
        t.panel(x,y,[(0,11),(2,11),(3,10),(5,9),(7,8)])
        t.line(x+2,y+1,x+8,y+3,"s")
        t.stamp(x-2,y,"hs/bs")
    elif slot=="LowerFace":
        x,y=(20 if front else (22 if turn else 25)),14+bob
        t.line(x-4,y,x,y+2,"s")
        if front or turn:t.line(x+7,y+2,x+(10 if turn else 12),y-1,"s")
        t.panel(x,y,[(1,7),(0,8),(0,9),(1,8),(2,6)])
        t.stamp(x,y,MASKS[model])
        t.bar(x+2,y+3,5,1,"s")
        accents(t,x+2,y+2,detail)
        if detail==3: t.stamp(x+7,y+2,"ah/.a")
    elif slot=="Neck":
        if model==0:
            # A loose blue-gray cowl follows the cheek and sits below the bill.
            x={"front":10,"turn":11,"side":12}[view]
            y=18+bob
            t.panel(x,y,[(0,3),(0,7),(1,13),(3,14),(6,15),(9,14)])
            t.stamp(x+1,y,"hh/hhb/bbs")
            t.stamp(x+10,y+2,".hh/bbs/ss.")
            accents(t,x+5,y+2,detail)
            return
        # Ribbed wool hat and scarf use one dye lot. Cap sits just above the eyebrows.
        cx = {"front":18,"turn":19,"side":20}[view]
        t.panel(cx-10,bob,[(6,13),(3,16),(2,17),(1,18),(0,19),(0,20),(1,19)])
        t.stamp(cx-7,bob,".hh/bbs")
        for dx in range(3,18,4): t.bar(cx-10+dx,bob+4,1,2,"s")
        t.bar(cx-6,bob+2,4,1,"h")
        y=18+bob
        x=13 if front else (14 if turn else 15)
        t.panel(x,y,[(1,10),(0,11),(1,10)])
        hang=2+model%5
        if model>=5: t.stamp(x+2,y+2,"aaahh/.bbs./..ss.")
        for dy in range(hang):
            offset=dy//2 if model in [2,4,7,9] else 0
            t.bar(x+1+offset,y+2+dy,2+model//5,1,"s" if dy==hang-1 else "b")
        accents(t,x+2,y+hang,detail)
        if detail==3: t.stamp(x+4,y+hang+2,"h./.s")
    elif slot=="Hands":
        # The gloved palm is drawn last; the renderer moves it together with the held object.
        x,y= (18 if front else (22 if turn else 25)),24+bob
        shapes=[".sk./khbk/kbbk/.kk.",".kk../khbkk/kbbbk/.kkk.",".k.k./kbbbk/kbssk/.kkk.",
                ".kkk./khbbk/.kbbk/..kk.",".k.k./kbbkk/kbbbk/.kkk.",".kk../khbk./kbbkk/.kbsk/..kk.",
                ".kkk/khbk/kbsk/.kk.",".kkk./khhbk/.ksbk/..kk.",".k.k/kbbk/kbbk/ksbk/.kk.",
                ".kk../kbbkk/khbbk/ksbbk/.kkk."]
        t.stamp(x,y,shapes[model]);accents(t,x+1,y+1,detail)
        if model==7: t.stamp(x-1,y+3,"ahh" if detail==1 else "saa/.s.")
    elif slot=="Back":
        x=5 if front else (6 if turn else 7)
        y=20+bob
        t.panel(x,y+1,[(1,4),(0,5),(0,6),(0,6),(0,6),(0,6),(1,5)])
        t.stamp(x,y,BAGS[model])
        t.bar(x+1,y+2,1,3,"h")
        t.line(x+4,y+1,x+9,y-1,"k")
        t.line(x+9,y-1,x+12,y+2,"s")
        t.line(x+4,y,x+9,y-2,"b")
        accents(t,x+2,y+3,detail)
        if detail==3: t.stamp(x+5,y+4,".a/.h/.s")
    else:
        handheld(t,model,detail,view,bob)

def handheld(t,model,detail,view,bob):
    front=view=="front"
    x=17 if front else (22 if view=="turn" else 25)
    y=20+bob
    if model in [0,1]:
        tea=model==1
        t.stamp(x-1,y,".kkkkkk../kwccccwk./kbhhhbbkk/kbhbbbs.k/kbbbbbsbk/.kssssk../..kkkk...")
        if tea: t.stamp(x+3,y+1,"ia/w./wa")
        else: t.stamp(x+2,y+1,"ww/.w")
        t.stamp(x+1,y-4,".i/../w./.i")
    elif model in [2,3]:
        # Brown espresso and large square ice are visible through the takeaway cup.
        pattern="....kk./...ab../.kkkkkk/kiwiiik/.cwcuk./.kccik./.khusk./.kccsk./..kkk.." if model==2 else "..kkk../.kbbbk./..kik../.khiik./kwhbbik/kibbssk/kwhhbbk/.kbbsk./..kkk.."
        t.stamp(x-1,y-2,pattern)
    elif model==4:
        t.stamp(x-4,y-5,"..kkkkkk../.khhbhhhkk/khhhbshbbk/kbhbshbssk/.kbbsbbsk./..kbsbsk.../...kbsk..../....ak...../....sk.....")
    elif model==5:
        t.stamp(x-1,y-5,"..kkkk../.khhhhk./khwbbgbk/kbvghbbk/kbbvggbk/.kbsbbk./..kkkk../...hk.../...ak.../...sk...")
    elif model in [6,8]:
        # For umbrellas the renderer registers this tile eight pixels above the body:
        # keep the grip in the hand while leaving two rows between scallops and hood.
        cx=18 if front else (20 if view=="turn" else 22)
        t.line(cx,5+bob,x+1,y+13,"k")
        t.line(cx+1,6+bob,x+2,y+12,"g")
        # A broad warm canopy with only two ribs. The scallops occupy the bottom row.
        t.stamp(cx-12,bob,"...........kkk.........../.......kkkkhhbkkk......../.....kkhhhbhhhhbbkkk...../...kkhhhhbshhhhhbbbskk.../.kkhhhhhbshhhhhhbbbsbbkk./khhhhhhbshhhhhhhbbbsbbbbk/kkssskkkkksskkkkksskkkkkk")
        if model==8:t.stamp(cx-7,2+bob,"ww..../.www../....ww")
        t.stamp(x,y+12,"kb../kb.k/.bbk")
    elif model==7:
        t.stamp(x,y+1,".kkkkkk./khhhhbbk/kbbaabbk/khbaabsk/.kssssk./..kkkk..")
        if detail==3: t.stamp(x+6,y+2,"kk/.a/.k")
    elif model==9:
        t.stamp(x,y-2,".kkkk./.khhk./.kssk./khhhbk/kbbabk/kbhhhk/kbbssk/kbbbsk/.kkkk.")
    if model in [6,8]:
        accents(t,cx-6,4+bob,detail)
    else:
        accents(t,x+1,y+(1 if model in [4,5] else 3),detail)

def finish_item(tile, slot, model, detail, view, bob):
    source = Image.frombytes("RGBA", (SIZE, SIZE), b"".join(b"".join(row) for row in tile.rows))
    image = render_pose(source)
    # These marks live on the finer grid. Clip them to fabric so a moving
    # collar, lens, glove or cup can never acquire floating details.
    marks = Image.new("RGBA", image.size)
    draw = ImageDraw.Draw(marks)
    scale = ART_SIZE / SIZE

    def seam(x, y, dx, dy, shade):
        start = (round(x * scale), round((y + bob) * scale))
        end = (round((x + dx) * scale), round((y + dy + bob) * scale))
        draw.line((start, end), fill=tuple(tile.palette[shade]))

    if slot in SLOTS[:5]:
        x = {"front": 21, "turn": 22, "side": 23}[view]
        if slot in ("Jacket", "Raincoat"):
            for y in (23, 25, 27):
                seam(x - 0.3, y, 0.65, 0, "h")
        elif slot == "Puffer":
            seam(x - 4, 24.4, 2.8, 0, "h")
            seam(x + 1, 27.4, 1.8, 0, "s")
        else:
            seam(x - 2.3, 20, 1.5, 0.6, "h")
            seam(x + 1, 25.5, 1, -0.6, "s")
    elif slot == "Eyes":
        x = {"front": 13, "turn": 15, "side": 19}[view]
        seam(x + 1.8, 11.5, 1.5, -1, "i")
    elif slot == "Back":
        x = {"front": 5, "turn": 6, "side": 7}[view]
        seam(x + 1.3, 24.1, 3, 0, "s")
        seam(x + 3.8, 24.4, 0, 1, "a")
    elif slot == "Hands":
        x = {"front": 18, "turn": 22, "side": 25}[view]
        seam(x + 1.2, 26.1, 1.3, 0.3, "s")
    elif slot == "LowerFace":
        x = {"front": 20, "turn": 22, "side": 25}[view]
        seam(x + 2, 16.2, 3 + detail % 2, 0, "h")
    elif slot == "Neck":
        x = {"front": 13, "turn": 14, "side": 15}[view]
        for offset in (1, 3, 5):
            seam(x + offset, 19.1, 0.5, 0.7, "s")
    elif slot == "Held":
        x = {"front": 17, "turn": 22, "side": 25}[view]
        if model in (6, 8):
            crown = {"front": 18, "turn": 20, "side": 22}[view]
            seam(crown + 1, 1.3, 3, 3.5, "s")
        elif model in (4, 5):
            seam(x + 1, 16.5, 2, 2.5, "h")
        else:
            seam(x + 0.8, 22, 0, 1.6, "h")

    # Preserve all silhouette/ink edges, including thin straps and the umbrella shaft.
    ink = tuple(INK)
    box = marks.getbbox()
    if box:
        for y in range(box[1], box[3]):
            for x in range(box[0], box[2]):
                color = marks.getpixel((x, y))
                base = image.getpixel((x, y))
                if color[3] and base[3] and base != ink:
                    image.putpixel((x, y), color)
    return narrow_outline(image, [tuple(INK)])


def build():
    fabrics = bytearray()
    for slot_no,slot in enumerate(SLOTS):
        count = 100 if slot_no < 5 else 50
        base_directory = ASSETS / f"Wardrobe{slot}.imageset"
        manifest = (base_directory / "Contents.json").read_bytes()
        fingerprints = set()
        preview = Image.new("RGBA", (5 * ART_SIZE, ART_SIZE))
        for index in range(count):
            page, local_index = divmod(index, ITEMS_PER_PAGE)
            if local_index == 0:
                page_count = min(ITEMS_PER_PAGE, count - index)
                sheet = Image.new("RGBA", (COLUMNS * ART_SIZE, page_count * POSES // COLUMNS * ART_SIZE))
            model, detail = divmod(index, 10 if slot_no < 5 else 5)
            swatch = swatch_for(slot, model, detail)
            if slot_no < 5:
                fabrics.extend(bytes.fromhex(swatch[0]))
            for pose in range(POSES):
                view = "front" if pose == 0 else ("turn" if pose == 5 else "side")
                bob = (pose - 1) % 2 if view == "side" else 0
                tile = Tile(swatch)
                if slot_no < 5:
                    clothing(tile, slot, model, detail, view, bob)
                else:
                    accessory(tile, slot, model, detail, view, bob)
                image = finish_item(tile, slot, model, detail, view, bob)
                if pose == 0:
                    fingerprint = image.tobytes()
                    assert fingerprint not in fingerprints, (slot, index)
                    fingerprints.add(fingerprint)
                row, col = divmod(local_index * POSES + pose, COLUMNS)
                sheet.paste(image, (col * ART_SIZE, row * ART_SIZE))
                if index == 0 and pose < 5:
                    preview.paste(image, (pose * ART_SIZE, 0))
            if local_index == page_count - 1:
                name = f"Wardrobe{slot}" if page == 0 else f"Wardrobe{slot}Page{page + 1}"
                directory = ASSETS / f"{name}.imageset"
                directory.mkdir(exist_ok=True)
                (directory / "Contents.json").write_bytes(manifest)
                sheet.save(directory / "atlas.png", compress_level=9)
        if slot_no < 5:
            preview.save(ASSETS / f"Wear{slot}.imageset" / "strip.png")
    for name, lifts in [("ColdCupWalk", [0,0,0,0]), ("ColdCupActing", [0,0,1,2,3,4,4,3,2,1,0])]:
        strip = Image.new("RGBA", (len(lifts) * ART_SIZE, ART_SIZE))
        for step, lift in enumerate(lifts):
            tile = Tile(swatch_for("Held", 2, 0))
            bob = step % 2 if name == "ColdCupWalk" else 0
            handheld(tile, 2, 0, "side", bob)
            cup = finish_item(tile, "Held", 2, 0, "side", bob)
            strip.paste(cup, (step * ART_SIZE, -round(lift * ART_SIZE / SIZE)))
        strip.save(ASSETS / f"{name}.imageset" / "strip.png")
    dataset = ASSETS/"WardrobeFabrics.dataset"
    dataset.mkdir(exist_ok=True)
    (dataset/"colors.rgb").write_bytes(fabrics)
    (dataset/"Contents.json").write_text(json.dumps({"data":[{"filename":"colors.rgb","idiom":"universal"}],"info":{"author":"xcode","version":1}},indent=2)+"\n")

if __name__=="__main__":
    build()
