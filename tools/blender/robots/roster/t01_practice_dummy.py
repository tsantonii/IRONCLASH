"""Practice Dummy (#1), middleweight: rusty training robot, box head, round white eyes, red crossed straps."""
from kit import Robot
import parts
from roster import robot


@robot(1, "PracticeDummy")
def build():
    r = Robot("PracticeDummy", "Standard", {
        "dark": ("metal", (.15, .135, .13)), "steel": ("metal", (.3, .27, .25)), "chrome": ("metal", (.62, .58, .54)),
        "trim": ("metal", (.45, .33, .25)), "plate": ("armour", (.41, .235, .145)), "plate2": ("armour", (.48, .285, .17)),
        "edge": ("armour", (.58, .37, .24)), "rust": ("armour", (.62, .27, .08)), "bare": ("armour", (.56, .53, .5)),
        "strap": ("armour", (.78, .1, .08)), "brass": ("armour", (.88, .6, .16)), "white": ("armour", (.88, .86, .8)),
        "glow": ("glow", (1, .95, .85)),
    }, glow=(255, 240, 214), grime=.3)
    parts.torso_frame(r)
    parts.back_unit(r)
    # chest: one plain bent plate with a bib, a training robot's armour
    r.joint("Torso")
    r.loft("plate", [(.84, 1.5, .5), (1.06, 2.16, .66), (1.52, 2.2, .62), (1.68, 1.7, .44)], (0, -.42, 0), corner=.5, n=2, bevel=.045)
    r.poly("plate2", [(-.5, .3), (.5, .3), (.62, .1), (.36, -.12), (-.36, -.12), (-.62, .1)], .12, (0, -.72, 1.42), (-6, 0, 0), bevel=.03, tip=.92)
    r.loft("plate2", [(1.62, .42, .92), (1.76, .3, .7)], (.78, 0, 0), corner=.3, n=2, bevel=.035, mir=True)
    for x in (.78, .56):
        r.bolt((x, -.76, 1.0), mir=True, r=.045)
    r.scuff("rust", .36, .26, (.6, -.768, 1.22), seed=3)
    r.scuff("rust", .32, .2, (-.6, -.768, 1.2), seed=8)
    r.scuff("bare", .24, .06, (-.66, -.769, 1.42), seed=5)
    r.scuff("rust", .3, .12, (.3, -.79, 1.5), (-6, 0, 0), seed=4)
    # crossed straps, brass hub, white core
    r.strap("strap", [(-.98, 1.7), (-.5, 1.4), (0, 1.1), (.4, .72), (.68, .4)], .17)
    r.strap("strap", [(.98, 1.7), (.5, 1.4), (0, 1.1), (-.4, .72), (-.68, .4)], .17, lift=.02)
    r.cyl("brass", .24, .14, (0, -.93, 1.12), (90, 0, 0), n=16, bevel=.03)
    r.ball("brass", .17, (0, -.99, 1.12), (1, .45, 1), u=12, v=6)
    r.cyl("steel", .17, .1, (0, -.56, .74), (90, 0, 0), n=14, bevel=.02)
    r.cyl("glow", .115, .05, (0, -.625, .74), (90, 0, 0), n=14, bevel=0)
    r.box("glow", (.09, .03, .07), (.3, -.56, .62), (0, 0, 12), bevel=0, mir=True)

    parts.hips_frame(r)
    r.joint("Hips")
    r.box("bare", (.34, .1, .15), (0, -.52, .24), bevel=.025)
    r.loft("strap", [(.36, 1.44, 1.05), (.47, 1.4, 1.02)], corner=.5, n=2, bevel=.015)

    r.joint("Head")
    r.cyl("dark", .27, .3, (0, 0, .06), n=12, bevel=.03)
    r.loft("plate", [(.14, .84, .84), (.24, .96, .95), (.94, .96, .95), (1.06, .82, .82)], corner=.22, n=2, bevel=.05)
    r.loft("dark", [(1.03, .6, .66), (1.12, .5, .56)], corner=.4, n=2, bevel=.025)
    r.box("plate2", (.92, .1, .16), (0, -.49, .93), bevel=.03)
    for s in (1,):
        r.cyl("dark", .195, .1, (.225, -.475, .64), (90, 0, 0), n=16, bevel=.02, mir=True)
        r.ring("edge", .19, .035, (.225, -.52, .64), (90, 0, 0), n=16, m=5, mir=True)
        r.cyl("glow", .145, .06, (.225, -.53, .64), (90, 0, 0), n=16, bevel=.015, mir=True)
    r.box("dark", (.5, .06, .13), (0, -.475, .31), bevel=.02)
    r.box("plate2", (.56, .09, .06), (0, -.485, .39), bevel=.018)
    r.box("bare", (.4, .05, .035), (0, -.5, .275), bevel=.01)
    r.box("bare", (.1, .3, .46), (.5, .02, .56), bevel=.035, mir=True)
    r.cyl("steel", .1, .06, (.57, .02, .5), (0, 90, 0), n=10, bevel=.015, mir=True)
    r.rod("plate2", (-.54, .06, .72), (-.6, .1, 1.36), .032, n=6)
    r.rod("dark", (-.54, .06, .7), (-.555, .07, .9), .06, n=8)
    r.ball("white", .07, (-.605, .105, 1.4), u=10, v=6)

    parts.upper_arm(r)
    parts.pauldron(r, (1.14, 1.16, .72), (.2, 0, .14))
    r.joint("UpperArm")
    r.mark("white", "01", .22, (.12, -.602, .1), (0, 12, 0))
    r.scuff("rust", .24, .12, (.5, -.603, .1), (0, 12, 0), seed=6)
    r.bolt((.52, -.6, -.02), r=.04)

    parts.forearm_frame(r)
    r.joint("Forearm")
    r.loft("plate", [(-.84, .8, .86), (-.76, .86, .92), (-.26, .78, .82), (-.14, .6, .64)], (.05, 0, 0), corner=.22, n=2, bevel=.045)
    r.box("plate2", (.1, .6, .5), (.47, 0, -.5), (0, 3, 0), bevel=.035)
    r.box("edge", (.88, .94, .08), (.05, 0, -.82), bevel=.025)
    r.scuff("rust", .4, .3, (.1, -.462, -.56), (-5, 0, 0), seed=7)
    r.scuff("bare", .28, .06, (.02, -.442, -.34), (-5, 0, 0), seed=9)
    r.bolt((.53, .2, -.36), (0, 90, 0), r=.045)
    r.bolt((.53, -.2, -.36), (0, 90, 0), r=.045)
    parts.fist(r, 1.14, -1.0, slot="plate", knuckle="edge", x=.03)

    parts.thigh_frame(r, 1.12, 1.08)
    r.joint("Thigh")
    r.loft("plate", [(-.94, .58, .3), (-.72, .74, .38), (-.16, .74, .36), (-.02, .56, .24)], (.04, -.26, 0), corner=.4, n=2, bevel=.04)
    r.loft("plate2", [(-.78, .13, .52), (-.18, .15, .6)], (.41, .0, 0), corner=.3, n=2, bevel=.03)
    r.scuff("rust", .34, .36, (.1, -.455, -.5), (-2, 0, 0), seed=11)
    r.scuff("bare", .1, .24, (-.16, -.452, -.32), (-2, 0, 0), seed=12)
    r.scuff("rust", .26, .3, (.485, 0, -.45), (0, 0, 90), seed=13)

    parts.shin_frame(r)
    r.loft("plate", [(-.98, .84, .82), (-.86, .88, .86), (-.3, .72, .72), (-.14, .54, .54)], (0, .0, 0), corner=.34, n=2, bevel=.045)
    r.box("plate2", (.44, .24, .34), (0, -.36, -.06), (6, 0, 0), bevel=.05, taper=(.8, .7))
    r.box("dark", (.46, .1, .42), (0, -.4, -.56), (-4, 0, 0), bevel=.03)
    r.box("bare", (.045, .03, .2), (.075, -.46, -.56), (-4, 0, 0), bevel=0, mir=True)
    r.box("bare", (.19, .03, .045), (0, -.455, -.47), (-4, 0, 0), bevel=0)
    r.box("plate2", (.09, .5, .5), (.43, .02, -.6), (0, -5, 0), bevel=.03)
    parts.boot(r, 1.12, 1.06)
    return r
