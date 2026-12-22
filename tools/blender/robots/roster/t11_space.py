"""Orbital League, levels 51-55: deep-space engineering, stencilled with their numbers."""
from mathutils import Vector
from armour import *
from materials import paint, GOLD, TITANIUM
from roster import robot


def visor_band(r, slot, y, z, w=.7, h=.12):
    """A curved strip of light across a round helmet."""
    n = 7
    rows = [[(math.sin(a) * w / 2 / math.sin(.9), y + (1 - math.cos(a)) * .34, z + d) for a in [(-.9 + 1.8 * i / (n - 1)) for i in range(n)]] for d in (h / 2, -h / 2)]
    r.panel(slot, rows, .05, bevel=0, out=Vector((0, -1, 0)))


@robot(51, "Moonwalker")
def moonwalker():
    """White and orange astronaut: bubble helmet with a black visor, suit rings, numbered shoulders."""
    r = body("Moonwalker", "Standard", paint("neutral", plate="#cfd0d2", plate2="#9a9da3", edge="#eceded", orange="#d8641e", black="#17181c", ink="#3a3c42", grey="#84878d"),
             glow=(130, 235, 255), glow2=(255, 120, 40), grime=.12, cod="plate2", finish={"armour": "Painted"})
    y = chest(r, "cut", "plate", "plate", "plate2")
    r.box("plate2", (.9, .1, .34), (0, y - .02, 1.12), bevel=.035)
    r.box("glow2", (.66, .05, .06), (0, y - .08, 1.2), bevel=.012)
    r.box("orange", (.7, .06, .1), (0, y - .07, 1.04), bevel=.02)
    r.rod("orange", (.26, y - .02, 1.5), (.86, y + .12, 1.42), .028, n=4, mir=True)
    r.box("glow", (.12, .05, .1), (.56, y - .02, 1.32), (0, -8, 0), bevel=.012, mir=True)
    abs_core(r, "vee", s=.8)
    buckle(r, "bar", glow="glow2")
    neck(r, .3)
    r.cyl("plate2", .5, .16, (0, 0, .14), n=20, bevel=.035)
    r.ball("plate", .6, (0, .03, .66), (1, 1, 1), u=20, v=13)
    r.ball("black", .55, (0, -.1, .63), (.92, .98, .86), u=20, v=12)
    r.ring("plate2", .45, .05, (0, -.34, .64), (90, 0, 0), n=26, m=6)
    visor_band(r, "glow", -.63, .74, .5, .07)
    visor_band(r, "glow2", -.63, .54, .46, .1)
    r.cyl("orange", .19, .12, (.58, .04, .64), (0, 90, 0), n=14, bevel=.03, mir=True)
    r.cyl("plate2", .12, .16, (.59, .04, .64), (0, 90, 0), n=12, bevel=.025, mir=True)
    r.poly("plate", [(0, -.08), (.42, .1), (.44, .24), (.1, .16)], .07, (.62, .12, .72), (0, -20, 60), bevel=.015, mir=True)
    shoulder(r, "roof", "plate", "orange", s=1.06, mark="51", ink="ink")
    r.joint("UpperArm")
    r.box("orange", (.06, .5, .08), (.8, 0, .1), (0, 28, 0), bevel=.012)
    fore(r, "power", "plate", "plate2", "plate2", hand="plate2", knuckle="grey", s=.94, fist=.94)
    r.box("glow2", (.06, .4, .1), (.62, 0, -.44), (0, 4, 0), bevel=.012)
    r.box("glow", (.16, .05, .2), (.3, -.49, -.62), (-4, 0, 0), bevel=.012)
    legs(r, "plate", "greave", "plate", "plate", knee="plate2", toe="plate", foot="plate2")
    r.joint("Shin")
    r.box("orange", (.4, .08, .12), (0, -.44, -.2), (4, 0, 0), bevel=.02)
    r.box("glow", (.24, .06, .12), (0, -.5, -.02), (6, 0, 0), bevel=.012)
    r.box("orange", (.1, .3, .34), (.44, -.04, -.52), (0, -5, 0), bevel=.03)
    r.joint("Torso")
    r.box("plate", (1.1, .4, 1.1), (0, .94, 1.36), bevel=.07)  # life support
    r.cyl("plate2", .16, 1.0, (.36, 1.2, 1.34), n=12, bevel=.05, mir=True)
    r.box("glow2", (.3, .05, .06), (0, 1.16, 1.6), bevel=0)
    return r


@robot(52, "Pulsar")
def pulsar():
    """A single ringed eye, a radar core of concentric rings, magenta-banded energy maces."""
    r = body("Pulsar", "Heavy", paint("violet", plate="#35303e", plate2="#24212a", edge="#7a6c8a", bronze="#6e5a3c", purple="#54327a", white="#dcd8e2", orb="#5c3a5c"),
             glow=(235, 90, 255), glow2=(110, 255, 160), glow3=(255, 226, 60), grime=.16, finish={"armour": "Carbon"})
    y = chest(r, "cut", "plate", "plate2", "bronze")
    y2 = y - .02
    for slot, R, t in (("bronze", .66, .16), ("plate2", .6, .2), ("glow2", .5, .22), ("plate2", .43, .25), ("glow2", .27, .27), ("plate2", .21, .29), ("glow3", .13, .33)):
        r.cyl(slot, R, t, (0, y2, 1.24), (90, 0, 0), n=24, bevel=.012)
    for a, b in (((.6, 1.56), (1.06, 1.6)), ((.66, 1.02), (1.0, 1.14))):
        r.rod("glow3", (a[0], y + .02, a[1]), (b[0], y + .26, b[1]), .025, n=4, mir=True)
    r.rod("glow", (.6, y + .02, .9), (.9, y + .2, 1.0), .025, n=4, mir=True)
    abs_core(r, "bars", "glow3", s=.8)
    buckle(r, "disc", "plate2", "glow3", .95)
    r.joint("Hips")
    r.ring("glow2", .2, .025, (0, -.62, .18), (90, 0, 0), n=16, m=4)
    y, top = head(r, "helm", "plate", "plate2", 1.02)
    r.cyl("plate2", .36, .2, (0, y + .02, .56), (90, 0, 0), n=20, bevel=.035)
    r.ring("glow", .25, .05, (0, y - .09, .56), (90, 0, 0), n=20, m=5)
    r.cyl("glow", .09, .06, (0, y - .09, .56), (90, 0, 0), n=12, bevel=.012)
    r.box("glow3", (.05, .16, .12), (.5, -.06, .5), bevel=.012, mir=True)
    plume(r, ("white", "purple"), .96, .08, 5, .5, "back", 74, .12, .1)
    shoulder(r, "roof", "plate", "purple", s=1.04)
    r.joint("UpperArm")
    for i in range(3):
        r.box("glow3", (.46 - .08 * i, .05, .045), (.2, -.72 + .02 * i, .32 - .1 * i), (-8, 12, 0), bevel=0)
    r.box("glow", (.05, .8, .05), (.8, 0, -.04), (0, 12, 0), bevel=0)
    k = fore(r, "ball", "plate", "plate2", "glow", hand="orb", s=1.2)
    r.loft("purple", [(-.6, 1.06 * k, 1.06 * k), (-.5, 1.0 * k, 1.0 * k)], (.04, 0, 0), corner=.96, n=5, bevel=.012)
    r.loft("glow3", [(-.42, .92 * k, .92 * k), (-.38, .9 * k, .9 * k)], (.04, 0, 0), corner=.96, n=5, bevel=0)
    legs(r, "plate", "greave", "plate2", "plate", knee="plate2", foot="bronze", toe="bronze")
    r.joint("Thigh")
    r.poly("glow3", [(-.12, .26), (-.04, .3), (.1, -.24), (.04, -.3)], .05, (.18, -.54, -.44), (-2, 0, 0), bevel=0)
    r.joint("Shin")
    r.poly("glow3", [(-.24, .06), (.24, .06), (.16, -.02), (-.16, -.02)], .06, (0, -.54, -.06), (4, 0, 0), bevel=0)
    r.poly("glow2", [(-.1, .2), (-.02, .24), (.06, .0), (0, -.24), (-.02, .0)], .05, (.12, -.55, -.54), (-4, 0, 0), bevel=0)
    r.box("glow3", (.05, .2, .3), (.5, -.1, -.5), (0, -5, 0), bevel=.012)
    return r


@robot(53, "StingerNine")
def stinger_nine():
    """Alien wasp: huge yellow eyes, whip antennae, violet talons, hazard-lit angular armour."""
    r = body("StingerNine", "Athletic", paint("black", plate="#3a3638", plate2="#262427", edge="#746c74", purple="#7c2f9c", white="#e6e0ea", bronze="#5c5044"),
             glow=(255, 226, 40), glow2=(110, 255, 150), glow3=(235, 80, 255), grime=.18, finish={"armour": "Matte"})
    y = chest(r, "cut", "plate", "plate2", "bronze")
    r.poly("plate", [(-.7, .16), (.7, .16), (.5, -.14), (-.5, -.14)], .12, (0, y - .02, 1.46), bevel=.03)
    for i in range(4):
        r.box("glow3" if i % 2 else "glow", (.12, .05, .05), ((i - 1.5) * .24, y - .09, 1.46), (0, 20, 0), bevel=0)
    r.box("dark", (.34, .08, .34), (0, y - .0, 1.06), bevel=.03)
    r.box("glow", (.28, .05, .28), (0, y - .05, 1.06), bevel=.012)
    r.box("dark", (.16, .05, .2), (0, y - .075, 1.02), bevel=0)
    r.rod("glow", (.5, y + .04, .98), (1.0, y + .2, 1.34), .025, n=4, mir=True)
    r.poly("glow3", [(0, 0), (.3, .1), (.34, .04), (.04, -.06)], .05, (.4, y + .26, .74), (0, 0, 14), bevel=0, mir=True)
    r.joint("Hips")
    r.poly("glow2", [(-.1, .1), (.1, .1), (0, -.14)], .05, (0, -.56, .1), bevel=0)
    y, top = head(r, "skull", "plate", "plate2", .98)
    r.poly("plate2", [(-.2, .3), (.2, .3), (.1, -.4), (-.1, -.4)], .12, (0, y - .02, .5), (-6, 0, 0), bevel=.03)
    for s in (1, -1):
        r.ball("glow", .2, (s * .25, y + .04, .58), (1.25, .6, .8), (0, s * -28, 0), u=14, v=9)
        r.tube("glow3", [(s * .14, -.1, .9), (s * .2, -.16, 1.3), (s * .44, -.1, 1.66), (s * .3, -.04, 1.96)], .035, n=6, steps=4)
        blade(r, "plate2", (s * .32, .1, .84), (-30, s * 26, 0), .5, .24, .1, tip=.1)
        blade(r, "purple", (s * .14, -.4, .26), (180, s * 16, 0), .24, .12, .06, tip=.1)
    shoulder(r, "cube", "plate", s=1.16, mark="53", ink="glow", tilt=14)
    r.joint("UpperArm")
    blade(r, "purple", (.2, .3, .4), (-28, 14, 0), .62, .22, .1, tip=.08)
    blade(r, "plate2", (.5, .2, .4), (-16, 40, 0), .5, .26, .1, tip=.08)
    r.box("glow", (.5, .06, .05), (.26, -.6, -.2), (0, 14, 0), bevel=0)
    fore(r, "box", "plate", "plate2", "plate2", hand="plate2", knuckle="purple", s=1.06, fist=.96)
    r.box("glow2", (.1, .05, .4), (-.12, -.5, -.5), (-5, -6, 0), bevel=.012)
    r.box("glow", (.1, .05, .34), (.22, -.5, -.48), (-5, 8, 0), bevel=.012)
    blade(r, "glow", (.54, .1, -.2), (0, 158, 0), .5, .18, .06, tip=.1)
    claws(r, "purple", .8, .2, 3, .24, -1.12, .26, .12, base="plate2", tilt=5, splay=9)
    for i in range(3):
        q = i - 1
        blade(r, "white", (.24 + .045, q * .32, -1.62), (180 + q * 9, 5, 0), .36, .13, .1, tip=.06)
    legs(r, "plate", "box", "plate", "plate2", knee="plate2", foot="plate2", toe="plate")
    r.joint("Thigh")
    r.poly("glow", [(-.06, .22), (.04, .26), (.1, -.1), (.0, -.24)], .05, (.18, -.49, -.44), (-2, 0, 0), bevel=0)
    r.joint("Shin")
    r.poly("glow2", [(-.1, .16), (.1, .2), (.06, -.18), (-.06, -.14)], .05, (.0, -.46, -.5), (-5, 0, 0), bevel=.01)
    r.box("glow", (.04, .1, .5), (.44, -.14, -.56), (0, -5, 0), bevel=0)
    r.joint("Torso")
    r.loft("plate2", [(0, .5, .44), (.5, .56, .5), (1.0, .34, .3), (1.3, .06, .06)], (0, .9, 1.0), (156, 0, 0), corner=.6, n=2, bevel=.03)  # abdomen and sting
    for z in (.7, .4):
        r.box("glow", (.56, .5, .07), (0, 1.08, z), (-24, 0, 0), bevel=.012)
    return r


@robot(54, "Comet")
def comet():
    """Ice-blue racer: crystal crest streaming back from the head, cool light in every seam."""
    r = body("Comet", "Standard", paint("cold", plate="#5f7da0", plate2="#3a4656", edge="#a9c2dc", ice=("shine", (.6, .86, .92)), silver="#a4b2c2", dk="#2a323e", white="#eef4fa"),
             glow=(120, 220, 255), glow2=(255, 226, 120), grime=.1, finish={"armour": "Polished"})
    y = chest(r, "vee", "plate", "plate", "silver", s=1.04)
    for m in (0, 1):
        r.poly("glow", [(0, 0), (.42, .12), (.42, .18), (0, .07)], .05, (.3 + .1 * m, y + .02, .98 + .3 * m), (0, 0, -9), bevel=0, mir=True)
    abs_core(r, "vee", "glow2", s=.7)
    buckle(r, "bar", glow="glow")
    y, top = head(r, "helm", "silver", "plate", 1.0)
    r.box("dark", (.66, .1, .2), (0, y + .02, .58), bevel=.03)
    bar(r, "glow2", .54, .09, (0, y - .04, .6))
    mouth(r, "guard", y, .28, .9, b="silver")
    for i, (z, l, a) in enumerate(((.98, .8, -30), (1.0, 1.0, -48), (.92, 1.05, -66), (.78, .95, -84), (.62, .7, -100))):
        for s in ((0,) if i % 2 == 0 else (1, -1)):
            r.loft("ice" if i % 2 == 0 else "glow", [(0, .2, .16), (l * .5, .17, .14), (l, .03, .03)], (s * .2, .04 + .1 * i, z), (a, s * 14, 0), corner=.1, n=1, bevel=.012)
    r.loft("ice", [(0, .2, .16), (.5, .16, .12), (.72, .03, .03)], (0, -.22, .96), (-14, 0, 0), corner=.1, n=1, bevel=.012)
    shoulder(r, "blade", "plate", "silver", s=1.08, mark="54", ink="white")
    r.joint("UpperArm")
    r.box("glow", (.05, .5, .06), (.74, 0, -.1), (0, 16, 0), bevel=0)
    k = fore(r, "power", "silver", "plate", "plate2", hand="silver", knuckle="edge", s=.94, fist=.94)
    r.poly("glow", [(-.16, .0), (0, .26), (.16, 0), (0, -.3)], .06, (.1, -.53, -.6), (-4, 0, 0), bevel=.012)
    r.poly("silver", [(-.09, .0), (0, .15), (.09, 0), (0, -.18)], .06, (.1, -.56, -.6), (-4, 0, 0), bevel=.012)
    r.loft("silver", [(-.9, .1, .5), (-.3, .14, .64), (.1, .04, .1)], (.62, .02, 0), (0, 4, 0), corner=.3, n=2, bevel=.025)
    legs(r, "plate", "box", "dk", "dk", knee="dk", foot="silver", toe="silver")
    r.joint("Thigh")
    r.poly("glow", [(-.07, .28), (.05, .3), (.1, .0), (.03, -.3), (-.07, -.24)], .05, (.12, -.54, -.44), (-2, 0, 0), bevel=0)
    r.poly("silver", [(-.05, .16), (.02, .18), (.04, -.1), (-.02, -.18)], .06, (.12, -.56, -.44), (-2, 0, 0), bevel=0)
    r.joint("Shin")
    r.box("glow", (.3, .06, .12), (0, -.53, -.04), (6, 0, 0), bevel=.012)
    r.box("glow", (.04, .06, .5), (.26, -.48, -.56), (-5, 0, 0), bevel=0)
    r.box("silver", (.16, .3, .56), (.5, .1, -.5), (0, -5, 0), bevel=.04)
    r.box("glow", (.05, .2, .4), (.6, .1, -.5), (0, -5, 0), bevel=.012)
    return r


@robot(55, "BlackSun")
def black_sun():
    """BOSS. An eclipse for a heart: black disc ringed in gold fire, light-edged armour, violet cape."""
    r = body("BlackSun", "Heavy", paint("black", plate="#26231f", plate2="#1a181a", edge="#6e5a30", gold=GOLD, purple="#3a2050", orb="#5a3458", black="#08080a"),
             glow=(255, 210, 60), glow2=(100, 255, 190), glow3=(235, 80, 255), grime=.1, belt="plate", finish={"armour": "Polished"})
    y = chest(r, "cut", "plate", "plate2", "plate2")
    r.cyl("plate2", .62, .2, (0, y + .02, 1.24), (90, 0, 0), n=28, bevel=.02)
    r.ring("glow", .55, .07, (0, y - .08, 1.24), (90, 0, 0), n=30, m=6)
    r.ball("black", .5, (0, y - .02, 1.24), (1, .34, 1), u=22, v=12)
    for i in range(12):  # corona
        a = math.radians(30 * i)
        if abs(math.sin(a)) < .95:
            r.loft("glow", [(0, .1, .06), (.2, .02, .03)], (math.sin(a) * .6, y - .06, 1.24 + math.cos(a) * .6), (0, math.degrees(a), 0), corner=.1, n=1, bevel=0)
    r.rod("glow", (.66, y + .02, 1.42), (1.1, y + .3, 1.56), .025, n=4, mir=True)
    r.rod("glow", (.6, y + .02, .98), (.98, y + .26, 1.12), .025, n=4, mir=True)
    abs_core(r, "vee", "glow3", s=.8)
    buckle(r, "bar", glow="glow2")
    cape(r, "purple", 3.6, 2.0, None, 1.7, folds=.12, cols=11)
    y, top = head(r, "block", "plate2", "plate", 1.0)
    eyes(r, "visor", "glow3", y=y, z=.6, s=1.06)
    mouth(r, "guard", y, .28, .9, b="plate")
    for i, a in enumerate((-66, -40, -14, 14, 40, 66)):
        q = math.radians(a)
        r.loft("glow" if i % 2 else "glow2", [(0, .14, .1), (.4, .1, .08), (.62, .02, .02)], (math.sin(q) * .38, .16, .7 + math.cos(q) * .32), (-8, a, 0), corner=.1, n=1, bevel=.01)
    shoulder(r, "roof", "plate", "gold", s=1.08, mark="55", ink="glow")
    r.joint("UpperArm")
    r.rod("glow", (-.3, -.64, .46), (.2, -.76, .3), .022, n=4)
    r.rod("glow", (.2, -.76, .3), (.7, -.6, .24), .022, n=4)
    k = fore(r, "ball", "plate", "plate2", "glow3", hand="orb", s=1.2)
    for z, q in ((-.6, 1.05), (-.44, .95)):
        r.loft("glow2", [(z - .03, q * k, q * k), (z + .03, q * .99 * k, q * .99 * k)], (.04, 0, 0), corner=.96, n=5, bevel=0)
    legs(r, "plate", "bell", "plate", "plate2", "plate", knee="plate2", foot="plate", toe="plate2")
    r.joint("Thigh")
    for a, b in (((-.36, -.76), (0, -.88)), ((0, -.88), (.4, -.74)), ((-.36, -.76), (-.34, -.4))):
        r.rod("glow", (a[0], -.56, a[1]), (b[0], -.56, b[1]), .025, n=4)
    r.joint("Shin")
    for a, b in (((-.44, -.74), (-.2, -.92)), ((-.2, -.92), (0, -.7)), ((0, -.7), (.2, -.92)), ((.2, -.92), (.46, -.74))):
        r.rod("glow", (a[0], -.6 - .1 * (abs(a[1]) - .7), a[1]), (b[0], -.6 - .1 * (abs(b[1]) - .7), b[1]), .028, n=4)
    r.poly("glow2", [(-.05, .16), (.06, .2), (.02, -.16)], .05, (.06, -.52, -.36), (-6, 0, 0), bevel=0)
    return r
