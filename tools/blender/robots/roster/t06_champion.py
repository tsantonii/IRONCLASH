"""Champion Robots, levels 26-30: championship-grade machines in silver, gold and enamel."""
from armour import *
from materials import paint, GOLD, TITANIUM, BONE
from roster import robot
from roster.t03_arena import shin_rail


@robot(26, "SilverFang")
def silver_fang():
    """Silver wolf: snout, red mane feathers, ivory claws on red knuckles, cyan veins."""
    r = body("SilverFang", "Athletic", paint("black", plate="#8f9296", plate2="#2a2b30", edge="#c9ccd0", red="#c2262c", white="#e4e2dc", bone=("armour", BONE)),
             glow=(70, 225, 255), grime=.2, belt="plate2", cod="plate2", back="plate2", finish={"armour": "Scratched"})
    y = chest(r, "ridge", "plate2", "plate2")
    collar(r, "edge", .6, .16, 1.72, -.04, 1.3)
    for s in (1, -1):  # scarf knots
        r.poly("red", star(4, .22, .1), .1, (s * .62, y + .1, 1.58), (0, s * 10, s * 14), bevel=.02, tip=.8)
        r.box("red", (.12, .07, .36), (s * .7, y + .1, 1.36), (0, s * -22, 0), bevel=.02)
    r.joint("Torso")
    r.box("steel", (.5, .1, .24), (.42, y + .3, .62), (0, -14, 12), bevel=.03, mir=True)
    abs_core(r, "bars", s=.6)
    r.joint("Hips")
    r.box("red", (.5, .14, .2), (0, -.5, .22), bevel=.03)
    r.box("plate", (.4, .1, .24), (.5, -.44, .16), (0, 0, 14), bevel=.03, mir=True)
    y, top = head(r, "beast", "plate", "white", 1.02)
    eyes(r, "angry", y=y - .02, z=.62, s=1.05)
    r.box("dark", (.2, .1, .1), (0, -.84, .5), bevel=.03)
    bar(r, "glow", .8, .05, (0, y - .0, .8))
    ears(r, "plate", None, .34, .1, .84, .42, .3, 12)
    plume(r, ("red", "white"), .9, .06, 6, .72, "back", 86, .16, .14)
    shoulder(r, "slab", "plate2", "plate", s=.98)
    r.joint("UpperArm")
    spike(r, "red", (.2, .1, .4), (-14, 10, 0), .7, .2, 4, "plate")
    spike(r, "red", (.56, .1, .36), (-10, 30, 0), .44, .14, 4)
    bar(r, "glow", .1, .4, (-.04, -.4, -.5), (0, 8, 0))
    fore(r, "box", "plate2", "plate", "plate", hand="plate2", knuckle="red", s=1.02, fist=.96)
    for x, z, a in ((-.14, -.5, 0), (.06, -.42, 0), (.24, -.56, 0)):
        bar(r, "glow", .07, .34, (x, -.475, z), (-5, a, 0))
    claws(r, "bone", .95, .17, 3, .3, -1.16, .23, .12, base="red", tilt=6)
    legs(r, "block", "block", "plate", "plate2", knee="edge", foot="plate2", toe="plate2")
    r.joint("Shin")
    bar(r, "glow", .1, .56, (.04, -.54, -.56), (-5, 0, 0))
    bar(r, "glow", .34, .1, (.04, -.52, -.36), (-5, 0, 0))
    r.joint("Thigh")
    bar(r, "glow", .08, .3, (.26, -.5, -.6), (-2, 0, 0))
    return r


@robot(27, "TitanPrime")
def titan_prime():
    """Gold titan with a target-disc chest and colossal blue hammer fists and dome shoulders."""
    r = body("TitanPrime", "Titan", paint("warm", plate="#b98a24", plate2="#a37718", edge="#e6bd54", blue="#1f3f9e", navy="#1a2a55", red="#b5282a", white="#ece8e0"),
             glow=(255, 214, 70), glow2=(255, 250, 240), grime=.24, back="plate2", finish={"armour": "Scratched"})
    y = chest(r, "cut", "plate", "plate", "edge")
    r.joint("Torso")
    for slot, R, t in (("edge", .74, .16), ("navy", .67, .2), ("red", .52, .24), ("navy", .37, .28), ("white", .22, .32)):  # target disc
        r.cyl(slot, R, t, (0, y + .02, 1.16), (90, 0, 0), n=26, bevel=.02)
    r.cyl("glow2", .18, .36, (0, y + .02, 1.16), (90, 0, 0), n=16, bevel=.015)
    for s in (1, -1):
        blade(r, "red", (s * .8, y + .24, 1.5), (0, s * 62, 0), .5, .3, .16, tip=.2)
        blade(r, "red", (s * .84, y + .24, 1.2), (0, s * 84, 0), .4, .26, .16, tip=.2)
    abs_core(r, "bars", s=.6)
    r.joint("Hips")
    r.box("red", (.6, .14, .2), (0, -.6, .24), bevel=.03)
    y, top = head(r, "helm", "plate", "edge", 1.02)
    r.box("dark", (.66, .1, .18), (0, y + .02, .58), bevel=.03)
    bar(r, "glow", .56, .1, (0, y - .04, .59))
    mouth(r, "guard", y, .28, .95, b="edge")
    r.loft("edge", [(0, .16, .7), (.2, .1, .3)], (0, 0, 1.0), corner=.4, n=2, bevel=.03)
    spike(r, "red", (.44, 0, .84), (0, 34, 0), .36, .1, 4, mir=True)
    shoulder(r, "dome", "blue", "plate", s=1.14, z=.06)
    r.joint("UpperArm")
    spike(r, "red", (.2, 0, .82), (0, 8, 0), .26, .12, 5, "plate")
    k = fore(r, "hammer", "blue", rim="plate", s=1.26)
    r.loft("edge", [(-.8, 1.12 * k, 1.2 * k), (-.7, 1.12 * k, 1.2 * k)], (.08, 0, 0), corner=.12, n=2, bevel=.02)
    for a in (0, 90):
        r.box("white", (.4, .05, .12), (.08, -.6 * k, -1.14), (0, a, 0), bevel=.015)
    legs(r, "block", "bell", "plate", "plate2", "edge", knee="edge", foot="edge", toe="plate")
    r.joint("Shin")
    r.box("red", (.3, .1, .4), (0, -.56, -.3), (-6, 0, 0), bevel=.03)
    return r


@robot(28, "AegisEternal")
def aegis_eternal():
    """Cracked ivory guardian over black: gold halo, horned black helm, two golden suns, round shield."""
    r = body("AegisEternal", "Standard", paint("black", plate="#cdbf9e", plate2="#26252a", edge="#ece2c6", gold=GOLD, grey="#8f8a80", crack="#6b5f48"),
             glow=(255, 206, 50), glow2=(200, 70, 255), grime=.26, belt="plate2", cod="plate", back="plate", finish={"armour": "Stone"})
    y = chest(r, "ridge", "plate2", "plate2")
    r.poly("plate", [(.06, .1), (.34, .34), (1.0, .42), (.82, .1), (.36, -.12)], .14, (0, y - .06, 1.22), (-2, 0, 16), bevel=.03, tip=.88, mir=True)
    r.poly("gold", star(4, .34, .12), .12, (0, y - .06, 1.3), (-4, 0, 0), bevel=.02, tip=.7)
    r.poly("gold", [(0, 0), (.3, .3), (.36, .24), (.1, -.1)], .1, (.56, y + .1, 1.42), (0, 0, 16), bevel=.02, mir=True)
    lamp(r, "gold", "glow", .15, (0, -.68, .82), t=.12)
    buckle(r, "disc", "gold", "glow", 1.05, .16)
    y, top = head(r, "helm", "plate2", "plate2", 1.0)
    r.loft("dark", [(.2, .6, .2), (.8, .72, .2)], (0, y + .1, 0), corner=.4, n=2, bevel=.03)
    r.poly("glow2", [(.05, -.03), (.1, .07), (.3, .1), (.24, -.05)], .05, (0, y - .02, .58), (0, 0, 8), bevel=0, mir=True)
    for s in (1, -1):
        horn(r, "plate2", [(s * .32, 0, .92), (s * .44, 0, 1.14), (s * .36, -.02, 1.36)], .12)
    halo(r, "glow", .62, 1.52, .045, 0, 8)
    shoulder(r, "cube", "plate", s=1.02)
    r.joint("UpperArm")
    r.box("plate", (.5, .6, .4), (.3, .0, .46), (0, 24, 0), bevel=.06)
    r.box("plate", (.46, .5, .36), (.12, 0, -.56), bevel=.04)
    fore(r, "box", "plate", "plate", "grey", hand="grey", knuckle="edge", s=1.12, fist=1.05)
    r.tube("crack", [(-.1, -.5, -.2), (.06, -.525, -.4), (-.04, -.535, -.56), (.2, -.54, -.74)], .014, n=4, steps=2)
    shield(r, "L", ROUND, "plate2", "gold", "glow", s=1.08, x=.68)
    legs(r, "block", "greave", "plate", "edge", knee="gold", foot="plate2", toe="plate2")
    r.joint("Thigh")
    r.tube("crack", [(-.2, -.49, -.3), (.0, -.51, -.5), (-.08, -.51, -.66), (.16, -.5, -.86)], .014, n=4, steps=2)
    r.joint("Shin")
    r.poly("dark", [(-.05, .2), (.06, .24), (.03, -.24), (-.05, -.2)], .05, (.2, -.5, -.56), (-4, 0, 0), bevel=0)
    return r


@robot(29, "CrimsonFury")
def crimson_fury():
    """Red and gunmetal gladiator: sunburst and red crest, yellow visor, crimson tower shield, shoulder flames."""
    r = body("CrimsonFury", "Standard", paint("neutral", plate="#66636a", plate2="#8e1c22", edge="#a5a1a6", red="#c42a26", gold=GOLD, grey="#8d8a8e", brass="#c89b34"),
             glow=(255, 206, 50), glow2=(255, 70, 60), glow3=(235, 90, 255), grime=.24, belt="plate", cod="plate2", back="plate", finish={"armour": "Scratched"})
    y = chest(r, "ridge", "plate", "plate", s=1.04)
    for i in range(3):
        r.box("brass", (.1, .07, .34), (.74 + .1 * i, y + .22 + .06 * i, 1.6 - .02 * i), (0, 26 - 18 * i, 14), bevel=.02, mir=True)
    r.rod("steel", (0, y - .02, .96), (0, y - .04, 1.54), .03, n=5)
    abs_core(r, "bars", "glow", s=.6)
    buckle(r, "plate", "brass", "glow", .95)
    y, top = head(r, "block", "grey", "plate", .98)
    eyes(r, "visor", y=y, z=.62, s=1.04)
    mouth(r, "grille", y, .32, .9)
    r.poly("dark", [(-.2, .1), (-.06, .1), (-.06, .02), (.2, .02), (.2, -.08), (-.2, -.08)], .04, (0, y - .03, .3), bevel=0)
    rays(r, "glow", 9, .46, .42, .62, .28, .12, 210)
    r.ring("brass", .46, .06, (0, .26, .62), (90, 0, 0), n=20, m=5)
    plume(r, "red", .92, -.02, 4, .5, "back", 60, .2, .2)
    shoulder(r, "roof", "plate", "grey", s=1.0)
    r.joint("UpperArm")
    for x, y2, a, l in ((.0, .1, 4, .72), (.3, .0, 18, .62), (.54, .1, 34, .46)):
        blade(r, "glow2" if x == .3 else "red", (x, y2, .4), (-8, a, 0), l, .3, .16, tip=.1)
    r.box("plate2", (.5, .54, .5), (.06, 0, -.52), bevel=.05)
    fore(r, "box", "plate2", "plate", "grey", hand="dark", knuckle="grey", s=1.04)
    r.box("plate", (.5, .08, .5), (.05, -.48, -.5), (-5, 0, 0), bevel=.03)
    bar(r, "glow3", .1, .24, (.12, -.54, -.5), (-5, 0, 0))
    shield(r, "R", [(-.36, 1.2), (.36, 1.2), (.62, .86), (.62, -.7), (.36, -1.2), (-.36, -1.2), (-.62, -.7), (-.62, .86)], "red", "plate2", "red", hub="slit", x=.72)
    legs(r, "block", "block", "plate2", "plate2", knee="grey", foot="grey", toe="grey")
    r.joint("Shin")
    bar(r, "glow2", .1, .44, (0, -.55, -.58), (-5, 0, 0))
    bar(r, "grey", .4, .14, (0, -.54, -.3), (-5, 0, 0))
    return r


@robot(30, "TheChampion")
def the_champion():
    """BOSS. Red and gold title-holder: sunburst helm, broad gold mantle, two champion's belts, golden cape."""
    r = body("TheChampion", "Heavy", paint("black", plate="#7c1a1c", plate2="#2a282b", edge="#b84a3c", gold=("shine", (.84, .6, .2)), brass="#c4932c", white="#ece6da"),
             glow=(255, 216, 110), glow2=(80, 230, 255), glow3=(255, 70, 40), grime=.16, belt="brass", cod="plate2", back="plate", finish={"armour": "Painted"})
    y = chest(r, "cut", "plate", "plate", "gold")
    r.poly("gold", [(.24, .5), (.42, .5), (.36, -.4), (.2, -.4)], .1, (0, y - .02, 1.24), (-2, 0, -4), bevel=.02, mir=True)
    r.poly("glow", star(2, .17, .12), .08, (0, y - .04, 1.44), bevel=.012, tip=.8)
    r.joint("Torso")  # upper belt
    r.loft("gold", [(.5, 1.34, 1.1), (.56, 1.42, 1.16), (.8, 1.5, 1.2), (.86, 1.42, 1.12)], corner=.5, n=2, bevel=.025)
    r.cyl("gold", .3, .14, (0, -.66, .7), (90, 0, 0), n=20, bevel=.03)
    r.cyl("glow2", .22, .16, (0, -.68, .7), (90, 0, 0), n=18, bevel=.015)
    r.cyl("glow", .15, .19, (0, -.68, .7), (90, 0, 0), n=14, bevel=.015)
    r.box("gold", (.22, .08, .26), (.44, -.6, .68), (0, 0, 14), bevel=.03, mir=True)
    buckle(r, "disc", "gold", "glow", 1.3, .18)
    r.joint("Hips")
    r.ring("glow3", .27, .03, (0, -.66, .18), (90, 0, 0), n=18, m=4)
    r.box("gold", (.3, .12, .3), (.54, -.52, .18), (0, 0, 12), bevel=.035, mir=True)
    cape(r, "brass", 3.5, 2.1, "gold", 1.35, folds=.08, cols=11)
    y, top = head(r, "helm", "plate", "gold", 1.0)
    r.loft("gold", [(.2, .62, .2), (.5, .74, .22), (.56, .7, .2)], (0, y + .08, 0), corner=.3, n=2, bevel=.025)
    r.box("dark", (.66, .1, .18), (0, y + .0, .64), bevel=.03)
    bar(r, "glow", .54, .08, (0, y - .06, .64))
    bar(r, "white", .3, .1, (0, y - .06, .36))
    r.loft("plate", [(0, .14, .8), (.14, .1, .5)], (0, .02, .98), corner=.4, n=2, bevel=.03)
    r.cyl("gold", .15, .1, (.47, 0, .52), (0, 90, 0), n=12, bevel=.025, mir=True)
    rays(r, "glow", 9, .52, .44, .6, .24, .09, 210)
    shoulder(r, "mantle", "brass", "gold", s=1.08)
    k = fore(r, "cuff", "plate2", "plate2", "glow", hand="dark", knuckle="steel", s=1.04)
    r.loft("gold", [(-.8, .96 * k, .98 * k), (-.7, .95 * k, .97 * k)], (.04, 0, 0), corner=.7, n=3, bevel=.012)
    r.joint("UpperArm")
    bar(r, "glow2", .08, .3, (.0, -.4, -.5), (0, 8, 0))
    legs(r, "block", "block", "plate2", "plate2", knee="plate2", toe="steel")
    r.joint("Shin")
    bar(r, "glow", .16, .34, (.02, -.6, -.5), (-5, 0, 0), t=.06)
    r.box("glow2", (.05, .1, .4), (.62, -.3, -.5), (0, -5, 0), bevel=.012)
    return r
