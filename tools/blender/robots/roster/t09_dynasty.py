"""Dragon Dynasty, levels 41-45: East Asian legends in armour."""
from mathutils import Vector
from armour import *
from materials import paint, GOLD
from roster import robot


@robot(41, "Ronin")
def ronin():
    """Straw hat over a shadowed visor, violet scarf tails, long tan banner cloth across black armour."""
    r = body("Ronin", "Athletic", paint("black", plate="#2a282e", plate2="#1f1e22", edge="#5c5660", straw="#c2a064", cloth="#a8803c", tan="#d0aa5c", purple="#7a2fb0", brown="#4a3a34"),
             glow=(235, 70, 255), grime=.2, finish={"armour": "Matte"})
    y = chest(r, "ridge", "plate", "plate2")
    r.poly("brown", [(.05, .4), (.2, .44), (.1, -.1), (0, -.14)], .08, (0, y - .02, 1.3), (-3, 0, 10), bevel=.015, mir=True)
    r.joint("Torso")
    r.poly("dark", [(-.46, .2), (.46, .2), (.36, -.22), (-.36, -.22)], .12, (0, -.6, .74), (-6, 0, 0), bevel=.025)
    r.poly("glow", [(-.16, 0), (0, .17), (.16, 0), (0, -.17)], .08, (0, -.67, .74), (-6, 0, 0), bevel=0)
    for s in (1, -1):
        r.box("glow", (.22, .04, .05), (s * .28, -.65, .84), (-6, s * 24, 0), bevel=0)
        r.box("glow", (.2, .04, .05), (s * .26, -.65, .64), (-6, s * -24, 0), bevel=0)
    collar(r, "tan", .5, .14, 1.74, -.02)
    y, top = head(r, "block", "plate", "plate2", .92)
    eyes(r, "visor", y=y, z=.56, s=1.0)
    r.cyl("straw", 1.02, .06, (0, 0, .82), n=20, bevel=.02)  # hat
    r.cyl("straw", .98, .46, (0, 0, 1.07), n=20, bevel=.012, r2=.12)
    for R, z in ((.86, .92), (.58, 1.07), (.3, 1.22)):
        r.ring("cloth", R, .022, (0, 0, z), n=20, m=4)
    r.ball("cloth", .1, (0, 0, 1.32), (1, 1, .6), u=8, v=5)
    r.joint("Torso")
    for dz, l in ((0, 1.0), (-.2, .82)):  # scarf tails
        r.panel("purple", [[(-.3 - .28 * i * l, .55 + .12 * i, 1.86 + dz + .16 * math.sin(i * 1.2 + dz * 5) - s) for i in range(7)] for s in (0, .15)], .035, bevel=.008, out=Vector((0, 1, 0)))
    r.panel("cloth", [[(x - .5 * t, -.76 - .22 * math.sin(t * 2.6), 1.74 - 2.35 * t) for x in (-.72, -.5, -.28)] for t in (0, .15, .35, .6, .85, 1)], .05, bevel=.012, out=Vector((0, -1, 0)))
    r.panel("tan", [[(x - .5 * t, -.785 - .22 * math.sin(t * 2.6), 1.74 - 2.35 * t) for x in (-.62, -.38)] for t in (.04, .15, .35, .6, .85, .96)], .04, bevel=.01, out=Vector((0, -1, 0)))
    r.panel("cloth", [[(x + .1 * t, -.62 - .1 * t, 1.74 - .9 * t) for x in (.62, .8)] for t in (0, .5, 1)], .05, bevel=.012, out=Vector((0, -1, 0)))
    shoulder(r, "slab", "plate", "plate2", s=.92)
    r.joint("UpperArm")
    r.box("glow", (.62, .6, .06), (.28, -.02, .5), (0, 18, 0), bevel=.012)
    fore(r, "cuff", "plate", "plate2", "edge", hand="dark", knuckle="edge", s=1.04)
    r.box("glow", (.05, .3, .34), (.48, -.06, -.5), (0, 8, 0), bevel=.012)
    legs(r, "block", "block", "plate", "plate2", knee="plate2", window="glow", win=(.2, .3))
    r.joint("Thigh")
    r.box("glow", (.06, .3, .44), (.5, -.2, -.5), bevel=.012)
    r.joint("Shin")
    r.box("glow", (.05, .2, .36), (.57, -.1, -.56), (0, -5, 0), bevel=.012)
    return r


@robot(42, "PaperCrane")
def paper_crane():
    """White origami crane: folded wing blades, white tassets over a red sash, cyan joints."""
    r = body("PaperCrane", "Athletic", paint("neutral", plate="#dcd8d0", plate2="#c9b48c", edge="#a5512f", red="#b51f28", navy="#2c3a56", grey="#5b5e66", white="#f0ede6"),
             glow=(80, 230, 255), grime=.18, belt="red", cod="plate", back="plate", finish={"armour": "Painted"})
    y = chest(r, "box", "plate", "plate2")
    r.poly("plate2", [(-.62, .3), (.62, .3), (.5, -.3), (-.5, -.3)], .08, (0, y - .0, 1.32), bevel=.03, tip=.95)
    r.poly("red", [(0, .42), (.1, .1), (.24, -.12), (.12, -.3), (0, -.36), (-.12, -.3), (-.24, -.12), (-.1, .1)], .09, (0, y - .05, 1.2), bevel=.012)
    r.poly("white", [(0, .06), (.1, -.1), (0, -.24), (-.1, -.1)], .06, (0, y - .1, 1.18), bevel=0)
    r.cyl("grey", .2, .14, (.78, y + .24, .74), (90, 0, 30), n=14, bevel=.03, mir=True)
    r.cyl("glow", .13, .16, (.79, y + .2, .74), (90, 0, 30), n=12, bevel=.012, mir=True)
    wings(r, ["white", "plate"], 4, 1.75, .34, .55, 1.4, 34, 19, 24)
    r.joint("Torso")
    for i in range(3):
        a = math.radians(38 + 19 * i)
        r.rod("edge", (.6 + .5 * math.sin(a), .92, 1.42 + .5 * math.cos(a)), (.6 + 1.5 * math.sin(a), .98, 1.42 + 1.5 * math.cos(a)), .025, n=4, mir=True)
    y, top = head(r, "block", "grey", "white", .92)
    eyes(r, "visor", y=y, z=.58, s=1.0)
    bar(r, "edge", .5, .05, (0, y - .02, .32))
    ears(r, "white", None, .4, .1, .74, .9, .22, 24, -26)
    spike(r, "white", (0, .0, .9), (-10, 0, 0), .4, .12, 4)
    shoulder(r, "roof", "white", "plate", s=1.0)
    r.joint("UpperArm")
    r.cyl("glow", .32, .1, (0, 0, -.5), n=14, bevel=.02)
    r.poly("red", [(-.2, .02), (.16, .06), (.1, -.05)], .05, (.24, -.62, .24), (-5, 12, 0), bevel=0)
    fore(r, "cuff", "white", "plate", "plate2", hand="grey", knuckle="steel", s=1.08)
    r.loft("glow", [(-.62, .9, .92), (-.56, .88, .9)], (.04, 0, 0), corner=.7, n=3, bevel=0)
    skirt(r, "white", 6, .84, .46, None, 210, 20, .92)
    r.joint("Hips")
    r.loft("red", [(.12, 1.1, .96), (.2, 1.18, 1.04), (.32, 1.18, 1.04), (.38, 1.1, .98)], corner=.6, n=3, bevel=.03)
    legs(r, "plate", "block", "plate2", "white", knee="red", foot="navy", toe="navy", window="glow", win=(.34, .16), wrim="plate2")
    r.joint("Shin")
    r.poly("edge", [(-.2, .1), (.1, .14), (.2, 0), (.02, .02)], .04, (0, -.53, -.72), (-5, 0, 0), bevel=0)
    return r


@robot(43, "StoneMonk")
def stone_monk():
    """Carved stone monk: two great prayer discs on the chest, tablet on the back, lamp for a crown."""
    r = body("StoneMonk", "Titan", paint("warm", plate="#9a8e80", plate2="#7d7266", edge="#c2b5a4", rope="#b07a30", disc="#26242a", grey="#8a8178"),
             glow=(235, 120, 255), glow2=(90, 225, 255), glow3=(255, 244, 214), grime=.3, belt="plate2", cod="plate", back="plate2", finish={"armour": "Stone"})
    y = chest(r, "box", "plate", "plate2", s=1.02)
    r.cyl("grey", .44, .14, (.46, y - .02, 1.42), (90, 0, 0), n=20, bevel=.03, mir=True)
    r.cyl("disc", .39, .2, (.46, y - .02, 1.42), (90, 0, 0), n=20, bevel=.04, mir=True)
    r.ring("dark", .24, .025, (.46, y - .12, 1.42), (90, 0, 0), n=18, m=4, mir=True)
    r.box("glow", (2.0, .06, .05), (0, y - .01, .98), bevel=0)
    r.rod("glow", (1.02, y + .02, 1.0), (1.1, y + .08, 1.6), .03, n=4, mir=True)
    r.ball("rope", .11, (0, y - .06, .98), u=10, v=7)
    r.rod("rope", (0, y - .04, 1.06), (0, y - .02, 1.3), .025, n=5)
    r.joint("Torso")
    for x in (-.32, .32):
        r.cyl("glow3", .1, .08, (x, -.7, .56), (90, 0, 0), n=10, bevel=.012)
    r.box("glow", (.3, .06, .1), (0, -.7, .56), bevel=.012)
    r.box("plate2", (1.7, .44, 1.5), (0, 1.1, 1.62), bevel=.05)  # tablet
    r.box("plate", (1.3, .36, 1.1), (0, 1.3, 1.66), bevel=.05)
    for z in (1.0, 1.62, 2.24):
        r.box("glow", (1.72, .1, .05), (0, .93, z), bevel=0)
    r.box("glow", (.05, .46, 1.4), (.86, 1.1, 1.62), bevel=0, mir=True)
    buckle(r, "plate", "glow", "glow2", 1.25)
    y, top = head(r, "block", "plate", "plate2", .9)
    r.box("dark", (.6, .1, .16), (0, y, .56), bevel=.02)
    r.box("glow3", (.12, .06, .06), (.16, y - .06, .56), bevel=0, mir=True)
    r.cyl("plate2", .12, .24, (0, 0, 1.02), n=8, bevel=.02)
    r.box("plate2", (.4, .38, .36), (0, 0, 1.28), bevel=.05)
    r.box("glow3", (.24, .06, .22), (0, -.19, 1.28), bevel=.015)
    shoulder(r, "roof", "plate", "plate2", s=1.06)
    r.joint("UpperArm")
    r.box("glow", (.7, .06, .05), (.22, -.76, .02), (0, 12, 0), bevel=0)
    k = fore(r, "power", "plate", "plate2", "plate2", hand="disc", knuckle="grey", s=1.04)
    r.loft("glow", [(-.62, 1.06 * k, 1.08 * k), (-.56, 1.05 * k, 1.07 * k)], (.07, 0, 0), corner=.28, n=2, bevel=0)
    tabard(r, "rope", 1.25, .4)
    legs(r, "block", "block", "plate", "plate2", knee="plate2", foot="plate2", toe="plate2", window="glow2", win=(.4, .44), wrim="glow")
    return r


@robot(44, "LanternGeneral")
def lantern_general():
    """Crimson samurai lit like a lantern: gold V horns, amber panels, banded arms, belt of coins."""
    r = body("LanternGeneral", "Heavy", paint("warm", plate="#8c1a1e", plate2="#3a2622", edge="#c4483c", gold=GOLD, dk="#2c2022", face="#4c4234", brass="#b98a2c"),
             glow=(255, 206, 50), glow2=(235, 120, 255), glow3=(255, 120, 40), grime=.22, belt="brass", cod="plate2", back="plate", finish={"armour": "Painted"})
    y = chest(r, "box", "plate2", "plate")
    r.poly("dk", [(.04, .4), (.86, .4), (.94, .1), (.8, -.42), (.04, -.42)], .12, (0, y - .02, 1.26), (-2, 0, 0), bevel=.035, tip=.95, mir=True)
    r.box("plate", (.12, .1, .8), (1.02, y + .06, 1.24), bevel=.03, mir=True)
    r.box("glow3", (.12, .06, .12), (1.02, y - .01, 1.5), bevel=.012, mir=True)
    r.joint("Torso")
    r.loft("plate", [(.36, 1.34, 1.06), (.8, 1.56, 1.16)], (0, -.06, 0), corner=.24, n=2, bevel=.03)
    for i in range(5):
        r.box("glow", (.16, .06, .22), ((i - 2) * .23, -.66, .66), (-6, 0, 0), bevel=.012)
    r.joint("Hips")
    for i in range(5):
        a = (i - 2) * .26
        r.cyl("gold", .12, .08, (a * 1.3, -.62 + abs(a) * .12, .3), (90, 0, 0), n=12, bevel=.02)
    buckle(r, "plate", "brass", "glow2", 1.1, .1)
    y, top = head(r, "skull", "face", "brass", 1.0)
    eyes(r, "slots", y=y, z=.52, x=.19, s=1.0)
    mouth(r, "teeth", y, .28, .8, slot="dark", b="face")
    r.loft("plate", [(.66, .94, .98), (.8, .96, 1.0), (.98, .8, .84), (1.12, .4, .44)], (0, .04, 0), corner=.7, n=3, bevel=.025)
    r.loft("plate", [(.3, 1.02, .5), (.7, .94, .5)], (0, .3, 0), corner=.4, n=2, bevel=.03)
    r.box("gold", (.7, .1, .1), (0, -.46, .74), bevel=.025)
    for s in (1, -1):  # V crest
        r.box("glow", (.11, .1, .56), (s * .22, -.42, 1.12), (0, s * 34, 0), bevel=.02)
        r.box("glow", (.1, .09, .46), (s * .42, -.42, 1.55), (0, s * 8, 0), bevel=.02)
    r.poly("gold", star(4, .16, .09), .08, (0, -.5, .88), bevel=.015)
    shoulder(r, "cube", "plate", s=1.06)
    r.joint("UpperArm")
    r.box("plate", (.94, 1.1, .14), (.28, 0, .54), (0, 14, 0), bevel=.04)
    r.box("glow", (.62, .68, .34), (.04, 0, -.5), bevel=.04)
    r.box("dk", (.64, .1, .36), (.04, 0, -.5), bevel=.02)
    k = fore(r, "cuff", "plate", "plate2", "glow", hand="dk", knuckle="steel", s=1.06)
    r.loft("brass", [(-.64, 1.0 * k, 1.02 * k), (-.56, .97 * k, .99 * k)], (.04, 0, 0), corner=.7, n=3, bevel=.012)
    skirt(r, "plate", 4, .66, .52, "gold", 170, 14, .96)
    legs(r, "block", "block", "plate", "plate", knee="plate2", foot="plate2", toe="plate", window="glow2", win=(.4, .16))
    r.joint("Shin")
    r.box("brass", (.5, .06, .06), (.02, -.6, -.86), (-5, 0, 0), bevel=.012)
    return r


@robot(45, "JadeEmperor")
def jade_emperor():
    """BOSS. Jade and gold emperor: tall lit crown, sweeping gold mantles, dragon cape, cut gem on the breast."""
    r = body("JadeEmperor", "Heavy", paint("neutral", plate="#14613f", plate2="#0f3f2c", edge="#4aa27c", gold=GOLD, brass="#b8923a", dk="#1f2622", grey="#6b706c"),
             glow=(110, 255, 214), glow2=(255, 208, 60), grime=.14, belt="brass", cod="plate2", back="plate", finish={"armour": "Polished"})
    y = chest(r, "cut", "plate", "plate", "gold")
    gem = [(0, .34), (.19, .0), (0, -.34), (-.19, .0)]
    r.poly("gold", [(x * 1.4, z * 1.32) for x, z in gem], .12, (0, y - .04, 1.32), bevel=.02, tip=.9)
    r.poly("glow", gem, .14, (0, y - .06, 1.32), bevel=.02, tip=.55)
    for a, b in (((.14, .9), (.9, 1.3)), ((.2, 1.6), (.8, 1.74)), ((.9, 1.3), (1.02, 1.6))):
        r.rod("gold", (a[0], y - .0, a[1]), (b[0], y + .14, b[1]), .04, n=5, mir=True)
    r.cyl("glow", .1, .1, (0, y + .06, .84), (90, 0, 0), n=12, bevel=.012)
    r.joint("Torso")
    r.loft("plate", [(.4, 1.22, 1.0), (.8, 1.4, 1.08)], (0, -.06, 0), corner=.3, n=2, bevel=.03)
    r.poly("gold", [(-.5, .1), (.5, .1), (0, -.2)], .06, (0, -.64, .64), (-5, 0, 0), bevel=.015)
    buckle(r, "bar", glow="glow")
    cape(r, "plate2", 3.4, 2.2, "gold", 1.35, folds=.05, cols=9)
    r.joint("Torso")
    for i in range(5):  # dragon curl on the cape
        a = i * 1.25
        r.ring("gold", .16 + .02 * i, .025, (math.sin(a) * .3, 1.72 + .02 * i, -.7 + math.cos(a) * .3), (74, 0, 0), n=10, m=4)
    y, top = head(r, "helm", "brass", "gold", 1.0)
    r.box("dark", (.66, .1, .18), (0, y + .02, .6), bevel=.03)
    bar(r, "glow2", .54, .08, (0, y - .04, .6))
    mouth(r, "grille", y, .32, .9)
    r.cyl("plate", .44, .5, (0, 0, 1.2), n=8, bevel=.03, r2=.5)
    r.cyl("gold", .47, .1, (0, 0, .98), n=8, bevel=.02)
    r.cyl("gold", .51, .07, (0, 0, 1.42), n=8, bevel=.015)
    r.poly("glow", [(0, .15), (.1, 0), (0, -.15), (-.1, 0)], .08, (0, -.46, 1.2), bevel=0)
    for i in range(6):
        a = math.radians(-90 + 60 * i + 30)
        x, q = math.cos(a) * .42, math.sin(a) * .42
        r.cyl("plate", .06, .34, (x, q, 1.6), n=6, bevel=.01)
        r.cyl("glow", .055, .14, (x, q, 1.82), n=6, bevel=.02)
    ears(r, "gold", None, .52, .06, .62, .62, .2, 20, -8)
    shoulder(r, "mantle", "plate", "gold", s=1.1)
    r.joint("UpperArm")
    blade(r, "gold", (.86, 0, .2), (0, 66, 0), .5, .7, .1, tip=.05)
    r.box("glow", (.1, .06, .4), (.1, -.38, -.5), (0, 8, 0), bevel=.012)
    k = fore(r, "cuff", "plate", "plate2", "gold", hand="grey", knuckle="steel", s=1.06)
    r.box("glow2", (.3, .06, .1), (.05, -.5 * k, -.6), (-9, 0, 0), bevel=.012)
    legs(r, "block", "block", "plate", "plate", knee="gold", foot="dk", toe="brass")
    for j, z0, y2 in (("Thigh", -.5, -.56), ("Shin", -.6, -.61)):
        r.joint(j)
        r.poly("gold", [(-.3, .24), (-.2, .28), (0, .0), (.2, .28), (.3, .24), (.04, -.24), (-.04, -.24)], .06, (.03, y2, z0), (-4, 0, 0), bevel=.015)
    r.joint("Shin")
    r.box("glow2", (.12, .06, .1), (.03, -.63, -.42), (-4, 0, 0), bevel=0)
    return r
