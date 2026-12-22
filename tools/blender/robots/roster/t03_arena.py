"""Arena Challengers, levels 11-15: specialised arena machines, square and heavily lit."""
from armour import *
from materials import paint, GOLD
from roster import robot


def shin_rail(r, glow, b="plate2", h=.7, x=.58):
    """A lit strip down the outside of the shin."""
    r.joint("Shin")
    w = r.f.sw
    r.box(b, (.12, .3, h + .14), (x * w, -.12, -.56), (0, -5, 0), bevel=.03)
    r.box(glow, (.06, .14, h), (x * w + .07, -.14, -.56), (0, -5, 0), bevel=.012)


def grille_bars(r, glow, y, z=.98, n=3, w=.62, step=.1, down=.8):
    r.joint("Torso")
    for i in range(n):
        bar(r, glow, w * down ** i, .055, (0, y - .015, z - step * i))


@robot(11, "CircuitBreaker")
def circuit_breaker():
    """Dark navy; big drums with cyan rings on both arms, visor, swept blue fins on head and back."""
    r = body("CircuitBreaker", "Standard", paint("cold", plate="#3b3f49", plate2="#2c3038", edge="#7e8796", blue="#3550a0", grey="#5b5d63"),
             glow=(70, 225, 255), grime=.16, finish={"armour": "Matte"})
    y = chest(r, "box", "plate", "plate2")
    r.poly("plate2", [(.14, .3), (.86, .32), (.9, .02), (.5, -.1), (.14, -.04)], .1, (0, y, 1.38), (-2, 0, -3), bevel=.025, tip=.94, mir=True)
    bar(r, "blue", .06, .42, (0, y - .02, 1.42))
    grille_bars(r, "glow", y, 1.08)
    r.poly("glow", [(0, 0), (.05, 0), (.13, .22), (.08, .22)], .05, (.78, y + .02, 1.0), bevel=0, mir=True)
    abs_core(r, "bars", s=.7)
    buckle(r, "bar", s=1.0)
    wings(r, ["blue"], 2, 1.35, .36, .95, 1.4, 42, 34)
    r.joint("Torso")
    r.rod("glow", (-.62, .86, 1.35), (-1.35, .9, 1.75), .03, n=5)
    r.rod("glow", (.62, .86, 1.35), (1.35, .9, 1.75), .03, n=5)
    y, top = head(r, "block", "plate", "plate2")
    eyes(r, "visor", y=y, z=.58, s=1.06)
    mouth(r, "guard", y, .28, .95, b="plate2")
    for s in (1, -1):
        blade(r, "blue", (s * .42, .1, .6), (-34, s * 34, 0), .95, .3, .09, bend=0, tip=.2)
    shoulder(r, "cube", "plate2", s=.98)
    k = fore(r, "barrel", "plate2", rim="glow", hand="grey", knuckle="edge", s=1.12, fist=1.0)
    r.box("plate", (.16, .5, .32), (.6, 0, -.58), bevel=.04)
    legs(r, "block", "block", "plate", "plate2", knee="plate2", toe="grey", foot="plate2")
    r.joint("Shin")
    bar(r, "glow", .2, .15, (0, -.5, -.04), (6, 0, 0))
    shin_rail(r, "glow")
    return r


def flame(r, slots=("glow2", "red"), l=.6, z=1.0, n=5):
    plume(r, slots, z, .02, n, l, "side", 58, .14, .14, 0, .8)


@robot(12, "Firebrand")
def firebrand():
    """Red over charcoal, yellow burning rings round the forearms, a flame of yellow bars on the head."""
    r = body("Firebrand", "Standard", paint("neutral", plate="#a52a22", plate2="#3a3a3e", edge="#d06a50", red="#d8402a", grey="#55555a", blue="#3f5fb0"),
             glow=(80, 230, 255), glow2=(255, 214, 40), grime=.18, belt="plate2", cod="plate2", back="plate2", finish={"armour": "Scratched"})
    y = chest(r, "box", "plate", "plate")
    r.box("plate2", (1.5, .16, .3), (0, y + .1, .92), bevel=.04)
    bar(r, "plate2", .08, .4, (0, y - .02, 1.4))
    bar(r, "blue", .04, .36, (0, y - .05, 1.4), t=.04)
    grille_bars(r, "glow", y + .03, 1.02)
    r.poly("glow", [(0, 0), (.05, 0), (.13, .26), (.08, .26)], .05, (.8, y + .04, .96), bevel=0, mir=True)
    abs_core(r, "bars", s=.7)
    buckle(r, "bar")
    wings(r, ["blue"], 1, 1.2, .36, .95, 1.4, 44, 30)
    y, top = head(r, "block", "plate2", "plate2")
    eyes(r, "visor", y=y, z=.58, s=1.06)
    mouth(r, "guard", y, .28, .95, b="grey")
    flame(r)
    for s in (1, -1):
        blade(r, "red", (s * .42, .1, .66), (-38, s * 40, 0), .66, .3, .1, tip=.3)
    shoulder(r, "stack", "plate", "plate2", s=.96)
    r.joint("UpperArm")
    r.box("glow", (.05, .36, .05), (.62, 0, .12), (0, 28, 0), bevel=0)
    fore(r, "barrel", "plate", rim="glow2", hand="plate2", knuckle="grey", s=1.12)
    r.cyl("red", .59, .1, (.04, 0, -.58), n=20, bevel=.03)
    legs(r, "block", "block", "plate2", "plate2", knee="plate2", toe="grey")
    r.joint("Thigh")
    r.box("plate", (.5, .16, .5), (.03, -.46, -.5), (-2, 0, 0), bevel=.04)
    shin_rail(r, "glow")
    return r


@robot(13, "Hammerhead")
def hammerhead():
    """Hammer-shaped head with a lamp on top, giant steel-blue block fists, brass exhausts and shoulders."""
    r = body("Hammerhead", "Heavy", paint("warm", plate="#33515f", plate2="#3a3936", edge="#7d9aa6", brass="#a8772c", grey="#6b665c", foot="#6d675c"),
             glow=(90, 235, 255), glow2=(70, 160, 255), grime=.28, belt="plate2", cod="plate2", finish={"armour": "Scratched"})
    y = chest(r, "box", "plate2", "plate")
    r.box("plate", (1.6, .14, .3), (0, y + .02, 1.52), bevel=.04)
    bar(r, "glow2", .44, .13, (0, y - .02, 1.24))
    bar(r, "glow2", .16, .18, (-.5, y - .08, 1.5), (0, -8, 0))
    abs_core(r, "smile")
    buckle(r, "plate", "plate2", "glow2")
    pipes(r, "brass", ((-1.0, .5, -58, 10), (-.96, .75, -58, 10), (-.92, 1.0, -58, 10), (1.0, .5, 58, 10), (.96, .75, 58, 10), (.92, 1.0, 58, 10)), .12, "steel", .8)
    y, top = head(r, "block", "plate2", "plate2", 1.0)
    r.box("plate", (1.7, .84, .3), (0, -.06, .86), bevel=.05)  # the hammer
    r.box("plate2", (.24, .6, .4), (.8, -.06, .8), bevel=.05, mir=True)
    r.box("glow", (.14, .05, .2), (.8, -.38, .8), bevel=.012, mir=True)
    eyes(r, "visor", y=y - .12, z=.62, s=.9)
    mouth(r, "teeth", y, .3, .95, slot="black", b="brass")
    r.box("plate2", (.3, .3, .14), (0, 0, 1.02), bevel=.03)
    r.box("plate2", (.34, .34, .34), (0, -.02, 1.24), bevel=.05)
    lamp(r, "steel", "glow", .11, (0, -.2, 1.25), t=.08)
    shoulder(r, "cube", "brass", "edge", s=1.12)
    r.joint("UpperArm")
    bar(r, "glow2", .3, .12, (.26, -.62, .1), (0, 12, 0))
    fore(r, "hammer", "plate", rim="grey", s=1.14)
    r.scuff("edge", .3, .12, (.1, -.76, -1.0), seed=4)
    r.scuff("brass", .24, .3, (.3, -.76, -1.3), seed=7)
    legs(r, "plate", "block", "plate", "brass", knee="grey", foot="foot", toe="foot", window="glow2", win=(.34, .13), sole="foot")
    r.joint("Thigh")
    r.scuff("brass", .4, .4, (.06, -.49, -.5), (-2, 0, 0), seed=3)
    return r


@robot(14, "GlassCannon")
def glass_cannon():
    """Pale rusted box robot with round cyan eyes; one shoulder carries a spotlight, the other a cannon."""
    r = body("GlassCannon", "Standard", paint("warm", plate="#b3a898", plate2="#6f6a62", edge="#d6cfc2", rust="#a4582a", white="#e2ddd2", grey="#8d8a84"),
             glow=(90, 230, 255), glow2=(90, 170, 255), glow3=(90, 255, 120), grime=.3, belt="plate2", cod="plate2", finish={"armour": "Weathered"})
    y = chest(r, "box", "plate", "plate")
    for i, (x, z, w, h) in enumerate(((-.7, 1.34, .4, .3), (.3, 1.5, .5, .14), (-.2, 1.1, .3, .16), (.8, 1.0, .3, .2), (-.84, .98, .26, .14))):
        r.scuff("rust", w, h, (x, y - .012, z), seed=3 + i)
    r.box("dark", (.5, .07, .28), (.5, y, 1.3), bevel=.03)
    bar(r, "glow3", .36, .16, (.5, y - .05, 1.3))
    bar(r, "dark", .4, .05, (-.4, y - .01, 1.22), (0, -8, 0))
    lamp(r, "steel", "glow", .17, (0, y - .02, .98), t=.12)
    bar(r, "glow", .16, .05, (.36, y - .02, .94), mir=True)
    abs_core(r, "bars", s=.6)
    buckle(r, "plate", "plate2", "glow2")
    y, top = head(r, "cube", "plate2", "plate2", .94)
    eyes(r, y=y, z=.6, x=.21, s=1.06, rim="plate")
    mouth(r, "grille", y, .28, .8)
    antenna(r, -.4, z=1.0, h=.5, slot="glow2", tip="glow2")
    shoulder(r, "cube", "plate", s=.94)
    r.joint("UpperArmL")  # cannon
    r.cyl("grey", .24, 1.15, (.34, .1, .72), (-14, 12, 0), n=16, bevel=.03)
    r.cyl("white", .28, .2, (.44, -.02, 1.2), (-14, 12, 0), n=16, bevel=.03)
    r.cyl("black", .19, .06, (.47, -.045, 1.31), (-14, 12, 0), n=14, bevel=0)
    r.cyl("dark", .27, .14, (.3, .15, .5), (-14, 12, 0), n=16, bevel=.03)
    r.joint("UpperArmR")  # spotlight and a slab
    r.box("plate", (.3, .3, .8), (.46, .16, .7), (0, 24, 0), bevel=.05)
    r.cyl("grey", .24, .4, (.06, -.04, .7), (80, 0, 0), n=14, bevel=.04)
    r.cyl("glow", .18, .06, (.06, -.26, .74), (80, 0, 0), n=14, bevel=.015)
    fore(r, "box", "plate2", "plate", "edge", hand="plate2", knuckle="edge", s=1.04)
    r.box("glow2", (.06, .28, .2), (.53, -.04, -.5), bevel=.012)
    r.scuff("rust", .4, .2, (.1, -.48, -.5), (-5, 0, 0), seed=7)
    legs(r, "block", "block", "plate2", "plate", knee="grey", toe="grey", window="glow2", win=(.24, .3))
    shin_rail(r, "white", "plate2", .5)
    return r


@robot(15, "ArenaWarden")
def arena_warden():
    """BOSS. Ochre gatekeeper: boxy grilled head with a lamp, purple lights, tower slab and a round shield."""
    r = body("ArenaWarden", "Heavy", paint("neutral", plate="#c08a1c", plate2="#3b3a40", edge="#e0b34a", rust="#8c4f30", rust2="#6e4436", grey="#55535a", foot="#96684c"),
             glow=(255, 214, 120), glow2=(185, 55, 255), glow3=(255, 90, 30), grime=.28, belt="rust2", cod="plate2", back="plate2", finish={"armour": "Weathered"})
    y = chest(r, "box", "plate2", "plate2")
    r.box("plate", (1.9, .12, .26), (0, y + .12, .84), bevel=.035)
    r.box("dark", (.42, .08, .42), (0, y, 1.38), bevel=.03)
    r.box("glow2", (.32, .05, .32), (0, y - .05, 1.38), bevel=.012)
    r.box("dark", (.14, .04, .14), (0, y - .08, 1.38), bevel=0)
    bar(r, "glow2", .06, .26, (0, y - .02, 1.02))
    bar(r, "glow2", .3, .06, (0, y - .02, .92))
    bar(r, "glow", .22, .08, (.5, y + .04, .86), mir=True)
    for x in (.4, .75):
        r.bolt((x, y - .01, 1.62), r=.05, mir=True)
    abs_core(r, "bars", "glow2", s=.6)
    y, top = head(r, "cube", "plate", "glow2", .98)
    r.box("edge", (1.04, .3, .14), (0, -.38, .92), bevel=.03)
    eyes(r, "visor", y=y - .01, z=.7, s=1.0)
    mouth(r, "teeth", y, .36, 1.1, slot="black", b="plate")
    r.cyl("dark", .12, .16, (0, 0, 1.12), n=10, bevel=.02)
    r.box("plate", (.32, .32, .3), (0, 0, 1.32), bevel=.05)
    lamp(r, "edge", "glow", .1, (0, -.17, 1.32), t=.07)
    r.joint("Torso")  # tower slab behind one shoulder
    r.box("plate2", (.6, .16, 1.5), (-1.25, .62, 2.1), (0, -10, 0), bevel=.05)
    r.box("glow3", (.34, .05, .16), (-1.29, .52, 2.2), (0, -10, 0), bevel=.012)
    r.box("dark", (.3, .3, .3), (-1.0, .5, 1.5), bevel=.04)
    shoulder(r, "cube", "rust", s=.98)
    r.joint("UpperArm")
    r.box("glow2", (.2, .05, .2), (.2, -.58, .08), (0, 12, 0), bevel=.03)
    k = fore(r, "box", "plate", "plate", "edge", hand="plate2", knuckle="grey", s=1.14)
    r.loft("glow2", [(-.6, .9 * k, .96 * k), (-.52, .89 * k, .95 * k)], (.05, 0, 0), corner=.2, n=2, bevel=0)
    for z in (-.3, -.62):
        r.box("edge", (.12, .7, .16), (.62, 0, z), bevel=.03)
    shield(r, "L", ROUND, "plate2", "grey", None, x=.78, s=.92)
    r.cyl("plate", .4, .1, (.98, 0, -.55), (0, 90, 0), n=16, bevel=.03)
    r.cyl("black", .3, .1, (1.01, 0, -.55), (0, 90, 0), n=16, bevel=.02)
    legs(r, "block", "bell", "rust", "rust2", "foot", knee="plate2", foot="foot", toe="foot", window="glow3", win=(.14, .22))
    r.joint("Thigh")
    r.box("plate2", (.62, .16, .6), (.03, -.48, -.5), (-2, 0, 0), bevel=.045)
    r.joint("Shin")
    r.loft("plate2", [(-.36, .88, .9), (-.26, .84, .86)], corner=.3, n=2, bevel=.02)
    return r
