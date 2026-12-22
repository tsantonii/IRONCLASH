"""Training Bots, levels 1-5: plain industrial machines. (Practice Dummy, #1, has its own file.)"""
import parts
from armour import *
from materials import paint, GOLD
from roster import robot


@robot(2, "SparringUnit")
def sparring_unit():
    """Grey sparring partner: red headband and belt, round white eyes, big buckle lamp."""
    r = body("SparringUnit", "Standard", paint("warm", plate="#706d6b", plate2="#8b8884", edge="#b3aea6", rust="#8e4a26", red="#b8241d", brass=GOLD),
             glow=(255, 244, 224), glow2=(255, 196, 92), grime=.28, finish={"armour": "Scratched"})
    y = chest(r)
    bar(r, "dark", .34, .05, (-.5, y + .02, 1.2), (0, -10, 0), mir=True)
    r.scuff("rust", .36, .1, (.62, y + .015, 1.12), seed=3)
    r.scuff("rust", .2, .14, (-.8, y + .02, 1.36), seed=5)
    abs_core(r, "lamp")
    r.joint("Hips")
    r.loft("red", [(.34, 1.46, 1.06), (.4, 1.5, 1.1), (.48, 1.46, 1.06)], corner=.5, n=2, bevel=.015)
    r.loft("red", [(.02, 1.4, 1.0), (.08, 1.46, 1.06), (.14, 1.42, 1.02)], corner=.5, n=2, bevel=.015)
    buckle(r, "disc", "edge", "glow2", 1.2)
    y, top = head(r, "cube", s=.94)
    eyes(r, y=y, z=.58, x=.215, s=1.1, rim="edge")
    mouth(r, y=y, z=.3)
    r.loft("red", [(.8, 1.0, 1.0), (.86, 1.08, 1.08), (1.0, 1.08, 1.08), (1.05, 1.0, 1.0)], corner=.25, n=2, bevel=.02)
    antenna(r, -.4, z=1.0, h=.5, tip="glow")
    shoulder(r, mark="02")
    r.scuff("rust", .3, .1, (.46, -.606, .24), (0, 12, 0), seed=6)
    fore(r, "box", hand="plate", knuckle="edge")
    r.scuff("rust", .4, .16, (.1, -.462, -.6), (-5, 0, 0), seed=7)
    bar(r, "red", .7, .06, (.05, -.47, -.75), (-3, 0, 0))
    legs(r, "plate", "box", window="glow", win=(.12, .14))
    r.joint("Thigh")
    r.scuff("rust", .3, .3, (.1, -.455, -.6), (-2, 0, 0), seed=11)
    return r


@robot(3, "RustJabber")
def rust_jabber():
    """Rust-red jabber in a gas mask, with a chimney on the back."""
    r = body("RustJabber", "Standard", paint("warm", plate="#8a4522", plate2="#5a4a42", edge="#c08a5c", rust="#b4541c", bare="#9a938c", stripe="#dccfb8"),
             glow=(255, 214, 160), glow2=(255, 196, 64), grime=.34, finish={"armour": "Weathered"})
    y = chest(r, "pec", "plate", "plate2")
    r.poly("plate", [(-.34, .16), (.34, .16), (.24, -.2), (0, -.34), (-.24, -.2)], .12, (0, y - .02, 1.24), (-4, 0, 0), bevel=.03, tip=.86)
    r.scuff("bare", .34, .1, (.66, y + .02, 1.3), seed=3)
    r.scuff("rust", .4, .2, (-.7, y + .02, 1.18), seed=8)
    abs_core(r, "lamp")
    r.joint("Torso")  # chimney
    r.rod("steel", (-.74, .3, 1.5), (-.74, .3, 2.66), .13, n=10)
    r.cyl("rust", .19, .34, (-.74, .3, 2.78), n=10, bevel=.03)
    r.cyl("glow2", .13, .14, (-.74, .3, 2.98), n=10, bevel=.02)
    y, top = head(r, "skull", "plate2", "steel", 1.08)
    r.loft("plate", [(.62, .8, .84), (.9, .82, .84), (1.08, .5, .54)], (0, .05, 0), corner=.55, n=3, bevel=.03)
    eyes(r, y=y - .02, z=.62, x=.2, s=1.0, rim="edge")
    r.loft("dark", [(0, .34, .34), (.16, .26, .24)], (0, y + .06, .3), (90, 0, 0), corner=.6, n=3, bevel=.03)  # mask
    r.cyl("rust", .1, .1, (0, y - .13, .3), (90, 0, 0), n=10, bevel=.02)
    lamp(r, "steel", "glow2", .085, (.27, y - .02, .22), (90, 0, 0), .16, 10, mir=True)
    r.tube("dark", [(-.3, y + .05, .2), (-.5, -.2, .0), (-.62, .3, -.1), (-.62, .5, .1)], .06, n=6, steps=3)
    antenna(r, .4, .1, .8, .55, tip="steel")
    shoulder(r, mark="03", ink="stripe")
    for i in (0, 1):
        r.decal("stripe", [(.36, .1 - i * .13), (.66, .1 - i * .13), (.66, .17 - i * .13), (.36, .17 - i * .13)], (0, -.606, .06), (0, 12, 0))
    fore(r, "box", hand="plate2", knuckle="rust")
    bar(r, "stripe", .7, .08, (.05, -.465, -.62), (-4, 0, 0))
    r.scuff("rust", .3, .16, (.1, -.45, -.4), (-5, 0, 0), seed=7)
    legs(r, "plate", "box", b="plate2", window="glow", win=(.1, .12), knee="plate")
    r.joint("Thigh")
    r.scuff("rust", .4, .44, (.06, -.458, -.46), (-2, 0, 0), seed=11)
    r.scuff("bare", .14, .2, (-.18, -.455, -.6), (-2, 0, 0), seed=12)
    return r


def hard_hat(r, main="plate2", rim="edge", lens="glow2", z=.7, s=1.0):
    r.joint("Head")
    r.loft(rim, [(z - .06, 1.1 * s, 1.2 * s, 0, -.05), (z - .01, 1.14 * s, 1.26 * s, 0, -.06), (z + .03, 1.06 * s, 1.16 * s, 0, -.04)], corner=.8, n=4, bevel=.012)
    r.loft(main, [(z, .94 * s, 1.0 * s), (z + .16, .92 * s, .98 * s), (z + .33, .78 * s, .82 * s), (z + .45, .5 * s, .54 * s), (z + .49, .22 * s, .26 * s)], corner=.92, n=4, bevel=0)
    r.loft(rim, [(-.5 * s, .2, .08), (-.36 * s, .2, .4), (0, .2, .56), (.36 * s, .2, .4), (.5 * s, .2, .08)], (0, 0, z), (90, 0, 0), corner=.3, n=2, bevel=.015)
    if lens:
        lamp(r, "trim", lens, .115, (0, -.53 * s, z + .18), (78, 0, 0), .1)


@robot(4, "BoltBruiser")
def bolt_bruiser():
    """Site worker: hard hat and huge yellow box gloves on a slim brown body."""
    r = body("BoltBruiser", "Standard", paint("warm", plate="#5c5044", plate2="#d69a18", edge="#eebb3a", rust="#86512a", grey="#77716a", yellow="#e0a51e"),
             glow=(255, 236, 206), glow2=(255, 214, 90), grime=.24, finish={"armour": "Scratched"})
    y = chest(r, "pec", "plate", "plate")
    r.poly("plate2", [(.2, .3), (.98, .34), (.9, .1), (.6, -.06), (.3, .04)], .12, (0, y, 1.3), (-5, 0, -5), bevel=.03, tip=.9, mir=True)
    r.poly("glow2", [(.0, .1), (.12, .12), (.2, -.02), (.06, -.04)], .04, (.5, y - .1, 1.36), (-5, 0, -5), bevel=0, mir=True)
    r.poly("plate2", [(-.2, .1), (.2, .1), (.12, -.16), (-.12, -.16)], .1, (0, y - .02, 1.14), bevel=.025, tip=.85)
    abs_core(r, "lamp")
    y, top = head(r, "skull", "grey", "steel", 1.06)
    eyes(r, y=y - .02, z=.56, x=.2, s=.88, rim="dark")
    mouth(r, "guard", y, .26, .9, b="grey")
    hard_hat(r, lens=None, z=.78, s=.96)
    r.box("plate2", (.1, .3, .44), (.47, .06, .56), bevel=.035, mir=True)
    antenna(r, -.4, .2, 1.05, .22, tip="glow2")
    shoulder(r, "roof", "plate", "plate2", mark="04")
    r.decal("yellow", [(.34, -.1), (.68, -.1), (.68, .16), (.5, .16)], (0, -.608, .1), (0, 12, 0))
    fore(r, "mitt", "yellow", "edge", hand="dark", knuckle="steel", s=1.16, fist=1.02)
    r.scuff("plate", .3, .2, (.3, -.705, -.66), (-1, 0, 0), seed=4)
    r.scuff("plate", .2, .1, (-.1, -.7, -.98), (-1, 0, 0), seed=9)
    legs(r, "plate", "box", b="plate2", window="glow", win=(.12, .14), knee="plate", toe="plate")
    r.joint("Shin")
    bar(r, "glow2", .2, .1, (0, -.5, -.07), (6, 0, 0))
    r.joint("Thigh")
    r.scuff("rust", .34, .3, (.1, -.455, -.5), (-2, 0, 0), seed=11)
    return r


@robot(5, "DrillSergeant")
def drill_sergeant():
    """BOSS. Olive officer: peaked cap, braided greatcoat, a drill for each hand."""
    r = body("DrillSergeant", "Heavy", paint("warm", plate="#46512c", plate2="#58653a", edge="#8a9160", gold=GOLD, coat="#3c4726", grey="#a8a59e", stripe="#e6e2d2", yellow="#e6b52c"),
             glow=(255, 246, 214), glow2=(255, 206, 60), grime=.16, belt="coat")
    f = r.f
    y = chest(r, "box", "plate", "plate2")
    for i in range(2):  # medal ribbons and braid
        r.box("stripe", (.52, .06, .075), (.62, y - .02, 1.42 - i * .15), (0, 0, 0), bevel=.012, mir=True)
    for i in range(4):
        bar(r, "gold", .28 - .03 * i, .05, (0, y - .04, 1.56 - .15 * i), (0, 0, 0))
        r.ball("gold", .05, (.16 - .015 * i, y - .06, 1.56 - .15 * i), u=8, v=5, mir=True)
    r.rod("gold", (0, y - .03, 1.02), (0, y - .03, 1.64), .035, n=6)
    abs_core(r, "lamp", s=1.15)
    collar(r, "coat", .56, .3, 1.74, .04)
    cape(r, "coat", 3.7, 2.0, "gold", 1.2, folds=.05, cols=7)
    buckle(r, "disc", "gold", "glow2", 1.3)
    r.joint("Hips")  # coat skirts either side
    for a, x, y2 in ((-20, .52, -.5), (-68, .84, -.12)):
        r.poly("coat", [(-.26, .1), (.26, .1), (.34, -1.55), (-.32, -1.5)], .07, (x, y2, .08), (-7, 0, -a), bevel=.02, mir=True)
    y, top = head(r, "skull", "grey", "steel", 1.04)
    eyes(r, "round", y=y - .02, z=.56, x=.2, s=.88, rim="dark")
    mouth(r, "guard", y, .26, .9, b="grey")
    r.loft("dark", [(0, .8, .46), (.06, .66, .42)], (0, -.42, .8), (-12, 0, 0), corner=.7, n=3, bevel=.02)  # peak
    r.loft("gold", [(.78, .92, .94), (.88, .94, .96)], (0, .02, 0), corner=.9, n=5, bevel=.015)
    r.loft("coat", [(.86, .92, .94), (1.04, 1.2, 1.24, 0, -.04), (1.16, 1.24, 1.26, 0, -.04), (1.28, .9, .94)], (0, .02, 0), corner=.92, n=5, bevel=.02)
    r.poly("gold", star(2, .17, .12), .08, (0, -.6, 1.06), (-14, 0, 0), bevel=.02, tip=.8)
    shoulder(r, "roof", "plate", "gold", mark="05", ink="stripe")
    r.box("glow2", (.5, .5, .05), (.16, 0, .56), (0, 12, 0), bevel=.012)
    k = fore(r, "cuff", "plate", "plate2", "dark", hand="grey", knuckle="grey", s=1.05, fist=.86)
    for i in range(3):  # drill
        r.cyl("grey", .3 - .07 * i, .16, (.04, 0, -1.4 - .15 * i), n=10, bevel=.035)
    r.cyl("glow", .02, .34, (.04, 0, -1.98), n=8, bevel=0, r2=.11)
    for a in range(4):
        r.box("stripe", (.13, .05, .3), (.04 + .5 * k * math.sin(a * 1.57 + .78), -.5 * k * math.cos(a * 1.57 + .78), -.52), (0, 0, math.degrees(a * 1.57 + .78)), bevel=.012)
    legs(r, "plate", "box", b="plate2", knee="plate2", toe="plate2")
    r.joint("Shin")
    for i in range(3):
        for m in (-1, 1):
            r.poly("yellow", [(0, 0), (m * .2, .13), (m * .2, .22), (0, .09)], .05, (0, -.5 + .012 * i, -.78 + .17 * i), (-5, 0, 0), bevel=0)
    return r
