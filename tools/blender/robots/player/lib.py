"""Pieces the parts share: vests, shoulders, modules, limbs, cables, lights, panel lines."""
import math
import bmesh
from mathutils import Vector
from kit import rrect, rad
from armour import bar, spike, blade, horn, heart, star, shoulder, legs, head, eyes, mouth, crown, toes, antenna  # noqa: F401
import parts
import player
from . import BELLY, BACK, CHEST


def tub(r, slot, secs, t=.1, corner=.25, n=2, bevel=.03, loc=(0, 0, 0), rot=(0, 0, 0), **kw):
    """An open shell with real thickness: sections (z, width, depth, centre x, centre y[, corner]) from the bottom up."""
    bm = bmesh.new()
    outer, inner = [], []
    n = 1 if player.LITE else n
    for s in secs:
        cx, cy = (s[3], s[4]) if len(s) > 4 else (0, 0)
        c = s[5] if len(s) > 5 else corner
        outer.append([bm.verts.new((x + cx, y + cy, s[0])) for x, y in rrect(s[1], s[2], max(c, .02), n)])
        inner.append([bm.verts.new((x + cx, y + cy, s[0])) for x, y in rrect(s[1] - 2 * t, s[2] - 2 * t, max(c, .02), n)])
    k = len(outer[0])
    for i in range(k):
        j = (i + 1) % k
        for a, b in zip(outer, outer[1:]):
            bm.faces.new((a[i], a[j], b[j], b[i]))
        for a, b in zip(inner, inner[1:]):
            bm.faces.new((a[j], a[i], b[i], b[j]))
        bm.faces.new((outer[0][j], outer[0][i], inner[0][i], inner[0][j]))
        bm.faces.new((outer[-1][i], outer[-1][j], inner[-1][j], inner[-1][i]))
    r._add(bm, slot, loc, rot, bevel, **kw)


def bolts(r, pts, y, slot="cr", R=.045, mir=True):
    """Small screws on a front face at (x, z)."""
    if player.LITE:
        return
    for x, z in pts:
        r.cyl(slot, R, .05, (x, y, z), (90, 0, 0), n=6, bevel=0, r2=R * .7, mir=mir)


def slot_line(r, w, h, loc, rot=(0, 0, 0), slot="dk", mir=False):
    """A recessed line or vent: dark, almost flush."""
    r.box(slot, (w, .03, h), loc, rot, bevel=0, mir=mir)


def vent(r, x, y, z, w=.3, n=3, step=.075, slot="dk", rim=None, mir=True, rot=(0, 0, 0)):
    if rim:
        r.box(rim, (w + .08, .05, step * n + .06), (x, y + .015, z), rot, bevel=.015, mir=mir)
    for i in range(n):
        r.box(slot, (w, .04, step * .5), (x, y - .015, z + (i - (n - 1) / 2) * step), rot, bevel=0, mir=mir)


def light(r, w, h, loc, rot=(0, 0, 0), rim="dk", t=.05, glow="g", mir=False, pad=.045):
    """A lit window set in a rim, facing the front."""
    r.box(rim, (w + pad * 2, t, h + pad * 2), loc, rot, bevel=.014, mir=mir)
    out = rad(rot) @ Vector((0, -t * .62, 0))
    r.box(glow, (w, t * .5, h), tuple(Vector(loc) + out), rot, bevel=0, mir=mir)


def lens(r, R, loc, rot=(90, 0, 0), rim="dk", glow="g", t=.1, n=14, ring=None, mir=False):
    """A round light in a stepped housing. rot turns +Z to where it looks."""
    out = rad(rot) @ Vector((0, 0, 1))
    r.cyl(rim, R * 1.42, t, loc, rot, n=n, bevel=.02, r2=R * 1.28, mir=mir)
    if ring:
        r.cyl(ring, R * 1.2, t, tuple(Vector(loc) + out * .03), rot, n=n, bevel=.012, mir=mir)
    r.cyl(glow, R, t, tuple(Vector(loc) + out * .05), rot, n=n, bevel=.018, mir=mir)


# ---------------------------------------------------------------- shell
VESTS = {
    "box": ([(.86, 1.86, 1.34, 0, -.05), (.98, 2.12, 1.5, 0, -.05), (1.58, 2.2, 1.5, 0, -.05), (1.82, 1.86, 1.22, 0, -.03)], .16),
    "cut": ([(.86, 1.62, 1.26, 0, -.05), (1.12, 2.04, 1.48, 0, -.05), (1.56, 2.2, 1.52, 0, -.06), (1.84, 1.8, 1.16, 0, -.03)], .34),
    "round": ([(.86, 1.8, 1.32, 0, -.05), (1.06, 2.1, 1.5, 0, -.05), (1.52, 2.16, 1.5, 0, -.05), (1.8, 1.78, 1.16, 0, -.03)], .62),
    "slab": ([(.8, 2.1, 1.44, 0, -.06), (.88, 2.22, 1.54, 0, -.06), (1.7, 2.24, 1.54, 0, -.06), (1.84, 2.06, 1.36, 0, -.05)], .08),
    "coat": ([(.72, 1.94, 1.38, 0, -.04), (1.0, 2.0, 1.44, 0, -.04), (1.6, 2.18, 1.48, 0, -.05), (1.82, 1.8, 1.14, 0, -.03)], .4),
}


def vest(r, slot="p", style="box", rim=None, low=None, mount="dk", t=.1, strap="dk"):
    """The armour round the chest, with a collar for the shoulder axles. Returns the front's y at mid height."""
    secs, corner = VESTS[style]
    r.joint("Torso")
    tub(r, slot, secs, t, corner, 3 if corner > .5 else 2, bevel=.035)
    if rim:  # a band round the neck opening
        z, w, d, _, y = secs[-1]
        tub(r, rim, [(z - .05, w * .97, d * .95, 0, y), (z + .05, w * .9, d * .88, 0, y)], .13, corner, 2, bevel=.018)
    if low:  # and one round the lower edge
        z, w, d, _, y = secs[0]
        tub(r, low, [(z - .05, w * 1.0, d * 1.0, 0, y), (z + .07, w * 1.09, d * 1.07, 0, y)], .1, corner, 2, bevel=.018)
    r.cyl(mount, .3, .1, (1.1, 0, 1.62), (0, 90, 0), n=12, bevel=.02, mir=True)  # bearing of the arm
    if strap:  # hinges where the front and the back half meet
        r.box(strap, (.07, .26, .12), (1.06, .04, 1.12), bevel=.015, mir=True)
    return secs[1][4] - secs[1][2] / 2


def pad_arm(r):
    """Bracket that carries a shoulder pad on the arm's ball."""
    r.joint("UpperArm")
    r.cyl("dk", .27, .12, (.06, 0, .27), n=10, bevel=.02)
    r.box("st", (.16, .84, .1), (.12, 0, .1), bevel=.02)


# ---------------------------------------------------------------- systems
def core(r, slot="b", low="dk", corner=.18, w=1.0, d=1.0, n=2, top=1.72, belt=None):
    """The machine room: upper housing (inside the shell) and the belly below it, with the port for the wiring's lamp."""
    r.joint("Torso")
    r.loft(slot, [(.8, 1.62 * w, .98 * d), (.9, 1.84 * w, 1.08 * d), (top - .14, 1.88 * w, 1.08 * d), (top, 1.62 * w, .86 * d)], corner=corner, n=n, bevel=.035)
    r.loft(low, [(.08, 1.16 * w, .84), (.18, 1.4 * w, 1.02), (.74, 1.56 * w, 1.1), (.84, 1.5 * w, 1.0)], corner=max(corner, .16), n=n, bevel=.03)
    if belt:
        r.loft(belt, [(.7, 1.6 * w, 1.13), (.74, 1.66 * w, 1.17), (.82, 1.66 * w, 1.17), (.86, 1.6 * w, 1.1)], corner=corner, n=n, bevel=.012)
    r.cyl("st", .2, .06, (0, BELLY + .01, .64), (90, 0, 0), n=12, bevel=.012)
    r.cyl("rub", .13, .07, (0, BELLY + .0, .64), (90, 0, 0), n=10, bevel=0)


def module(r, slot="p", style="box", rim="b", cap="dk", s=1.0):
    """The machine on each forearm; ends above the wrist. Returns its half depth."""
    r.joint("Forearm")
    k = s
    if style == "box":
        r.loft(slot, [(-.78, .78 * k, .84 * k), (-.7, .86 * k, .92 * k), (-.28, .8 * k, .86 * k), (-.16, .62 * k, .68 * k)], (.04, 0, 0), corner=.18, n=2, bevel=.035)
        r.loft(rim, [(-.82, .8 * k, .86 * k), (-.79, .92 * k, .98 * k), (-.66, .92 * k, .98 * k), (-.62, .84 * k, .9 * k)], (.04, 0, 0), corner=.18, n=2, bevel=.015)
    elif style == "round":
        r.cyl(slot, .42 * k, .5, (.04, 0, -.46), n=16, bevel=.04)
        r.cyl(rim, .46 * k, .14, (.04, 0, -.72), n=16, bevel=.03)
    elif style == "slant":
        r.loft(slot, [(-.8, .84 * k, .98 * k), (-.62, .88 * k, 1.0 * k), (-.24, .74 * k, .78 * k), (-.12, .54 * k, .56 * k)], (.04, 0, 0), corner=.4, n=2, bevel=.035)
        r.loft(rim, [(-.84, .8 * k, .92 * k), (-.8, .9 * k, 1.04 * k), (-.7, .92 * k, 1.05 * k), (-.66, .87 * k, .98 * k)], (.04, 0, 0), corner=.4, n=2, bevel=.012)
    r.loft(cap, [(-.18, .56 * k, .6 * k), (-.08, .44 * k, .48 * k)], (.02, 0, 0), corner=.4, n=2, bevel=.02)
    return {"box": .455, "round": .42, "slant": .46}[style] * k


# ---------------------------------------------------------------- skeleton
def belt(r, slot="b", w=1.0, d=1.0, cod=None, side="dk", h=1.0, corner=.3):
    """Pelvis armour over the frame's hips, with hip guards. Returns the front's y."""
    r.joint("Hips")
    r.loft(slot, [(-.1 * h, 1.36 * w, .9 * d), (-.02, 1.56 * w, 1.06 * d), (.24, 1.6 * w, 1.08 * d), (.33, 1.44 * w, .96 * d)], corner=corner, n=2, bevel=.03)
    if cod:
        r.poly(cod, [(-.26, .1), (.26, .1), (.2, -.28), (.09, -.44), (-.09, -.44), (-.2, -.28)], .16, (0, -.46 * d, 0), (6, 0, 0), bevel=.03, tip=.86)
        r.loft(cod, [(-.34, .3, .1), (.06, .56, .14)], (0, .46 * d, 0), corner=.3, n=2, bevel=.02)
    if side:
        r.cyl(side, .17, .1, (.79 * w, 0, .1), (0, 90, 0), n=10, bevel=.02, mir=True)
    return -.54 * d


def arm(r, slot="b", w=1.0, d=1.0, corner=.22, cap="t", z0=-.8, z1=-.18, elbow=.21):
    """Upper-arm armour and elbow caps."""
    r.joint("UpperArm")
    r.loft(slot, [(z0, .5 * w, .54 * d), (z0 + .08, .6 * w, .64 * d), (z1 - .1, .58 * w, .62 * d), (z1, .46 * w, .5 * d)], corner=corner, n=2, bevel=.03)
    if cap:
        r.cyl(cap, elbow, .09, (.27, 0, -.95), (0, 90, 0), n=12, bevel=.02, mir=True)
        r.cyl("cr", .08, .04, (.33, 0, -.95), (0, 90, 0), n=6, bevel=0, mir=True)


def knee(r, slot="t", R=.23, w=.3, bolt="cr"):
    r.joint("Thigh")
    r.cyl(slot, R, .1, (w, 0, -1.1), (0, 90, 0), n=12, bevel=.02, mir=True)
    r.cyl(bolt, R * .4, .05, (w + .06, 0, -1.1), (0, 90, 0), n=6, bevel=0, mir=True)


def thigh(r, slot="b", w=1.0, d=1.0, corner=.2, z0=-.94, z1=-.06):
    r.joint("Thigh")
    r.loft(slot, [(z0, .56 * w, .62 * d), (z0 + .12, .7 * w, .76 * d), (z1 - .16, .74 * w, .8 * d), (z1, .56 * w, .6 * d)], (.02, 0, 0), corner=corner, n=2, bevel=.035)


def shin(r, slot="p", w=1.0, d=1.0, corner=.2, z0=-1.0, z1=-.1, flare=1.0):
    """Shin armour. Returns the front's y at mid height."""
    r.joint("Shin")
    r.loft(slot, [(z0, .78 * w * flare, .8 * d * flare), (z0 + .12, .84 * w * flare, .86 * d * flare), (z1 - .16, .72 * w, .76 * d), (z1, .54 * w, .56 * d)], corner=corner, n=2, bevel=.04)
    return -.41 * d * (1 + flare) / 2


def boot(r, slot="d", sole="dk", toe=None, w=1.0, l=1.0):
    parts.boot(r, w, l, slot, sole, toe or slot)


# ---------------------------------------------------------------- wiring
def cable(r, pts, slot="rub", R=.055, glow=None, clamp="st", ends=True, steps=3, mir=False, n=6, off=(0, -.03, .02)):
    """A braided cable with a lit channel along it and a connector at each end."""
    r.tube(slot, pts, R, n=n, steps=steps, mir=mir)
    if glow:
        r.tube(glow, [tuple(a + b for a, b in zip(p, off)) for p in pts], R * .62, n=4, steps=steps, mir=mir)
    if ends and not player.LITE:
        for a, b in ((pts[0], pts[1]), (pts[-1], pts[-2])):
            a, b = Vector(a), Vector(b)
            d = (b - a).normalized()
            r.rod(clamp, a - d * .02, a + d * .1, R * 1.75, n=8, bevel=.012, mir=mir)


def loom(r, glow="g", rim="st", R=1.0, chest=True, clamp="t"):
    """The cable routing every wiring part has: belly to back round the ribs, down the arms and the legs."""
    k = .05 * R
    r.joint("Torso")
    cable(r, [(.24, BELLY - .04, .6), (.56, BELLY - .02, .56), (.87, -.3, .7), (.9, .2, .76), (.66, .62, .95)], glow=glow, R=k, clamp=clamp, mir=True)
    cable(r, [(.4, BACK + .16, 1.42), (.62, BACK + .22, 1.72), (.95, BACK + .0, 1.84), (1.12, .4, 1.74)], glow=glow, R=k, clamp=clamp, mir=True, off=(0, .03, .02))
    r.joint("UpperArm")
    cable(r, [(.12, .3, .02), (.24, .42, -.22), (.26, .41, -.6), (.2, .22, -.93)], glow=glow, R=k, clamp=clamp, off=(.03, .02, 0))
    r.joint("Forearm")
    cable(r, [(.24, .18, .02), (.3, .4, -.12), (.26, .42, -.36)], glow=glow, R=k, clamp=clamp, off=(.03, .02, 0))
    r.joint("Thigh")
    cable(r, [(.3, .14, .02), (.5, .16, -.24), (.5, .16, -.7), (.38, .06, -1.06)], glow=glow, R=k, clamp=clamp, off=(.03, -.02, 0))
    r.box("st", (.16, .14, .07), (.45, .16, -.48), bevel=.012)
    r.joint("Shin")
    cable(r, [(.38, .08, -.02), (.48, .2, -.2), (.4, .24, -.46)], glow=glow, R=k, clamp=clamp, off=(.03, -.02, 0))


def backpack(r, slot="b", trim="st", w=1.0, h=1.0, corner=.22):
    """Power distribution on the back, behind the shell. Returns its rear y."""
    r.joint("Torso")
    y = BACK + .16
    r.box("dk", (.5 * w, .3, .5 * h), (0, BACK, 1.28), bevel=.02)
    r.loft(slot, [(.92, .72 * w, .24), (1.02, .9 * w, .34), (1.52 * h, .9 * w, .34), (1.64 * h, .66 * w, .22)], (0, y, 0), corner=corner, n=2, bevel=.03)
    for i in range(3):
        r.box("dk", (.46 * w, .05, .05), (0, y + .18, 1.08 + .1 * i), bevel=0)
    r.box(trim, (.1, .26, .3), (.46 * w, y, 1.28), bevel=.02, mir=True)
    return y + .17


# ---------------------------------------------------------------- decoration
def band(r, slot, z, w, d, h=.1, loc=(0, 0, 0), rot=(0, 0, 0), corner=.3, n=2, bevel=0):
    """A hoop round a limb or a housing."""
    x = h * .22
    r.loft(slot, [(z - h / 2, w - .05, d - .05), (z - h / 2 + x, w, d), (z + h / 2 - x, w, d), (z + h / 2, w - .05, d - .05)], loc, rot, corner=corner, n=n, bevel=bevel)


def gem(r, slot, loc, R, scale=(1, 1, 1), rot=(0, 0, 0), u=5, v=4, **kw):
    """A rough faceted lump: ice, moss, stone."""
    r.ball(slot, R, loc, scale, rot, u=u, v=v, **kw)


def shards(r, slot, loc, rot, l, R, seed=1, n=4, spread=26):
    """A cluster of crystals growing along the turned +Z."""
    import random
    rnd = random.Random(seed)
    base = rad(rot)
    for i in range(n):
        k = 1 if i == 0 else rnd.uniform(.5, .8)
        a = i * 2.4
        o = (0, 0) if i == 0 else (math.cos(a) * R * 1.1, math.sin(a) * R * 1.1)
        at = Vector(loc) + base @ Vector((o[0], o[1], 0))
        turn = base @ rad((-math.sin(a) * spread * (i > 0), math.cos(a) * spread * (i > 0), rnd.uniform(0, 70)))
        e = turn.to_euler()
        q = tuple(math.degrees(x) for x in e)
        r.cyl(slot, R * k * .8, l * k * .7, tuple(at + turn @ Vector((0, 0, l * k * .35))), q, n=5, bevel=0, r2=R * k)
        r.cyl(slot, R * k, l * k * .3, tuple(at + turn @ Vector((0, 0, l * k * .85))), q, n=5, bevel=0, r2=R * .08)


def moss(r, loc, R, slot="a", dark="ad"):
    r.ball(slot, R, loc, (1, 1, .92), u=8, v=5)
    for a in (.5, 2.4, 4.4):
        r.ball(dark, R * .5, (loc[0] + math.cos(a) * R * .62, loc[1] + math.sin(a) * R * .62, loc[2] + R * .42), u=6, v=4)


def icicles(r, pts, slot="ice"):
    """(x, y, z, length, radius) hanging down."""
    for x, y, z, l, R in pts:
        r.cyl(slot, R * .1, l, (x, y, z - l / 2), n=5, bevel=0, r2=R)


def drape(r, slot, l=2.9, w=1.8, edge=None, flare=1.25, cols=9, folds=.05):
    """A cape that starts at the shell's collar and falls clear of the back unit."""
    r.joint("Torso")
    path = [(1.84, .6), (1.72, 1.02), (1.3, 1.2), (.5, 1.28), (1.84 - l, 1.5)]
    rows = []
    for i, (z, y) in enumerate(path):
        half = w / 2 * (1 + (flare - 1) * i / 4)
        rows.append([(half * (2 * j / (cols - 1) - 1), y + folds * (.2 + .4 * i) * (1 if j % 2 else -1), z) for j in range(cols)])
    r.panel(slot, rows, .06, bevel=.012, out=Vector((0, 1, .2)))
    if edge:
        r.panel(edge, [[(x * 1.01, y + .015, z + .16) for x, y, z in rows[-1]], [(x * 1.01, y + .02, z - .02) for x, y, z in rows[-1]]], .09, bevel=.012, out=Vector((0, 1, 0)))


def dome(r, slot, ring, s=1.0, tilt=10, z=0):
    pad_arm(r)
    return shoulder(r, "dome", slot, ring, s=s, tilt=tilt, z=z)


def cube(r, slot, top=None, s=1.0, tilt=6, w=1.06, d=1.1, h=.8, corner=.12):
    """A square shoulder block with a separate lid. Returns its front y."""
    pad_arm(r)
    rot, at = (0, tilt, 0), (.2, 0, .16)
    r.loft("dk", [(-.5 * h, .8 * w * s, .84 * d * s), (0, .86 * w * s, .9 * d * s)], at, rot, corner=corner, n=2, bevel=.02)
    r.loft(slot, [(-.4 * h, .94 * w * s, .94 * d * s), (-.32 * h, w * s, d * s), (.3 * h, w * s, d * s), (.4 * h, .9 * w * s, .9 * d * s)], at, rot, corner=corner, n=2, bevel=.04)
    if top:
        r.loft(top, [(.26 * h, 1.04 * w * s, 1.04 * d * s), (.34 * h, 1.08 * w * s, 1.08 * d * s), (.48 * h, 1.02 * w * s, 1.02 * d * s), (.54 * h, .84 * w * s, .84 * d * s)], at, rot, corner=corner, n=2, bevel=.02)
    return -d * s / 2


def ribbon(r, slot, a, b, w, y, t=.06, y2=None, mir=False, bevel=.012):
    """A straight band on a front face from (x, z) to (x, z)."""
    (x0, z0), (x1, z1) = a, b
    l = math.hypot(x1 - x0, z1 - z0)
    r.box(slot, (w, t, l), ((x0 + x1) / 2, y if y2 is None else (y + y2) / 2, (z0 + z1) / 2), (0, math.degrees(math.atan2(x1 - x0, z1 - z0)), 0), bevel=bevel, mir=mir)


def sun(r, disc, ray, loc, R, n=8, l=.2, w=.1, t=.07, rot0=0):
    """A disc with rays, facing the front."""
    r.cyl(disc, R, t, loc, (90, 0, 0), n=20, bevel=.015)
    for i in range(n):
        a = math.radians(rot0) + 2 * math.pi * i / n
        c, s = math.sin(a), math.cos(a)
        r.box(ray, (w, t * .9, l), (loc[0] + c * (R + l * .42), loc[1], loc[2] + s * (R + l * .42)), (0, math.degrees(a), 0), bevel=.012, taper=(.7, .9))
