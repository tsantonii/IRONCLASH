"""The Iron Pantheon, levels 56-60: ceremonial machines of the gods."""
from mathutils import Vector
from armour import *
from materials import paint, GOLD, BONE
from roster import robot


def trim(r, slot, pts, y, R=.028, mir=True):
    """Metal piping through (x, z) or (x, z, extra depth) points on a front face."""
    for a, b in zip(pts, pts[1:]):
        r.rod(slot, (a[0], y + (a[2] if len(a) > 2 else 0), a[1]), (b[0], y + (b[2] if len(b) > 2 else 0), b[1]), R, n=5, mir=mir)


@robot(56, "Valkyrie")
def valkyrie():
    """White and gold shield-maiden: winged helm, gold kite shield, a wing blade on her other arm."""
    r = body("Valkyrie", "Standard", paint("neutral", plate="#d2d0cc", plate2="#a9aab0", edge="#f2efe8", gold=GOLD, ink="#4a4a50", white="#eeebe4", grey="#5b5e66", brass="#b8944a"),
             glow=(255, 214, 90), glow2=(110, 240, 220), grime=.1, belt="plate2", cod="plate2", back="plate", finish={"armour": "Polished"})
    y = chest(r, "cut", "plate", "plate", "gold")
    trim(r, "gold", [(.1, 1.02), (.5, .96, .02), (.96, 1.14, .2), (1.04, 1.5, .24)], y - .01)
    r.poly("gold", [(-.04, .2), (.04, .2), (.02, -.24), (-.02, -.24)], .06, (0, y - .04, 1.3), bevel=.012)
    abs_core(r, "vee", "glow2", "gold", s=.8)
    y, top = head(r, "helm", "white", "white", 1.0)
    r.box("dark", (.66, .1, .18), (0, y + .02, .58), bevel=.03)
    bar(r, "glow2", .54, .07, (0, y - .04, .6))
    mouth(r, "guard", y, .28, .95, b="white")
    r.poly("gold", [(-.34, .1), (0, -.02), (.34, .1), (.26, .2), (0, .3), (-.26, .2)], .1, (0, y - .04, .76), bevel=.02, tip=.9)
    for s in (1, -1):  # wings on the helm
        for i in range(3):
            r.loft("white" if i < 2 else "glow2", [(0, .1, .24), (.5 - .1 * i, .08, .2), (.84 - .2 * i, .02, .04)], (s * (.48 + .03 * i), .02 + .14 * i, .62 - .06 * i), (-24 - 16 * i, s * (14 + 6 * i), 0), corner=.2, n=1, bevel=.015)
    shoulder(r, "cube", "plate", s=1.12, mark="56", ink="ink")
    r.joint("UpperArm")
    r.loft("gold", [(-.32, .98, 1.12), (-.25, 1.0, 1.14)], (.25, 0, .06), (0, 12, 0), corner=.12, n=2, bevel=.015)
    fore(r, "box", "white", "plate2", "gold", hand="white", knuckle="plate2", s=1.06)
    shield(r, "L", KITE, "plate2", "gold", "glow", s=1.36, x=.76, z=-.4)
    r.cyl("gold", .34, .1, (.92, 0, -.24), (0, 90, 0), n=18, bevel=.025)
    r.cyl("glow", .2, .12, (.93, 0, -.24), (0, 90, 0), n=14, bevel=.02)
    r.joint("ForearmR")  # wing blade
    for i, (l, z) in enumerate(((1.5, -.1), (1.2, -.3), (.9, -.46))):
        r.loft("gold" if i == 0 else "white", [(0, .1, .3), (l * .6, .07, .24), (l, .02, .03)], (.56 + .05 * i, .12 + .1 * i, z), (176 + 10 * i, -8, 0), corner=.2, n=1, bevel=.015)
    r.box("glow", (.03, .05, .9), (.7, .04, -.85), (0, -8, 0), bevel=0)
    wings(r, ["white", "gold"], 3, 1.6, .32, .5, 1.4, 22, 18, 26)
    skirt(r, "plate", 6, .84, .48, None, 230, 16, .94)
    tabard(r, "white", 1.3, .44, "gold", "glow")
    legs(r, "plate", "greave", "plate2", "plate", knee="gold", foot="plate", toe="plate")
    r.joint("Shin")
    r.poly("gold", [(-.2, .1), (0, .0), (.2, .1), (.16, .16), (0, .07), (-.16, .16)], .06, (0, -.5, -.28), (0, 0, 0), bevel=.012)
    r.box("glow", (.05, .14, .24), (.44, -.12, -.4), (0, -5, 0), bevel=.012)
    return r


@robot(57, "Chronos")
def chronos():
    """Black and gold lord of time: a great lit clock ring behind him, hourglass gem, gilded greaves."""
    r = body("Chronos", "Heavy", paint("black", plate="#33302e", plate2="#232124", edge="#8a7444", gold=GOLD, grey="#7c7a80", brass="#b8923a"),
             glow=(255, 208, 70), glow2=(110, 255, 200), grime=.1, belt="brass", cod="plate2", back="plate", finish={"armour": "Polished"})
    y = chest(r, "cut", "plate", "plate", "gold")
    r.box("glow", (.5, .06, .08), (0, y - .05, 1.56), bevel=.012)
    r.poly("glow", [(-.05, .26), (.05, .26), (.03, -.26), (-.03, -.26)], .06, (0, y - .05, 1.28), bevel=0)
    trim(r, "gold", [(.14, 1.0), (.5, .94, .02), (.98, 1.12, .22), (1.1, 1.52, .28), (.7, 1.66, .2)], y - .01, .032)
    r.joint("Torso")
    lamp(r, "gold", "glow2", .2, (0, -.66, .76), t=.16)
    r.poly("gold", [(.2, .1), (.6, .2), (.56, .06), (.2, -.06)], .08, (0, -.6, .7), (0, 0, 10), bevel=.015, mir=True)
    r.ring("brass", 1.36, .05, (0, 1.06, 2.0), (90, 0, 0), n=36, m=5)  # clock
    r.ring("glow", 1.24, .035, (0, 1.04, 2.0), (90, 0, 0), n=36, m=4)
    for i in range(12):
        a = math.radians(30 * i)
        r.box("glow", (.06, .06, .26 if i % 3 == 0 else .15), (math.sin(a) * 1.1, 1.04, 2.0 + math.cos(a) * 1.1), (0, 30 * i, 0), bevel=0)
    for a, l in ((40, .9), (-64, .66)):
        q = math.radians(a)
        r.rod("brass", (0, 1.1, 2.0), (math.sin(q) * l, 1.1, 2.0 + math.cos(q) * l), .035, n=5)
    r.rod("dark", (0, .7, 1.6), (0, 1.1, 2.0), .08, n=8)
    y, top = head(r, "helm", "plate", "gold", 1.0)
    r.box("dark", (.66, .1, .18), (0, y + .02, .58), bevel=.03)
    bar(r, "glow", .54, .08, (0, y - .04, .6))
    mouth(r, "grille", y, .32, .9)
    r.poly("gold", [(-.05, .3), (.05, .3), (.03, -.2), (-.03, -.2)], .08, (0, y - .05, .66), bevel=.012)
    crown(r, "gold", .96, .47, 8, .42)
    shoulder(r, "roof", "plate", "gold", s=1.08)
    r.joint("UpperArm")
    for i in range(4):  # numerals
        r.box("glow", (.04, .05, .22), (-.02 + .13 * i, -.71, .24 - .03 * i), (-8, 12 + (18 if i == 1 else -18 if i == 2 else 0), 0), bevel=0)
    k = fore(r, "cuff", "plate2", "plate2", "gold", hand="grey", knuckle="steel", s=1.06)
    r.loft("glow", [(-.61, .98 * k, 1.0 * k), (-.57, .97 * k, .99 * k)], (.04, 0, 0), corner=.7, n=3, bevel=0)
    skirt(r, "plate", 6, .86, .5, "gold", 230, 14, .94)
    tabard(r, "plate2", 1.5, .46, "gold", "glow")
    legs(r, "plate", "bell", "plate2", "plate", "gold", knee="gold", foot="brass", toe="brass")
    r.joint("Shin")
    r.box("glow2", (.16, .06, .2), (0, -.6, .0), (6, 0, 0), bevel=.012)
    trim(r, "gold", [(-.3, -.3), (0, -.5), (.3, -.3)], -.55, .03, False)
    return r


@robot(58, "Prometheus")
def prometheus():
    """Molten titan: magma glowing in the cracks, forge-block fists, crest of green and gold flame."""
    r = body("Prometheus", "Titan", paint("warm", plate="#5e463c", plate2="#3e3230", edge="#a8724e", rock="#8a4a38", bronze="#8a6034", gold=GOLD, teal="#3a8a78"),
             glow=(255, 110, 24), glow2=(110, 255, 200), glow3=(255, 214, 60), grime=.26, belt="bronze", cod="plate2", finish={"armour": "Stone"})
    y = chest(r, "cut", "plate", "plate", "plate2")
    trim(r, "glow", [(.06, 1.02), (.34, .94), (.5, 1.1, .02), (.94, 1.2, .16)], y - .01, .045)
    trim(r, "glow", [(.34, .94), (.7, .92, .1)], y - .01, .035)
    r.box("glow", (.4, .06, .1), (0, y - .05, 1.42), bevel=.012)
    r.box("glow", (.12, .05, .12), (.6, y - .02, 1.46), (0, 20, 0), bevel=0, mir=True)
    for a, b in (((.2, 1.5), (.5, 1.34)), ((.8, 1.5), (.96, 1.34))):
        r.rod("glow", (a[0], y - .0, a[1]), (b[0], y + .06, b[1]), .018, n=4, mir=True)
    abs_core(r, "vee", "glow2", "bronze", s=.9)
    buckle(r, "plate", "bronze", "glow2", 1.0)
    y, top = head(r, "block", "rock", "plate2", 1.0)
    eyes(r, "visor", "glow", y=y, z=.6, s=1.04)
    mouth(r, "grille", y, .3, .9, glow="glow")
    for i, a in enumerate((-60, -42, -24, -6, 12, 30, 46)):
        q = math.radians(a)
        l = .5 + .22 * math.cos(q) + (.08 if i % 2 else 0)
        r.loft(("glow2", "glow3", "glow")[i % 3] if i < 3 else ("glow3", "glow")[i % 2], [(0, .17, .14), (l * .55, .14, .12), (l, .03, .03)], (math.sin(q) * .32, .1 - .04 * (i % 2), .82 + math.cos(q) * .16), (-14, a, 0), corner=.15, n=1, bevel=.012)
    shoulder(r, "roof", "plate", "bronze", s=1.08, mark="58", ink="gold")
    r.joint("UpperArm")
    r.rod("glow", (-.4, -.6, .5), (.1, -.7, .4), .025, n=4)
    r.rod("glow", (.44, -.74, .1), (.86, -.4, .12), .03, n=4)
    k = fore(r, "hammer", "rock", rim="plate2", s=1.12)
    w, d = .55 * k + .01, .59 * k + .01
    for q in (-.2, .26):  # magma seams round the block
        r.box("glow", (.08, 2 * d + .02, .7), (.08 + q, 0, -1.18), bevel=0)
    r.box("glow", (2 * w + .02, .08, .7), (.08, .1, -1.18), bevel=0)
    for z in (-1.0, -1.34):
        r.loft("glow", [(z - .04, 2 * w, 2 * d), (z + .04, 2 * w, 2 * d)], (.08, 0, 0), corner=.12, n=2, bevel=0)
    legs(r, "block", "block", "plate", "plate2", knee="bronze", foot="bronze", toe="bronze", window="glow2", win=(.36, .46), wrim="plate2")
    r.joint("Shin")
    r.box("plate2", (.05, .07, .46), (.03, -.68, -.58), (-5, 0, 0), bevel=0)
    r.box("glow", (.5, .06, .09), (0, -.68, -1.0), (-14, 0, 0), bevel=.012)
    r.joint("Thigh")
    r.rod("glow", (-.3, -.56, -.36), (.1, -.58, -.56), .022, n=4)
    r.rod("glow", (.1, -.58, -.56), (.04, -.57, -.84), .022, n=4)
    return r


@robot(59, "Oblivion")
def oblivion():
    """The void given armour: horned hood, blade-winged shoulders, crescent scythes along both arms."""
    r = body("Oblivion", "Heavy", paint("violet", plate="#2f2c38", plate2="#1f1d26", edge="#5e586e", grey="#4a4656", black="#0b0a10", ink="#d8a8f0"),
             glow=(215, 80, 255), glow2=(150, 220, 255), grime=.08, finish={"armour": "Matte"})
    y = chest(r, "vee", "plate", "plate2", "plate", s=1.02)
    for a, b in (((.2, .98), (.62, 1.2)), ((.62, 1.2), (1.04, 1.26)), ((.3, 1.56), (.74, 1.5))):
        r.rod("glow", (a[0], y + .04, a[1]), (b[0], y + .2, b[1]), .022, n=4, mir=True)
    r.box("glow2", (.12, .05, .1), (.66, y + .08, 1.42), (0, 20, 0), bevel=0, mir=True)
    r.joint("Torso")
    r.poly("glow", [(-.26, .14), (.26, .14), (0, -.2)], .06, (0, -.62, .74), (-5, 0, 0), bevel=0)
    r.poly("plate2", [(-.12, .07), (.12, .07), (0, -.08)], .06, (0, -.65, .74), (-5, 0, 0), bevel=0)
    r.poly("glow", [(0, 0), (.3, .12), (.3, .06), (.04, -.06)], .05, (.32, -.58, .7), bevel=0, mir=True)
    y, top = head(r, "block", "black", "black", .92)
    r.poly("glow", [(.06, -.03), (.1, .06), (.3, .1), (.26, -.03)], .05, (0, y - .03, .6), bevel=0, mir=True)
    r.poly("glow", [(-.1, .03), (.1, .03), (0, -.05)], .04, (0, y - .02, .34), bevel=0)
    prof = ((-.5, -.1), (-.6, .4), (-.52, .96), (-.3, 1.2), (.3, 1.2), (.52, .96), (.6, .4), (.5, -.1))
    r.panel("plate", [[(x * k, yy, .36 + (z - .36) * q) for x, z in prof] for yy, k, q in ((-.6, .98, 1.0), (-.2, 1.06, 1.04), (.3, 1.0, 1.0), (.6, .66, .74))], .12, bevel=.035, out=Vector((0, 0, 1)))
    r.panel("plate2", [[(x * k, .58 + b, .3 + (z - .3) * q) for x, z in prof] for b, k, q in ((0, .7, .76), (.06, .1, .12))], .06, bevel=.02, out=Vector((0, 1, 0)))
    for s in (1, -1):
        r.loft("plate2", [(0, .2, .24), (.4, .14, .16), (.66, .06, .07)], (s * .36, .02, 1.14), (-4, s * 6, 0), corner=.2, n=1, bevel=.02)
        r.loft("glow", [(0, .07, .08), (.24, .015, .02)], (s * .43, -.03, 1.78), (-4, s * 6, 0), corner=.2, n=1, bevel=0)
    shoulder(r, "blade", "plate", "plate2", s=1.08, mark="59", ink="ink")
    r.joint("UpperArm")
    for (x, a, l, w) in ((.3, 16, 1.1, .5), (.7, 58, .8, .44)):
        blade(r, "plate", (x, .1, .28), (-12, a, 0), l, w, .14, tip=.03)
        blade(r, "glow", (x + .02, .08, .5), (-12, a, 0), l * .5, .06, .16, tip=.1)
    r.rod("glow", (.3, -.6, -.14), (.8, -.3, -.1), .03, n=4)
    fore(r, "slim", "plate2", "plate", hand="grey", knuckle="edge", s=1.1, fist=.74)
    arc = [(math.radians(a), R) for a, R in zip(range(-78, 79, 13), (0, .16, .34, .5, .62, .7, .72, .7, .62, .5, .34, .16, 0))]
    out = [(math.cos(a) * 1.3 - .72, math.sin(a) * 1.3) for a, _ in arc]
    inn = [(math.cos(a) * (1.3 - R) - .72, math.sin(a) * 1.3 * (1 - R * .2)) for a, R in arc]
    r.poly("plate", out + inn[::-1][1:-1], .16, (.34, .06, -.66), (0, 8, 14), bevel=.03, tip=.94)  # scythe, edge outward
    r.poly("glow", [(x - .06, z) for x, z in out[6:11]] + [(x - .2, z) for x, z in out[6:11]][::-1], .2, (.34, .06, -.66), (0, 8, 14), bevel=.01)
    r.poly("glow", [(x - .05, z) for x, z in out[2:5]] + [(x - .1, z) for x, z in out[2:5]][::-1], .2, (.34, .06, -.66), (0, 8, 14), bevel=0)
    r.poly("glow", [(-.16, .3), (.16, .2), (.0, -.62), (-.14, -.1)], .14, (.38, .06, -1.74), (0, 24, 14), bevel=.012)
    for z in (-.4, -.9):
        r.box("dark", (.4, .14, .12), (.5, .04, z), bevel=.02)
    skirt(r, "plate", 6, .9, .5, None, 240, 14, .8)
    legs(r, "leaf", "box", "plate", "plate", knee="plate2", foot="plate2", toe="plate")
    r.joint("Shin")
    r.box("glow2", (.18, .06, .14), (0, -.58, .0), (6, 0, 0), bevel=.012)
    r.rod("glow", (.28, -.5, -.3), (.4, -.44, -.84), .028, n=4)
    r.rod("glow", (-.24, -.52, -.7), (.1, -.56, -.86), .022, n=4)
    r.joint("Thigh")
    r.box("glow", (.05, .1, .36), (.5, -.26, -.5), bevel=0)
    return r


@robot(60, "IroncladZero")
def ironclad_zero():
    """BOSS. The first and last: ivory and gold, haloed, winged crown, green light at the heart, block gauntlets."""
    r = body("IroncladZero", "Titan", paint("neutral", plate="#dcd6c8", plate2="#b4ada0", edge="#f6f1e4", gold=GOLD, brass="#c09a48", ink="#6a5a38", ivory=("armour", BONE), grey="#6a6660"),
             glow=(110, 255, 200), glow2=(255, 214, 90), grime=.08, belt="brass", cod="plate2", back="plate", finish={"armour": "Polished"})
    y = chest(r, "cut", "plate", "plate", "gold", s=1.02)
    trim(r, "gold", [(.1, .98), (.5, .92, .02), (1.02, 1.12, .24), (1.16, 1.5, .3), (.74, 1.7, .22)], y - .01, .034)
    trim(r, "gold", [(.12, 1.56), (.4, 1.44), (.86, 1.5, .1)], y - .02, .024)
    r.poly("gold", [(0, .26), (.14, .06), (.05, -.3), (-.05, -.3), (-.14, .06)], .1, (0, y - .06, 1.3), bevel=.02, tip=.8)
    r.poly("glow2", [(0, .14), (.06, .03), (0, -.18), (-.06, .03)], .08, (0, y - .1, 1.31), bevel=0)
    for x in (.42, .72):
        r.rod("glow2", (x, y + .02, 1.02), (x + .12, y + .08, 1.24), .02, n=4, mir=True)
    abs_core(r, "vee", "glow", "gold", s=1.0)
    r.joint("Torso")
    r.poly("gold", [(-.6, .12), (-.3, -.14), (0, -.22), (.3, -.14), (.6, .12), (.5, .16), (.26, -.04), (0, -.12), (-.26, -.04), (-.5, .16)], .08, (0, -.72, .66), (-5, 0, 0), bevel=.012)
    y, top = head(r, "helm", "plate", "edge", 1.02)
    r.box("dark", (.68, .1, .18), (0, y + .02, .6), bevel=.03)
    bar(r, "glow2", .56, .07, (0, y - .04, .62))
    r.poly("edge", [(-.26, .14), (.26, .14), (.2, -.16), (0, -.24), (-.2, -.16)], .16, (0, y + .0, .32), bevel=.025, tip=.9)
    for z in (.36, .28):
        bar(r, "dark", .26, .025, (0, y - .08, z), t=.03, bevel=0)
    r.poly("gold", [(-.36, .06), (0, -.06), (.36, .06), (.2, .2), (0, .42), (-.2, .2)], .1, (0, y - .04, .78), bevel=.02, tip=.9)
    r.poly("glow", [(0, .2), (.08, .06), (0, -.04), (-.08, .06)], .08, (0, y - .09, .86), bevel=0)
    for s in (1, -1):  # crest of wings
        for i in range(4):
            r.loft("edge" if i % 2 == 0 else "glow", [(0, .1, .2), (.4, .08, .16), (.74 - .1 * i, .02, .03)], (s * (.3 + .06 * i), -.1 + .16 * i, .84 - .06 * i), (-18 - 16 * i, s * (16 + 7 * i), 0), corner=.2, n=1, bevel=.014)
    halo(r, "glow2", .78, 1.86, .045, .1, 8)
    shoulder(r, "cube", "plate", s=1.16, mark="60", ink="ink")
    r.joint("UpperArm")
    r.loft("gold", [(-.4, 1.12, 1.24), (-.32, 1.16, 1.28)], (.3, 0, .06), (0, 12, 0), corner=.12, n=2, bevel=.015)
    r.loft("edge", [(.4, 1.1, 1.18), (.54, .96, 1.04)], (.3, 0, .06), (0, 12, 0), corner=.12, n=2, bevel=.03)
    r.box("glow", (.06, .5, .07), (.98, 0, -.04), (0, 12, 0), bevel=.012)
    k = fore(r, "mitt", "plate", "plate2", s=1.12, hand="edge", knuckle="plate2", fist=1.0)
    for z in (-1.1, -.44):
        r.loft("gold", [(z - .04, 1.12 * k, 1.24 * k), (z + .04, 1.12 * k, 1.23 * k)], (.1, 0, 0), corner=.14, n=2, bevel=.015)
    r.poly("gold", [(-.3, .2), (0, .28), (.3, .2), (.24, -.1), (0, -.26), (-.24, -.1)], .08, (.1, -.6 * k - .02, -.74), bevel=.015, tip=.92)
    r.poly("glow", [(-.16, .1), (0, .16), (.16, .1), (0, -.14)], .08, (.1, -.6 * k - .06, -.74), bevel=0)
    wings(r, ["edge", "gold", "edge"], 5, 2.0, .36, .6, 1.4, 16, 16, 26)
    skirt(r, "plate", 7, .94, .52, "gold", 236, 14, .92)
    tabard(r, "edge", 1.5, .56, "gold", None)
    r.joint("Hips")
    r.poly("gold", [(-.16, .2), (.16, .2), (0, -.4)], .06, (0, -.76, -.24), (-5, 0, 0), bevel=.012)
    buckle(r, "gem", "gold", "glow", 1.1)
    legs(r, "plate", "greave", "plate2", "plate", knee="gold", foot="plate", toe="edge")
    r.joint("Shin")
    trim(r, "gold", [(-.3, -.22), (0, -.46), (.3, -.22)], -.62, .03, False)
    r.poly("glow", [(-.05, .2), (.05, .2), (.02, -.22), (-.02, -.22)], .05, (.24, -.58, -.6), (-4, 10, 0), bevel=0)
    r.joint("Thigh")
    r.poly("glow", [(-.05, .24), (.05, .26), (.02, -.2)], .05, (.32, -.54, -.56), (-2, 0, 20), bevel=0)
    return r
