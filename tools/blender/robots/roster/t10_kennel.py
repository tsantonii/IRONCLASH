"""The Iron Kennel, levels 46-50: beasts of steel, built for biting."""
from armour import *
from materials import paint, BONE
from roster import robot
from roster.t03_arena import grille_bars


@robot(46, "DireWolf")
def dire_wolf():
    """Black wolf: tall ears, hackles down its back, red shoulder spines and long bone claws."""
    r = body("DireWolf", "Athletic", paint("black", plate="#302f36", plate2="#222127", edge="#6c6874", red="#cc2440", bone=("armour", BONE), grey="#4e4c56"),
             glow=(235, 90, 255), glow2=(90, 215, 255), grime=.18, finish={"armour": "Scratched"})
    y = chest(r, "ridge", "plate", "plate2", s=1.05)
    r.poly("red", [(0, .16), (.24, .12), (.2, .02), (.1, .02), (.06, -.18), (0, -.16)], .08, (.4, y + .14, 1.5), (0, 0, 18), bevel=.015, mir=True)
    collar(r, "plate", .6, .2, 1.72, .04, 1.3)
    r.joint("Torso")
    for i, z in enumerate((1.9, 1.6, 1.3, 1.0)):  # hackles
        for s in (1, -1):
            blade(r, "plate2" if i % 2 else "grey", (s * .24, .7, z), (-52, s * 24, 0), .7 - .07 * i, .26, .1, tip=.1)
    y, top = head(r, "beast", "plate", "plate2", 1.05)
    eyes(r, "angry", y=y - .02, z=.62, s=1.05)
    r.box("dark", (.2, .1, .12), (0, -.87, .52), bevel=.03)
    r.poly("grey", [(-.1, .2), (.1, .2), (.06, -.3), (-.06, -.3)], .06, (0, -.62, .72), (-66, 0, 0), bevel=.012)
    for s in (1, -1):
        spike(r, "bone", (s * .13, -.74, .32), (180, 0, 0), .16, .04, 4)
    ears(r, "plate", "glow", .3, .1, .86, .72, .32, 10)
    shoulder(r, "slab", "plate", "grey", s=.96)
    r.joint("UpperArm")
    spike(r, "red", (.42, .06, .36), (-8, 16, 0), .72, .2, 4, "plate2")
    blade(r, "plate2", (.6, .1, .3), (-20, 48, 0), .6, .3, .12, tip=.1)
    r.box("glow", (.06, .4, .06), (.86, 0, .2), (0, 18, 0), bevel=0)
    fore(r, "box", "plate", "plate2", "grey", hand="plate2", knuckle="red", s=1.04, fist=.98)
    r.box("glow", (.06, .34, .36), (.54, -.1, -.5), (0, 3, 0), bevel=.012)
    r.box("red", (.62, .16, .3), (.06, -.44, -.96), bevel=.035)
    claws(r, "bone", 1.05, .18, 4, .22, -1.16, .2, .12, base="red", tilt=5)
    legs(r, "block", "block", "plate", "plate", knee="grey", foot="plate2", toe="grey")
    r.joint("Thigh")
    r.poly("glow2", [(-.08, .1), (.06, .14), (.02, -.14)], .04, (.1, -.5, -.4), (-2, 0, 0), bevel=0)
    r.joint("Shin")
    r.box("glow", (.05, .2, .5), (.57, -.1, -.56), (0, -5, 0), bevel=.012)
    r.box("glow", (.05, .05, .4), (.3, -.52, -.56), (-5, 0, 0), bevel=0)
    return r


@robot(47, "Mantis")
def mantis():
    """Praying mantis: bulging pink eyes, sickle forearms longer than its legs, leaf-shaped plates."""
    r = body("Mantis", "Light", paint("neutral", plate="#4c7a24", plate2="#33501c", edge="#86b844", brown="#5a4632", leaf="#5c9a2c", olive="#4a4a28", yellow="#e6c02a"),
             glow=(255, 110, 235), glow2=(255, 214, 50), glow3=(170, 255, 190), grime=.2, belt="olive", cod="plate2", back="plate2", finish={"armour": "Painted"})
    y = chest(r, "vee", "plate", "leaf", "brown", s=1.02)
    r.poly("glow2", [(0, .2), (.07, .0), (0, -.24), (-.07, .0)], .07, (0, y - .06, 1.2), bevel=0)
    for x, z in ((.46, 1.36), (.7, 1.28)):
        r.scuff("brown", .26, .2, (x, y + .06, z), (0, 0, 12), seed=9, mir=True)
    r.joint("Hips")
    for x in (-.4, 0, .4):
        lamp(r, "olive", "glow2", .13, (x, -.6 + abs(x) * .16, .22), t=.1)
    y, top = head(r, "skull", "leaf", "plate2", .84)
    for s in (1, -1):
        r.ball("glow", .27, (s * .36, -.2, .66), (.86, .9, 1.05), (0, s * 12, 0), u=14, v=9)
        r.ring("plate2", .24, .045, (s * .33, -.12, .66), (90, 0, s * 26), n=16, m=5)
        r.tube("leaf", [(s * .12, -.06, .84), (s * .24, -.1, 1.16), (s * .52, -.16, 1.46), (s * .84, -.22, 1.52)], .035, n=6, steps=3)
        r.ball("leaf", .05, (s * .84, -.22, 1.52), u=8, v=5)
    r.poly("leaf", [(-.12, .2), (.12, .2), (.06, -.26), (-.06, -.26)], .1, (0, y - .04, .42), bevel=.02)
    r.box("yellow", (.22, .06, .05), (0, y - .04, .2), bevel=.012)
    shoulder(r, "blade", "leaf", "plate2", s=.98)
    r.joint("UpperArm")
    for a, l, c in ((62, .8, "plate"), (84, .7, "glow")):
        blade(r, c, (.36, .2, .16), (-24, a, 0), l, .3, .08, tip=.05)
    r.box("glow2", (.12, .06, .26), (.2, -.62, .1), (0, 30, 0), bevel=.012)
    fore(r, "slim", "plate", "plate2", hand="olive", knuckle="yellow", s=1.0, fist=.84)
    out = [(-.12, 1.0), (.18, .9), (.4, .3), (.42, -.4), (.24, -1.3), (-.02, -2.0), (-.14, -1.3), (-.2, -.2), (-.22, .6)]
    r.poly("leaf", out, .14, (.46, -.06, -.46), (0, 4, 90), bevel=.035, tip=.86)  # sickle
    r.poly("plate2", [(x * .55 + .04, z * .7) for x, z in out], .22, (.47, -.06, -.5), (0, 4, 90), bevel=.025, tip=.8)
    r.poly("glow", [(-.21, .56), (-.15, .6), (-.13, -.2), (-.08, -1.24), (-.13, -1.24), (-.2, -.2)], .17, (.46, -.06, -.46), (0, 4, 90), bevel=0)
    legs(r, "leaf", "slim", "olive", "leaf", knee="leaf", foot="leaf", toe="edge")
    r.joint("Thigh")
    r.poly("yellow", [(-.08, .2), (.06, .24), (.1, -.1), (0, -.26)], .06, (.2, -.42, -.42), (0, 0, 20), bevel=.012)
    r.joint("Shin")
    blade(r, "leaf", (.4, .06, -.6), (-16, 14, 0), .84, .3, .1, tip=.08)
    r.box("glow", (.05, .1, .5), (.47, -.08, -.5), (0, 6, 0), bevel=.012)
    r.box("glow3", (.2, .06, .08), (0, -.66, -1.02), bevel=.012)
    return r


@robot(48, "Kodiak")
def kodiak():
    """Brown bear: heavy brow with search lamps, honey-coloured snout, two enormous crate fists."""
    r = body("Kodiak", "Heavy", paint("warm", plate="#62412c", plate2="#4a3a30", edge="#94694a", fur="#7a4a2c", red="#a0222a", tan="#b08a5c", grey="#6d645c", dk="#2c2624"),
             glow=(255, 120, 190), glow2=(120, 230, 255), glow3=(255, 180, 70), grime=.3, belt="plate2", cod="plate2", back="plate", finish={"armour": "Weathered"})
    y = chest(r, "box", "plate", "plate2")
    r.box("plate2", (1.5, .12, .5), (0, y - .01, 1.3), bevel=.045)
    r.box("tan", (.6, .1, .26), (.12, y - .07, 1.4), bevel=.03)
    r.box("glow", (.5, .05, .1), (.12, y - .13, 1.36), bevel=.012)
    r.joint("Torso")
    r.poly("glow", [(-.24, .1), (.24, .1), (.16, -.12), (-.16, -.12)], .06, (0, -.72, .64), bevel=0)
    buckle(r, "plate", "red", "glow2", 1.3)
    y, top = head(r, "skull", "fur", "red", 1.08)
    r.loft("tan", [(0, .48, .36), (.2, .42, .3), (.32, .28, .2)], (0, y + .06, .38), (90, 0, 0), corner=.6, n=3, bevel=.025)
    r.ball("dk", .1, (0, y - .28, .48), (1.2, .7, .8), u=10, v=6)
    r.box("dk", (.24, .05, .04), (0, y - .24, .3), bevel=0)
    eyes(r, "slots", y=y - .02, z=.68, x=.21, s=.82)
    r.box("plate2", (1.02, .7, .22), (0, -.1, .94), (-4, 0, 0), bevel=.045)
    r.box("red", (.12, .5, .5), (.5, .02, .6), bevel=.04, mir=True)
    for s in (1, -1):
        lamp(r, "dk", "glow3", .14, (s * .3, -.44, 1.1), t=.12)
    r.box("plate2", (.3, .3, .26), (0, 0, 1.2), bevel=.04)
    lamp(r, "red", "glow", .11, (0, -.16, 1.22), t=.08)
    shoulder(r, "roof", "plate", "plate2", s=1.1)
    r.joint("UpperArm")
    r.box("plate2", (.7, .8, .1), (.18, 0, .6), (0, 12, 0), bevel=.03)
    r.box("red", (.36, .08, .3), (.3, -.74, .1), (-4, 12, 0), bevel=.03)
    r.box("glow", (.2, .08, .14), (.3, -.78, .1), (-4, 12, 0), bevel=.012)
    k = fore(r, "hammer", "fur", rim="plate2", s=1.24)
    r.scuff("edge", .5, .3, (-.1, -.6 * k - .005, -1.34), seed=5)
    r.scuff("plate2", .4, .24, (.3, -.6 * k - .005, -.98), seed=12)
    legs(r, "block", "block", "plate2", "plate2", knee="grey", foot="dk", toe="grey", window="glow2", win=(.5, .5), wrim="red")
    r.joint("Shin")
    r.box("red", (.94, .1, .12), (.03, -.6, -.28), (-5, 0, 0), bevel=.025)
    return r


@robot(49, "Hydra")
def hydra():
    """Three heads: two long-necked serpents rear up behind the shoulders, violet bands, target ring chest."""
    r = body("Hydra", "Standard", paint("violet", plate="#40324c", plate2="#2c2534", edge="#7c6a8c", teal="#2f6a72", teal2="#1f4850", brown="#6a5440", purple="#8a2fc0", grey="#5c5266"),
             glow=(255, 60, 150), glow2=(120, 230, 255), glow3=(225, 80, 255), grime=.2, belt="plate2", cod="plate2", back="teal2", finish={"armour": "Scratched"})
    y = chest(r, "box", "teal", "plate2")
    for z in (1.12, 1.32, 1.52):
        r.box("teal2", (1.72, .05, .05), (0, y - .0, z), bevel=.012)
    r.cyl("teal2", .36, .1, (0, y - .02, 1.34), (90, 0, 0), n=20, bevel=.02)
    r.ring("glow", .25, .07, (0, y - .08, 1.34), (90, 0, 0), n=20, m=6)
    r.joint("Torso")
    r.box("glow", (.36, .1, .3), (0, -.66, .68), (0, 45, 0), bevel=.03)
    for s in (1, -1):
        r.poly("glow3", [(0, .1), (.16, -.02), (.3, .1), (.3, .02), (.16, -.12), (0, 0)], .05, (s * .28, -.64, .7), (0, 0 if s > 0 else 180, 0), bevel=0)
        r.cyl("grey", .2, .14, (s * .72, -.4, .62), (90, 0, s * 40), n=14, bevel=.03)
        r.cyl("glow2", .13, .17, (s * .73, -.42, .62), (90, 0, s * 40), n=12, bevel=.012)
        pts = [(s * .5, .6, 1.5), (s * .84, .8, 2.1), (s * .7, .5, 2.7), (s * .92, .16, 3.12)]  # neck and head
        r.tube("teal2", pts, .15, n=8, steps=4)
        for t, q in ((.0, 1.0), (.5, 1.0)):
            r.ball("teal", .2, pts[1] if t == 0 else pts[2], (1, 1, .7), u=10, v=6)
        hx, hy, hz = pts[3]
        r.loft("teal", [(-.3, .44, .3), (.0, .5, .4), (.34, .34, .24)], (hx, hy - .1, hz + .08), (90, 0, s * 14), corner=.24, n=2, bevel=.045)
        r.loft("teal2", [(-.2, .4, .1), (.3, .28, .08)], (hx, hy - .1, hz - .14), (84, 0, s * 14), corner=.2, n=2, bevel=.02)
        for q in (1, -1):
            r.ball("glow", .06, (hx + q * .15 + s * .04, hy - .3, hz + .2), u=8, v=5)
    y, top = head(r, "block", "grey", "plate2", .96)
    eyes(r, "slots", "glow3", y=y, z=.58, x=.2, s=1.05)
    mouth(r, "guard", y, .28, .9, b="plate2")
    for x, a in ((-.26, -16), (0, 0), (.26, 16)):
        blade(r, "glow3" if x else "grey", (x, .04, .92), (-10, a, 0), .4, .2, .1, tip=.1)
    shoulder(r, "cube", "teal", s=1.0)
    r.joint("UpperArm")
    r.box("brown", (.86, .9, .16), (.28, 0, .5), (0, 14, 0), bevel=.045)
    r.tube("purple", [(-.2, -.5, .5), (.3, -.62, .3), (.8, -.3, .1), (.76, .3, -.1)], .055, n=6, steps=3)
    k = fore(r, "cuff", "grey", "plate2", "glow3", hand="plate2", knuckle="grey", s=1.04, fist=1.04)
    r.loft("teal", [(-.64, 1.0 * k, 1.02 * k), (-.56, .97 * k, .99 * k)], (.04, 0, 0), corner=.7, n=3, bevel=.012)
    r.loft("purple", [(-.38, .86 * k, .88 * k), (-.28, .8 * k, .83 * k)], (.04, 0, 0), corner=.7, n=3, bevel=.012)
    legs(r, "block", "block", "plate", "plate", knee="plate2", foot="grey", toe="grey")
    r.joint("Thigh")
    r.tube("glow3", [(-.3, -.5, -.3), (.1, -.54, -.46), (.5, -.3, -.6)], .035, n=5, steps=3)
    r.joint("Shin")
    r.box("glow", (.18, .06, .3), (.1, -.52, -.46), (-5, 0, 0), bevel=.012)
    r.box("glow3", (.05, .16, .5), (.57, -.1, -.56), (0, -5, 0), bevel=.012)
    return r


@robot(50, "TyrantRex")
def tyrant_rex():
    """BOSS. Tyrannosaur: long-jawed grinning head, red dorsal blades, jawed shoulders, talons of bone."""
    r = body("TyrantRex", "Titan", paint("warm", plate="#565a2a", plate2="#3c3f22", edge="#8c9048", bone=("armour", BONE), red="#b5222a", tan="#a59a68", dk="#26281a", grey="#6a6a58"),
             glow=(255, 214, 50), glow2=(255, 70, 50), glow3=(130, 220, 255), grime=.28, belt="plate2", cod="plate2", back="plate2", finish={"armour": "Weathered"})
    y = chest(r, "box", "plate", "plate2", s=1.02)
    r.poly("dk", [(-.62, .3), (.62, .3), (.5, -.28), (-.5, -.28)], .1, (0, y - .0, 1.26), bevel=.03)
    for i in range(4):
        r.box("tan", (1.06 - .08 * i, .08, .08), (0, y - .06, 1.46 - .13 * i), bevel=.02)
    r.joint("Torso")
    r.box("dk", (.9, .14, .3), (0, -.68, .64), bevel=.03)
    r.poly("glow", [(-.3, .1), (-.18, .1), (0, -.04), (.18, .1), (.3, .1), (.26, -.12), (.16, -.12), (.14, .0), (0, -.12), (-.14, .0), (-.16, -.12), (-.26, -.12)], .06, (0, -.77, .64), bevel=0)
    for i, z in enumerate((2.0, 1.6, 1.2, .8)):  # dorsal plates
        blade(r, "red" if i % 2 == 0 else "plate2", (0, .8, z), (-56, 0, 90), .7 - .08 * i, .44, .12, tip=.1)
    y, top = head(r, "skull", "plate", "plate2", 1.22)
    r.loft("plate", [(0, .9, .44), (.4, .82, .4, 0, -.01), (.74, .62, .32, 0, -.04), (.84, .5, .22, 0, -.05)], (0, -.2, .72), (90, 0, 0), corner=.26, n=2, bevel=.045)  # muzzle
    r.loft("plate2", [(0, .78, .18), (.66, .56, .15)], (0, -.2, .28), (88, 0, 0), corner=.24, n=2, bevel=.035)
    r.box("dk", (.6, .6, .2), (0, -.5, .44), bevel=.02)
    for i in range(5):  # grin
        r.box("bone", (.1, .08, .2), ((i - 2) * .125, -.94, .46), bevel=.015)
        if i < 4:
            r.box("bone", (.08, .11, .19), (.37 - .02 * i, -.86 + .15 * i, .46), bevel=.015, mir=True)
    for s in (1, -1):
        r.box("plate2", (.24, .3, .14), (s * .32, -.36, 1.0), (0, 0, s * 12), bevel=.03)
        r.ball("glow2", .085, (s * .4, -.52, .92), u=8, v=6)
        r.ball("dk", .045, (s * .14, -1.02, .8), u=6, v=4)
    for q, l in ((-.2, .5), (.12, .78), (.44, .62)):
        blade(r, "red", (0, q, 1.0 - .1 * abs(q)), (-24 - 30 * q, 0, 90), l, .32, .1, tip=.08)
    shoulder(r, "cube", "plate", s=1.14)
    r.joint("UpperArm")
    r.box("plate2", (.96, .3, .3), (.24, -.62, .36), (0, 12, 0), bevel=.05)  # upper jaw
    for i in range(4):
        r.loft("bone", [(-.2, .03, .03), (0, .15, .12)], (-.12 + .24 * i, -.7, .2 - .05 * i), (0, 12, 0), corner=.2, n=2, bevel=.01)
    r.ball("glow2", .09, (.44, -.76, .4), u=8, v=6)
    for y2 in (-.2, .24):
        spike(r, "plate2", (.24, y2, .5), (0, 10, 0), .36, .14, 4)
    k = fore(r, "mitt", "plate", "plate2", s=1.1, hand="plate2", knuckle="grey", fist=1.0)
    r.loft("red", [(-.98, 1.14 * k, 1.26 * k), (-.84, 1.13 * k, 1.25 * k)], (.1, 0, 0), corner=.14, n=2, bevel=.025)
    for i in range(3):
        r.box("glow", (.14, .06, .16), (-.16 + .26 * i, -.6 * k - .02, -.68), bevel=.015)
    r.box("glow3", (.3, .06, .14), (.1, -.58 * k, -.4), (-6, 0, 0), bevel=.012)
    legs(r, "block", "bell", "plate", "plate2", "plate", knee="grey", foot="plate", toe="plate2")
    toes(r, "bone", .4, 4)
    r.joint("Shin")
    r.ring("glow", .1, .03, (.3, -.52, -.4), (84, 0, 0), n=10, m=4)
    r.box("tan", (.36, .1, .2), (0, -.52, -.24), (-6, 0, 0), bevel=.03)
    return r
