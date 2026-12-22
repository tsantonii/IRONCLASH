"""Block Boss (#10), titan: construction boss, hard hat, black and yellow armour, huge cyan-lit gauntlets."""
from kit import Robot
import parts
from roster import robot


def slashes(r, slot, xs, z0, z1, y, lean=.14, w=.1, rot=(0, 0, 0), x=0):
    """Hazard stripes painted on a flat plate."""
    for cx in xs:
        r.decal(slot, [(cx - w / 2, z0), (cx + w / 2, z0), (cx + w / 2 + lean, z1), (cx - w / 2 + lean, z1)], (x, y, 0), rot)


@robot(10, "BlockBoss")
def build():
    r = Robot("BlockBoss", "Titan", {
        "dark": ("metal", (.1, .1, .105)), "steel": ("metal", (.26, .26, .27)), "chrome": ("metal", (.6, .6, .6)),
        "trim": ("metal", (.6, .43, .12)), "plate": ("armour", (.2, .182, .162)), "plate2": ("armour", (.9, .58, .08)),
        "edge": ("armour", (.93, .63, .12)), "grey": ("armour", (.36, .35, .34)), "black": ("armour", (.105, .094, .082)),
        "rust": ("armour", (.5, .3, .17)), "white": ("armour", (.95, .78, .35)), "lamp": ("glow2", (1, .82, .3)), "glow": ("glow", (.25, .88, 1)),
    }, glow=(70, 222, 255), glow2=(255, 206, 84), grime=.2)
    parts.torso_frame(r, 1.24, 1.16)
    parts.back_unit(r, 1.3, 1.2, "plate2")
    r.joint("Torso")
    r.loft("plate", [(.8, 1.86, .6), (1.04, 2.66, .8), (1.54, 2.72, .76), (1.74, 2.1, .5)], (0, -.5, 0), corner=.45, n=2, bevel=.05)
    # yellow vest: two lapels over a rusty centre plate
    r.poly("rust", [(-.34, .36), (.34, .36), (.38, 0), (.26, -.3), (-.26, -.3), (-.38, 0)], .1, (0, -.9, 1.3), bevel=.025, tip=.92)
    r.poly("plate2", [(.3, .4), (.86, .42), (1.0, .14), (.86, -.18), (.48, -.42), (.34, -.3), (.42, .0)], .15, (0, -.92, 1.3), (0, 0, -3), bevel=.035, tip=.93, mir=True)
    r.scuff("edge", .2, .08, (-1.12, -.905, 1.4), seed=4)
    for cx in (.5, .74):
        r.decal("black", [(cx - .07, -.24), (cx + .05, -.2), (cx + .16, .1), (cx + .1, .3), (cx - .02, .08)], (0, -1.045, 1.3), (0, 0, -3), mir=True)
    r.box("steel", (.09, .06, .5), (0, -.96, 1.32), bevel=.02)
    r.bolt((0, -1.0, 1.1), r=.05, slot="lamp")
    r.poly("glow", [(-.24, .13), (-.14, .13), (-.07, .0), (.07, .0), (.14, .13), (.24, .13), (.12, -.1), (-.12, -.1)], .06, (0, -.66, .72), bevel=0)
    r.box("glow", (.05, .03, .16), (.5, -.6, .6), (0, 14, 18), bevel=0, mir=True)
    r.loft("plate", [(1.62, .6, 1.12), (1.86, .42, .8)], (.98, .02, 0), corner=.35, n=2, bevel=.045, mir=True)
    r.box("glow", (.3, .06, .05), (.9, -.33, 1.84), (0, 8, 0), bevel=0, mir=True)

    parts.hips_frame(r, 1.24, 1.14, belt="plate2")
    r.joint("Hips")
    slashes(r, "black", (.42, .62, -.68, -.48), .15, .32, -.585, .08, .08)
    r.cyl("edge", .32, .16, (0, -.63, .2), (90, 0, 0), n=20, bevel=.035)
    r.ring("trim", .25, .045, (0, -.72, .2), (90, 0, 0), n=18, m=5)
    r.cyl("lamp", .2, .06, (0, -.73, .2), (90, 0, 0), n=16, bevel=.02)

    r.joint("Head")
    r.cyl("dark", .3, .28, (0, .04, .05), n=12, bevel=.03)
    r.loft("grey", [(.1, .66, .66), (.24, .8, .8), (.7, .82, .82)], corner=.3, n=2, bevel=.045)
    r.box("grey", (.6, .14, .22), (0, -.4, .2), bevel=.045, taper=(1.05, 1))
    r.box("dark", (.4, .04, .05), (0, -.475, .24), bevel=.01)
    r.box("dark", (.72, .1, .24), (0, -.375, .5), bevel=.03)
    r.poly("glow", [(.07, -.02), (.09, .06), (.27, .09), (.29, .01), (.24, -.065), (.12, -.07)], .05, (0, -.435, .5), bevel=.01, mir=True)
    r.box("grey", (.1, .28, .3), (.42, .02, .42), bevel=.035, mir=True)
    # hard hat
    r.loft("edge", [(.64, 1.1, 1.2, 0, -.05), (.69, 1.14, 1.26, 0, -.06), (.73, 1.06, 1.16, 0, -.04)], corner=.8, n=4, bevel=.012)
    r.loft("plate2", [(.7, .94, 1.0), (.86, .92, .98), (1.03, .78, .82), (1.15, .5, .54), (1.19, .22, .26)], corner=.92, n=4, bevel=0)
    r.loft("edge", [(-.5, .2, .08), (-.36, .2, .4), (0, .2, .56), (.36, .2, .4), (.5, .2, .08)], (0, 0, .7), (90, 0, 0), corner=.3, n=2, bevel=.015)
    r.cyl("trim", .15, .12, (0, -.5, .88), (78, 0, 0), n=14, bevel=.02)
    r.cyl("lamp", .115, .05, (0, -.565, .895), (78, 0, 0), n=14, bevel=.012)
    r.rod("steel", (-.4, .2, .95), (-.42, .22, 1.24), .025, n=6)
    r.ball("glow", .05, (-.42, .22, 1.27), u=8, v=5)

    parts.upper_arm(r, 1.2)
    parts.pauldron(r, (1.42, 1.42, .84), (.24, 0, .16), tilt=11)
    r.joint("UpperArm")
    r.mark("white", "10", .27, (.16, -.735, .14), (0, 11, 0))
    r.box("grey", (.4, .08, .3), (.62, -.6, .14), (0, 11, 38), bevel=.03)
    # roll-cage drum on top of the shoulder
    r.cyl("dark", .36, .5, (-.02, .12, .58), (0, 101, 0), n=16, bevel=.05)
    r.ring("grey", .34, .06, (-.27, .12, .63), (0, 101, 0), n=16, m=5)
    r.ring("grey", .34, .06, (.23, .12, .535), (0, 101, 0), n=16, m=5)
    r.box("lamp", (.14, .05, .08), (0, -.24, .62), (0, 11, 0), bevel=.012)

    parts.forearm_frame(r, 1.2)
    r.joint("Forearm")
    # gauntlet: a power fist bigger than the head
    r.loft("plate", [(-.98, 1.16, 1.2), (-.84, 1.24, 1.28), (-.34, 1.12, 1.14), (-.1, .72, .76)], (.08, 0, 0), corner=.3, n=2, bevel=.06)
    r.loft("edge", [(-.36, 1.22, 1.24), (-.3, 1.26, 1.28), (-.2, 1.08, 1.1), (-.17, .98, 1.0)], (.08, 0, 0), corner=.3, n=2, bevel=.02)
    r.box("grey", (.16, .86, .62), (.7, 0, -.66), (0, 4, 0), bevel=.05)
    r.box("glow", (.05, .09, .56), (.785, -.24, -.66), (0, 4, 0), bevel=.012)
    r.box("glow", (.05, .09, .56), (.785, .24, -.66), (0, 4, 0), bevel=.012)
    r.box("glow", (.05, .4, .09), (.77, 0, -.88), (0, 4, 0), bevel=.012)
    r.box("glow", (.62, .05, .07), (.1, -.645, -.86), bevel=.012)
    r.box("glow", (.07, .05, .3), (.42, -.635, -.68), (-4, 0, 0), bevel=.012)
    r.box("grey", (.5, .08, .28), (-.04, -.62, -.62), (-5, 0, 0), bevel=.03)
    r.piston((-.3, .5, -.1), (-.42, .56, -.7), .07)
    r.scuff("edge", .3, .1, (-.2, -.6, -.36), (-5, 0, 0), seed=6)
    parts.fist(r, 1.72, -1.02, slot="black", knuckle="grey", x=.08)

    parts.thigh_frame(r, 1.22, 1.14)
    r.joint("Thigh")
    r.loft("plate", [(-.92, .62, .3), (-.7, .78, .38), (-.18, .78, .36), (-.04, .6, .24)], (.05, -.28, 0), corner=.4, n=2, bevel=.045)
    r.decal("plate2", [(-.24, -.7), (-.02, -.72), (.2, -.3), (.14, -.2), (-.06, -.42)], (.05, -.482, 0), (-2, 0, 0))
    r.decal("plate2", [(.12, -.72), (.28, -.7), (.3, -.46), (.24, -.44)], (.05, -.482, 0), (-2, 0, 0))
    r.loft("plate2", [(-.78, .13, .54), (-.2, .16, .62)], (.44, .02, 0), corner=.3, n=2, bevel=.035)

    parts.shin_frame(r, 1.2, 1.14)
    r.loft("plate2", [(-.9, .92, .88), (-.8, .96, .92), (-.32, .8, .8), (-.14, .62, .62)], corner=.32, n=2, bevel=.05)
    r.box("plate", (.56, .28, .42), (0, -.42, -.06), (6, 0, 0), bevel=.055, taper=(.82, .7))
    r.box("lamp", (.13, .04, .17), (0, -.555, -.08), (12, 0, 0), bevel=.012)
    r.decal("black", [(-.3, -.76), (-.12, -.76), (.0, -.36), (-.14, -.32)], (0, -.462, 0), (-7, 0, 0))
    r.decal("black", [(.02, -.76), (.2, -.76), (.26, -.4), (.12, -.36)], (0, -.462, 0), (-7, 0, 0))
    r.box("plate", (.1, .6, .5), (.48, .02, -.52), (0, -7, 0), bevel=.035)
    r.loft("grey", [(-1.0, 1.0, 1.02), (-.92, 1.1, 1.12), (-.8, 1.1, 1.12), (-.74, 1.0, 1.0)], (0, -.02, 0), corner=.4, n=2, bevel=.03)
    r.box("glow", (.6, .04, .055), (0, -.585, -.86), bevel=.01)
    r.box("glow", (.04, .5, .055), (.555, 0, -.86), bevel=.01, mir=True)
    parts.boot(r, 1.3, 1.16, toe="plate")
    return r
