"""Scrapyard Legends, levels 31-35: improvised from wrecks."""
from armour import *
from materials import paint, GOLD, TITANIUM
from roster import robot
from roster.t03_arena import shin_rail, grille_bars


@robot(31, "Magpie")
def magpie():
    """Black and white bird: long steel beak, quills of barrel from the back, bare silver hands."""
    r = body("Magpie", "Light", paint("neutral", plate="#33353a", plate2="#26272b", edge="#a9adb2", silver="#b9b8b4", grey="#6c6d70"),
             glow=(240, 246, 255), glow2=(90, 215, 255), grime=.24, finish={"armour": "Scratched"})
    y = chest(r, "box", "plate", "plate2", s=1.06)
    r.poly("grey", [(-.6, .34), (.6, .34), (.66, -.26), (-.66, -.26)], .08, (0, y - .0, 1.32), bevel=.03, tip=.96)
    r.poly("plate2", [(-.52, .28), (.52, .28), (.58, -.2), (-.58, -.2)], .08, (0, y - .04, 1.32), bevel=.02, tip=.97)
    grille_bars(r, "glow", y - .07, 1.24, 3, .4, .09, .84)
    r.box("silver", (.16, .1, .5), (.76, y + .06, 1.2), (0, 6, 12), bevel=.03, mir=True)
    abs_core(r, "bars", "glow", s=.5)
    buckle(r, "bar", glow="glow", s=.8)
    r.joint("Torso")
    for i, (x, a) in enumerate(((-.3, -26), (-.42, -46), (-.44, -66), (-.42, -88), (.3, 26), (.42, 48))):  # quills
        pipes(r, "plate2" if i % 2 == 0 else "grey", ((x, 1.35, a, 22),), .1, "steel", 1.55 - .1 * (i % 3))
    y, top = head(r, "helm", "plate2", "plate", .98)
    r.loft("silver", [(0, .66, .3), (.44, .44, .24, 0, -.01), (.92, .1, .1, 0, -.12)], (0, -.34, .8), (90, 0, 0), corner=.4, n=2, bevel=.03)  # beak
    r.loft("grey", [(0, .36, .1), (.4, .2, .07)], (0, -.3, .44), (90, 0, 0), corner=.3, n=2, bevel=.02)
    for i in range(4):
        r.box("silver", (.05, .04, .08), ((i - 1.5) * .09, y - .04, .36), bevel=0)
    r.cyl("glow2", .07, .06, (.28, y - .06, .62), (90, 0, 14), n=10, bevel=.01, mir=True)
    ears(r, "plate2", None, .24, .22, .9, .42, .26, 14, -20)
    shoulder(r, "cube", "plate2", s=1.0)
    r.joint("UpperArm")
    r.box("grey", (.5, .2, .4), (.24, -.42, .1), (-8, 12, 0), bevel=.04)
    fore(r, "box", "silver", "grey", "grey", hand="silver", knuckle="edge", s=1.06, fist=1.1)
    legs(r, "block", "block", "plate", "plate2", knee="plate2", foot="silver", toe="silver")
    r.joint("Shin")
    bar(r, "glow2", .05, .5, (.3, -.48, -.55), (-5, 0, 0))
    return r


@robot(32, "Crankshaft")
def crankshaft():
    """Ochre engine block: car grille chest, exposed glowing gears at the waist, lamp cocked on the head."""
    r = body("Crankshaft", "Heavy", paint("warm", plate="#a87a1e", plate2="#3a332a", edge="#d8ac48", cream="#d8cba2", rust="#7e4726", grey="#7d776c"),
             glow=(255, 226, 60), glow2=(255, 214, 140), grime=.34, belt="rust", cod="plate2", back="plate", finish={"armour": "Weathered"})
    y = chest(r, "box", "plate", "plate2")
    r.box("plate2", (1.7, .1, .56), (0, y, 1.3), bevel=.045)
    r.box("plate", (1.5, .1, .16), (0, y - .05, 1.5), bevel=.03)
    r.box("glow", (.2, .05, .12), (-.5, y - .1, 1.5), bevel=.012)
    r.box("cream", (.66, .08, .15), (.1, y - .06, 1.18), bevel=.025)
    for i in range(6):
        r.box("dark", (.03, .04, .1), (-.14 + i * .1, y - .1, 1.18), bevel=0)
    r.joint("Torso")
    r.box("plate2", (1.3, .2, .3), (0, -.52, .7), bevel=.04)
    for x, R in ((-.4, .17), (0, .15), (.4, .17)):  # gears
        r.cyl("trim", R, .1, (x, -.66, .72), (90, 0, 0), n=8, bevel=.02)
        r.cyl("glow", R * .62, .1, (x, -.69, .72), (90, 0, 0), n=10, bevel=.01)
        r.cyl("plate2", R * .3, .12, (x, -.7, .72), (90, 0, 0), n=8, bevel=.01)
    buckle(r, "disc", "grey", "glow2", 1.0, .24)
    y, top = head(r, "block", "plate", "plate2", 1.0)
    r.box("dark", (.72, .1, .2), (0, y, .56), bevel=.02)
    r.poly("glow", [(-.3, .06), (.3, .06), (.24, -.05), (-.24, -.05)], .05, (0, y - .06, .56), bevel=0)
    r.box("plate2", (.74, .14, .2), (0, y + .02, .28), bevel=.04)
    r.box("plate", (1.0, .56, .1), (0, -.2, .84), (-6, 0, 0), bevel=.03)
    r.box("plate2", (.22, .22, .16), (-.18, 0, 1.06), (0, -14, 0), bevel=.03)
    r.cyl("plate2", .2, .3, (-.22, -.02, 1.24), (90, 0, 0), n=12, bevel=.04)
    r.cyl("glow", .14, .06, (-.22, -.18, 1.24), (90, 0, 0), n=12, bevel=.015)
    shoulder(r, "cube", "plate", s=1.1)
    r.joint("UpperArm")
    for loc, rot in (((.26, -.6, .12), (0, 12, 0)), ((.79, 0, .02), (0, 12, 90))):  # headlight panels
        r.box("plate2", (.6, .08, .46), loc, rot, bevel=.03)
        r.box("glow", (.42, .12, .28), loc, rot, bevel=.015)
    fore(r, "power", "plate", "grey", "grey", hand="dark", knuckle="grey", s=1.02, fist=1.0)
    r.cyl("cream", .24, .14, (.66, 0, -.6), (0, 90, 0), n=14, bevel=.03)
    legs(r, "block", "block", "plate", "plate2", knee="plate", foot="plate", toe="cream", sole="dark")
    r.joint("Thigh")
    for m in (-1, 1):
        bar(r, "glow", .08, .42, (.04, -.57, -.5), (-2, m * 38, 0))
    r.joint("Shin")
    r.loft("cream", [(-.42, 1.13, 1.16), (-.32, 1.1, 1.12)], (.03, 0, 0), corner=.14, n=2, bevel=.02)
    r.loft("plate2", [(-.76, 1.18, 1.22), (-.5, 1.15, 1.18)], (.03, 0, 0), corner=.14, n=2, bevel=.02)
    return r


@robot(33, "RustReaper")
def rust_reaper():
    """Rusted executioner in a white skull mask, cyan X on its chest, bolts and rods through its head."""
    r = body("RustReaper", "Standard", paint("warm", plate="#6e4433", plate2="#4a3a34", edge="#a87a5c", rust="#9a4a22", bone="#e2dcca", grey="#7d746c", brass="#c8922c", steelp="#a8a29a"),
             glow=(80, 225, 255), glow2=(255, 226, 90), grime=.4, belt="plate", cod="plate2", finish={"armour": "Weathered"})
    y = chest(r, "box", "plate", "plate2")
    for m in (-1, 1):
        bar(r, "glow", .13, .74, (0, y - .02 + .004 * m, 1.32), (0, m * 34, 0))
    r.cyl("glow", .08, .05, (0, y - .02, .9), (90, 0, 0), n=10, bevel=0)
    for i, (x, z) in enumerate(((-.76, 1.42), (.74, 1.16), (-.7, 1.02), (.7, 1.54))):
        r.scuff("rust", .4, .24, (x, y - .012, z), seed=20 + i)
        r.bolt((x * 1.2, y - .02, z + .1), r=.045)
    abs_core(r, "bars", s=.6)
    r.joint("Hips")
    r.box("glow", (.3, .1, .22), (-.62, -.5, .22), (0, 0, -12), bevel=.02)
    r.box("plate2", (.36, .1, .06), (-.62, -.54, .22), (0, 0, -12), bevel=.01)
    pipes(r, "dark", ((-.5, 1.5, -20, 10), (-.3, 1.55, -8, 14)), .04, "steel", 1.6)
    y, top = head(r, "cube", "plate2", "plate", .92)
    r.loft("bone", [(.34, .78, .16), (.5, .92, .2), (.98, .94, .2), (1.06, .8, .14)], (0, y + .0, 0), corner=.2, n=2, bevel=.03)
    r.box("bone", (.5, .16, .3), (0, y + .0, .28), bevel=.03)
    r.poly("dark", [(.07, -.09), (.1, .12), (.36, .15), (.34, -.09)], .05, (0, y - .1, .7), bevel=0, mir=True)
    r.cyl("glow2", .085, .06, (.21, y - .12, .72), (90, 0, 0), n=10, bevel=.01, mir=True)
    for s in (-1, 1):
        r.box("dark", (.08, .04, .2), (s * .1, y - .09, .28), bevel=0)
    r.box("glow", (.13, .13, .36), (-.24, .0, 1.2), bevel=.02)
    r.box("plate2", (.14, .14, .4), (.1, .1, 1.18), bevel=.02)
    r.rod("brass", (.4, -.14, .86), (1.1, -.2, .8), .08, n=6)
    shoulder(r, "cube", "plate", s=1.02)
    r.joint("UpperArm")
    for i in (0, 1):
        r.box("glow2" if i else "brass", (.34, .06, .09), (.26, -.56, .2 - .17 * i), (0, 12, 0), bevel=.015)
    r.scuff("rust", .4, .3, (.76, 0, .0), (0, 12, 90), seed=4)
    fore(r, "power", "plate", "plate2", "plate2", hand="plate2", knuckle="grey", s=1.04, fist=1.12)
    bar(r, "glow", .06, .4, (.3, -.545, -.6), (-4, 10, 0))
    r.cyl("brass", .15, .1, (.63, 0, -.44), (0, 90, 0), n=10, bevel=.02)
    r.scuff("rust", .5, .4, (-.05, -.535, -.62), (-4, 0, 0), seed=7)
    legs(r, "block", "block", "plate", "plate2", knee="plate2", toe="steelp", foot="plate", window="glow", win=(.22, .3), wrim="plate2")
    r.joint("Thigh")
    r.scuff("rust", .5, .44, (.04, -.54, -.5), (-2, 0, 0), seed=11)
    return r


@robot(34, "TwinBarrel")
def twin_barrel():
    """Olive gunship: twin-ringed reactor belly, cyan strips, one arm a howitzer, the other a brass fist."""
    r = body("TwinBarrel", "Titan", paint("warm", plate="#47472f", plate2="#353428", edge="#868462", brass="#b9842a", grey="#6b6a60", rust="#7c4a2a"),
             glow=(80, 225, 255), glow2=(255, 160, 40), grime=.36, belt="plate2", cod="plate", back="plate2", finish={"armour": "Weathered"})
    y = chest(r, "box", "plate", "plate")
    for i, w in enumerate((.42, .5)):
        bar(r, "glow", w, .1, (.66 - .04 * i, y - .02, 1.52 - .2 * i), mir=True)
    r.box("plate2", (.2, .08, .6), (0, y - .0, 1.36), bevel=.02)
    for z in (1.5, 1.34, 1.18):
        r.bolt((.06, y - .06, z), r=.035, mir=True)
    r.joint("Torso")
    r.box("rust", (1.6, .24, .4), (0, -.56, .72), bevel=.06)
    r.cyl("plate2", .36, .2, (0, -.72, .8), (90, 0, 0), n=20, bevel=.035)
    r.ring("glow", .3, .04, (0, -.83, .8), (90, 0, 0), n=20, m=5)
    r.cyl("glow2", .21, .1, (0, -.82, .8), (90, 0, 0), n=16, bevel=.02)
    r.cyl("glow2", .1, .08, (.56, -.68, .7), (90, 0, 0), n=10, bevel=.015, mir=True)
    buckle(r, "plate", "plate2", "glow", 1.0)
    y, top = head(r, "block", "plate", "plate2", 1.04)
    r.box("dark", (.74, .1, .28), (0, y, .56), bevel=.03)
    bar(r, "glow2", .3, .08, (.18, y - .06, .54))
    r.box("brass", (.08, .12, .6), (-.06, y - .08, .66), (0, 16, 0), bevel=.02)
    r.box("glow", (.05, .16, .2), (-.5, -.1, .5), bevel=.012)
    r.cyl("brass", .1, .14, (-.1, 0, 1.12), n=8, bevel=.02)
    r.ball("glow2", .13, (-.1, 0, 1.28), u=10, v=7)
    shoulder(r, "roof", "plate", "plate2", s=1.1)
    r.joint("UpperArm")
    r.box("glow", (.1, 1.0, .08), (.86, 0, -.1), (0, 12, 0), bevel=.012)
    bar(r, "glow", .7, .07, (.26, -.79, -.06), (0, 12, 0))
    r.cyl("brass", .2, .26, (.1, .16, .62), n=10, bevel=.03)
    r.cyl("glow2", .14, .1, (.1, .16, .78), n=10, bevel=.02)
    r.cyl("glow2", .1, .1, (.5, -.1, -.52), (0, 90, 0), n=10, bevel=.015)
    r.joint("ForearmR")  # howitzer
    r.cyl("plate", .62, .9, (.04, 0, -.72), n=16, bevel=.05)
    r.cyl("grey", .66, .14, (.04, 0, -.4), n=18, bevel=.03)
    r.cyl("glow", .64, .1, (.04, 0, -.82), n=18, bevel=.02)
    r.cyl("grey", .56, .34, (.04, 0, -1.3), n=16, bevel=.05)
    r.cyl("black", .36, .06, (.04, 0, -1.47), n=14, bevel=.01)
    r.cyl("grey", .2, .3, (.6, -.1, -.3), (0, 40, 0), n=10, bevel=.03)
    kept = r.f.fw
    r.joint("ForearmL")
    r.loft("plate", [(-.9, 1.16, 1.2), (-.8, 1.22, 1.26), (-.34, 1.08, 1.1), (-.12, .7, .74)], (.07, 0, 0), corner=.24, n=2, bevel=.05)
    r.loft("brass", [(-.74, 1.26, 1.3), (-.5, 1.2, 1.24)], (.07, 0, 0), corner=.24, n=2, bevel=.03)
    r.box("brass", (1.0, 1.0, .5), (.07, 0, -1.2), bevel=.08)
    for i in range(4):
        r.box("dark", (1.02, .2, .3), (.07, -.36 + .24 * i, -1.4), bevel=.04)
    legs(r, "block", "block", "plate", "plate2", knee="grey", foot="plate2", toe="grey")
    r.joint("Shin")
    bar(r, "glow", .52, .16, (.02, -.63, -.42), (-5, 0, 0))
    r.joint("Thigh")
    r.cyl("glow2", .1, .08, (.6, -.1, -.4), (0, 90, 0), n=10, bevel=.015)
    return r


@robot(35, "LadyLodestone")
def lady_lodestone():
    """BOSS. Scarlet magnet queen: crown, white-tipped magnet over one shoulder, pink field lines, heavy black fists."""
    r = body("LadyLodestone", "Heavy", paint("neutral", plate="#a51f2c", plate2="#8d8a90", edge="#d4596a", white="#d8d5d6", grey="#77747a", gold=GOLD, dk="#2c2a30", face="#a39aa6", brass="#c4932c"),
             glow=(255, 150, 235), glow2=(255, 214, 60), grime=.2, belt="plate2", cod="plate", back="dk", finish={"armour": "Scratched"})
    y = chest(r, "box", "plate", "plate")
    r.box("white", (.96, .1, .78), (-.22, y - .0, 1.28), bevel=.04)
    r.box("glow", (.05, .06, .8), (.3, y - .03, 1.28), bevel=0)
    r.box("dk", (.2, .08, .14), (-.1, y - .07, 1.2), (0, 20, 0), bevel=.02)
    r.box("dk", (.16, .08, .16), (.66, y - .02, 1.16), bevel=.025)
    r.joint("Torso")
    r.loft("plate", [(.36, 1.34, 1.06), (.8, 1.56, 1.16)], (0, -.06, 0), corner=.24, n=2, bevel=.03)
    r.poly("glow2", [(-.14, .1), (.14, .1), (0, -.16)], .06, (0, -.68, .64), bevel=0)
    r.box("glow2", (.1, .05, .2), (.3, -.65, .64), bevel=0, mir=True)
    r.box("glow2", (.08, .05, .14), (.5, -.62, .64), bevel=0, mir=True)
    r.loft("plate2", [(.86, 1.7, 1.2), (.92, 1.74, 1.22)], (0, -.18, 0), corner=.2, n=2, bevel=.02)
    buckle(r, "disc", "grey", "glow", .95)
    r.joint("Torso")  # magnet
    r.box("plate", (.34, .34, .8), (-.95, .5, 2.05), (0, -14, 0), bevel=.05)
    r.box("white", (.35, .35, .3), (-1.08, .5, 2.55), (0, -14, 0), bevel=.05)
    y, top = head(r, "helm", "grey", "face", .98)
    r.loft("face", [(.2, .56, .2), (.4, .7, .24), (.72, .7, .22)], (0, y + .08, 0), corner=.4, n=2, bevel=.03)
    eyes(r, "slots", y=y - .06, z=.58, x=.18, s=.86, back="dk")
    r.poly("face", [(-.05, .16), (.05, .16), (.08, -.06), (-.08, -.06)], .1, (0, y - .06, .46), bevel=.02)
    bar(r, "plate", .2, .06, (0, y - .07, .3))
    crown(r, "gold", .96, .46, 8, .34)
    shoulder(r, "roof", "plate", "white", s=1.06)
    r.joint("UpperArm")
    r.box("grey", (.8, .8, .14), (.14, 0, .6), (0, 12, 0), bevel=.04)
    bar(r, "glow", .6, .06, (.22, -.72, .22), (0, 12, 0))
    k = fore(r, "power", "dk", "brass", "brass", hand="dk", knuckle="grey", s=1.04, fist=1.08)
    r.ring("brass", .3, .06, (.68, 0, -.62), (0, 90, 0), n=16, m=5)
    bar(r, "glow2", .1, .2, (.36, -.6, -.6), (-4, 0, 0))
    legs(r, "block", "block", "plate", "plate", knee="grey", foot="white", toe="white")
    r.joint("Shin")
    r.box("dk", (.2, .06, .5), (.1, -.58, -.6), (-5, 0, 0), bevel=.02)
    r.box("brass", (.12, .3, .8), (.68, -.1, -.5), (0, -5, 0), bevel=.03)
    r.joint("Thigh")
    for x, z in ((-.24, -.24), (.32, -.24), (.32, -.8)):
        r.bolt((x, -.56, z), r=.045)
    return r
