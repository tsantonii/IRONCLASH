"""Boss Robots, levels 21-25: massive industrial powerhouses."""
from armour import *
from materials import paint, GOLD, TITANIUM
from roster import robot
from roster.t03_arena import shin_rail, flame


@robot(21, "VoltageQueen")
def voltage_queen():
    """Violet queen: tall crown with lit tips, layered gold-tipped shoulders, armoured skirt, glowing heart."""
    r = body("VoltageQueen", "Athletic", paint("violet", plate="#5a3aa0", plate2="#33303a", edge="#9a7fd6", gold=GOLD, grey="#8b8794"),
             glow=(255, 208, 40), glow2=(90, 225, 255), grime=.14, belt="grey", cod="plate2", back="plate", finish={"armour": "Scratched"})
    y = chest(r, "cut", "plate", "plate", "gold")
    r.box("dark", (.03, .04, .5), (0, y - .02, 1.36), bevel=0)
    r.rod("gold", (.74, y + .1, 1.0), (.8, y + .16, 1.66), .025, n=5, mir=True)
    r.poly("gold", heart(.74), .1, (0, y + .02, .92), bevel=.02, tip=.92)
    r.poly("glow", heart(.56), .08, (0, y - .05, .92), bevel=0)
    bar(r, "glow", .22, .07, (.36, y + .08, .96), (0, -24, 0), mir=True)
    y, top = head(r, "helm", "plate", "grey", .96)
    r.box("dark", (.6, .1, .2), (0, y + .02, .56), bevel=.03)
    bar(r, "glow", .52, .1, (0, y - .04, .57))
    mouth(r, "guard", y, .28, .85, b="grey")
    crown(r, "plate", .98, .4, 7, .5, "glow", "gold")
    shoulder(r, "stack", "plate", "gold", s=1.02)
    r.joint("UpperArm")
    for i, (x, z, a) in enumerate(((.34, .46, 30), (.62, .24, 56), (.72, -.06, 78))):
        for y2 in (-.3, .22):
            blade(r, "glow" if i % 2 == 0 else "gold", (x, y2, z), (0, a, 0), .42, .26, .09, tip=.05)
    fore(r, "cuff", "plate", "plate2", "gold", hand="dark", knuckle="steel", s=1.04, fist=1.0)
    r.box("plate", (.14, .5, .44), (.44, 0, -.5), (0, 6, 0), bevel=.04)
    skirt(r, "plate", 7, .8, .46, None, 220, 24, .86)
    r.joint("Hips")
    r.box("grey", (.5, .12, .2), (0, -.5, .24), bevel=.03)
    legs(r, "plate", "box", "plate2", "plate2", knee="plate2")
    r.joint("Shin")
    bar(r, "glow2", .24, .12, (0, -.5, -.02), (6, 0, 0))
    r.poly("glow", [(-.05, .3), (.05, .36), (.07, -.3), (-.04, -.36)], .06, (.47, -.1, -.52), (0, -5, 90), bevel=0)
    bar(r, "glow", .07, .26, (.1, -.45, -.66), (-5, 0, 0))
    return r


@robot(22, "FoundryColossus")
def foundry_colossus():
    """Olive steel furnace: great riveted dome shoulders, grilled head with three lamps, lit furnace shins."""
    r = body("FoundryColossus", "Titan", paint("warm", plate="#48482f", plate2="#6b675c", edge="#8f8a76", ochre="#c08a26", grey="#7f7b72", blue="#2f4a78", dome="#8a857a"),
             glow=(255, 206, 50), glow2=(80, 230, 255), grime=.32, belt="ochre", cod="plate2", back="plate2", finish={"armour": "Weathered"})
    y = chest(r, "box", "plate", "plate", s=1.02)
    r.box("ochre", (.46, .1, .26), (-.62, y, 1.46), bevel=.03)
    r.box("grey", (.7, .1, .16), (.16, y - .01, 1.2), bevel=.03)
    r.box("ochre", (.5, .09, .2), (.8, y, 1.5), (0, 10, 0), bevel=.03)
    for x in (-1.0, -.4, .4, 1.0):
        r.bolt((x, y - .01, 1.02), r=.055)
    abs_core(r, "bars", "glow2", s=.7)
    r.joint("Torso")
    r.poly("glow2", [(-.18, .18), (-.06, .18), (-.06, .3), (.06, .3), (.06, .1), (.18, .1), (.18, -.06), (-.18, -.06)], .05, (0, -.7, .62), bevel=0)
    r.joint("Hips")
    r.box("ochre", (.7, .2, .36), (.42, -.5, .06), (-4, 0, 6), bevel=.045, mir=True)
    y, top = head(r, "block", "plate", "plate", 1.06)
    r.box("dark", (.7, .1, .16), (0, y, .66), bevel=.02)
    bar(r, "glow", .58, .09, (0, y - .06, .66))
    mouth(r, "teeth", y, .34, 1.0, slot="black", b="grey")
    r.box("glow", (.05, .2, .2), (.5, -.04, .56), bevel=.012, mir=True)
    for x, s, h in ((0, "glow", .26), (-.32, "glow2", .12), (.32, "glow2", .12)):
        r.cyl("grey", .09, h + .1, (x, 0, 1.06 + h / 2), n=8, bevel=.015)
        r.ball(s, .12, (x, 0, 1.18 + h), u=10, v=7)
        r.ring("plate2", .1, .03, (x, 0, 1.12 + h), n=10, m=4)
    shoulder(r, "dome", "dome", "plate", s=1.2, z=.04, tilt=8)
    r.joint("UpperArm")
    r.box("glow2", (.24, .06, .24), (-.1, -.72, .5), (-30, 8, 0), bevel=.03)
    r.poly("ochre", [(-.16, .14), (.16, .14), (.16, -.14), (.06, -.14), (.06, .02), (-.06, .02), (-.06, -.14), (-.16, -.14)], .08, (.3, -1.0, .06), (0, 8, 0), bevel=.012)
    fore(r, "power", "plate2", "blue", "grey", hand="dark", knuckle="grey", s=1.02, fist=.98)
    r.box("blue", (.5, .1, .36), (.08, -.6, -.6), (-4, 0, 0), bevel=.03)
    bar(r, "ochre", .36, .2, (.08, -.67, -.6), (-4, 0, 0))
    legs(r, "block", "block", "plate2", "ochre", knee="plate2", foot="grey", toe="grey", window="glow2", win=(.5, .46), wrim="ochre", sole="dark")
    return r


@robot(23, "InfernoEngine")
def inferno_engine():
    """White chest over a burning core; yellow horned shoulders, flame crest, winged ears, black limbs."""
    r = body("InfernoEngine", "Athletic", paint("neutral", plate="#c9c4bb", plate2="#333236", edge="#f0ece2", yellow="#e6a718", red="#b52a20", grey="#6b6a6c"),
             glow=(255, 200, 40), glow2=(80, 225, 255), glow3=(255, 80, 30), grime=.2, belt="plate2", cod="plate2", back="plate2", finish={"armour": "Scratched"})
    y = chest(r, "cut", "plate", "plate", "plate")
    r.box("dark", (.04, .05, .56), (0, y - .02, 1.34), bevel=0)
    bar(r, "yellow", .07, .2, (0, y - .06, 1.5))
    r.joint("Torso")
    r.loft("red", [(.4, .96, .8), (.62, 1.16, .94), (.86, 1.2, .96)], (0, -.06, 0), corner=.3, n=2, bevel=.03)
    for i in range(4):  # fire behind bars
        r.box("glow" if i % 2 else "glow3", (.13, .06, .34), ((i - 1.5) * .24, -.56, .68), (-8, 0, 0), bevel=.012)
    r.box("glow", (.2, .06, .3), (0, -.58, .7), (-8, 0, 0), bevel=.012)
    buckle(r, "bar", glow="glow")
    y, top = head(r, "helm", "plate", "plate2", 1.0)
    r.box("dark", (.66, .1, .2), (0, y + .02, .58), bevel=.03)
    bar(r, "glow", .54, .1, (0, y - .04, .59))
    mouth(r, "guard", y, .28, .9, b="plate2")
    lamp(r, "red", "glow", .1, (.47, -.02, .56), (90, 0, 90), .08)
    lamp(r, "red", "glow", .1, (-.47, -.02, .56), (90, 0, -90), .08)
    ears(r, "plate", None, .42, .2, .56, .6, .34, 18, -24)
    flame(r, ("glow", "red"), .62, .98)
    shoulder(r, "roof", "plate2", "yellow", s=1.0)
    r.joint("UpperArm")
    r.loft("yellow", [(0, .84, .9), (.5, .1, .12, .24, 0)], (.24, 0, .34), (0, 18, 0), corner=.14, n=2, bevel=.035)
    bar(r, "glow", .36, .1, (.24, -.6, .04), (0, 12, 0))
    fore(r, "box", "plate2", "yellow", "yellow", hand="dark", knuckle="grey", s=1.02)
    spike(r, "red", (.5, 0, -.3), (0, 80, 0), .24, .12, base="yellow")
    bar(r, "glow", .1, .4, (.26, -.47, -.5), (-5, 0, 0))
    legs(r, "plate", "box", "plate2", "plate2", knee="plate2")
    r.joint("Thigh")
    r.poly("plate", [(-.12, .3), (.22, .34), (.2, -.3), (.02, -.4)], .08, (.06, -.48, -.46), (-2, 0, 0), bevel=.02)
    bar(r, "glow", .07, .4, (-.14, -.5, -.46), (-2, 8, 0))
    r.joint("Shin")
    bar(r, "glow2", .26, .12, (0, -.5, -.02), (6, 0, 0))
    r.loft("yellow", [(-.44, .1, .2), (.3, .12, .34), (.5, .04, .1, .08, .1)], (.5, -.05, -.5), (0, -6, 0), corner=.3, n=2, bevel=.02)
    r.box("glow", (.05, .1, .5), (.56, -.08, -.56), (0, -6, 0), bevel=.012)
    return r


def bricks(r, slot, w, z0, z1, y, rows, cols, gap=.05, t=.09):
    """A brick wall on a flat front, every other row shifted half a brick."""
    h = (z1 - z0) / rows
    for i in range(rows):
        bw = w / cols
        shift = bw / 2 if i % 2 else 0
        x = -w / 2 + (shift if shift else 0)
        edges = [-w / 2] + [-w / 2 + shift + bw * j for j in range(0 if shift else 1, cols + 1)]
        for a, b in zip(edges, edges[1:]):
            b = min(b, w / 2)
            if b - a > .12:
                r.box(slot, (b - a - gap, t, h - gap), ((a + b) / 2, y, z0 + h * (i + .5)), bevel=.018)
        if shift and w / 2 - edges[-1] > .12:
            r.box(slot, (w / 2 - edges[-1] - gap, t, h - gap), ((edges[-1] + w / 2) / 2, y, z0 + h * (rows - .5 if False else i + .5)), bevel=.018)


@robot(24, "TheWall")
def the_wall():
    """A walking brick wall: brick chest and shoulders, olive legs, blue gloves, a plank shield."""
    r = body("TheWall", "Titan", paint("warm", plate="#5c5c3c", plate2="#8f8a7e", edge="#a9a68c", brick="#a4492f", blue="#24467e", wood="#a0592c", grey="#6e6a62"),
             glow=(255, 208, 50), grime=.32, belt="brick", cod="plate", back="plate", finish={"armour": "Stone"})
    r.joint("Torso")
    r.loft("plate2", [(.66, 1.9, .94), (.76, 2.44, 1.2), (1.84, 2.6, 1.24), (1.92, 2.5, 1.14)], (0, -.32, 0), corner=.08, n=2, bevel=.035)
    r.loft("plate", [(.3, 1.4, .98), (.7, 1.6, 1.1)], (0, -.06, 0), corner=.2, n=2, bevel=.035)
    bricks(r, "brick", 2.42, .78, 1.86, -.95, 4, 3)
    for s in (1, -1):
        for i in range(4):
            r.box("brick", (.09, .5 if i % 2 else 1.0, .22), (s * 1.29, -.32 + (.26 if i % 2 else 0), .91 + .27 * i), bevel=.018)
    bar(r, "glow", .5, .08, (-.5, -1.02, 1.05))
    bar(r, "glow", 2.3, .05, (0, -.96, 1.9))
    abs_core(r, "bars", s=.6)
    buckle(r, "disc", "grey", "glow", 1.35)
    r.joint("Hips")
    r.box("brick", (.44, .14, .28), (.62, -.54, .22), (0, 0, 8), bevel=.025, mir=True)
    y, top = head(r, "block", "plate", "plate", .98)
    r.box("dark", (.66, .1, .2), (0, y, .62), bevel=.02)
    r.poly("glow", [(-.28, .06), (.28, .06), (.2, -.05), (.05, .0), (-.05, .0), (-.2, -.05)], .05, (0, y - .06, .62), bevel=0)
    mouth(r, "teeth", y, .32, .95, slot="black", b="grey")
    r.cyl("grey", .1, .16, (0, 0, 1.06), n=8, bevel=.02)
    r.ball("glow", .16, (0, 0, 1.26), u=12, v=8)
    r.ring("grey", .16, .035, (0, 0, 1.2), n=12, m=4)
    r.joint("UpperArm")
    r.loft("plate2", [(-.4, 1.1, 1.24), (.44, 1.2, 1.3), (.5, 1.12, 1.22)], (.26, 0, .16), (0, 10, 0), corner=.08, n=2, bevel=.035)
    for face in (0, 1):  # bricks on the front and outside of the shoulder
        for i in range(3):
            for j in range(2):
                q = (j - .5) * .58 + (.14 if i % 2 else -.02)
                loc = (.24 + q + .04 * i, -.66, -.1 + .27 * i) if face == 0 else (.86 + .045 * (i - 1), q, -.18 + .27 * i)
                r.box("brick", (.5, .08, .22) if face == 0 else (.08, .52, .22), loc, (0, 10, 0), bevel=.018)
    fore(r, "power", "blue", "plate2", "grey", hand="dark", knuckle="grey", s=1.0, fist=.96)
    bar(r, "glow", .44, .32, (.08, -.63, -.62), (-4, 0, 0))
    shield(r, "L", [(-.62, 1.1), (.62, 1.1), (.8, .8), (.8, -.9), (.6, -1.2), (-.6, -1.2), (-.8, -.9), (-.8, .8)], "wood", "wood", None, x=.86)
    for q in (-.3, .3):
        r.box("plate2", (.1, 1.3, .12), (1.24, 0, -.5 + q * 1.6), bevel=.02)
    legs(r, "block", "block", "plate", "plate", knee="grey", foot="dark", toe="grey", sole="dark")
    r.joint("Shin")
    bar(r, "glow", .56, .1, (0, -.64, -.4), (-5, 0, 0))
    return r


@robot(25, "OmegaBreaker")
def omega_breaker():
    """BOSS. Pale skull-box with bent red antennae, omega on a dark red chest, red striped sledge gloves."""
    r = body("OmegaBreaker", "Titan", paint("black", plate="#8e8b8b", plate2="#2b292c", edge="#c9c5c2", red="#b81e22", deep="#5e1518", white="#ece6e0"),
             glow=(255, 60, 50), glow2=(255, 90, 190), grime=.24, belt="plate2", cod="plate", back="plate2", finish={"armour": "Scratched"})
    y = chest(r, "box", "deep", "plate2")
    r.box("plate2", (2.3, .2, .3), (0, y + .08, 1.62), (10, 0, 0), bevel=.05)
    r.joint("Torso")
    for i in range(-50, 231, 20):  # omega
        q = math.radians(i)
        r.box("glow", (.12, .1, .1), (math.cos(q) * .26, y - .05, 1.24 + math.sin(q) * .26), (0, 90 - i, 0), bevel=0)
    bar(r, "glow", .2, .09, (.24, y - .03, 1.04), mir=True)
    abs_core(r, "bars", "glow2", s=.7)
    buckle(r, "plate", "plate", "glow2", .8)
    y, top = head(r, "cube", "plate", "edge", .9)
    eyes(r, y=y, z=.62, x=.2, s=.95, glow="glow2", rim="plate2")
    mouth(r, "grille", y, .3, 1.0)
    for s in (1, -1):  # bent antennae
        r.box("red", (.12, .12, .5), (s * .26, .02, 1.2), (0, s * 22, 0), bevel=.025)
        r.box("red", (.11, .11, .56), (s * .3, .02, 1.64), (0, s * -14, 0), bevel=.025)
    shoulder(r, "slab", "plate2", "red", s=1.02)
    r.joint("UpperArm")
    for i, x in enumerate((-.1, .26, .6)):
        r.box("red", (.15, .15, .5), (x, .2, .66 - .03 * i), (0, 4 * i, 0), bevel=.03)
    r.box("plate", (.5, .5, .4), (.04, -.02, -.5), bevel=.05)
    k = fore(r, "hammer", "red", rim="plate2", s=1.1)
    r.loft("plate2", [(-.92, 1.13 * k, 1.21 * k), (-.7, 1.1 * k, 1.18 * k), (-.62, .9 * k, .96 * k)], (.08, 0, 0), corner=.12, n=2, bevel=.04)
    r.loft("white", [(-1.02, 1.12 * k, 1.2 * k), (-.93, 1.12 * k, 1.2 * k)], (.08, 0, 0), corner=.12, n=2, bevel=.012)
    for i in range(3):
        r.box("white", (.22, .05, .24), (-.24 + .32 * i, -.6 * k, -1.2), bevel=.02)
        r.box("white", (.05, .22, .24), (.08 + .56 * k, -.34 + .32 * i, -1.2), bevel=.02)
    lamp(r, "plate2", "glow2", .07, (.4, -.6 * k - .02, -.78), t=.05)
    legs(r, "block", "block", "plate", "plate2", knee="plate", toe="edge", window="glow", win=(.24, .24))
    return r
