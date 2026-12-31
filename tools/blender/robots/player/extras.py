"""What finishes grow, one small model each: it stands on the origin of the Torso joint and points up."""
from . import part
from .lib import *

L = dict(magenta=(255, 60, 200), cyan=(40, 230, 235), yellow=(255, 225, 60), pink=(255, 90, 160), fire=(255, 130, 24), hot=(255, 226, 120))


def extra(name, **look):
    return part("Extra_" + name, "Omega", lit=L, **look)


@extra("spike", p=(190, 34, 32))
def spike_(r):
    r.joint("Torso")
    r.cyl("d", .13, .07, (0, 0, .02), n=6, bevel=0)
    r.cyl("p", .1, .5, (0, 0, .28), (4, 0, 0), n=5, bevel=0, r2=.012)
    r.cyl("pd", .06, .24, (.1, .04, .13), (0, 24, 0), n=5, bevel=0, r2=.01)


@extra("icicle")
def icicle_(r):
    r.joint("Torso")
    shards(r, "ice", (0, 0, -.02), (0, 0, 0), .52, .1, 2, 5, 30)


@extra("wisp")
def wisp(r):
    r.joint("Torso")
    r.ball("g", .11, (0, 0, .16), u=10, v=7)
    r.ball("g", .055, (.12, .04, .4), u=8, v=5)
    r.tube("g", [(-.02, .02, .02), (.16, .06, .12), (.1, -.04, .3), (-.06, .04, .42), (.04, .02, .6)], .022, n=4, steps=3)


@extra("flame")
def flame(r):
    r.joint("Torso")
    for x, y, h, s in ((0, 0, .5, "fire"), (.1, .03, .32, "fire"), (-.09, .02, .26, "fire"), (.01, -.05, .3, "hot")):
        r.loft(s, [(0, .08, .08), (h * .3, .17, .15), (h * .65, .1, .09, .02, 0), (h, .015, .015, -.02, 0)], (x, y, 0), corner=.5, n=1, bevel=0)


@extra("pixel")
def pixel(r):
    r.joint("Torso")
    for i, (x, y, z, s) in enumerate(((0, 0, .1, .19), (.18, .02, .25, .12), (-.12, .05, .34, .1), (.06, -.05, .46, .08), (-.2, -.03, .14, .09), (.24, -.02, .48, .06))):
        r.box(("magenta", "cyan", "yellow")[i % 3], (s, s, s), (x, y, z), bevel=0)


@extra("leaf", p=(66, 128, 46), b=(104, 160, 62))
def leaf(r):
    r.joint("Torso")
    r.ball("p", .18, (0, 0, .1), (1, 1, .85), u=8, v=5)
    r.ball("b", .1, (.13, -.06, .17), u=7, v=4)
    for i in range(5):
        a = i * 1.257
        r.poly("be" if i % 2 else "p", [(-.05, 0), (-.08, .13), (0, .28), (.08, .13), (.05, 0)], .025, (math.cos(a) * .12, math.sin(a) * .12, .08), (-52, 0, math.degrees(a) + 90), bevel=0)
    r.ball("pink", .05, (-.04, -.08, .27), u=6, v=4)


@extra("heart")
def heart_(r):
    r.joint("Torso")
    r.poly("pink", heart(.3), .1, (0, 0, .2), bevel=0 if player.LITE else .02)
    r.poly("pink", heart(.15), .06, (.2, .03, .42), (0, 14, 0), bevel=0)


@extra("vent", t=(196, 200, 208))
def vent_(r):
    r.joint("Torso")
    r.cyl("d", .12, .07, (0, 0, .02), n=10, bevel=.012)
    r.cyl("t", .085, .3, (0, 0, .18), n=10, bevel=.012)
    r.cyl("g", .095, .06, (0, 0, .32), n=10, bevel=.012)


@extra("bolt", t=(214, 222, 230))
def bolt(r):
    r.joint("Torso")
    r.cyl("st", .14, .04, (0, 0, .01), n=12, bevel=.01)
    r.cyl("t", .1, .1, (0, 0, .06), n=6, bevel=.018)


@extra("shard")
def shard(r):
    r.joint("Torso")
    shards(r, "g", (0, 0, -.02), (0, 0, 0), .5, .09, 6, 3, 24)


@extra("lava", p=(48, 34, 32))
def lava(r):
    r.joint("Torso")
    gem(r, "p", (0, 0, .03), .17, (1.1, 1, .7), u=6, v=4)
    gem(r, "g", (.03, -.03, .11), .1, (1, 1, .7), u=7, v=4)
    r.cyl("g", .04, .16, (-.06, .03, .18), (0, -14, 0), n=5, bevel=0, r2=.01)


@extra("frost")
def frost(r):
    r.joint("Torso")
    for i, (a, l) in enumerate(((0, .58), (-26, .44), (26, .44), (-52, .3), (52, .3))):
        r.loft("ice" if i else "g", [(0, .05, .05), (l * .55, .12, .06), (l, .012, .012)], (0, .02 * (i % 2), 0), (0, a, 0), corner=.3, n=1, bevel=0)


@extra("coil", t=(150, 154, 164))
def coil(r):
    r.joint("Torso")
    r.cyl("t", .06, .42, (0, 0, .2), n=8, bevel=0)
    for z, q in ((.08, .12), (.19, .105), (.3, .09)):
        r.cyl("g", q, .05, (0, 0, z), n=10, bevel=.012)
    r.ball("t", .075, (0, 0, .43), u=8, v=5)


@extra("barrel", t=(196, 170, 40))
def barrel(r):
    r.joint("Torso")
    r.cyl("d", .15, .06, (0, 0, .02), n=10, bevel=.012)
    r.cyl("g", .12, .24, (0, 0, .16), n=10, bevel=0)
    r.cyl("d", .14, .07, (0, 0, .3), n=10, bevel=.015)
    for i in range(3):
        a = i * 2.094
        r.rod("t", (math.cos(a) * .13, math.sin(a) * .13, .02), (math.cos(a) * .13, math.sin(a) * .13, .3), .018, n=4, bevel=0)


@extra("orb", p=(16, 8, 30))
def orb(r):
    r.joint("Torso")
    r.ball("p", .17, (0, 0, .22), u=12, v=8)
    r.ring("g", .25, .014, (0, 0, .22), (24, 14, 0), n=20, m=4)
    r.ball("g", .035, (.22, -.1, .26), u=6, v=4)
    r.cyl("d", .06, .08, (0, 0, .03), n=6, bevel=0)


@extra("ray")
def ray(r):
    r.joint("Torso")
    for a, l in ((0, .66), (-24, .5), (24, .5), (-50, .34), (50, .34)):
        r.loft("g", [(.0, .05, .05), (l * .4, .09, .06), (l, .015, .015)], (0, 0, 0), (0, a, 0), corner=.3, n=1, bevel=0)


@extra("ghost")
def ghost(r):
    r.joint("Torso")
    for i, (x, z, w) in enumerate(((.04, .02, .46), (-.1, .11, .3), (.16, .19, .24), (-.02, .28, .16))):
        r.box(("cyan", "magenta")[i % 2], (w, .12, .035), (x, 0, z), bevel=0)
