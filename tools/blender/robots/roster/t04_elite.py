"""Elite Machines, levels 16-20: experimental, violet-lit."""
from armour import *
from materials import paint, GOLD, BONE
from roster import robot
from roster.t03_arena import shin_rail, grille_bars


@robot(16, "Specter")
def specter():
    """Black hooded ghost, face lost in shadow, violet slits everywhere, stacked shoulders."""
    r = body("Specter", "Standard", paint("black", plate="#2f2e33", plate2="#232227", edge="#5a5860", grey="#45434a"),
             glow=(205, 60, 255), glow2=(110, 200, 255), grime=.14, finish={"armour": "Matte"})
    y = chest(r, "box", "plate", "plate2")
    r.poly("plate2", [(.14, .3), (.9, .32), (.94, .06), (.2, .0)], .1, (0, y, 1.38), (-2, 0, -3), bevel=.025, tip=.94, mir=True)
    bar(r, "dark", .3, .12, (.56, y - .07, 1.54), mir=True)
    bar(r, "glow", .17, .3, (0, y - .02, 1.48))
    bar(r, "glow", 1.5, .045, (0, y - .03, 1.3))
    grille_bars(r, "glow", y, 1.16, 4, .74)
    r.poly("glow", [(0, 0), (.05, 0), (.12, .3), (.07, .3)], .05, (.84, y + .02, .94), bevel=0, mir=True)
    abs_core(r, "bars", s=.7)
    buckle(r, "bar")
    y, top = head(r, "block", "dark", "dark", .9)
    eyes(r, "visor", y=y - .02, z=.58, s=.96)
    bar(r, "glow", .4, .035, (0, y - .03, .44))
    # hood: an open-fronted shell leaning forward
    V = __import__("mathutils").Vector
    prof = ((-.6, -.1), (-.62, .5), (-.5, .98), (-.24, 1.22), (0, 1.28), (.24, 1.22), (.5, .98), (.62, .5), (.6, -.1))
    r.panel("plate", [[(x * k, yy, .36 + (z - .36) * q) for x, z in prof] for yy, k, q in ((-.62, 1.0, 1.0), (-.2, 1.08, 1.04), (.3, 1.02, 1.0), (.62, .66, .74))], .12, bevel=.035, out=V((0, 0, 1)))
    r.panel("plate2", [[(x * k, .6 + b, .3 + (z - .3) * q) for x, z in prof] for b, k, q in ((0, .7, .76), (.06, .1, .12))], .06, bevel=.02, out=V((0, 1, 0)))
    r.panel("plate2", [[(x * k, yy, .36 + (z - .36) * k) for x, z in prof] for yy, k in ((-.66, 1.02), (-.56, 1.04))], .1, bevel=.02, out=V((0, 0, 1)))
    shoulder(r, "stack", "plate", "plate2", s=1.05)
    r.joint("UpperArm")
    for i in range(2):
        r.box("glow", (.05, .5, .05), (.68 + .02 * i, -.05, .2 - .28 * i), (0, 26 + 10 * i, 0), bevel=0)
    fore(r, "box", "plate", "plate2", hand="plate2", knuckle="grey", s=1.06, fist=1.02)
    r.decal("glow", [(-.2, -.72), (-.12, -.72), (.12, -.3), (.04, -.3)], (.05, -.485, 0), (-5, 0, 0))
    r.decal("glow", [(.04, -.72), (.12, -.72), (.3, -.4), (.24, -.34)], (.05, -.485, 0), (-5, 0, 0))
    legs(r, "block", "block", "plate", "plate2", knee="plate2", toe="grey")
    r.joint("Shin")
    bar(r, "glow", .2, .15, (0, -.5, -.04), (6, 0, 0))
    bar(r, "glow2", .12, .09, (0, -.535, -.04), (6, 0, 0), t=.03)
    shin_rail(r, "glow")
    return r


@robot(17, "StaticStorm")
def static_storm():
    """Navy robot with tuning-fork antennae, yellow prongs on one shoulder, violet panels."""
    r = body("StaticStorm", "Standard", paint("cold", plate="#2c3468", plate2="#3a3c4a", edge="#7680b4", grey="#7c7d86", yellow="#e2b81e", blue="#3b56b4"),
             glow=(200, 60, 255), glow2=(255, 224, 60), grime=.18, cod="plate2", finish={"armour": "Scratched"})
    y = chest(r, "box", "plate", "plate2")
    r.poly("plate", [(.12, .32), (.94, .34), (.96, .0), (.4, -.2), (.12, -.1)], .1, (0, y, 1.36), (-2, 0, -3), bevel=.025, tip=.94, mir=True)
    r.box("dark", (.2, .05, .9), (0, y + .0, 1.28), bevel=.02)
    r.decal("glow2", [(-.12, .2), (-.04, .22), (.06, -.02), (.0, -.0), (.08, -.26), (-.04, .04), (.02, .03)], (-.1, y - .1, 1.42))
    r.poly("glow", [(0, 0), (.09, .05), (.09, .5), (0, .4)], .05, (.74, y - .06, 1.0), bevel=0, mir=True)
    bar(r, "glow", .3, .18, (0, y - .04, .94))
    abs_core(r, "bars", s=.6)
    buckle(r, "plate", "plate2", "glow", 1.0)
    collar(r, "yellow", .5, .16, 1.76)
    y, top = head(r, "block", "grey", "plate2", .98)
    eyes(r, "visor", y=y, z=.58, s=1.04)
    mouth(r, "guard", y, .28, .95, b="grey")
    bar(r, "glow", .2, .06, (0, y + .1, 1.0), (30, 0, 0))
    for s in (1, -1):
        r.box("blue", (.1, .1, .7), (s * .56, .1, .98), (-24, s * 24, 0), bevel=.02)
        r.box("glow", (.08, .08, .3), (s * .32, .16, 1.16), (-24, s * 16, 0), bevel=.012)
    shoulder(r, "cube", "plate", "yellow", s=1.0)
    r.joint("UpperArm")
    r.box("yellow", (.7, .9, .1), (.2, 0, .46), (0, 12, 0), bevel=.03)
    r.joint("UpperArmR")
    for y2, a in ((-.2, 10), (.2, -8)):
        r.box("yellow", (.18, .16, .9), (.3, y2, .92), (a, 16, 0), bevel=.03)
    r.joint("UpperArmL")
    r.box("blue", (.16, .16, .6), (.1, .3, .72), (-16, 6, 0), bevel=.03)
    fore(r, "box", "plate", "grey", hand="grey", knuckle="edge", s=1.04, fist=1.04)
    r.box("glow", (.05, .1, .5), (.52, -.26, -.5), (0, 3, 0), bevel=.012)
    legs(r, "block", "block", "plate", "plate", knee="grey", foot="plate2", toe="plate2")
    r.joint("Shin")
    bar(r, "glow", .09, .56, (0, -.51, -.56), (-5, 0, 0))
    bar(r, "grey", .28, .16, (0, -.52, -.3), (-5, 0, 0))
    shin_rail(r, "glow", "plate2", .5)
    return r


@robot(18, "Juggernaut")
def juggernaut():
    """Bull: ivory horns, huge red dome shoulders, dull gold plating, tiny head sunk between them."""
    r = body("Juggernaut", "Titan", paint("warm", plate="#76201e", plate2="#665c4c", edge="#a88f5c", bone=BONE, grey="#55504a", amber="#e08a1e", black="#1d1b1d"),
             glow=(195, 60, 255), glow2=(255, 170, 60), glow3=(255, 236, 226), grime=.28, belt="plate2", cod="plate2", back="plate2", finish={"armour": "Scratched"})
    y = chest(r, "box", "plate2", "plate2", s=1.02)
    r.box("plate", (2.0, .12, .5), (0, y, 1.38), bevel=.045)
    r.box("edge", (2.1, .1, .07), (0, y - .01, 1.66), bevel=.02)
    bar(r, "glow", .4, .14, (-.1, y - .07, 1.46), (0, -4, 0))
    bar(r, "glow", .6, .1, (.05, y - .07, 1.24))
    r.box("plate2", (.9, .12, .2), (0, y + .04, .92), bevel=.03)
    bar(r, "glow", .6, .07, (0, y - .03, .92))
    r.bolt((.72, y - .02, .92), r=.08, slot="glow", mir=True)
    abs_core(r, "bars", s=.8)
    y, top = head(r, "block", "grey", "grey", 1.0)
    r.loft("grey", [(.86, .84, .84), (1.02, .6, .6)], corner=.2, n=2, bevel=.04)
    eyes(r, "visor", y=y - .02, z=.62, s=1.08, back="black")
    r.box("black", (.56, .1, .3), (0, y + .02, .3), bevel=.03)
    r.cyl("plate2", .19, .3, (.48, 0, .74), (0, 90, 0), n=10, bevel=.03, mir=True)
    for s in (1, -1):
        horn(r, "bone", [(s * .56, 0, .74), (s * .9, -.04, .78), (s * 1.12, -.1, 1.0), (s * 1.16, -.14, 1.42)], .2)
    shoulder(r, "dome", "plate", "plate2", s=1.12, z=.06)
    r.joint("UpperArm")
    bar(r, "glow", .32, .16, (.24, -.98, .04), (0, 12, 0))
    lamp(r, "edge", "glow2", .13, (.84, -.5, .1), (90, 0, 50), .1)
    fore(r, "power", "plate", "plate2", "glow", hand="black", knuckle="grey", s=1.04, fist=.98)
    r.box("edge", (.12, .8, .2), (.74, 0, -.36), (0, 4, 0), bevel=.03)
    r.scuff("edge", .4, .12, (.1, -.655, -.76), (-3, 0, 0), seed=4)
    legs(r, "block", "bell", "plate2", "edge", "plate2", knee=None, foot="plate2", toe="plate2")
    r.joint("Shin")
    r.box("plate", (.9, .34, .6), (0, -.36, -.44), (-6, 0, 0), bevel=.05)
    r.box("edge", (.44, .12, .24), (0, -.57, -.36), (-6, 0, 0), bevel=.03)
    bar(r, "glow3", .3, .12, (0, -.64, -.36), (-6, 0, 0))
    spike(r, "bone", (0, -.44, -.02), (70, 0, 0), .3, .11, base="edge")
    return r


@robot(19, "Bloodline")
def bloodline():
    """Old vampire: one red eye, eyepatch, bat-wing pauldrons, tattered red cape."""
    r = body("Bloodline", "Standard", paint("black", plate="#3a3334", plate2="#5a4f49", edge="#8a7c72", red="#86161c", grey="#4a4546"),
             glow=(205, 60, 255), glow2=(255, 44, 40), grime=.24, belt="plate2", cod="plate2", back="plate", finish={"armour": "Scratched"})
    y = chest(r, "box", "plate", "plate2")
    r.poly("grey", [(.16, .3), (.92, .32), (.94, .06), (.2, .0)], .1, (0, y, 1.38), (-2, 0, -3), bevel=.025, tip=.94, mir=True)
    bar(r, "dark", .3, .12, (.56, y - .07, 1.54), mir=True)
    bar(r, "glow", .2, .3, (0, y - .02, 1.5))
    lamp(r, "red", "glow2", .16, (0, y - .02, 1.08), t=.12)
    bar(r, "glow", .42, .045, (.5, y - .02, 1.24), (0, 5, 0), mir=True)
    abs_core(r, "bars", s=.6)
    buckle(r, "plate", "plate2", "glow")
    cape(r, "red", 3.3, 1.7, None, 1.5, folds=.13, cols=11)
    y, top = head(r, "block", "grey", "plate", .98)
    r.box("dark", (.8, .1, .24), (0, y - .02, .6), bevel=.03)
    r.poly("glow2", [(0, .22), (.09, .02), (.05, -.2), (-.05, -.2), (-.09, .02)], .08, (-.08, y - .09, .6), bevel=.012)
    r.cyl("black", .15, .08, (.24, y - .08, .6), (90, 0, 0), n=12, bevel=.02)
    r.strap("black", [(-.4, .86), (.0, .74), (.4, .5)], .05)
    mouth(r, "grille", y - .01, .28, .8)
    antenna(r, -.3, .1, .95, .4, slot="glow", tip="glow")
    shoulder(r, "slab", "red", "plate", s=.9)
    for i, (a, l) in enumerate(((48, .8), (66, .95), (86, .7))):  # folded wing
        r.joint("UpperArm")
        blade(r, "red" if i % 2 == 0 else "plate", (.3, .24, .3 - .1 * i), (-34, a, 0), l, .34, .07, tip=.1)
    fore(r, "box", "plate", "plate", hand="grey", knuckle="edge", s=1.06, fist=1.06)
    bar(r, "glow", .52, .1, (.05, -.5, -.6), (-3, 14, 0))
    r.box("glow", (.05, .1, .5), (.53, -.2, -.5), (0, 3, 0), bevel=.012)
    legs(r, "block", "block", "plate2", "plate", knee="plate", toe="plate2", window="glow", win=(.2, .22))
    return r


@robot(20, "IronRegent")
def iron_regent():
    """BOSS. Purple and gold king: spiked crown, dome shoulders, sash of gold, twin white blades, quilted legs."""
    r = body("IronRegent", "Heavy", paint("violet", plate="#4d2078", plate2="#4b4752", edge="#8e62c0", gold=GOLD, grey="#6c6874", white="#e8e2d2", dk="#26232c"),
             glow=(205, 60, 255), grime=.16, belt="plate2", cod="plate2", back="plate", finish={"armour": "Painted"})
    y = chest(r, "box", "plate", "plate2")
    for z in (0, -.2):
        r.poly("gold", [(.04, -.18), (.04, -.3), (1.02, .1), (1.02, .22)], .08, (0, y - .02, 1.5 + z), bevel=.02, mir=True)
    r.box("gold", (.12, .1, .7), (0, y - .03, 1.26), bevel=.025)
    lamp(r, "gold", "glow", .1, (0, y - .06, 1.3), t=.08)
    r.box("plate2", (1.5, .12, .3), (0, y + .04, .86), bevel=.04)
    r.cyl("glow", .1, .06, (.44, y - .03, .88), (90, 0, 0), n=12, bevel=.012, mir=True)
    r.box("gold", (.36, .06, .1), (.62, y - .02, 1.08), bevel=.02, mir=True)
    bar(r, "glow", .3, .07, (0, y - .03, .86))
    abs_core(r, "bars", s=.7)
    buckle(r, "plate", "plate2", "glow", 1.1)
    cape(r, "plate", 3.4, 2.0, "gold", 1.3, folds=.1, cols=11)
    y, top = head(r, "cube", "grey", "plate2", .92)
    eyes(r, "slots", y=y, z=.64, x=.2, s=1.1)
    mouth(r, "teeth", y, .34, 1.0, slot="dk", b="grey")
    r.box("gold", (.08, .08, .46), (0, y - .02, .62), bevel=.02)
    crown(r, "gold", .98, .5, 8, .36)
    shoulder(r, "dome", "plate", "gold", s=1.0)
    r.joint("UpperArm")
    r.box("gold", (.12, 1.0, .1), (.22, 0, .76), (0, 12, 0), bevel=.025)
    fore(r, "box", "plate2", "gold", "gold", hand="dk", knuckle="grey", s=1.08)
    r.box("glow", (.05, .14, .46), (.66, 0, -.5), (0, 3, 0), bevel=.012)
    r.loft("white", [(-.7, .1, .22), (.7, .09, .2), (.95, .04, .06)], (.74, .12, -.1), (0, 2, 0), corner=.3, n=2, bevel=.02)  # sword along the arm
    r.box("gold", (.16, .36, .1), (.74, .12, -.72), bevel=.025)
    legs(r, "block", "block", "dk", "plate2", knee="grey", toe="plate2", foot="dk")
    for j, y2, z0, z1 in (("Thigh", -.5, -.84, -.2), ("Shin", -.55, -.86, -.3)):  # quilting
        r.joint(j)
        for m in (-1, 1):
            for q in (-.18, .0, .18):
                r.box("grey", (.02, .02, .62), (q + .03, y2, (z0 + z1) / 2), (-3, m * 34, 0), bevel=0)
    r.joint("Shin")
    bar(r, "glow", .1, .5, (0, -.6, -.54), (-5, 0, 0))
    return r
