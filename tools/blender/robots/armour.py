"""
The component library: heads, chests, shoulders, gauntlets, legs and accessories, in several styles each, that fit
every body framework. A robot (roster/*.py) picks some, gives them paint slots and sizes, and adds what is only its own.
To change a robot's look, swap a style or a slot; to add a style, add a branch here and every robot can use it.

Sizes come from the framework (r.f), so the same call is slim on Light and massive on Titan. See kit.py for axes.
"""
import math
from types import SimpleNamespace as NS
from kit import Robot
import parts

# chest w/d, hips w/d, upper arm, forearm, thigh w/d, shin w/d, boot w/l, fist
_KEYS = "tw td hw hd aw fw lw ld sw sd bw bl fs".split()
FRAMES = {n: NS(**dict(zip(_KEYS, v))) for n, v in {
    "Light": (.8, .82, .8, .82, .8, .84, .9, .92, .82, .86, .78, .94, .9),
    "Athletic": (.88, .88, .86, .88, .9, .94, .98, 1.0, .92, .94, .9, 1.0, 1.0),
    "Standard": (1, 1, 1, 1, 1, 1, 1.1, 1.06, 1, 1, 1.1, 1.05, 1.14),
    "Heavy": (1.13, 1.08, 1.13, 1.08, 1.12, 1.12, 1.18, 1.12, 1.12, 1.1, 1.2, 1.12, 1.36),
    "Titan": (1.24, 1.16, 1.24, 1.14, 1.2, 1.2, 1.24, 1.16, 1.22, 1.16, 1.32, 1.18, 1.56)}.items()}


def body(name, frame, paint, glow=(255, 255, 255), glow2=None, glow3=None, grime=.18, finish=None, belt="plate", cod="plate", back="plate"):
    """A robot with its whole mechanical frame in place: joints, pistons, waist, hips, limbs."""
    r = Robot(name, frame, paint, glow, glow2, grime, glow3, finish)
    f = r.f = FRAMES[frame]
    parts.torso_frame(r, f.tw, f.td)
    if back:
        parts.back_unit(r, f.tw * .95, f.td, back)
    parts.hips_frame(r, f.hw, f.hd, belt, cod)
    parts.upper_arm(r, f.aw)
    parts.forearm_frame(r, f.fw)
    parts.thigh_frame(r, f.lw, f.ld)
    parts.shin_frame(r, f.sw, f.sd)
    return r


# ---------------------------------------------------------------- small details
def bar(r, slot, w, h, loc, rot=(0, 0, 0), t=.05, **kw):
    """A flat strip facing the front."""
    r.box(slot, (w, t, h), loc, rot, bevel=kw.pop("bevel", 0 if slot.startswith("glow") else .015), **kw)


def lamp(r, rim, glow, R, loc, rot=(90, 0, 0), t=.08, n=14, **kw):
    """A light in a rim; faces the front unless turned."""
    r.cyl(rim, R * 1.32, t, loc, rot, n=n, bevel=.02, **kw)
    a = math.radians(rot[0]), math.radians(rot[1])
    out = (math.sin(a[1]) * math.cos(a[0]), -math.sin(a[0]), math.cos(a[0]) * math.cos(a[1])) if rot[0] in (90, 0) else (0, -math.sin(a[0]), math.cos(a[0]))
    r.cyl(glow, R, t, tuple(c + o * t * .45 for c, o in zip(loc, out)), rot, n=n, bevel=.012, **kw)


def spike(r, slot, loc, rot, l, R, n=5, base=None, **kw):
    """A cone from loc along the turned +Z."""
    from kit import rad
    from mathutils import Vector
    turn = rad(rot)
    r.cyl(slot, R, l, tuple(Vector(loc) + turn @ Vector((0, 0, l / 2))), rot, n=n, bevel=0, r2=R * .06, **kw)
    if base:
        r.cyl(base, R * 1.35, .07, loc, rot, n=8, bevel=.015, **kw)


def blade(r, slot, loc, rot, l, w, t=.06, bend=0, tip=.12, belly=1.15, bevel=.012, **kw):
    """A flat tapering blade (feather, horn, claw, fin) along the turned +Z, bending toward +Y."""
    r.loft(slot, [(0, t, w * .8), (l * .35, t * 1.05, w * belly * .87, 0, bend * .12), (l * .7, t * .8, w * .66, 0, bend * .49), (l, t * .3, w * tip, 0, bend)],
           loc, rot, corner=.3, n=2, bevel=bevel, **kw)


def horn(r, slot, pts, R, n=7, tip=.15, steps=3, **kw):
    """A curved horn through points, thick to thin."""
    k = len(pts) - 1
    for i, (a, b) in enumerate(zip(pts, pts[1:])):
        r0, r1 = R * (1 - (1 - tip) * i / k), R * (1 - (1 - tip) * (i + 1) / k)
        from mathutils import Vector
        d = Vector(b) - Vector(a)
        e = d.to_track_quat("Z", "Y").to_euler()
        r.cyl(slot, r0, d.length * 1.06, tuple((Vector(a) + Vector(b)) / 2), tuple(math.degrees(x) for x in e), n=n, bevel=0, r2=r1, **kw)


def heart(k=1.0):
    pts = []
    for i in range(16):
        a = 2 * math.pi * i / 16
        pts.append((k * .0625 * 16 * math.sin(a) ** 3 / 2, k * (.0625 * (13 * math.cos(a) - 5 * math.cos(2 * a) - 2 * math.cos(3 * a) - math.cos(4 * a)) / 2 + .06)))
    return pts[::-1]


def star(n, R, q, turn=90):
    return [((R if i % 2 == 0 else q) * math.cos(math.radians(turn + 180 * i / n)), (R if i % 2 == 0 else q) * math.sin(math.radians(turn + 180 * i / n))) for i in range(2 * n)]


# ---------------------------------------------------------------- chest
def chest(r, style="pec", a="plate", b="plate2", trim="edge", s=1.0):
    """Chest armour. Returns the y of its front, for whatever goes on it."""
    w, d = r.f.tw * s, r.f.td * s
    r.joint("Torso")
    if style == "pec":  # one bent plate with a bib and collar guards
        r.loft(a, [(.84, 1.5 * w, .5 * d), (1.06, 2.16 * w, .66 * d), (1.52, 2.2 * w, .62 * d), (1.68, 1.7 * w, .44 * d)], (0, -.42 * d, 0), corner=.5, n=2, bevel=.045)
        r.poly(b, [(-.5 * w, .3), (.5 * w, .3), (.62 * w, .1), (.36 * w, -.12), (-.36 * w, -.12), (-.62 * w, .1)], .12, (0, -.72 * d, 1.42), (-6, 0, 0), bevel=.03, tip=.92)
        r.loft(b, [(1.62, .42 * w, .92 * d), (1.76, .3 * w, .7 * d)], (.78 * w, 0, 0), corner=.3, n=2, bevel=.035, mir=True)
        return -.79 * d
    if style == "box":  # a flat-fronted block, like the front of a lorry
        r.loft(a, [(.72, 1.5 * w, .62 * d), (.9, 2.02 * w, .86 * d), (1.56, 2.12 * w, .88 * d), (1.74, 1.78 * w, .62 * d)], (0, -.38 * d, 0), corner=.14, n=2, bevel=.04)
        r.loft("steel" if a == b else b, [(.3, 1.16 * w, .84 * d), (.46, 1.3 * w, .98 * d), (.8, 1.46 * w, 1.0 * d)], (0, -.06 * d, 0), corner=.2, n=2, bevel=.035)
        r.belly = True
        r.loft(b, [(1.66, .5 * w, 1.0 * d), (1.82, .36 * w, .76 * d)], (.76 * w, .02, 0), corner=.25, n=2, bevel=.04, mir=True)
        return -.82 * d
    if style == "cut":  # wide shoulders cut in to a narrow waist, two slanted plates
        r.loft(a, [(.84, 1.0 * w, .46 * d), (1.12, 1.9 * w, .74 * d), (1.44, 2.24 * w, .78 * d), (1.7, 1.6 * w, .48 * d)], (0, -.38 * d, 0), corner=.5, n=2, bevel=.045)
        r.poly(b, [(.04 * w, .34), (.72 * w, .38), (.98 * w, .16), (.72 * w, -.1), (.24 * w, -.26), (.04 * w, -.24)], .14, (0, -.78 * d, 1.3), (-3, 0, -5), bevel=.035, tip=.92, mir=True)
        r.loft(b, [(1.62, .44 * w, .9 * d), (1.78, .3 * w, .66 * d)], (.76 * w, 0, 0), corner=.35, n=2, bevel=.035, mir=True)
        r.poly(trim, [(-.13 * w, .4), (.13 * w, .4), (.09 * w, .3), (-.09 * w, .3)], .1, (0, -.86 * d, 1.29), bevel=.02, tip=.9)
        return -.87 * d
    if style == "vee":  # swept wings meeting in a keel
        r.loft(a, [(.86, 1.16 * w, .46 * d), (1.12, 2.04 * w, .6 * d), (1.5, 2.16 * w, .58 * d), (1.66, 1.62 * w, .42 * d)], (0, -.42 * d, 0), corner=.6, n=2, bevel=.035)
        r.poly(b, [(.05 * w, .02), (.22 * w, .3), (1.0 * w, .4), (1.06 * w, .16), (.72 * w, -.04), (.22 * w, -.3)], .13, (0, -.74 * d, 1.2), (-4, 0, -9), bevel=.028, tip=.88, mir=True)
        r.poly(trim, [(-.2 * w, .3), (.2 * w, .3), (.13 * w, -.08), (0, -.3), (-.13 * w, -.08)], .14, (0, -.83 * d, 1.16), (4, 0, 0), bevel=.03, tip=.8)
        r.loft(b, [(1.6, .4 * w, .8 * d), (1.74, .28 * w, .58 * d)], (.7 * w, .02, 0), corner=.4, n=2, bevel=.03, mir=True)
        return -.9 * d
    if style == "ridge":  # faceted like a ship's bow, for beasts and knights
        for m in (False, True):
            pts = [[(0, -.98 * d, 1.62), (.62 * w, -.74 * d, 1.7), (1.04 * w, -.28 * d, 1.62)],
                   [(0, -1.02 * d, 1.3), (.72 * w, -.8 * d, 1.34), (1.14 * w, -.28 * d, 1.32)],
                   [(0, -.86 * d, .9), (.5 * w, -.72 * d, .9), (.86 * w, -.3 * d, .94)]]
            r.panel(a, [[(x * (-1 if m else 1), y, z) for x, y, z in (row[::-1] if m else row)] for row in pts], .14, bevel=.03, out=__import__("mathutils").Vector((0, -1, 0)))
        r.loft(b, [(1.58, .6 * w, 1.1 * d), (1.8, .4 * w, .8 * d)], (.7 * w, 0, 0), corner=.3, n=2, bevel=.04, mir=True)
        return -1.02 * d
    raise ValueError(style)


def collar(r, slot, R=.62, h=.26, z=1.72, y=0, lean=1.18):
    r.joint("Torso")
    r.loft(slot, [(0, R * 1.7, R * 1.5), (h, R * 1.7 * lean, R * 1.5 * lean)], (0, y, z), corner=.6, n=3, bevel=.03)


def abs_core(r, style="lamp", glow="glow", rim="steel", s=1.0):
    """What shows between chest and belt."""
    d = r.f.td
    r.joint("Torso")
    y = (-.57 if getattr(r, "belly", False) else -.53) * d
    if style == "lamp":
        lamp(r, rim, glow, .12 * s, (0, y - .04, .72), t=.09)
    elif style == "vee":
        r.poly(rim, [(-.22, .15), (.22, .15), (.13, -.13), (0, -.21), (-.13, -.13)], .1, (0, y, .7), bevel=.02, tip=.86)
        r.poly(glow, [(-.14, .1), (.14, .1), (.08, -.07), (0, -.14), (-.08, -.07)], .05, (0, y - .06, .71), bevel=0)
    elif style == "bars":
        for i in range(3):
            bar(r, glow, (.62 - .14 * i) * s, .05, (0, y - .02 - .02 * (2 - i), .78 - .13 * i), t=.08)
    elif style == "smile":
        r.poly(glow, [(-.26, .13), (-.15, .13), (-.07, 0), (.07, 0), (.15, .13), (.26, .13), (.12, -.1), (-.12, -.1)], .08, (0, y - .03, .7), bevel=0)
    bar(r, glow, .1, .06, (.34 * r.f.tw, y + .03, .58), (0, 14, 12), mir=True)


def buckle(r, style="disc", rim="edge", glow="glow", s=1.0, z=.22):
    r.joint("Hips")
    y = -.53 * r.f.hd
    if style == "disc":
        r.cyl(rim, .27 * s, .14, (0, y - .04, z), (90, 0, 0), n=18, bevel=.03)
        r.cyl(glow, .17 * s, .06, (0, y - .12, z), (90, 0, 0), n=16, bevel=.02)
    elif style == "plate":
        r.box(rim, (.54 * s, .12, .3 * s), (0, y - .02, z), bevel=.035)
        bar(r, glow, .34 * s, .15 * s, (0, y - .09, z))
    elif style == "bar":
        bar(r, glow, .42 * s, .07, (0, y - .02, z))
    elif style == "gem":
        r.poly(rim, star(2, .3 * s, .2 * s), .14, (0, y - .04, z), bevel=.03, tip=.8)
        r.poly(glow, star(2, .17 * s, .11 * s), .06, (0, y - .12, z), bevel=0)


def skirt(r, slot, n=5, l=.72, w=.42, edge=None, spread=150, flare=16, tip=.75, y=0, z=.12):
    """Armour plates hanging from the belt."""
    r.joint("Hips")
    hw, hd = r.f.hw, .52 * r.f.hd
    for i in range(n):
        a = math.radians(-90 - spread / 2 + spread * i / (n - 1) if n > 1 else -90)
        side = math.cos(a)  # the side plates stand further out: the thigh swings up behind them
        loc = (side * hw * (.7 + .2 * side * side), math.sin(a) * hd + y, z)
        rot = (-flare, 0, math.degrees(a) + 90)
        r.poly(slot, [(-w / 2, 0), (w / 2, 0), (w / 2 * tip * 1.15, -l * .8), (0, -l), (-w / 2 * tip * 1.15, -l * .8)], .08, loc, rot, bevel=.022, tip=.94)
        if edge:
            r.poly(edge, [(-w / 2 * tip, -l * .8), (w / 2 * tip, -l * .8), (0, -l * .98)], .1, loc, rot, bevel=.012)


def tabard(r, slot, l=1.3, w=.42, edge=None, glow=None):
    """A long pointed plate or cloth in front."""
    r.joint("Hips")
    y = -.6 * r.f.hd
    r.poly(slot, [(-w / 2, .1), (w / 2, .1), (w / 2, -l * .82), (0, -l), (-w / 2, -l * .82)], .07, (0, y, 0), (-5, 0, 0), bevel=.02)
    if edge:
        for s in (-1, 1):
            r.rod(edge, (s * w / 2, y - .02, .1), (s * w / 2, y + .02 - l * .07, -l * .82), .032, n=4)
            r.rod(edge, (s * w / 2, y + .02 - l * .07, -l * .82), (0, y + .02 - l * .09, -l), .032, n=4)
    if glow:
        r.poly(glow, [(-.035, 0), (.035, 0), (.07, -l * .55), (0, -l * .75), (-.07, -l * .55)], .03, (0, y - .055, 0), (-5, 0, 0), bevel=0)


def cape(r, slot, l=3.4, w=1.7, edge=None, flare=1.35, z=1.66, folds=.09, cols=9, rows=5, x=0):
    """Hangs from the shoulders behind the back unit."""
    r.joint("Torso")
    y0 = .86 * r.f.td
    grid = []
    for i in range(rows):
        t = i / (rows - 1)
        half = w / 2 * (1 + (flare - 1) * t)
        grid.append([(x + half * (2 * j / (cols - 1) - 1), y0 + .5 * t + .28 * math.sin(t * 2.4) + folds * (.4 + t) * (1 if j % 2 else -1), z - l * t + (.12 * t if j % 2 else 0)) for j in range(cols)])
    from mathutils import Vector
    r.panel(slot, grid, .05, bevel=.012, out=Vector((0, 1, 0)))
    if edge:
        r.panel(edge, [[(a * 1.01, b + .015, c + .16) for a, b, c in grid[-1]], [(a * 1.01, b + .015, c - .02) for a, b, c in grid[-1]]], .08, bevel=.012, out=Vector((0, 1, 0)))


# ---------------------------------------------------------------- arms
def shoulder(r, style="roof", a="plate", rim="edge", s=1.0, mark=None, ink="white", tilt=12, z=0, under="dark"):
    k = r.f.aw * s
    r.joint("UpperArm")
    face = -.6 * k
    if style == "roof":
        parts.pauldron(r, (1.14 * k, 1.16 * k, .72 * k), (.2 * k, 0, .14 + z), a, rim, under, tilt)
    elif style == "blade":  # swept back and out
        r.loft(under, [(-.28 * k, .88 * k, .92 * k), (.12 * k, .84 * k, .84 * k)], (.18 * k, 0, .1 + z), (0, tilt + 3, 0), corner=.4, n=2, bevel=.02)
        r.loft(a, [(-.26 * k, 1.14 * k, 1.14 * k), (.12 * k, 1.14 * k, 1.02 * k), (.4 * k, .66 * k, .6 * k, -.14 * k, 0)], (.22 * k, 0, .12 + z), (0, tilt + 4, 0), corner=.55, n=2, bevel=.04)
        r.loft(rim, [(-.31 * k, 1.13 * k, 1.13 * k), (-.27 * k, 1.19 * k, 1.19 * k), (-.19 * k, 1.19 * k, 1.19 * k), (-.15 * k, 1.13 * k, 1.13 * k)], (.22 * k, 0, .12 + z), (0, tilt + 4, 0), corner=.55, n=2, bevel=.012)
    elif style == "dome":
        r.loft(under, [(-.34 * k, .9 * k, .9 * k), (0, .9 * k, .9 * k)], (.18 * k, 0, .12 + z), (0, tilt, 0), corner=.8, n=3, bevel=.02)
        r.ball(a, .64 * k, (.2 * k, 0, .14 + z), (1, 1, .92), (0, tilt, 0), u=16, v=10)
        r.loft(rim, [(-.2 * k, 1.28 * k, 1.28 * k), (-.12 * k, 1.36 * k, 1.36 * k), (.04 * k, 1.36 * k, 1.36 * k), (.1 * k, 1.27 * k, 1.27 * k)], (.2 * k, 0, .08 + z), (0, tilt, 0), corner=.95, n=5, bevel=.015)
        face = -.68 * k
    elif style == "slab":  # a thick flat block that juts out
        r.loft(under, [(-.34 * k, .8 * k, .84 * k), (0, .9 * k, .94 * k)], (.16 * k, 0, .1 + z), (0, tilt + 6, 0), corner=.2, n=2, bevel=.02)
        r.loft(a, [(-.16 * k, 1.16 * k, 1.16 * k), (0, 1.3 * k, 1.24 * k), (.26 * k, 1.3 * k, 1.24 * k), (.38 * k, 1.12 * k, 1.04 * k)], (.24 * k, 0, .14 + z), (0, tilt + 6, 0), corner=.16, n=2, bevel=.045)
        r.loft(rim, [(-.05 * k, 1.27 * k, 1.21 * k), (-.02 * k, 1.34 * k, 1.28 * k), (.07 * k, 1.34 * k, 1.28 * k), (.1 * k, 1.27 * k, 1.21 * k)], (.24 * k, 0, .14 + z), (0, tilt + 6, 0), corner=.16, n=2, bevel=.012)
        face = -.62 * k
    elif style == "stack":  # three overlapping plates down the arm
        for i in range(3):
            q = 1 - .12 * i
            r.loft(a if i != 1 else (rim if rim != a else a), [(-.2 * k, 1.06 * k * q, 1.14 * k * q), (.04 * k, 1.08 * k * q, 1.12 * k * q), (.22 * k, .8 * k * q, .84 * k * q)],
                   ((.24 + .1 * i) * k, 0, (.24 - .27 * i) * k + z), (0, tilt + 8 + 12 * i, 0), corner=.24, n=2, bevel=.035)
        face = -.58 * k
    elif style == "cube":  # compact block
        r.loft(a, [(-.44 * k, .74 * k, .86 * k), (-.3 * k, .86 * k, .98 * k), (.26 * k, .94 * k, 1.04 * k), (.42 * k, .7 * k, .78 * k)], (.22 * k, 0, .06 + z), (0, tilt, 0), corner=.12, n=2, bevel=.035)
        face = -.545 * k
    elif style == "mantle":  # a broad epaulette, pointed outward
        r.loft(under, [(-.3 * k, .8 * k, .84 * k), (.1 * k, .8 * k, .84 * k)], (.14 * k, 0, .1 + z), corner=.5, n=2, bevel=.02)
        r.loft(rim, [(-.04 * k, 1.44 * k, 1.34 * k), (.08 * k, 1.54 * k, 1.42 * k), (.16 * k, 1.48 * k, 1.36 * k)], (.3 * k, 0, .2 + z), (0, tilt + 6, 0), corner=.62, n=3, bevel=.02)
        r.loft(a, [(.1 * k, 1.34 * k, 1.24 * k), (.26 * k, 1.12 * k, 1.04 * k), (.4 * k, .66 * k, .62 * k)], (.26 * k, 0, .2 + z), (0, tilt + 6, 0), corner=.62, n=3, bevel=.035)
        face = -.68 * k
    else:
        raise ValueError(style)
    if mark:
        r.mark(ink, mark, .24 * k, (.14 * k, face - (.012 if style != "roof" else .006), .1 + z), (0 if style in ("roof", "slab") else -5, tilt, 0))
    return face


def fore(r, style="box", a="plate", b="plate2", rim="edge", glow="glow", s=1.0, hand="dark", knuckle="steel", fist=1.0):
    """Forearm armour and hand. The knuckles are the bottom (-Z)."""
    k = r.f.fw * s
    f = r.f.fs * fist
    r.joint("Forearm")
    if style == "box":
        r.loft(a, [(-.84, .8 * k, .86 * k), (-.76, .86 * k, .92 * k), (-.26, .78 * k, .82 * k), (-.14, .6 * k, .64 * k)], (.05, 0, 0), corner=.22, n=2, bevel=.045)
        r.box(b, (.1, .6 * k, .5), (.05 + .42 * k, 0, -.5), (0, 3, 0), bevel=.035)
        r.loft(rim, [(-.87, .84 * k, .9 * k), (-.84, .9 * k, .96 * k), (-.78, .9 * k, .96 * k), (-.75, .84 * k, .9 * k)], (.05, 0, 0), corner=.22, n=2, bevel=.012)
        parts.fist(r, f, -1.0, hand, knuckle, .03)
    elif style == "slim":
        r.loft(a, [(-.84, .62 * k, .74 * k), (-.72, .74 * k, .84 * k), (-.3, .65 * k, .72 * k), (-.12, .46 * k, .5 * k)], (.02, 0, 0), corner=.4, n=2, bevel=.035)
        r.loft(b, [(-.8, .1, .4 * k), (-.5, .14, .6 * k), (-.1, .08, .34 * k)], (.36 * k, 0, 0), (0, 3, 0), corner=.5, n=2, bevel=.03)
        parts.fist(r, f, -.98, hand, knuckle)
    elif style == "power":  # a gauntlet bigger than the head
        r.loft(a, [(-.98, .97 * k, 1.0 * k), (-.84, 1.03 * k, 1.07 * k), (-.34, .94 * k, .95 * k), (-.1, .62 * k, .64 * k)], (.07, 0, 0), corner=.28, n=2, bevel=.055)
        r.loft(rim, [(-.36, 1.0 * k, 1.02 * k), (-.3, 1.05 * k, 1.07 * k), (-.2, .92 * k, .94 * k), (-.17, .84 * k, .86 * k)], (.07, 0, 0), corner=.28, n=2, bevel=.02)
        r.box(b, (.14, .7 * k, .56), (.07 + .5 * k, 0, -.64), (0, 4, 0), bevel=.045)
        parts.fist(r, f * 1.06, -1.02, hand, knuckle, .07)
    elif style == "barrel":  # a drum with bands
        r.cyl(a, .5 * k, .56, (.04, 0, -.56), n=18, bevel=.05)
        r.cyl("dark", .4 * k, .8, (.04, 0, -.52), n=14, bevel=.03)
        for z in (-.8, -.36):
            r.cyl(rim, .56 * k, .13, (.04, 0, z), n=26, bevel=.025)
        parts.fist(r, f, -1.04, hand, knuckle, .04)
    elif style == "cuff":  # a flared bracer with bright rims
        r.loft(a, [(-.86, .96 * k, .98 * k), (-.7, .92 * k, .94 * k), (-.24, .7 * k, .74 * k), (-.12, .56 * k, .58 * k)], (.04, 0, 0), corner=.7, n=3, bevel=.03)
        for z, q in ((-.72, 1.0), (-.46, .88)):
            r.loft(rim, [(z - .06, .98 * k * q, 1.0 * k * q), (z, 1.03 * k * q, 1.05 * k * q), (z + .05, .98 * k * q, 1.0 * k * q)], (.04, 0, 0), corner=.7, n=3, bevel=.012)
        parts.fist(r, f, -1.02, hand, knuckle, .04)
    elif style == "mitt":  # an open-ended box glove round a fist
        r.loft(a, [(-1.18, 1.0 * k, 1.12 * k), (-1.08, 1.08 * k, 1.2 * k), (-.42, 1.08 * k, 1.18 * k), (-.24, .8 * k, .86 * k)], (.1, 0, 0), corner=.14, n=2, bevel=.06)
        r.box(b, (.1, .8 * k, .5), (.1 + .55 * k, 0, -.76), bevel=.04)
        parts.fist(r, f * 1.05, -1.1, hand, knuckle, .06)
    elif style == "hammer":  # a solid block for a hand
        r.loft("dark", [(-.72, .66 * k, .7 * k), (-.2, .5 * k, .54 * k)], corner=.4, n=2, bevel=.03)
        r.loft(rim, [(-.74, .84 * k, .9 * k), (-.66, .9 * k, .96 * k), (-.54, .8 * k, .86 * k)], (.06, 0, 0), corner=.2, n=2, bevel=.025)
        r.loft(a, [(-1.62, .98 * k, 1.06 * k), (-1.54, 1.1 * k, 1.18 * k), (-.8, 1.1 * k, 1.18 * k), (-.7, .96 * k, 1.04 * k)], (.08, 0, 0), corner=.12, n=2, bevel=.06)
    elif style == "ball":  # a wrecking ball in a cuff
        r.loft(a, [(-.8, 1.0 * k, 1.0 * k), (-.62, 1.04 * k, 1.04 * k), (-.24, .74 * k, .74 * k), (-.12, .56 * k, .56 * k)], (.04, 0, 0), corner=.96, n=5, bevel=.02)
        for z, q, c in ((-.86, 1.08, rim), (-.74, 1.12, b)):
            r.cyl(c, .5 * k * q, .13, (.04, 0, z), n=20, bevel=.03)
        r.ball(hand, .5 * k, (.04, 0, -1.02), u=16, v=10)
    else:
        raise ValueError(style)
    return k


def claws(r, slot, l=.8, w=.1, n=3, x=.1, z=-1.2, spread=.17, t=.05, bend=.28, base=None, tilt=0, splay=5):
    """Long blades over the knuckles."""
    r.joint("Forearm")
    for i in range(n):
        q = i - (n - 1) / 2
        blade(r, slot, (x, q * spread, z), (180 + q * splay, tilt, 0), l * (1 - .07 * abs(q)), w, t, bend=0, tip=.08, bevel=.008)
        if base:
            r.box(base, (.17, spread * .8, .34), (x, q * spread, z + .1), bevel=.03)


def shield(r, side, outline, slot, rim, glow=None, hub="disc", x=.62, z=-.55, thick=.12, s=1.0, turn=0):
    """On one forearm (side "L" or "R"), facing outward. outline: (across, up) points."""
    r.joint("Forearm" + side)
    k = r.f.fw
    x = x * k
    at, rot = (x, 0, z), (0, turn, 90)
    out = [(p * s, q * s) for p, q in outline]
    r.poly(rim, [(p * 1.0, q * 1.0) for p, q in out], thick, at, rot, bevel=.03, tip=.95)
    r.poly(slot, [(p * .84, q * .86) for p, q in out], thick * 1.5, (x + .02, 0, z), rot, bevel=.03, tip=.86)
    r.box("steel", (.3, .3, .3), (x - .15, 0, z), bevel=.03)
    if glow and hub == "disc":
        r.cyl(rim, .3 * s, .08, (x + thick * .8, 0, z), (0, 90 + turn, 0), n=18, bevel=.025)
        r.cyl(glow, .21 * s, .08, (x + thick * .8 + .03, 0, z), (0, 90 + turn, 0), n=16, bevel=.015)
    elif glow:
        r.poly(glow, [(p * .1, q * .62) for p, q in out], .04, (x + thick * .86, 0, z), rot, bevel=0)


ROUND = [(math.cos(2 * math.pi * i / 14), math.sin(2 * math.pi * i / 14)) for i in range(14)]
KITE = [(-.42, .95), (.42, .95), (.62, .55), (.52, -.35), (0, -1.15), (-.52, -.35), (-.62, .55)]
HEX = [(-.4, 1.0), (.4, 1.0), (.62, .6), (.62, -.6), (.4, -1.0), (-.4, -1.0), (-.62, -.6), (-.62, .6)]
DOOR = [(-.72, .95), (.72, .95), (.72, -.95), (-.72, -.95)]


# ---------------------------------------------------------------- legs
def legs(r, thigh="plate", shin="box", a="plate", b="plate2", rim="edge", knee="plate2", foot=None, toe=None, window=None, win=(.26, .34), wrim="dark", sole="dark"):
    """Armour for both legs. window: a glow slot for a panel on the shin."""
    f = r.f
    w, d = f.lw / 1.1, f.ld / 1.06
    r.joint("Thigh")
    if thigh == "plate":
        r.loft(a, [(-.94, .58 * w, .3 * d), (-.72, .74 * w, .38 * d), (-.16, .74 * w, .36 * d), (-.02, .56 * w, .24 * d)], (.04, -.26 * d, 0), corner=.4, n=2, bevel=.04)
        r.loft(b, [(-.78, .13, .52 * d), (-.18, .15, .6 * d)], (.41 * w, 0, 0), corner=.3, n=2, bevel=.03)
    elif thigh == "block":
        r.loft(a, [(-.98, .76 * w, .84 * d), (-.9, .86 * w, .94 * d), (-.22, .88 * w, .96 * d), (-.04, .66 * w, .74 * d)], (.04, -.02, 0), corner=.12, n=2, bevel=.035)
        r.box(b, (.08, .5 * d, .44), (.04 + .44 * w, -.02, -.55), bevel=.03)
    elif thigh == "leaf":
        r.poly(a, [(-.24 * w, .42), (.22 * w, .46), (.36 * w, .2), (.24 * w, -.3), (.05 * w, -.48), (-.15 * w, -.26), (-.31 * w, .1)], .16, (.03, -.34 * d, -.42), (-3, 0, 6), bevel=.035, tip=.84)
        r.loft(b, [(-.74, .09, .34 * d), (-.42, .12, .5 * d), (-.12, .1, .44 * d)], (.34 * w, .02, 0), (0, -3, 0), corner=.5, n=2, bevel=.025)
    w, d = f.sw, f.sd
    r.joint("Shin")
    front = -.46 * d
    if shin == "box":
        r.loft(a, [(-.98, .84 * w, .82 * d), (-.86, .88 * w, .86 * d), (-.3, .72 * w, .72 * d), (-.14, .54 * w, .54 * d)], corner=.34, n=2, bevel=.045)
        r.box(b, (.09, .5 * d, .5), (.43 * w, .02, -.6), (0, -5, 0), bevel=.03)
        front = -.43 * d
    elif shin == "block":  # a broad square boot-leg
        r.loft(a, [(-1.02, 1.0 * w, 1.02 * d), (-.94, 1.06 * w, 1.08 * d), (-.26, .94 * w, .98 * d), (-.1, .7 * w, .72 * d)], (.03, 0, 0), corner=.12, n=2, bevel=.04)
        r.box(b, (.1, .56 * d, .56), (.03 + .53 * w, .02, -.6), (0, -5, 0), bevel=.035)
        front = -.525 * d
    elif shin == "slim":
        r.loft(a, [(-.96, .6 * w, .62 * d), (-.76, .67 * w, .7 * d), (-.36, .68 * w, .72 * d), (-.12, .48 * w, .52 * d)], (0, .02, 0), corner=.5, n=2, bevel=.035)
        r.loft(b, [(-.8, .07, .34 * d), (-.3, .12, .52 * d), (.06, .05, .24 * d, 0, .12)], (.37 * w, .06, 0), corner=.5, n=2, bevel=.022)
        front = -.34 * d
    elif shin == "bell":  # flares to a rimmed foot
        r.loft(a, [(-.9, .78 * w, .78 * d), (-.8, .82 * w, .82 * d), (-.32, .68 * w, .7 * d), (-.14, .52 * w, .54 * d)], corner=.32, n=2, bevel=.05)
        r.loft(rim, [(-1.0, .84 * w, .9 * d), (-.92, .92 * w, .98 * d), (-.8, .92 * w, .98 * d), (-.74, .84 * w, .88 * d)], (0, -.02, 0), corner=.4, n=2, bevel=.03)
        r.box(b, (.09, .5 * d, .44), (.41 * w, .02, -.5), (0, -7, 0), bevel=.03)
        front = -.4 * d
    elif shin == "greave":  # a pointed plate from ankle to over the knee
        r.loft(a, [(-.98, .74 * w, .74 * d), (-.8, .82 * w, .82 * d), (-.36, .76 * w, .78 * d), (-.12, .52 * w, .54 * d)], corner=.5, n=2, bevel=.045)
        r.poly(b, [(-.2 * w, .3), (0, .46), (.2 * w, .3), (.27 * w, -.1), (.12 * w, -.5), (-.12 * w, -.5), (-.27 * w, -.1)], .14, (0, -.4 * d, -.4), (-4, 0, 0), bevel=.035, tip=.8)
        front = -.5 * d
    if knee and shin != "greave":
        r.box(knee, (.46 * w, .26 * d, .36), (0, -.36 * d, -.06), (6, 0, 0), bevel=.05, taper=(.8, .7))
    elif knee:
        r.poly(knee, [(-.2 * w, .06), (0, .26), (.2 * w, .06), (.14 * w, -.16), (-.14 * w, -.16)], .16, (0, -.36 * d, .02), (6, 0, 0), bevel=.03, tip=.75)
    if window:
        r.box(wrim, (win[0] * w + .12, .1, win[1] + .12), (0, front - .0, -.58), (-5, 0, 0), bevel=.03)
        bar(r, window, win[0] * w, win[1], (0, front - .05, -.58), (-5, 0, 0))
    parts.boot(r, f.bw, f.bl, foot or a, sole, toe or b)
    return front


def toes(r, slot, l=.34, n=4):
    """Beast claws on the feet."""
    r.joint("Shin")
    for i in range(n):
        x = (i - (n - 1) / 2) * .62 * r.f.bw / n
        r.box(slot, (.5 * r.f.bw / n, l, .17), (x, -.66 * r.f.bl - l * .2, -1.09), bevel=.03, taper=(.7, .55), shift=(0, .06))


# ---------------------------------------------------------------- heads
def neck(r, R=.26):
    r.joint("Head")
    r.cyl("dark", R, .32, (0, .02, .06), n=12, bevel=.03)


def eyes(r, style="round", glow="glow", y=-.44, z=.6, x=.2, s=1.0, rim="edge", back="dark"):
    r.joint("Head")
    if style == "round":
        r.cyl(back, .17 * s, .1, (x, y + .02, z), (90, 0, 0), n=16, bevel=.02, mir=True)
        r.ring(rim, .165 * s, .032 * s, (x, y - .03, z), (90, 0, 0), n=16, m=5, mir=True)
        r.cyl(glow, .125 * s, .06, (x, y - .04, z), (90, 0, 0), n=16, bevel=.015, mir=True)
    elif style == "angry":
        r.poly(back, [(.03 * s, .03 * s), (.1 * s, .15 * s), (.33 * s, .2 * s), (.35 * s, .06 * s), (.2 * s, -.06 * s), (.07 * s, -.06 * s)], .08, (0, y, z), (0, 0, 8), bevel=.012, mir=True)
        r.poly(glow, [(.085 * s, .035 * s), (.13 * s, .1 * s), (.29 * s, .15 * s), (.3 * s, .07 * s), (.19 * s, -.015 * s), (.11 * s, -.02 * s)], .05, (0, y - .05, z), (0, 0, 8), bevel=0, mir=True)
    elif style == "visor":
        r.box(back, (.74 * s, .1, .21 * s), (0, y + .02, z), bevel=.03)
        r.box(glow, (.6 * s, .05, .1 * s), (0, y - .035, z), bevel=0)
    elif style == "slots":
        r.box(back, (.3 * s, .08, .15 * s), (x, y + .01, z), (0, -6, 0), bevel=.02, mir=True)
        r.box(glow, (.22 * s, .05, .08 * s), (x, y - .03, z), (0, -6, 0), bevel=0, mir=True)


def mouth(r, style="grille", y=-.44, z=.28, s=1.0, slot="dark", glow="glow", b="plate2"):
    r.joint("Head")
    if style == "grille":
        r.box(slot, (.46 * s, .06, .13 * s), (0, y, z), bevel=.02)
        r.box("chrome", (.36 * s, .05, .035), (0, y - .02, z), bevel=.01)
    elif style == "teeth":  # upright slits, a knight's or a digger's
        r.box(b, (.6 * s, .14, .32 * s), (0, y + .02, z), bevel=.035)
        for i in range(4):
            r.box(slot, (.055 * s, .04, .22 * s), ((i - 1.5) * .13 * s, y - .055, z), bevel=0)
    elif style == "guard":  # a pointed chin plate
        r.poly(b, [(-.3 * s, .16 * s), (-.1 * s, .1 * s), (.1 * s, .1 * s), (.3 * s, .16 * s), (.26 * s, -.12 * s), (.12 * s, -.24 * s), (-.12 * s, -.24 * s), (-.26 * s, -.12 * s)], .16, (0, y + .02, z), (4, 0, 0), bevel=.03, tip=.84)
        r.box(slot, (.26 * s, .03, .04), (0, y - .07, z - .02), bevel=0)


def head(r, style="cube", a="plate", b="plate2", s=1.0):
    """The bare head; give it eyes(), mouth() and something on top. Returns (front y, top z)."""
    neck(r, .26 * s)
    if style == "cube":
        r.loft(a, [(.14, .84 * s, .84 * s), (.24, .96 * s, .95 * s), (.14 + .8 * s, .96 * s, .95 * s), (.14 + .92 * s, .82 * s, .82 * s)], corner=.22, n=2, bevel=.05)
        r.box(b, (.1, .3 * s, .4 * s), (.5 * s, .02, .56), bevel=.035, mir=True)
        return -.475 * s, .14 + .92 * s
    if style == "skull":  # rounded, narrow jaw
        r.loft(a, [(.1, .46 * s, .52 * s, 0, -.06), (.28, .72 * s, .76 * s, 0, -.02), (.1 + .54 * s, .84 * s, .86 * s), (.1 + .8 * s, .72 * s, .76 * s, 0, .02), (.1 + .9 * s, .42 * s, .48 * s, 0, .04)], corner=.6, n=3, bevel=.02)
        r.cyl(b, .13 * s, .1, (.42 * s, .05, .54), (0, 90, 0), n=10, bevel=.02, mir=True)
        return -.42 * s, .1 + .9 * s
    if style == "helm":  # helmet with cheek guards round a dark face
        r.loft("dark", [(.12, .56 * s, .6 * s), (.3, .72 * s, .74 * s), (.1 + .7 * s, .74 * s, .76 * s)], (0, -.02, 0), corner=.35, n=2, bevel=.03)
        r.loft(a, [(.1 + .56 * s, .88 * s, .92 * s), (.1 + .74 * s, .86 * s, .9 * s), (.1 + .92 * s, .56 * s, .62 * s, 0, .04)], corner=.5, n=3, bevel=.03)
        r.loft(a, [(.22, .72 * s, .3), (.1 + .6 * s, .88 * s, .4)], (0, .22 * s, 0), corner=.4, n=2, bevel=.03)
        r.poly(b, [(-.24 * s, .3 * s), (.2 * s, .3 * s), (.06 * s, -.26 * s), (-.12 * s, -.26 * s)], .1, (.42 * s, -.12 * s, .42), (0, 0, 90), bevel=.025, mir=True)
        return -.4 * s, .1 + .92 * s
    if style == "block":  # square, flat-topped, brow ledge
        r.loft(a, [(.12, .72 * s, .74 * s), (.22, .82 * s, .84 * s), (.12 + .76 * s, .84 * s, .86 * s), (.12 + .88 * s, .7 * s, .72 * s)], corner=.16, n=2, bevel=.045)
        r.box(b, (.9 * s, .24, .13), (0, -.38 * s, .12 + .72 * s), bevel=.03)
        r.box(b, (.09, .32 * s, .34 * s), (.44 * s, 0, .5), bevel=.03, mir=True)
        return -.42 * s, .12 + .88 * s
    if style == "beast":  # brow and snout
        r.loft(a, [(.12, .56 * s, .6 * s), (.3, .8 * s, .8 * s), (.1 + .66 * s, .86 * s, .86 * s), (.1 + .86 * s, .56 * s, .6 * s, 0, .06)], (0, .04, 0), corner=.4, n=2, bevel=.04)
        r.loft(a, [(0, .62 * s, .4 * s), (.3 * s, .5 * s, .34 * s, 0, -.02), (.5 * s, .36 * s, .24 * s, 0, -.04)], (0, -.3 * s, .42 * s + .06), (90, 0, 0), corner=.3, n=2, bevel=.035)
        r.loft(b, [(0, .5 * s, .14 * s), (.42 * s, .34 * s, .1 * s)], (0, -.28 * s, .2 * s), (84, 0, 0), corner=.3, n=2, bevel=.025)
        return -.42 * s, .1 + .86 * s
    raise ValueError(style)


# ---------------------------------------------------------------- on the head
def antenna(r, x=-.44, y=.1, z=.8, h=.6, slot="steel", tip="white", lean=-.05, R=.065):
    r.joint("Head")
    r.rod("dark", (x, y, z - .04), (x + lean * .3, y, z + .16), .055, n=8)
    r.rod(slot, (x, y, z), (x + lean, y + .03, z + h), .028, n=6)
    r.ball(tip, R, (x + lean, y + .03, z + h + R * .6), u=10, v=6)


def crown(r, slot, z=1.0, R=.42, n=7, h=.32, tip=None, band=None):
    r.joint("Head")
    r.cyl(slot, R, .16, (0, 0, z + .04), n=max(12, n), bevel=.02)
    if band:
        r.cyl(band, R * 1.05, .06, (0, 0, z), n=max(12, n), bevel=.015)
    for i in range(n):
        a = -math.pi / 2 + 2 * math.pi * i / n
        c, q = math.cos(a), math.sin(a)
        r.poly(slot, [(-.12, 0), (.12, 0), (.05, h * .6), (0, h), (-.05, h * .6)], .07, (c * R * .92, q * R * .92, z + .1), (-8, 0, math.degrees(a) + 90), bevel=.012)
        if tip:
            r.ball(tip, .05, (c * R * 1.02, q * R * 1.02, z + .13 + h), u=8, v=5)


def plume(r, slots, z=.95, y=0, n=5, l=.55, fan="side", spread=70, w=.15, t=.1, lean=0, tip=.6):
    """Bars or feathers standing in a fan: "side" across the head, "back" along it."""
    r.joint("Head")
    for i in range(n):
        q = i / (n - 1) - .5 if n > 1 else 0
        slot = slots[i % len(slots)] if isinstance(slots, (list, tuple)) else slots
        k = l * (1 - .5 * abs(q)) if fan == "side" else l * (1 - .35 * abs(q + .1))
        if fan == "side":
            r.loft(slot, [(0, w, t), (k, w * tip, t * .8)], (q * .5, y, z), (-lean, q * spread, 0), corner=.2, n=2, bevel=.015)
        else:
            blade(r, slot, (0, y + q * .62, z - abs(q) * .16), (12 - (q + .5) * spread, 0, 0), k, w * 1.7, t, bend=.1, tip=.3)


def halo(r, slot, R=.55, z=1.45, t=.05, y=0, tilt=0):
    r.joint("Head")
    r.ring(slot, R, t, (0, y, z), (tilt, 0, 0), n=24, m=5)


def rays(r, slot, n=9, R=.5, l=.38, z=.6, y=.3, w=.09, spread=200):
    """A sunburst behind the head."""
    r.joint("Head")
    for i in range(n):
        a = math.radians(-spread / 2 + spread * i / (n - 1))
        r.loft(slot, [(0, w, .06), (l, w * .6, .05)], (math.sin(a) * R, y, z + math.cos(a) * R), (0, math.degrees(a), 0), corner=.2, n=2, bevel=.012)


def ears(r, slot, inner=None, x=.3, y=.05, z=.9, l=.42, w=.26, out=14, back=0):
    r.joint("Head")
    r.poly(slot, [(-w / 2, 0), (w / 2, 0), (w * .28, l * .6), (0, l), (-w * .34, l * .5)], .12, (x, y, z), (back, out, 0), bevel=.025, tip=.85, mir=True)
    if inner:
        r.poly(inner, [(-w * .26, .05), (w * .26, .05), (0, l * .72)], .04, (x + .01, y - .07, z), (back, out, 0), bevel=0, mir=True)


# ---------------------------------------------------------------- on the back
def pipes(r, slot, pts, R=.09, tip=None, l=1.0):
    """Straight barrels from the back: (x, z, lean out, lean back)."""
    from kit import rad
    from mathutils import Vector
    r.joint("Torso")
    for x, z, o, b in pts:
        turn = rad((-b, o, 0))
        at = Vector((x, .6 * r.f.td, z))
        r.cyl(slot, R, l, tuple(at + turn @ Vector((0, 0, l / 2))), (-b, o, 0), n=10, bevel=.02)
        if tip:
            r.cyl(tip, R * 1.2, .1, tuple(at + turn @ Vector((0, 0, l))), (-b, o, 0), n=10, bevel=.015)


def wings(r, slots, n=4, l=1.3, w=.26, x=.5, z=1.35, start=25, step=17, back=20, edge=None):
    """Blades spread behind the shoulders."""
    r.joint("Torso")
    y = .72 * r.f.td
    r.cyl("dark", .17, .3, (x, y, z), (90, 0, 0), n=12, bevel=.03, mir=True)
    for i in range(n):
        slot = slots[i % len(slots)] if isinstance(slots, (list, tuple)) else slots
        r.loft(slot, [(0, w * .6, .07), (l * .45, w, .08), (l * .82, w * .8, .06), (l, w * .1, .03)], (x, y + .04 * i, z), (-back * .3, start + step * i, 0), corner=.3, n=2, bevel=.015, mir=True)
