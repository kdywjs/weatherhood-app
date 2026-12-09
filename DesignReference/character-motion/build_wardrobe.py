"""Export Weatherhood's original, integer-grid outfit layers (Python standard library).

Atlas columns are itemIndex % 10; rows are (itemIndex // 10) * 6 + pose.
Pose 0 looks forward, poses 1..4 match the right-facing walk drawings, pose 5 is the three-quarter turn.
"""
import json
import struct
import zlib
from pathlib import Path

HERE = Path(__file__).resolve().parent
ASSETS = HERE.parents[1] / "Weatherhood" / "Assets.xcassets"
SIZE = 36
POSES = 6
CLEAR = bytes(4)
INK = bytes.fromhex("381638ff")
# Curated textile palettes: fabric, shadow, highlights, signature embroidery.
SWATCHES = [
    ("86ad9c","466e67","bdd3aa","ffd58f"), ("ce806d","8c525b","f8b58b","fff1c5"),
    ("8096bf","4b577b","b3cbe0","f3ba87"), ("ccaa69","94744d","f7dca3","5f9388"),
    ("ae89ad","715973","ddbdc9","f4df93"), ("7295a0","465869","acd1cf","d7aa78"),
    ("a3a270","6a704f","dbd19c","bb6c64"), ("c98495","92576d","f4bbbd","a1cdba"),
    ("8988af","535573","c3b6d1","e8b572"), ("ab937e","775e59","d6c4a9","95bcca"),
]
SLOTS = ["Tee","LongSleeve","Jacket","Puffer","Raincoat","Eyes","LowerFace","Neck","Hands","Back","Held"]

def rgba(code):
    return bytes.fromhex(code+"ff")

class Tile:
    def __init__(self, swatch):
        self.rows = [[CLEAR]*SIZE for _ in range(SIZE)]
        self.clip = None
        self.palette = dict(zip("bsha", map(rgba, swatch)))
        self.palette.update(k=INK, w=rgba("ffead0"), p=rgba("b67fbd"), d=rgba("754b80"),
                            c=rgba("83503a"), i=rgba("d9e7dc"), u=rgba("744334"))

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

# Hand-cut hood rows, top to collar: (left edge, right edge, left fabric width, right fabric width).
# Each opening follows the painted bill/eyes. A profile has a crown and a deep back, with no far cheek.
HOOD = {
    "front": [(11,24,14,0),(9,26,18,0),(8,27,20,0),(7,28,8,7),(6,29,6,5),
              (6,29,5,4),(6,29,4,3)] + [(6,29,4,3)]*8 +
             [(7,29,4,3),(8,28,4,3),(9,27,5,4),(11,26,6,5)],
    "turn": [(12,25,14,0),(10,27,18,0),(9,28,20,0),(8,29,10,6),(7,30,8,4),
             (7,30,7,3),(7,30,6,2)] + [(7,30,6,2)]*5 +
            [(7,29,6,0),(7,29,6,0),(7,29,6,0),(8,29,6,0),(9,28,6,0),
             (10,27,7,0),(11,26,8,3)],
    "side": [(14,24,11,0),(12,26,15,0),(11,27,17,0),(10,28,11,5),(9,29,10,3),
             (8,29,8,2),(8,29,7,0)] + [(8,29,6,0)]*8 +
            [(9,28,6,0),(10,27,6,0),(11,26,7,0),(12,26,8,0)]
}

def hood(t,view,bob):
    pixels=set()
    for row,(left,right,near,far) in enumerate(HOOD[view],start=1+bob):
        pixels.update((x,row) for x in range(left,left+near))
        pixels.update((x,row) for x in range(right-far+1,right+1))
    for x,y in pixels:
        edge = any((x+dx,y+dy) not in pixels for dx,dy in ((-1,0),(1,0),(0,-1),(0,1)))
        color = "k" if edge else ("h" if (x-2,y-1) not in pixels else "b")
        if not edge and (x+2,y+1) not in pixels: color="s"
        t.dot(x,y,color)

def clothing(t,slot,cut,detail,view,bob):
    # Fitted blocks share a neckline and sleeve head across poses. The outer shell gains ease at
    # shoulders, underarm and hem separately; the hand, feet and bill retain their body anchors.
    chest={"front":19,"turn":21,"side":23}[view]
    center={"front":19,"turn":20,"side":20}[view]
    left,right={"front":(12,26),"turn":(12,27),"side":(12,26)}[view]
    ease={"Tee":0,"LongSleeve":0,"Jacket":1,"Puffer":2,"Raincoat":2}[slot]
    left-=ease
    right+=ease
    hem={"Tee":8,"LongSleeve":9,"Jacket":10,"Puffer":10,"Raincoat":11}[slot]
    length=hem+[0,0,1,0,1,0,0,1,0,1][cut]
    y=19+bob
    if slot=="Raincoat": hood(t,view,bob)
    silhouette=[(center-4,center+4),(left+1,right-1)]
    for dy in range(2,length):
        rounded=1 if dy==length-1 else 0
        flare=1 if slot in ("Jacket","Raincoat") and dy>=length-4 else 0
        silhouette.append((left+rounded-flare,right-rounded+flare))
    t.panel(0,y,silhouette)
    # Embroidery, zip and quilting never poke through the cut edge, even on the three-quarter pose.
    t.clip={(x,y+dy) for dy,(first,last) in enumerate(silhouette) for x in range(first,last+1)}
    for dy,(first,last) in enumerate(silhouette[2:],start=2):
        t.dot(first,y+dy,"s")
        if view!="front": t.dot(first+1,y+dy,"s")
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
        t.stamp(chest-4,y+1,"hh.bb/.h.sa")
        t.bar(left+1,y+length-2,width-1,1,"a")
    # Bottom band, side tab, pocket, piping, toggle, monogram, checker, cuff, zip, or vent.
    ornament=["aaahhh","h./a./a.","hhha/hbbh/.ss.","ahhhh","a.a/.h.","h.a/aha",
              "haha/ahah","hh./saa","ws/w./ws","a..a/.ss."]
    t.stamp(left+1+(detail%3),y+length-3,ornament[detail])
    if slot in ("Jacket","Raincoat"):
        t.line(chest,y+2,chest,y+length-2,"s")
        t.dot(chest,y+2,"h")
    t.clip=None

LENSES=[".kkk./khbbk/ksbsk/.kkk.","kkkkkk/khbbsk/.kssk./..kk..","..kkkk/.khbbk/kbbssk/.kkkk.",
        "kkkkkk/kahbbk/kbbssk/.kkkk.","...kkk/.kkbbk/khbssk/.kkkk.","kkkkk/kbbbk/.ksk./..k..",
        ".kkkkk/khhbbk/kbbbsk/..kkk.","..kkk./.khbbk/kbbbk./.kkk..","kkkkkk/khhbsk/.kkkk.",
        "kk..kk/khkkbk/.kbsk./..kk.."]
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
        if front:
            t.bar(9,y+1,17,1,"k")
            for x in [10,20]: t.stamp(x,y,LENSES[model])
        elif turn:
            t.line(11,y+1,27,y+1,"k")
            t.stamp(15,y,LENSES[model])
            # The far lens foreshortens at the temple instead of sliding a full front pair across the face.
            far="/".join(row[::2] for row in LENSES[model].split("/"))
            t.stamp(25,y,far)
        else:
            t.line(13,y+1,25,y+2,"k");t.stamp(22,y,LENSES[model])
        accents(t,21 if front else (16 if turn else 23),y+1,detail)
        # Preserve a dark rim but let the original facial expression read through the glass.
        for row in t.rows:
            for i,col in enumerate(row):
                if col!=CLEAR and col!=INK: row[i]=col[:3]+bytes([146])
    elif slot=="LowerFace":
        x,y=(13 if front else (19 if turn else 25)),13+bob
        t.line(x-4,y,x,y+2,"s")
        if front or turn:t.line(x+7,y+2,x+(10 if turn else 12),y-1,"s")
        t.stamp(x,y,MASKS[model])
        accents(t,x+2,y+2,detail)
        if detail==3: t.stamp(x+7,y+2,"ah/.a")
    elif slot=="Neck":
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
        x=9 if front else (8 if turn else 7)
        y=20+bob
        t.stamp(x,y,BAGS[model])
        t.line(x+4,y+1,x+9,y-1,"s")
        t.line(x+9,y-1,x+12,y+2,"h")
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
        t.stamp(x,y,".kkkkk../kwcucwkk/kabbbksk/kbbhbkkk/kbbssk../.kkkk...")
        if tea:t.stamp(x+3,y+1,"..w/w.s/..a")
        t.stamp(x+2,y-4,".w/../w./.w")
    elif model in [2,3]:
        pattern="....k./...a../.kkkkk/kwcwik/.kccsk/.kccsk/.kask./..kk.." if model==2 else "..kk../.kaak./..kk../.khbbk/kihbbk/kbabhk/.kbbk./.kkkk."
        t.stamp(x,y-1,pattern)
    elif model==4:
        t.stamp(x-4,y-4,"..kkkkkk../.khahhhbkk/khhabbhbbk/kabahbbbk./.kabbbbk../..kabbk.../...kbk..../....ak....")
    elif model==5:
        t.stamp(x-1,y-5,"..kkkk../.kabbbk./khshbsbk/khbbahbk/kabsshbk/.kbbbak./..kkkk../...kk.../...ab.../...sk...")
    elif model in [6,8]:
        # For umbrellas the renderer registers this tile eight pixels above the body:
        # keep the grip in the hand while leaving two rows between scallops and hood.
        cx=18 if front else (20 if view=="turn" else 22)
        t.line(cx,5+bob,x+1,y+13,"s")
        t.stamp(cx-12,bob,"...........kkk.........../........kkkahaakk......../.....kkhhhbhabbbabkk...../...kkhhbhbbhabbbabbakk.../.kkhhhbhbbahabbbabbabkk../khhhhbhbbbahaabbbabbabbbk/kkkkkbkkkkkbkkkkkkbkkkkkk")
        if model==8:t.stamp(cx-7,2+bob,"ww..../.www../....ww")
        t.stamp(x,y+12,"kb/kb/.kk")
    elif model==7:
        t.stamp(x,y+1,".kkkkkk./khaahbbk/kbbbabbk/kahhhhbk/.kssssk./..kkkk..")
    elif model==9:
        t.stamp(x,y-2,".kkkk./.khhk./.kkkk./khhbbk/kbbabk/kbbbsk/kbbbsk/.kkkk.")
    if model in [6,8]:
        accents(t,cx-6,4+bob,detail)
    else:
        accents(t,x+1,y+(1 if model in [4,5] else 3),detail)

def png(w,h,rows):
    def chunk(tag,content):
        return struct.pack(">I",len(content))+tag+content+struct.pack(">I",zlib.crc32(tag+content))
    return (b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",w,h,8,6,0,0,0))+
            chunk(b"IDAT",zlib.compress(b"".join(b"\0"+row for row in rows),9))+chunk(b"IEND",b""))

def build():
    for slot_no,slot in enumerate(SLOTS):
        count=100 if slot_no<5 else 50
        sheet_rows=[bytearray(SIZE*10*4) for _ in range(SIZE*POSES*(count//10))]
        fingerprints=set()
        for i in range(count):
            model,detail=divmod(i,10 if slot_no<5 else 5)
            swatch=SWATCHES[(detail+model*3+slot_no)%len(SWATCHES)]
            for pose in range(POSES):
                view="front" if pose==0 else ("turn" if pose==5 else "side")
                bob=(pose-1)%2 if view=="side" else 0
                tile=Tile(swatch)
                if slot_no<5: clothing(tile,slot,model,detail,view,bob)
                else: accessory(tile,slot,model,detail,view,bob)
                packed=[b"".join(row) for row in tile.rows]
                if pose==0:
                    fingerprint=b"".join(packed)
                    assert fingerprint not in fingerprints, (slot,i)
                    fingerprints.add(fingerprint)
                y0=((i//10)*POSES+pose)*SIZE
                x0=(i%10)*SIZE*4
                for y,row in enumerate(packed):
                    sheet_rows[y0+y][x0:x0+SIZE*4]=row
        directory=ASSETS/f"Wardrobe{slot}.imageset"
        directory.mkdir(exist_ok=True)
        (directory/"atlas.png").write_bytes(png(SIZE*10,len(sheet_rows),sheet_rows))
        (directory/"Contents.json").write_text(json.dumps({"images":[{"filename":"atlas.png","idiom":"universal"}],"info":{"author":"xcode","version":1}},indent=2)+"\n")

if __name__=="__main__":
    build()
