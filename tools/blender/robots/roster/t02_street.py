"""Street Fighters, levels 6-10: scrap-built brawlers. (Neon Viper, #9, and Block Boss, #10, have their own files.)"""
from armour import *
from materials import paint, GOLD
from roster import robot


@robot(6, "AlleyCat")
def alley_cat():
    """Slim cat: tall ears, cyan eyes, long bright claws, green scratches of paint."""
    r = body("AlleyCat", "Light", paint("neutral", plate="#544840", plate2="#3a3837", edge="#9a8a78", rust="#8a4d28", green="#3f6b44", inner="#d9c7b4", claw=("shine", (.8, .86, .9))),
             glow=(110, 235, 255), glow2=(120, 255, 140), grime=.3, finish={"armour": "Weathered"})
    y = chest(r, "vee", "plate", "plate", "plate2")
    r.poly("glow2", [(-.09, .16), (0, .06), (.09, .16), (.05, -.04), (0, -.14), (-.05, -.04)], .05, (0, y - .02, 1.24), bevel=0)
    r.scuff("rust", .4, .14, (.56, y + .13, 1.38), (-4, 0, -9), seed=3)
    r.scuff("rust", .3, .12, (-.5, y + .1, 1.3), (-4, 0, 9), seed=6)
    abs_core(r, "vee", "glow2")
    buckle(r, "bar", glow="glow2")
    y, top = head(r, "skull", "plate2", "plate", .98)
    eyes(r, "round", y=y - .01, z=.55, x=.18, s=.76, rim="edge")
    mouth(r, "guard", y + .02, .24, .72, b="plate")
    ears(r, "plate2", "inner", .24, .05, .86, .66, .28, 10)
    r.poly("plate", [(-.06, .3), (.06, .3), (.04, -.05), (-.04, -.05)], .08, (0, y - .02, .72), (-8, 0, 0), bevel=.02)
    shoulder(r, "blade", "plate", "edge", mark="06")
    k = fore(r, "slim", "plate2", "green", hand="dark", s=1.12, fist=.95)
    r.decal("glow2", [(-.14, -.6), (.02, -.6), (.02, -.55), (-.09, -.55), (-.09, -.4), (-.14, -.4)], (.06, -.425 * k, 0), (-5, 0, 0))
    r.loft("plate", [(-1.02, .12, .62), (-.6, .16, .72), (-.14, .1, .46)], (.4, 0, 0), corner=.3, n=2, bevel=.03)
    claws(r, "claw", 1.15, .17, 3, .3, -1.0, .21, .1, base="steel", tilt=4)
    legs(r, "leaf", "slim", "plate", "plate2", knee="plate", toe="plate")
    r.joint("Shin")
    r.decal("glow2", [(-.07, -.7), (.0, -.64), (.07, -.72), (.07, -.5), (.0, -.56), (-.07, -.48)], (0, -.36, 0), (-3, 0, 0))
    r.joint("Thigh")
    r.scuff("rust", .2, .34, (.05, -.425, -.4), (-3, 0, 6), seed=4)
    return r


@robot(7, "ScrapBrawler")
def scrap_brawler():
    """Headband with streaming tails, spiked shoulder, chain sash with a red stud."""
    r = body("ScrapBrawler", "Standard", paint("warm", plate="#5d463a", plate2="#4a423e", edge="#9c8876", rust="#94502c", red="#b52a20", bare="#8f8a86", chain=("metal", (.62, .58, .52))),
             glow=(150, 235, 255), glow2=(110, 240, 130), glow3=(255, 70, 40), grime=.34, finish={"armour": "Weathered"})
    y = chest(r, "vee", "plate", "plate", "plate2")
    r.strap("chain", [(-.98, 1.66), (-.4, 1.3), (0, 1.02), (.5, .8)], .13)
    r.strap("chain", [(.98, 1.66), (.4, 1.3), (0, 1.02)], .13, lift=.02)
    lamp(r, "chain", "glow3", .13, (0, y - .1, 1.04), t=.1)
    r.scuff("rust", .4, .16, (.6, y + .11, 1.42), (-4, 0, -9), seed=2)
    r.scuff("bare", .3, .1, (-.66, y + .1, 1.36), (-4, 0, 9), seed=5)
    abs_core(r, "vee", "glow2")
    y, top = head(r, "skull", "plate2", "plate", 1.04)
    eyes(r, "angry", y=y, z=.5)
    mouth(r, "guard", y, .24, .8, b="plate")
    ears(r, "plate2", None, .27, .1, .86, .3, .24, 8)
    r.loft("red", [(.7, .9, .92), (.75, .94, .96), (.88, .92, .94), (.92, .84, .86)], (0, .01, 0), corner=.6, n=3, bevel=.015)
    from mathutils import Vector
    for k, (dx, dz) in enumerate(((-1.5, .16), (-1.35, -.24))):  # the tails stream to one side
        r.panel("red", [[(-.3 + dx * t, .46 + .32 * t + .1 * math.sin(6 * t + k), .8 + dz * t + .12 * math.sin(5 * t + k) + s * (.09 + .03 * t)) for t in (0, .2, .4, .6, .8, 1)] for s in (-1, 1)], .04, bevel=.01, out=Vector((0, 1, 0)))
    shoulder(r, "roof", "plate", "red", mark="07", s=.96)
    for loc, rot in (((.1, -.2, .5), (14, 10, 0)), ((.42, .1, .46), (-6, 34, 0)), ((.12, .3, .5), (-20, 6, 0)), ((.7, -.2, .2), (10, 66, 0))):
        spike(r, "red", loc, rot, .4, .1, base="steel")
    fore(r, "box", "plate", "plate2", hand="plate2", knuckle="bare", s=.96)
    for z in (-.4, -.68):
        spike(r, "bare", (.46, 0, z), (0, 90, 0), .24, .06, base="steel")
    r.scuff("rust", .4, .3, (.1, -.445, -.56), (-5, 0, 0), seed=7)
    legs(r, "plate", "box", "plate", "plate2", knee="plate")
    r.joint("Thigh")
    r.scuff("rust", .4, .44, (.06, -.458, -.46), (-2, 0, 0), seed=11)
    r.joint("Shin")
    r.scuff("bare", .3, .4, (.06, -.448, -.6), (-5, 0, 0), seed=13)
    return r


@robot(8, "PipeWrench")
def pipe_wrench():
    """Plumber: enormous red box gloves and red shoulders on a brown body, twin green lights."""
    r = body("PipeWrench", "Heavy", paint("warm", plate="#5a4c44", plate2="#6a5b50", edge="#a08f7e", rust="#8e4f2c", red="#b8342a", redhi="#d8705e", bare="#a9a29a"),
             glow=(120, 255, 170), glow2=(130, 220, 255), grime=.3, finish={"armour": "Scratched"})
    y = chest(r, "pec")
    lamp(r, "steel", "glow", .13, (0, y - .02, 1.12), t=.1)
    r.scuff("rust", .44, .2, (.7, y + .02, 1.24), seed=3)
    r.scuff("bare", .3, .1, (-.7, y + .02, 1.4), seed=5)
    r.scuff("rust", .3, .16, (-.8, y + .02, 1.14), seed=8)
    abs_core(r, "lamp")
    pipes(r, "steel", ((-.3, 1.2, -8, 14), (.3, 1.2, 8, 14)), .1, "rust", .9)
    y, top = head(r, "skull", "plate2", "plate", 1.06)
    eyes(r, y=y - .01, z=.58, x=.2, s=.86, rim="edge")
    mouth(r, "guard", y, .26, .84, b="plate")
    r.cyl("red", .15, .1, (.47, .05, .56), (0, 90, 0), n=12, bevel=.025, mir=True)
    antenna(r, -.42, .1, .8, .72, tip="glow")
    shoulder(r, "roof", "red", "plate", mark="08", s=1.12)
    r.scuff("plate", .34, .12, (.6, -.758, .16), (0, 12, 0), seed=6)
    fore(r, "mitt", "red", "redhi", hand="dark", knuckle="steel", s=1.2, fist=1.0)
    k = 1.12 * 1.2
    r.scuff("redhi", .3, .2, (.36, -.6 * k - .008, -.6), seed=4)
    r.scuff("plate", .36, .16, (-.1, -.6 * k - .008, -.94), seed=9)
    for z in (-.5, -1.06):
        bar(r, "redhi", 1.0 * k, .05, (.1, -.6 * k, z), bevel=.012)
    legs(r, "plate", "box", b="plate2", window="glow2", win=(.1, .1))
    r.joint("Shin")
    bar(r, "glow2", .24, .1, (0, -.56, .0), (6, 0, 0))
    r.joint("Thigh")
    r.scuff("rust", .4, .4, (.1, -.49, -.46), (-2, 0, 0), seed=11)
    return r
