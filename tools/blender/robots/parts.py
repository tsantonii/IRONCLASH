"""
Interchangeable mechanical components, shared by every robot. Each takes the Robot and a few sizes, so the
same part looks different on a light, middle or heavy body. Armour that makes a robot itself lives in its own file.
Slots every robot must define: dark, steel, chrome, trim, plate, plate2, edge, glow.
"""


def torso_frame(r, w=1.0, d=1.0):
    """Waist, abdomen, chest mass, collar and neck base."""
    r.joint("Torso")
    r.bellows("dark", .5 * w, -.02, .34, 3, .8)
    r.loft("dark", [(.3, 1.08 * w, .8 * d), (.62, 1.3 * w, .96 * d), (.82, 1.5 * w, 1.0 * d)], corner=.5, n=2, bevel=.03)
    for s in (0, 1):  # ribs of the abdomen
        r.box("steel", (.3 * w, .12, .13), (.4 * w, -.47 * d - .03 * s, .44 + .19 * s), (0, 0, 18), bevel=.025, mir=True)
    r.piston((.5 * w, .26 * d, .02), (.66 * w, .34 * d, .85), .07, mir=True)
    r.loft("dark", [(.72, 1.5 * w, 1.0 * d), (1.05, 2.12 * w, 1.24 * d), (1.55, 2.18 * w, 1.2 * d), (1.8, 1.5 * w, .92 * d)], corner=.5, n=2, bevel=.05)
    r.cyl("dark", .4, .3, (0, 0, 1.82), n=14, bevel=.04)
    r.ring("steel", .42, .07, (0, 0, 1.86), n=14, m=5)
    r.tube("steel", [(.3, .32, 1.95), (.5, .5 * d, 1.75), (.55, .62 * d, 1.3)], .055, n=6, steps=3, mir=True)


def back_unit(r, w=1.0, d=1.0, slot="plate"):
    """Power pack with two exhausts and cooling fins."""
    r.joint("Torso")
    r.loft(slot, [(.8, .95 * w, .3), (1.0, 1.15 * w, .42), (1.55, 1.15 * w, .42), (1.72, .85 * w, .26)], (0, .66 * d, 0), corner=.4, n=2, bevel=.035)
    for i in range(3):
        r.box("dark", (.62 * w, .06, .07), (0, .66 * d + .22, 1.06 + .17 * i), bevel=.012)
    r.cyl("dark", .1, .42, (.42 * w, .72 * d, 1.75), (-14, 0, 0), n=8, bevel=.015, mir=True)
    r.cyl("chrome", .115, .07, (.42 * w, .775 * d, 1.96), (-14, 0, 0), n=8, bevel=.012, mir=True)


def hips_frame(r, w=1.0, d=1.0, belt="plate", cod="plate"):
    r.joint("Hips")
    r.loft("dark", [(-.34, .5 * w, .5 * d), (-.1, 1.05 * w, .78 * d), (.16, 1.2 * w, .84 * d), (.3, 1.1 * w, .8 * d)], corner=.45, n=2, bevel=.04)
    r.loft(belt, [(.1, 1.34 * w, .96 * d), (.16, 1.4 * w, 1.02 * d), (.32, 1.4 * w, 1.02 * d), (.37, 1.32 * w, .95 * d)], corner=.5, n=2, bevel=.02)
    r.poly(cod, [(-.24, .12), (.24, .12), (.17, -.36), (.08, -.5), (-.08, -.5), (-.17, -.36)], .16, (0, -.47 * d, 0), (7, 0, 0), bevel=.03, tip=.86)
    r.loft(cod, [(-.32, .34, .1), (.1, .62 * w, .14)], (0, .46 * d, 0), corner=.3, n=2, bevel=.025)
    r.bolt((.52 * w, -.52 * d, .24), mir=True, r=.05)


def upper_arm(r, w=1.0, plate="plate"):
    """Shoulder ball, arm core, bicep plate and elbow."""
    r.joint("UpperArm")
    r.ball("dark", .36 * w, (0, 0, 0), u=12, v=7)
    r.loft("dark", [(-.86, .4 * w, .42 * w), (-.55, .5 * w, .52 * w), (-.2, .44 * w, .46 * w)], corner=.6, n=3, bevel=.02)
    r.loft(plate, [(-.78, .2 * w, .44 * w), (-.6, .26 * w, .52 * w), (-.3, .24 * w, .5 * w)], (.21 * w, 0, 0), corner=.4, n=2, bevel=.025)
    r.piston((-.1 * w, .27 * w, -.25), (-.06 * w, .27 * w, -.88), .055)
    r.box("steel", (.2 * w, .08, .3), (0, -.27 * w, -.52), bevel=.025)
    r.hinge(.2 * w, .46 * w, (0, 0, -.95))


def fist(r, s=1.0, z=-.98, slot="dark", knuckle="steel", x=0):
    """A closed hand that hits with its knuckles (down the forearm). s scales it."""
    r.joint("Forearm")
    r.box(slot, (.5 * s, .62 * s, .4 * s), (x + .02 * s, 0, z), bevel=.05 * s)
    for i in range(4):
        y = (-.24 + .16 * i) * s
        dz = (.02, 0, .012, .04)[i] * s
        r.box(slot, (.54 * s, .148 * s, .2 * s), (x + .01 * s, y, z - .27 * s + dz), bevel=.035 * s)
        r.box(knuckle, (.2 * s, .12 * s, .06 * s), (x + .1 * s, y, z - .38 * s + dz), bevel=.02 * s)
        r.box(slot, (.15 * s, .14 * s, .34 * s), (x - .29 * s, y, z - .13 * s + dz), bevel=.03 * s)
    r.box(slot, (.4 * s, .15 * s, .17 * s), (x - .1 * s, -.38 * s, z - .06 * s), (0, 18, 0), bevel=.035 * s)
    r.box(knuckle, (.17 * s, .13 * s, .15 * s), (x - .3 * s, -.37 * s, z - .15 * s), (0, 18, 0), bevel=.03 * s)


def forearm_frame(r, w=1.0):
    r.joint("Forearm")
    r.ball("dark", .23 * w, (0, .02, 0), u=10, v=6)
    r.loft("dark", [(-.85, .52 * w, .54 * w), (-.2, .4 * w, .42 * w), (-.05, .3 * w, .32 * w)], corner=.5, n=2, bevel=.025)


def thigh_frame(r, w=1.0, d=1.0):
    r.joint("Thigh")
    r.ball("dark", .33 * w, (0, 0, -.02), u=12, v=7)
    r.loft("dark", [(-1.0, .42 * w, .5 * d), (-.6, .54 * w, .62 * d), (-.12, .56 * w, .62 * d)], corner=.5, n=2, bevel=.03)
    r.piston((-.05 * w, .34 * d, -.2), (-.02 * w, .3 * d, -1.0), .065)
    r.hinge(.21 * w, .5 * w, (0, 0, -1.1))


def shin_frame(r, w=1.0, d=1.0):
    r.joint("Shin")
    r.loft("dark", [(-1.0, .42 * w, .48 * d), (-.5, .52 * w, .6 * d), (-.08, .38 * w, .42 * d)], corner=.5, n=2, bevel=.03)
    r.piston((.0, .34 * d, -.22), (.0, .32 * d, -.98), .06)
    r.cyl("dark", .15, .56 * w, (0, .04, -1.0), (0, 90, 0), n=10, bevel=.02)


def boot(r, w=1.0, l=1.0, slot="plate", sole="dark", toe="plate2"):
    """Foot; the sole is at -1.2, on the ground."""
    r.joint("Shin")
    r.loft(sole, [(-1.2, .74 * w, 1.12 * l), (-1.1, .76 * w, 1.14 * l), (-1.04, .7 * w, 1.06 * l)], (0, -.14 * l, 0), corner=.3, n=2, bevel=.02)
    r.loft(slot, [(-1.07, .68 * w, .66 * l, 0, .04), (-.88, .6 * w, .5 * l, 0, .08)], corner=.35, n=2, bevel=.03)
    r.box(toe, (.66 * w, .5 * l, .24), (0, -.44 * l, -.98), bevel=.035, taper=(.78, .5), shift=(0, .1 * l))
    r.box("dark", (.03, .3 * l, .03), (.15 * w, -.4 * l, -.855), (24, 0, 0), bevel=0, mir=True)
    r.box(sole, (.36 * w, .2, .26), (0, .43 * l, -1.05), bevel=.03, taper=(.8, .7))


def pauldron(r, size=(1.2, 1.2, .7), loc=(.2, 0, .12), slot="plate", rim="edge", under="dark", tilt=12):
    """The big angular shoulder: a roofed box over a dark underside, with a rim along its lower edge."""
    r.joint("UpperArm")
    w, d, h = size
    rot = (0, tilt, 0)
    r.loft(under, [(-.42 * h, w * .86, d * .86), (.1 * h, w * .8, d * .8)], loc, rot, corner=.3, n=2, bevel=.02)
    r.loft(slot, [(-.34 * h, w * 1.0, d * 1.0), (.22 * h, w * .96, d * .92), (.52 * h, w * .62, d * .56, -.05 * w, 0)], loc, rot, corner=.36, n=2, bevel=.04)
    r.loft(rim, [(-.42 * h, w * .98, d * .98), (-.38 * h, w * 1.05, d * 1.05), (-.25 * h, w * 1.05, d * 1.05), (-.2 * h, w * .99, d * .98)], loc, rot, corner=.36, n=2, bevel=.015)
