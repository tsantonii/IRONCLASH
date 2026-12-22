"""Wiring: the lamp on the belly, the power unit on the back and the cables between everything."""
from . import part
from .lib import *


def lampbase(r, slot="dk", R=.3, y=BELLY - .06):
    r.joint("Torso")
    r.cyl(slot, R, .14, (0, y, .64), (90, 0, 0), n=14, bevel=.03, r2=R * .9)
    return y - .07


def ribs(r, glow="g", w=.06, x=.99, rim=None):
    """Lit conductors down both sides of the belly."""
    r.box(glow, (w, .05, .34), (.7, BELLY - .02, .62), (0, -12, 0), bevel=0, mir=True)


@part("Wiring_Mk1")
def mk1(r):
    loom(r)
    y = lampbase(r, "d", .27)
    r.cyl("t", .235, .06, (0, y, .64), (90, 0, 0), n=14, bevel=.015)
    r.cyl("g", .18, .06, (0, y - .035, .64), (90, 0, 0), n=14, bevel=.02)
    ribs(r)
    y = backpack(r, "b", "p")
    r.box("a", (.26, .05, .16), (0, y + .02, 1.46), bevel=.015)


@part("Wiring_Apex")
def apex(r):
    loom(r)
    y = lampbase(r, "d", .2)
    r.poly("b", [(-.34, .2), (.34, .2), (.38, .1), (.3, -.2), (-.3, -.2), (-.38, .1)], .12, (0, y + .02, .64), bevel=.03, tip=.9)
    r.box("g", (.42, .05, .24), (0, y - .055, .64), bevel=.012)
    ribs(r, w=.07)
    y = backpack(r, "p", "b", w=1.1, corner=.36)
    r.box("g", (.07, .05, .5), (.36, y, 1.26), bevel=0, mir=True)
    r.box("a", (.5, .06, .12), (0, y - .02, 1.56), bevel=.02)
    r.rod("t", (.42, .84, .98), (.62, .84, 1.66), .07, mir=True)


@part("Wiring_Bastion")
def bastion(r):
    loom(r, R=1.3)
    y = lampbase(r, "dk", .38)
    r.cyl("b", .32, .08, (0, y, .64), (90, 0, 0), n=14, bevel=.02)
    r.cyl("g", .24, .08, (0, y - .045, .64), (90, 0, 0), n=16, bevel=.03)
    bolts(r, [(.2, .9), (.2, .38)], y + .03, slot="t")
    y = backpack(r, "p", "t", w=1.3, corner=.12)
    r.box("a", (.5, .05, .14), (0, y + .0, 1.52), bevel=.015)
    for m in (1, -1):  # tesla coils
        x = m * .42
        r.cyl("dk", .09, .8, (x, .92, 1.86), n=8, bevel=.015)
        for z, q in ((1.72, .2), (1.88, .17), (2.04, .14)):
            r.cyl("t", q, .07, (x, .92, z), n=12, bevel=.018)
        r.ball("g", .16, (x, .92, 2.36), u=12, v=8)


@part("Wiring_Vector")
def vector(r):
    loom(r, R=.9)
    y = lampbase(r, "d", .2)
    r.poly("p", [(-.34, .2), (.34, .2), (.18, -.22), (-.18, -.22)], .12, (0, y + .02, .64), bevel=.025, tip=.92)
    for i, w in enumerate((.42, .3, .18)):
        r.box("g", (w, .05, .06), (0, y - .05, .75 - .11 * i), bevel=0)
    ribs(r, w=.045)
    r.box("g", (.045, .05, .3), (.6, BELLY - .02, .62), (0, -12, 0), bevel=0, mir=True)
    y = backpack(r, "p", "b", w=.96, corner=.5)
    for x in (-.24, .24):
        r.box("g", (.05, .05, .5), (x, y + .0, 1.26), bevel=0)
    r.poly("a", [(-.18, .06), (.18, .06), (.12, -.07), (-.12, -.07)], .06, (0, y, 1.52), bevel=.015)


@part("Wiring_Obsidian")
def obsidian(r):
    loom(r)
    y = lampbase(r, "d", .2)
    r.poly("b", [(-.3, 0), (0, .3), (.3, 0), (0, -.3)], .12, (0, y + .02, .62), bevel=.03, tip=.88)
    r.poly("g", [(-.19, 0), (0, .19), (.19, 0), (0, -.19)], .06, (0, y - .055, .62), bevel=.012)
    for a, b in (((.32, .52), (.5, .8)), ((.56, .44), (.74, .74)), ((.2, .26), (.42, .36))):
        ribbon(r, "g", a, b, .055, BELLY - .03, .05, mir=True, bevel=0)
    y = backpack(r, "p", "b", w=1.0, corner=.5)
    ribbon(r, "g", (.1, .98), (.34, 1.24), .05, y, .05, mir=True, bevel=0)
    ribbon(r, "g", (.34, 1.24), (.16, 1.5), .05, y, .05, mir=True, bevel=0)
    blade(r, "a", (.32, .9, 1.5), (-20, 14, 0), .62, .3, .12, tip=.25, mir=True)


@part("Wiring_Solar")
def solar(r):
    loom(r, glow="a", clamp="b")
    y = lampbase(r, "b", .28)
    sun(r, "a", "a", (0, y, .64), .25, 8, .12, .11)
    r.cyl("g", .19, .08, (0, y - .03, .64), (90, 0, 0), n=16, bevel=.02)
    r.cyl("t", .08, .08, (0, y - .06, .64), (90, 0, 0), n=10, bevel=.015)
    ribs(r, "a", w=.07)
    y = backpack(r, "p", "t", corner=.5)
    r.cyl("a", .26, .07, (0, y + .0, 1.26), (90, 0, 0), n=18, bevel=.015)
    r.cyl("g", .18, .07, (0, y + .025, 1.26), (90, 0, 0), n=16, bevel=.015)
    r.box("g", (.5, .1, .07), (0, y - .08, 1.62), bevel=.012)


@part("Wiring_Ivy")
def ivy(r):
    loom(r, glow="a", clamp="b")
    y = lampbase(r, "p", .25)
    r.cyl("pd", .2, .16, (0, y - .02, .64), (90, 0, 0), n=10, bevel=.02)
    r.ball("g", .16, (0, y - .1, .64), (1, .7, 1), u=12, v=8)
    ribbon(r, "a", (.26, .42), (.7, .8), .06, BELLY - .04, .06, mir=True)
    ribbon(r, "ad", (.3, .74), (.72, .36), .05, BELLY - .03, .05, mir=True)
    for x, z, R in ((.42, .44, .1), (.68, .76, .11)):
        moss(r, (x, BELLY - .06, z), R)
        moss(r, (-x, BELLY - .06, z), R * .85)
    y = backpack(r, "b", "p", corner=.1)
    moss(r, (.34, .94, 1.66), .22)
    moss(r, (-.34, .96, 1.6), .18)
    r.ball("g", .11, (0, .94, 1.8), u=10, v=7)
    r.tube("a", [(-.4, y, .98), (-.1, y + .02, 1.2), (.1, y + .02, 1.02), (.36, y, 1.4)], .035, n=5)
    for j, p in (("UpperArm", (.28, .3, -.42)), ("Forearm", (.34, .36, -.24)), ("Shin", (.44, .2, -.24))):
        r.joint(j)
        moss(r, p, .12)


@part("Wiring_Winter")
def winter(r):
    loom(r, clamp="cr")
    y = lampbase(r, "d", .22)
    r.cyl("t", .27, .09, (0, y, .64), (90, 0, 0), n=8, bevel=.02)
    r.poly("g", [(-.18, 0), (0, .19), (.18, 0), (0, -.19)], .06, (0, y - .055, .64), bevel=.012)
    r.box("g", (.36, .06, .06), (.52, BELLY - .04, .82), bevel=0, mir=True)
    icicles(r, [(.4, BELLY - .05, .8, .34, .07), (.55, BELLY - .05, .8, .24, .06), (.68, BELLY - .04, .8, .38, .07), (-.4, BELLY - .05, .8, .28, .06), (-.55, BELLY - .05, .8, .36, .07), (-.68, BELLY - .04, .8, .24, .06)])
    y = backpack(r, "p", "b", corner=.16)
    r.box("a", (.4, .06, .12), (0, y, 1.5), bevel=.015)
    shards(r, "ice", (.3, .92, 1.58), (-10, 14, 0), .66, .14, 4, 3)
    shards(r, "ice", (-.3, .92, 1.58), (-10, -14, 0), .66, .14, 9, 3)
    r.joint("UpperArm")
    icicles(r, [(.27, .4, -.24, .22, .05), (.27, .4, -.5, .16, .04)])


@part("Wiring_VoltageQueen")
def queen(r):
    loom(r, clamp="t")
    y = lampbase(r, "d", .3)
    r.cyl("a", .27, .08, (0, y, .64), (90, 0, 0), n=20, bevel=.02)
    r.poly("g", [(-.15, 0), (0, .19), (.15, 0), (0, -.19)], .06, (0, y - .05, .64), bevel=.012)
    for a, b in (((.28, .74), (.76, .8)), ((.28, .64), (.78, .5)), ((.24, .5), (.6, .26)), ((.68, .3), (.66, .82))):
        ribbon(r, "g", a, b, .04, BELLY - .03, .045, mir=True, bevel=0)
    y = backpack(r, "p", "t", corner=.4)
    r.cyl("t", .3, .07, (0, y, 1.28), (90, 0, 0), n=20, bevel=.015)
    r.cyl("a", .22, .08, (0, y + .02, 1.28), (90, 0, 0), n=18, bevel=.015)
    for i in range(7):  # the web: a fan of electrodes
        a = math.radians(-78 + 26 * i)
        l = 1.5 if i % 2 else 1.25
        s, c = math.sin(a), math.cos(a)
        r.rod("t", (s * .2, .98, 1.36 + c * .2), (s * .55, 1.02, 1.36 + c * .55), .05, n=6)
        r.rod("g", (s * .5, 1.02, 1.36 + c * .5), (s * l, 1.1, 1.36 + c * l), .032, n=5, bevel=0)
    for i in range(6):
        a, b = math.radians(-78 + 26 * i), math.radians(-52 + 26 * i)
        r.rod("g", (math.sin(a) * .95, 1.06, 1.36 + math.cos(a) * .95), (math.sin(b) * .95, 1.06, 1.36 + math.cos(b) * .95), .022, n=4, bevel=0)
