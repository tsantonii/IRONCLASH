"""Systems: the machine room in the torso and a machine on each forearm (the hands belong to the frame)."""
from . import part
from .lib import *


@part("Systems_Mk1")
def mk1(r):
    core(r, "b")
    r.box("bd", (1.5, .06, .62), (0, -.55, 1.3), bevel=.025)
    bolts(r, [(.8, 1.58), (.8, .96)], -.55)
    r.box("d", (1.14, .1, .34), (0, BELLY - .02, .31), bevel=.03)
    light(r, .2, .12, (.36, BELLY - .07, .32), glow="g", mir=True)
    for x, y in ((-.55, .42),):
        r.cyl("st", .13, .34, (x, y, 1.86), n=10, bevel=.02)
        r.cyl("t", .1, .3, (x, y, 2.1), n=10, bevel=.02)
        r.cyl("dk", .07, .02, (x, y, 2.255), n=10, bevel=0)
    vent(r, .7, .57, 1.2, .3, 4, slot="dk")
    module(r, "p", rim="b")
    light(r, .34, .13, (.02, -.46, -.42), rim="d", glow="a")
    r.loft("t", [(-.2, .66, .7), (-.1, .6, .64)], (.04, 0, 0), corner=.2, n=2, bevel=.025)
    r.box("bd", (.08, .5, .3), (.46, 0, -.45), bevel=.025)
    bolts(r, [(.28, -.6), (.28, -.28)], -.44)


@part("Systems_Apex")
def apex(r):
    core(r, "b", corner=.32)
    r.poly("bd", [(-.7, .36), (.7, .36), (.54, -.36), (-.54, -.36)], .07, (0, -.55, 1.28), bevel=.025, tip=.94)
    bolts(r, [(.72, 1.56)], -.56, slot="st")
    r.poly("d", [(-.62, .14), (.62, .14), (.44, -.14), (-.44, -.14)], .12, (0, BELLY - .02, .3), bevel=.025, tip=.92)
    r.box("g", (.72, .05, .06), (0, BELLY - .09, .3), bevel=0)
    for m in (1, -1):  # cooling fins behind the ribs
        r.poly("p", [(-.36, -.34), (.26, -.38), (.42, .5), (.24, .62)], .12, (m * .93, .16, 1.0), (0, 0, 90), bevel=.03)
    r.cyl("t", .15, .16, (.5, .58, .56), (-90, 0, 0), n=12, bevel=.02, mir=True)
    r.cyl("g", .1, .16, (.5, .61, .56), (-90, 0, 0), n=12, bevel=0, mir=True)
    module(r, "p", "slant", rim="b", cap="d")
    r.poly("a", [(-.24, .16), (.24, .16), (.3, -.12), (-.3, -.12)], .12, (.04, -.45, -.4), (-14, 0, 0), bevel=.03, tip=.84)
    r.box("g", (.05, .4, .34), (.48, 0, -.44), (0, 6, 0), bevel=0)
    r.box("d", (.2, .1, .14), (.2, -.5, -.72), bevel=.02)
    r.box("d", (.2, .1, .14), (-.12, -.5, -.72), bevel=.02)


@part("Systems_Bastion")
def bastion(r):
    from .skeletons import treads
    core(r, "b", corner=.1, d=1.02, belt="dk")
    treads(r, [(x, z) for z in (1.0, 1.2, 1.4) for x in (.14, .42, .7)], -.55)
    bolts(r, [(.82, 1.6), (.82, .96)], -.55)
    r.box("d", (1.5, .12, .36), (0, BELLY - .02, .29), bevel=.03)
    light(r, .34, .1, (0, BELLY - .07, .26), glow="a", rim="dk")
    lens(r, .1, (.52, BELLY - .07, .3), t=.08, mir=True)
    for m in (1, -1):
        r.cyl("dk", .15, .4, (m * .6, .4, 1.86), n=10, bevel=.02)
        r.cyl("t", .11, .5, (m * .6, .4, 2.1), n=10, bevel=.02)
    r.piston((.84, .3, .3), (.86, .34, .84), .07, body="t", shaft="cr", mir=True)
    y = module(r, "p", rim="p", s=1.1)
    r.loft("b", [(-.34, .9, .96), (-.16, .86, .92), (-.1, .7, .76)], (.04, 0, 0), corner=.12, n=2, bevel=.03)
    r.loft("a", [(-.42, 1.0, 1.06), (-.35, 1.0, 1.06)], (.04, 0, 0), corner=.12, n=2, bevel=.012)
    treads(r, [(-.2, -.24), (.05, -.24), (.3, -.24)], -.49, mir=False)
    bolts(r, [(.36, -.56), (.36, -.72)], -y - .06, slot="t")
    r.rod("t", (.46, .36, .0), (.46, .36, -.5), .07)
    r.rod("t", (-.3, .4, .0), (-.3, .4, -.5), .07)


@part("Systems_Vector")
def vector(r):
    core(r, "b", "d", corner=.36)
    for m in (1, -1):
        ribbon(r, "be", (m * .72, 1.6), (m * .1, 1.0), .05, -.56, bevel=0)
    r.poly("p", [(-.5, .12), (.5, .12), (.34, -.13), (-.34, -.13)], .1, (0, BELLY - .01, .3), bevel=.025, tip=.9)
    light(r, .34, .09, (0, BELLY - .06, .31), pad=.03, t=.05, glow="a")
    r.poly("p", [(-.26, -.42), (.2, -.36), (.34, .5), (.06, .6)], .1, (.94, .1, 1.0), (0, 0, 84), bevel=.03, mir=True)
    r.cyl("t", .2, .16, (0, .62, .52), (-90, 0, 0), n=16, bevel=.02)
    for i in range(6):
        r.box("p", (.07, .05, .17), (math.sin(i * 1.047) * .1, .71, .52 + math.cos(i * 1.047) * .1), (0, i * 60 + 20, 0), bevel=0)
    module(r, "p", "round", rim="bd", cap="d")
    r.loft("b", [(-.84, .74, .8), (-.78, .84, .9), (-.62, .84, .9), (-.58, .76, .82)], (.04, 0, 0), corner=.16, n=2, bevel=.02)
    r.poly("a", [(-.22, -.3), (.2, -.34), (.26, .12), (.08, .38), (-.18, .24)], .1, (.5, 0, -.42), (0, 0, 90), bevel=.03, tip=.85)
    r.box("g", (.05, .05, .3), (.16, -.4, -.4), bevel=0)
    r.box("g", (.05, .05, .3), (-.08, -.4, -.4), bevel=0)


@part("Systems_Obsidian")
def obsidian(r):
    core(r, "p", "b", corner=.5)
    r.poly("b", [(-.72, .3), (.72, .3), (.46, -.34), (0, -.5), (-.46, -.34)], .08, (0, -.55, 1.26), bevel=.025, tip=.9)
    r.poly("p", [(-.46, .16), (.46, .16), (.26, -.12), (0, -.2), (-.26, -.12)], .12, (0, BELLY - .01, .3), bevel=.03, tip=.84)
    r.box("g", (.26, .05, .05), (.22, BELLY - .07, .34), (0, -16, 0), bevel=0, mir=True)
    r.poly("g", [(-.07, .05), (.07, .05), (0, -.09)], .05, (0, BELLY - .075, .24), bevel=0)
    blade(r, "b", (.62, .44, 1.6), (-12, 10, 0), .72, .32, .16, tip=.3, mir=True)
    module(r, "p", "slant", rim="b", cap="d")
    r.poly("b", [(-.2, .24), (.2, .24), (.24, -.16), (0, -.34), (-.24, -.16)], .1, (.04, -.45, -.42), (-10, 0, 0), bevel=.025, tip=.84)
    r.box("g", (.08, .05, .3), (.04, -.51, -.42), (-10, 0, 0), bevel=0)
    for y in (-.2, .16):
        blade(r, "a", (.47, y, -.68), (180, -4, 0), .42, .2, .1, tip=.3)
    blade(r, "b", (.44, .12, -.5), (-16, 14, 0), .6, .3, .1, tip=.2)


@part("Systems_Solar")
def solar(r):
    core(r, "p", "b", corner=.92, n=4)
    for x in (-.5, 0, .5):
        slot_line(r, .025, .7, (x, -.5 if x else -.545, 1.26))
    r.loft("g", [(.36, 1.54, 1.16), (.44, 1.54, 1.16)], corner=.6, n=3, bevel=.012)
    r.loft("a", [(.2, 1.46, 1.12), (.24, 1.54, 1.18), (.31, 1.54, 1.18), (.35, 1.48, 1.12)], corner=.6, n=3, bevel=.012)
    for x, z, a in ((-.62, 1.66, -30), (.62, 1.66, 30)):
        r.box("a", (.2, .12, .62), (x + .1 * (a > 0) - .1 * (a < 0), .5, z + .3), (0, a, 0), bevel=.03, taper=(.7, .8))
    module(r, "p", "round", rim="b", cap="b")
    r.cyl("a", .465, .13, (.04, 0, -.32), n=18, bevel=.03)
    r.cyl("g", .445, .06, (.04, 0, -.44), n=18, bevel=0)
    lens(r, .13, (.04, -.42, -.6), rim="t", t=.1)


@part("Systems_Tide")
def tide(r):
    core(r, "b", "bd", corner=.14)
    for z in (1.02, 1.28, 1.54):
        slot_line(r, 1.5, .025, (0, -.545, z))
    r.box("d", (1.16, .1, .32), (0, BELLY - .02, .3), bevel=.03)
    for x in (-.36, 0, .36):  # louvres of the pump
        r.box("p", (.27, .06, .2), (x, BELLY - .07, .3), bevel=.02)
        r.box("g", (.2, .03, .045), (x, BELLY - .105, .32), bevel=0)
    r.cyl("st", .24, .16, (.0, .6, .52), (-90, 0, 0), n=14, bevel=.02)
    for i in range(3):  # propeller
        r.box("t", (.13, .05, .3), (math.sin(i * 2.094) * .16, .72, .52 + math.cos(i * 2.094) * .16), (18, i * 120, 0), bevel=.012)
    r.poly("p", [(-.24, 0), (.3, 0), (.26, .5), (.12, .62)], .14, (.62, .38, 1.66), (0, 0, 90), bevel=.03, tip=.85)
    module(r, "p", "round", rim="b", cap="b", s=.98)
    for z in (-.3, -.46):
        r.cyl("pd", .45, .08, (.04, 0, z), n=16, bevel=.025)
    r.cyl("a", .45, .06, (.04, 0, -.58), n=16, bevel=.012)
    r.cyl("g", .43, .04, (.04, 0, -.38), n=16, bevel=0)


@part("Systems_Spark")
def spark(r):
    core(r, "b", "bd", corner=.3)
    r.box("p", (1.2, .12, .3), (0, BELLY - .01, .28), bevel=.04)
    r.poly("g", heart(.3), .06, (0, BELLY - .08, .28), bevel=.01)
    r.poly("g", heart(.16), .06, (.38, BELLY - .07, .29), bevel=0, mir=True)
    r.rod("t", (.62, .42, 1.6), (.62, .42, 2.08), .1, mir=True)
    r.ball("p", .15, (.62, .42, 2.12), u=10, v=7, mir=True)
    y = module(r, "p", rim="b", cap="d")
    r.poly("t", heart(.52), .06, (.04, -y - .005, -.44), bevel=.012)
    r.poly("g", heart(.38), .06, (.04, -y - .04, -.44), bevel=.01)
    r.cyl("b", .22, .1, (.47, 0, -.44), (0, 90, 0), n=14, bevel=.03)


@part("Systems_Winter")
def winter(r):
    core(r, "b", "bd", corner=.16)
    ribbon(r, "bd", (-.6, 1.02), (.5, 1.54), .03, -.545, bevel=0)
    r.box("d", (1.1, .1, .32), (0, BELLY - .02, .3), bevel=.03)
    light(r, .66, .1, (0, BELLY - .07, .31), rim="dk")
    icicles(r, [(-.5, BELLY - .04, .16, .2, .05), (.46, BELLY - .04, .16, .26, .06), (.3, BELLY - .04, .16, .13, .04)])
    for m in (1, -1):
        r.cyl("cr", .17, .34, (m * .58, .4, 1.84), n=14, bevel=.02)
        r.cyl("t", .21, .14, (m * .58, .4, 2.06), n=14, bevel=.03)
    y = module(r, "p", rim="b", cap="b")
    band(r, "a", -.24, .86, .92, .1, (.04, 0, 0), corner=.18)
    gem(r, "ice", (.4, -.1, -.46), .26, (.7, 1, 1.1), (0, 10, 40))
    icicles(r, [(.34, -.4, -.78, .3, .08), (.1, -.44, -.78, .2, .06), (.46, .0, -.78, .34, .08), (.44, .3, -.78, .2, .06)])
    light(r, .26, .08, (0, -y - .015, -.46), rim="d", pad=.03)


@part("Systems_WindUp")
def windup(r):
    core(r, "p", "pd", corner=.14)
    r.box("d", (1.16, .1, .34), (0, BELLY - .02, .3), bevel=.03)
    light(r, .24, .13, (-.38, BELLY - .07, .32), rim="b", pad=.035)
    lens(r, .09, (0, BELLY - .06, .3), rim="t", glow="a", t=.07)
    lens(r, .13, (.36, BELLY - .06, .3), rim="a", glow="d", t=.08, ring="b")
    # the key, clear of the wiring's unit on the back
    r.cyl("st", .09, .5, (.72, .8, .62), (-90, 0, 0), n=10, bevel=.015)
    r.ring("t", .17, .06, (.72, 1.06, .8), (0, 90, 0), n=14, m=6)
    r.ring("t", .17, .06, (.72, 1.06, .44), (0, 90, 0), n=14, m=6)
    r.box("t", (.1, .14, .2), (.72, 1.06, .62), bevel=.02)
    y = module(r, "b", rim="p", cap="t")
    band(r, "t", -.2, .8, .86, .14, (.04, 0, 0), corner=.18)
    lens(r, .15, (.04, -y, -.46), rim="p", glow="a", t=.08)
    r.ball("p", .2, (.46, 0, -.46), (.6, 1, 1), u=12, v=7)
    bolts(r, [(.3, -.3), (.3, -.62)], -y - .01, slot="t")


@part("Systems_Inferno")
def inferno(r):
    core(r, "b", "d", corner=.12)
    ribbon(r, "bd", (.2, 1.5), (.7, 1.0), .03, -.545, bevel=0)
    r.box("a", (1.36, .12, .06), (0, BELLY - .02, .455), bevel=.015)
    r.box("p", (1.24, .1, .28), (0, BELLY - .02, .29), bevel=.03)
    for x in (-.4, -.13, .13, .4):
        light(r, .13, .15, (x, BELLY - .06, .29), pad=.025, t=.05)
    for i, x in enumerate((-.74, -.5, .5, .74)):
        r.cyl("t", .1, .66, (x, .42, 1.96), n=10, bevel=.015)
        r.cyl("dk", .125, .08, (x, .42, 1.8), n=10, bevel=.015)
        r.cyl("g", .085, .07, (x, .42, 2.31), n=10, bevel=.015)
    y = module(r, "p", rim="d", cap="dk")
    light(r, .36, .24, (.04, -y - .01, -.42), rim="d", pad=.06)
    for x in (-.05, .12):
        r.box("dk", (.03, .05, .26), (x, -y - .045, -.42), bevel=0)
    band(r, "g", -.7, .95, 1.01, .06, (.04, 0, 0), corner=.18)
    r.cyl("t", .08, .36, (.52, .16, -.38), n=8, bevel=.012)
    r.cyl("t", .08, .36, (.52, -.08, -.38), n=8, bevel=.012)


@part("Systems_Omega")
def omega(r):
    core(r, "b", "d", corner=.18)
    r.box("bd", (1.4, .06, .5), (0, -.55, 1.28), bevel=.025)
    r.box("p", (.16, .1, .3), (.56, BELLY - .02, .3), bevel=.025, mir=True)
    r.ring("a", .16, .04, (0, BELLY - .05, .3), (90, 0, 0), n=18, m=6)
    r.cyl("dk", .15, .06, (0, BELLY - .02, .3), (90, 0, 0), n=16, bevel=0)
    r.box("g", (.05, .06, .15), (.05, BELLY - .06, .28), bevel=0, mir=True)
    y = module(r, "b", rim="d", cap="d", s=1.06)
    r.loft("p", [(-.86, .96, 1.06), (-.8, 1.02, 1.12), (-.6, 1.02, 1.12), (-.55, .94, 1.04)], (.04, 0, 0), corner=.14, n=2, bevel=.025)
    band(r, "a", -.5, .98, 1.06, .08, (.04, 0, 0), corner=.14)
    for i in range(4):  # knuckle bars of the breaker
        r.box("t", (.07, .15, .2), (.565, -.36 + .24 * i, -.7), bevel=.025)
        r.box("t", (.14, .07, .2), (-.24 + .19 * i, -.57, -.7), bevel=.025)
    r.piston((.46, .34, .0), (.46, .34, -.5), .07, body="t", shaft="cr")
    light(r, .3, .06, (.04, -y - .01, -.32), rim="d", pad=.03)
