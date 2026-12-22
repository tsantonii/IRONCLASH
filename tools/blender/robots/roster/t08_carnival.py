"""Midnight Carnival, levels 36-40: unsettling theatrical machines."""
from mathutils import Vector
from armour import *
from materials import paint, GOLD
from roster import robot


@robot(36, "Tumbler")
def tumbler():
    """Jester: three-horned cap with bells, glowing heart, violet ball shoulders, striped wrecking-ball hands."""
    r = body("Tumbler", "Athletic", paint("violet", plate="#5a2590", plate2="#2a2733", edge="#8f62c4", teal="#1f8a94", pink="#c22c62", gold=GOLD, yellow="#ecc02c", dk="#232028", plum="#6c1f4c"),
             glow=(70, 240, 255), grime=.12, belt="plate2", cod="plate2", back="plate2", finish={"armour": "Painted"})
    y = chest(r, "box", "plate2", "plate2", s=1.02)
    r.poly("dk", heart(1.5), .16, (0, y + .0, 1.18), bevel=.035, tip=.94)
    r.poly("plate", heart(1.36), .2, (0, y - .02, 1.18), bevel=.045, tip=.88)
    r.poly("glow", heart(.66), .1, (0, y - .12, 1.24), bevel=.012)
    for s in (1, -1):
        r.poly("glow", [(0, 0), (.3, .06), (.34, .26), (.26, .1)], .06, (.42, y + .04, .92), bevel=0, mir=True) if s > 0 else None
    abs_core(r, "bars", s=.7)
    y, top = head(r, "block", "dk", "plate2", .96)
    eyes(r, "slots", y=y, z=.58, x=.2, s=1.15)
    mouth(r, "guard", y, .28, .9, b="plate2")
    bar(r, "glow", .1, .03, (.1, y - .06, .3), mir=True)
    r.loft("plate", [(.88, .9, .92), (1.0, .82, .84), (1.12, .5, .5)], (0, .02, 0), corner=.7, n=3, bevel=.03)
    for pts, slot in (([(-.2, .04, 1.0), (-.5, .04, 1.36), (-.86, .02, 1.42), (-1.12, -.02, 1.1)], "teal"), ([(.2, .04, 1.0), (.46, .04, 1.4), (.8, .02, 1.46), (1.04, -.02, 1.18)], "pink"),
                      ([(-.1, .3, .96), (-.36, .5, 1.04), (-.6, .56, .8), (-.72, .56, .4)], "teal")):
        horn(r, slot, pts, .26, 8, .34)
        r.ball("yellow", .1, pts[-1], u=10, v=7)
    shoulder(r, "dome", "plate", "glow", s=1.02, tilt=16)
    r.joint("UpperArm")
    r.loft("plate", [(-.12, 1.2, 1.2), (.0, 1.29, 1.29), (.08, 1.29, 1.29), (.12, 1.2, 1.2)], (.18, 0, .03), (0, 16, 0), corner=.95, n=5, bevel=.012)
    r.poly("glow", heart(.3), .05, (.2, -.6, .3), (-20, 0, 0), bevel=0)
    fore(r, "ball", "plum", "yellow", "plate", hand="black", s=1.26)
    legs(r, "block", "block", "plate2", "plate2", knee="plate2", foot="dk", toe="edge")
    r.joint("Shin")
    bar(r, "glow", .36, .16, (0, -.47, -.06), (6, 0, 0))
    r.poly("glow", [(-.05, .2), (.07, .24), (.0, .0), (.05, -.2), (-.08, .02)], .05, (.05, -.51, -.6), (-5, 0, 0), bevel=0)
    r.joint("Thigh")
    r.box("plate", (.4, .1, .4), (.04, -.47, -.5), (-2, 0, 0), bevel=.03)
    bar(r, "glow", .05, .3, (.28, -.49, -.5), (-2, 8, 0))
    return r


@robot(37, "Strongbot")
def strongbot():
    """Circus bear strongman behind a plank barrel-front, edges lit cyan, bear face with a red nose."""
    r = body("Strongbot", "Titan", paint("warm", plate="#a4772c", plate2="#7a5526", edge="#d3a552", wood="#8a5a2a", red="#8c1f1c", cream="#ead9a8", grey="#6d665c", dk="#2b2420"),
             glow=(80, 230, 255), glow2=(255, 248, 226), grime=.26, belt="plate", cod="plate2", back="red", finish={"armour": "Scratched"})
    r.joint("Torso")
    oct1 = [(-.98, .82), (.98, .82), (1.5, .3), (1.5, -.3), (.98, -.82), (-.98, -.82), (-1.5, -.3), (-1.5, .3)]
    r.poly("plate2", oct1, .7, (0, -.5, 1.24), bevel=.06, tip=.98)
    r.poly("glow", [(x * .97, z * .97) for x, z in oct1], .08, (0, -.87, 1.24), bevel=.015)
    r.poly("wood", [(x * .88, z * .86) for x, z in oct1], .16, (0, -.92, 1.24), bevel=.05, tip=.94)
    r.poly("plate2", [(x * .6, z * .52) for x, z in oct1], .1, (0, -1.01, 1.24), bevel=.03, tip=.96)
    r.poly("wood", [(x * .52, z * .4) for x, z in oct1], .1, (0, -1.04, 1.24), bevel=.025, tip=.96)
    for z in (-.44, .0, .44):
        r.box("dk", (2.0 if z else .1, .03, .025), (0, -1.005, 1.24 + z), bevel=0)
    for x in (-1.0, 1.0):
        for z in (-.36, .36):
            r.bolt((x, -1.01, 1.24 + z), r=.05)
    abs_core(r, "bars", s=.5)
    buckle(r, "plate", "plate2", "glow", 1.15)
    r.joint("Hips")
    bar(r, "glow2", .2, .07, (0, -.72, .24))
    y, top = head(r, "skull", "plate", "plate2", 1.12)
    r.loft("cream", [(0, .5, .34), (.16, .44, .3), (.26, .3, .2)], (0, y + .06, .36), (90, 0, 0), corner=.7, n=3, bevel=.02)
    r.ball("red", .12, (0, y - .22, .44), (1.1, .8, .9), u=10, v=7)
    r.poly("dk", [(-.2, .06), (0, -.02), (.2, .06), (.14, -.05), (0, -.1), (-.14, -.05)], .04, (0, y - .19, .28), bevel=0)
    eyes(r, "round", "glow2", y=y - .02, z=.7, x=.21, s=.95, rim="cream", back="dk")
    r.cyl("dk", .05, .04, (.2, y - .1, .7), (90, 0, 0), n=8, bevel=0, mir=True)
    for m in (1, -1):
        lamp(r, "plate", "red", .15, (m * .34, .02, 1.14), t=.16)
    shoulder(r, "stack", "plate", "plate2", s=1.16)
    r.joint("UpperArm")
    r.box("glow", (.05, .9, .05), (.76, 0, .06), (0, 22, 0), bevel=0)
    r.joint("UpperArmR")
    r.loft("red", [(0, .5, .7), (.3, .3, .5)], (-.1, .2, .5), corner=.5, n=3, bevel=.05)
    fore(r, "power", "plate", "edge", "edge", hand="grey", knuckle="edge", s=1.06, fist=1.0)
    r.cyl("cream", .24, .14, (.7, 0, -.5), (0, 90, 0), n=14, bevel=.03)
    legs(r, "block", "bell", "plate", "plate2", "plate", knee="plate", foot="plate", toe="edge", window="glow", win=(.38, .44), wrim="plate2", sole="plate2")
    r.joint("Shin")
    for x in (-.08, .08):
        bar(r, "plate2", .035, .44, (x, -.56, -.58), (-5, 0, 0), t=.05, bevel=0)
    return r


@robot(38, "Marionette")
def marionette():
    """Porcelain-pink puppet on wires: gold crown, big pink heart, mossy joints, a pole with a torn red flag."""
    r = body("Marionette", "Light", paint("neutral", plate="#cbb8ae", plate2="#c08a9a", edge="#ecdcd2", pink="#c98fa4", moss="#3e6a40", gold=("shine", (.88, .66, .22)), face="#a59ab4", red="#8e1a22", brown="#7a5c48", mauve="#8a7480"),
             glow=(255, 120, 230), glow2=(90, 225, 255), grime=.26, belt="plate", cod="plate2", back="pink", finish={"armour": "Scratched"})
    y = chest(r, "box", "plate", "pink", s=1.02)
    r.poly("pink", heart(1.36), .14, (0, y - .0, 1.18), bevel=.035, tip=.92)
    r.poly("glow", heart(1.0), .12, (0, y - .06, 1.19), bevel=.02, tip=.94)
    for x, z in ((.74, 1.5), (-.72, 1.46), (.7, .98), (-.68, .94), (-.8, 1.2)):
        r.ball("moss", .1, (x, y + .04, z), (1, .6, 1), u=8, v=5)
    abs_core(r, "smile")
    y, top = head(r, "cube", "face", "mauve", .84)
    eyes(r, "slots", "glow2", y=y, z=.56, x=.2, s=.95)
    r.poly("red", [(-.08, .02), (0, .05), (.08, .02), (0, -.05)], .04, (0, y - .02, .3), bevel=0)
    bar(r, "mauve", .04, .16, (0, y - .02, .44))
    crown(r, "gold", .88, .44, 9, .34)
    r.joint("Torso")  # flagpole
    r.rod("steel", (-.3, .62, 1.0), (-.44, .66, 4.0), .035, n=6)
    r.panel("red", [[(-.44 + .24 * i, .66 + .1 * math.sin(i * 1.3), 3.95 - .05 * i + .06 * math.sin(i * 1.7) - s * (.36 - .03 * i)) for i in range(8)] for s in (0, .5, 1)], .035, bevel=.008, out=Vector((0, -1, 0)))
    for s in (1, -1):  # wires
        r.tube("steel", [(-.44, .66, 3.96), (s * .7 - .2, .55, 3.0), (s * 1.3, .5, 1.9)], .012, n=3, steps=3)
    shoulder(r, "dome", "pink", "pink", s=.96, tilt=10)
    r.joint("UpperArm")
    r.ball("moss", .11, (-.1, -.42, .36), (1, .7, 1), u=8, v=5)
    r.cyl("glow2", .09, .06, (.3, -.6, .16), (90, 0, 0), n=10, bevel=.012)
    r.tube("steel", [(.3, .3, .6), (.9, .5, .2), (.8, .4, -.6)], .012, n=3, steps=3)
    fore(r, "ball", "pink", "plate", "plate", hand="mauve", s=1.18)
    r.joint("Forearm")
    r.ball("moss", .08, (.2, -.46, -.5), (1, .7, 1), u=8, v=5)
    legs(r, "block", "block", "plate", "plate", knee="moss", foot="brown", toe="brown")
    r.joint("Thigh")
    r.box("moss", (.34, .3, .2), (.02, -.2, -1.02), bevel=.05)
    for x, z in ((-.18, -.3), (.24, -.7)):
        r.ball("moss", .08, (x, -.4, z), (1, .6, 1), u=8, v=5)
        r.poly("pink", [(-.05, 0), (0, .16), (.05, 0), (0, -.16)], .04, (x + .2, -.44, z), bevel=0)
    r.joint("Shin")
    r.ball("moss", .13, (.02, -.46, -.5), (1, .7, 1), u=10, v=6)
    r.ball("moss", .08, (-.2, -.46, -.8), (1, .7, 1), u=8, v=5)
    return r


@robot(39, "MadameFortune")
def madame_fortune():
    """Fortune teller: violet feathered turban, brass face, traffic-light of omens down the front."""
    r = body("MadameFortune", "Standard", paint("violet", plate="#77738a", plate2="#5a4a86", edge="#a9a4bc", brass="#a8802c", gold=GOLD, purple="#4a2a8a", lilac="#8f7fc4", yellow="#e6c33a", brown="#7c5c34"),
             glow=(255, 220, 50), glow2=(90, 255, 160), glow3=(235, 110, 255), grime=.24, belt="plate", cod="brass", back="plate2", finish={"armour": "Scratched"})
    y = chest(r, "box", "plate", "plate2")
    r.ring("glow2", .2, .055, (0, y - .04, 1.42), (90, 0, 0), n=18, m=5)
    r.poly("glow", heart(.5), .06, (0, y - .02, .98), bevel=0)
    for i, (x, z, a) in enumerate(((.5, 1.3, 40), (.66, 1.06, -30), (.76, 1.5, 10))):
        r.poly("yellow", [(-.03, -.1), (.05, -.08), (.02, .12)], .04, (x, y - .01, z), (0, a, 0), bevel=0, mir=True)
    for x in (.34, .9):
        for z in (.9, 1.6):
            r.bolt((x, y - .01, z), r=.04, mir=True)
    abs_core(r, "bars", "glow3", s=.5)
    buckle(r, "disc", "lilac", "glow", 1.15, .18)
    r.joint("Hips")
    r.ring("glow3", .22, .035, (0, -.66, .18), (90, 0, 0), n=16, m=4)
    y, top = head(r, "skull", "brass", "plate", 1.04)
    eyes(r, "slots", y=y, z=.52, x=.19, s=1.0, back="dark")
    r.poly("brass", [(-.05, .14), (.05, .14), (.09, -.05), (-.09, -.05)], .12, (0, y - .02, .42), bevel=.02)
    r.poly("dark", [(-.17, .03), (0, .0), (.17, .03), (.12, -.05), (-.12, -.05)], .04, (0, y + .02, .25), bevel=0)
    r.loft("purple", [(.62, .92, .96), (.74, 1.02, 1.06), (.92, .98, 1.0), (1.08, .66, .7), (1.14, .3, .34)], (0, .03, 0), corner=.8, n=4, bevel=.02)
    lamp(r, "gold", "glow3", .1, (0, -.52, .84), t=.1)
    plume(r, ("lilac", "purple", "yellow"), 1.02, .04, 5, .66, "side", 80, .18, .12, 6, .8)
    r.cyl("glow3", .08, .06, (.46, .02, .5), (0, 90, 0), n=10, bevel=.01, mir=True)
    shoulder(r, "roof", "plate", "brass", s=.98)
    r.joint("UpperArm")
    r.poly("lilac", [(-.3, .14), (.3, .14), (.4, -.06), (-.4, -.06)], .07, (.24, -.62, .14), (-6, 12, 0), bevel=.02)
    r.box("brass", (.5, .54, .4), (.04, 0, -.54), bevel=.05)
    fore(r, "cuff", "plate", "plate2", "lilac", hand="plate", knuckle="edge", s=1.12, fist=1.1)
    for x, z, a in ((-.2, -.6, 20), (.2, -.46, -30), (.1, -.8, 60)):
        r.poly("yellow", [(-.04, -.12), (.05, -.08), (.02, .12)], .04, (x, -.52, z), (-6, a, 0), bevel=0)
    legs(r, "block", "slim", "brass", "brass", knee="plate", foot="brown", toe="brown")
    r.joint("Shin")
    r.loft("plate2", [(-.92, .8, .82), (-.5, .86, .86), (-.24, .7, .72)], corner=.4, n=2, bevel=.04)
    r.poly("glow", [(-.26, .2), (-.17, .24), (0, -.02), (.17, .24), (.26, .2), (.02, -.2), (-.02, -.2)], .06, (0, -.46, -.54), (-3, 0, 0), bevel=0)
    return r


@robot(40, "TheRingmaster")
def the_ringmaster():
    """BOSS. Top hat, monocle and moustache; scarlet tailcoat with gold epaulettes, striped trousers, twin batons."""
    r = body("TheRingmaster", "Heavy", paint("warm", plate="#7a1420", plate2="#2a2426", edge="#b03a40", gold=("shine", (.8, .58, .2)), brass="#b98a2c", black="#1b181a", white="#ece6da", red="#a01c26", grey="#5a544f", face="#8e2a24"),
             glow=(80, 225, 255), glow2=(255, 230, 120), grime=.16, belt="brass", cod="plate2", back="plate", finish={"armour": "Painted"})
    y = chest(r, "box", "plate", "plate")
    r.poly("white", [(-.24, .46), (.24, .46), (.16, -.42), (-.16, -.42)], .08, (0, y - .0, 1.28), bevel=.02)
    r.poly("glow2", [(-.12, .44), (.12, .44), (.05, .16), (0, .08), (-.05, .16)], .05, (0, y - .06, 1.28), bevel=0)
    r.poly("red", [(.2, .5), (.62, .46), (.5, .0), (.16, -.44), (.12, -.2), (.26, .1)], .12, (0, y - .02, 1.26), bevel=.025, mir=True)
    for i in range(4):
        r.box("gold", (.14, .06, .08), (.78, y - .02, 1.6 - .19 * i), bevel=.015, mir=True)
    r.joint("Torso")
    r.loft("plate2", [(.4, 1.36, 1.04), (.8, 1.54, 1.14)], (0, -.06, 0), corner=.24, n=2, bevel=.03)
    bar(r, "glow", .16, .22, (0, -.66, .72))
    buckle(r, "disc", "gold", "brass", 1.05)
    r.joint("Torso")  # tails
    r.panel("plate", [[(x * (1 + .3 * t), .82 + .5 * t, 1.5 - 3.2 * t) for x in (.08, .4, .8, 1.02)] for t in (0, .3, .6, .85)], .07, bevel=.015, out=Vector((0, 1, 0)), mir=True)
    y, top = head(r, "skull", "face", "brass", 1.04)
    eyes(r, "round", y=y - .01, z=.56, x=.19, s=.84, rim="gold", back="black")
    r.poly("black", [(.0, .05), (.2, .08), (.42, .0), (.56, .16), (.46, -.1), (.2, -.09), (0, -.04)], .12, (0, y - .1, .36), bevel=.02, mir=True)
    r.poly("brass", [(-.07, .1), (.07, .1), (.1, -.06), (-.1, -.06)], .14, (0, y - .06, .47), bevel=.02)
    r.poly("brass", [(-.16, .06), (.16, .06), (.06, -.14), (-.06, -.14)], .12, (0, y + .04, .2), bevel=.02)
    r.cyl("black", .72, .08, (0, 0, .86), n=22, bevel=.025)
    r.cyl("black", .44, .72, (0, 0, 1.24), n=18, bevel=.03, r2=.5)
    r.cyl("red", .465, .15, (0, 0, .98), n=18, bevel=.012, r2=.475)
    shoulder(r, "mantle", "brass", "gold", s=1.0)
    r.joint("UpperArm")
    for i in range(7):  # fringe
        a = math.radians(-75 + 25 * i)
        r.box("gold", (.07, .15, .3), (.36 + .72 * math.cos(a) * .98, .72 * math.sin(a), -.02 - .2 * math.cos(a)), (0, 12, math.degrees(a)), bevel=.012)
    r.box("plate", (.56, .6, .5), (.04, 0, -.5), bevel=.05)
    fore(r, "power", "brass", "gold", "gold", hand="brass", knuckle="gold", s=1.0, fist=.98)
    r.cyl("white", .11, 1.9, (.1, -.66, -1.02), (90, 0, 0), n=12, bevel=.02)  # baton across the fist
    for y2, s in ((-1.6, "white"), (.0, "red"), (-.02, "glow")):
        r.cyl(s, .16 if s != "glow" else .17, .16 if s != "glow" else .05, (.1, y2 + (.12 if s == "glow" else 0), -1.02), (90, 0, 0), n=12, bevel=.02)
    legs(r, "block", "block", "white", "white", knee="brass", foot="plate2", toe="grey")
    r.joint("Thigh")
    for i in range(4):
        r.box("red", (.12, 1.16, .74), (-.32 + .24 * i, -.02, -.55), bevel=.012)
    r.joint("Shin")
    r.loft("plate2", [(-1.0, 1.14, 1.16), (-.3, 1.02, 1.06)], (.03, 0, 0), corner=.12, n=2, bevel=.035)
    r.loft("gold", [(-.32, 1.1, 1.14), (-.2, 1.08, 1.1)], (.03, 0, 0), corner=.12, n=2, bevel=.02)
    r.poly("gold", [(-.3, .0), (.3, .0), (0, -.24)], .05, (.02, -.58, -.3), (-4, 0, 0), bevel=.012)
    return r
