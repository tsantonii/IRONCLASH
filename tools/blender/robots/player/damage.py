"""Battle damage, one small model each (Shared.Combat.FightDamage puts them on a robot as its health goes down). A piece
stands on the origin of the Torso joint: +Z looks out of the armour, -Y is down the robot. Its paint group takes the
colour of the plate it sits on, so a buckled rim looks like that plate torn open. Rims reach below the origin (SKIRT) to
close the gap on round plates."""
import math
import random
import bmesh
from mathutils import Vector, noise
from . import part
from .lib import *

SKIRT = -.1
MORE = dict(bare=(188, 190, 196), torn=(120, 121, 128), hole=(15, 14, 18), inner=(52, 51, 58), copper=(214, 116, 48), brass=(214, 158, 52), oil=(9, 8, 10), pale=(236, 246, 255), scuff=(160, 162, 170))


def piece(name, **look):
    return part("Extra_" + name, "Omega", more=MORE, p=(150, 150, 154), b=(84, 84, 90), **look)


def raw(r, faces):
    """Faces as they are: [(slot, [points])], no bevel, wound so that they look out of the armour or as given."""
    bm = bmesh.new()
    edge = bm.faces.layers.int.new("edge")
    at = {}
    for slot, pts in faces:
        vs = []
        for p in pts:
            k = tuple(round(c, 4) for c in p)
            if k not in at:
                at[k] = bm.verts.new(p)
            if at[k] not in vs:
                vs.append(at[k])
        if len(vs) < 3:
            continue
        try:
            f = bm.faces.new(vs)
        except ValueError:
            continue
        f.material_index, f[edge] = r.slots.index(slot), 0
    r._join(bm)
    bm.free()


def rings(rows, slots):
    """Bands between closed loops of points; rows run from the outside in, slots[i] = the band after row i."""
    out = []
    for a, b, slot in zip(rows, rows[1:], slots):
        n = len(a)
        for i in range(n):
            j = (i + 1) % n
            out.append((slot, [a[i], a[j], b[j], b[i]]))
    return out


def loop(rnd, n, radius, h, wide=1, tall=1, rough=0, rise=0, shift=(0, 0), teeth=None, shape=None):
    """shape: phases of a slow wobble, so that a hole is never a circle."""
    out = []
    for i in range(n):
        a = 2 * math.pi * i / n
        k = radius * (1 + rnd.uniform(-rough, rough)) * (teeth[i] if teeth else 1)
        if shape:
            k *= 1 + .13 * math.sin(2 * a + shape[0]) + .09 * math.sin(3 * a + shape[1]) + .06 * math.sin(5 * a + shape[2])
        out.append(Vector((math.cos(a) * k * wide + shift[0], math.sin(a) * k * tall + shift[1], h + rnd.uniform(-rise, rise))))
    return out


def fissure(r, rnd, start, angle, length, wide, slot="hole", lift=.012, edge="scuff", fork=True):
    """A crack that runs away from `start`, thinner and thinner, with one bright lip."""
    p, rows, steps = Vector(start), [], max(3, int(length / .11))
    for i in range(steps + 1):
        side = Vector((-math.sin(angle), math.cos(angle), 0))
        w = wide * (1 - i / steps) * rnd.uniform(.75, 1.2) / 2 + .002
        rows.append((p - side * w, p + side * w, p + side * (w + wide * .42 * (1 - i / steps) + .003)))
        angle += rnd.uniform(.3, .75) * (1 if i % 2 else -1)
        p = p + Vector((math.cos(angle), math.sin(angle), 0)) * length / steps
        p.z = lift + (start[2] - lift) * max(0, 1 - (i + 1) / 2)
        if fork and i == steps // 2:
            fissure(r, rnd, tuple(p), angle + rnd.choice((-.9, .9)), length * .45, wide * .6, slot, lift, edge, False)
    faces = []
    for (a, b, c), (d, e, f) in zip(rows, rows[1:]):
        faces += [(slot, [a, d, e, b]), (edge, [b, e, f, c])]
    raw(r, faces)


def tear(r, seed, R, wide=1, tall=1, n=24, lip=.17, open_=.62, cracks=3, buckle=.035, plates=6):
    """The plate torn open: a buckled rim, teeth of metal bent outwards, and the dark inside."""
    rnd = random.Random(seed)
    # a few uneven plates bent out, split from each other down to the rim
    cuts = sorted(rnd.sample(range(0, n, 2), plates))
    teeth, high = [], []
    size = {c: (rnd.uniform(.72, .98), rnd.uniform(.35, 1.35)) for c in cuts}
    for i in range(n):
        c = max((c for c in cuts if c <= i), default=cuts[-1])
        long, up = size[c]
        seam = i in cuts
        teeth.append((1.22 if seam else long) * rnd.uniform(.95, 1.05))
        high.append(lip * (.12 if seam else up * rnd.uniform(.8, 1.1)))
    args = dict(wide=wide, tall=tall, shape=[rnd.uniform(0, 6.28) for _ in range(3)])
    # the rim lies on the armour and hardly reaches past the hole: only the torn plates stand up
    skirt = loop(rnd, n, R * (open_ + .22), SKIRT * .5, rough=.05, **args)
    foot = loop(rnd, n, R * (open_ + .2), .004, rough=.05, **args)
    swell = loop(rnd, n, R * (open_ + .1), buckle, rough=.04, rise=.008, **args)
    edge = loop(rnd, n, R * open_, 0, teeth=teeth, **args)
    for p, h in zip(edge, high):
        p.z = h
    # the thickness of the plate, then its back, down to the machinery
    under = [Vector((p.x * .93, p.y * .93, p.z - .035)) for p in edge]
    wall = loop(rnd, n, R * open_ * 1.02, .012, **args)
    raw(r, rings([skirt, foot, swell, edge], ["p", "p", "p"]))
    raw(r, rings([edge, under], ["bare"]))
    raw(r, rings([under, wall], ["torn"]))
    floor = Vector((0, 0, .004))
    raw(r, [("hole", [wall[i], wall[(i + 1) % n], floor]) for i in range(n)])
    # bare metal along the bend
    for i in range(0, n, 2):
        a, b = edge[i], swell[i]
        side = (edge[(i + 1) % n] - edge[i - 1]).normalized() * .035
        up = Vector((0, 0, .006))
        raw(r, [("scuff", [a + up, a.lerp(b, .55) + side + up * 2, a.lerp(b, .8) + up * 2, a.lerp(b, .5) - side + up * 2][::-1])])
    for _ in range(cracks):
        a = rnd.uniform(0, 6.28)
        fissure(r, rnd, (math.cos(a) * R * (open_ + .06) * wide, math.sin(a) * R * (open_ + .06) * tall, buckle + .012), a, R * rnd.uniform(.18, .26), .04, fork=False)
    return rnd


def bend(r, radius, lift=0):
    """Wraps what this joint has so far round a ball: the same wound for a shoulder or a limb."""
    for v in r.meshes[r.at].verts:
        v.co.z -= min((v.co.x ** 2 + v.co.y ** 2) / (2 * radius), .6) - lift


def drum(r, w, R, loc, rot=(0, 0, 0), bands=3):
    """A coil: dark core, glowing windings, metal rings; lies along X."""
    x, y, z = loc
    r.cyl("inner", R * .82, w, loc, (0, 90, rot[2]), n=10, bevel=0)
    c, s = math.cos(math.radians(rot[2])), math.sin(math.radians(rot[2]))
    for i in range(bands):
        d = (i - (bands - 1) / 2) * w / bands
        r.cyl("g", R, w / bands * .5, (x + c * d, y + s * d, z), (0, 90, rot[2]), n=12, bevel=0)
    for d in (-w / 2, w / 2):
        r.cyl("st", R * 1.12, .045, (x + c * d, y + s * d, z), (0, 90, rot[2]), n=12, bevel=0)


# ---------------------------------------------------------------- light

@piece("dent")
def dent(r):
    r.joint("Torso")
    rnd = random.Random(4)
    n = 20
    o = dict(shape=(.6, 2.1, 4.0))
    rows = [loop(rnd, n, .5, SKIRT, rough=.02, **o), loop(rnd, n, .49, .002, rough=.02, **o), loop(rnd, n, .43, .034, rough=.02, **o), loop(rnd, n, .34, .03, rough=.02, **o), loop(rnd, n, .2, .012, rough=.02)]
    raw(r, rings(rows, ["p", "p", "p", "pd"]) + [("pd", [rows[-1][i], rows[-1][(i + 1) % n], Vector((0, 0, .004))]) for i in range(n)])
    for i in range(9):  # scraped bright where it was hit
        a, k = rnd.uniform(0, 6.28), rnd.uniform(.36, .43)
        p, d = Vector((math.cos(a) * k, math.sin(a) * k, .044)), Vector((math.cos(a + 1.2), math.sin(a + 1.2), 0)) * rnd.uniform(.05, .1)
        q = Vector((-d.y, d.x, 0)).normalized() * .014
        raw(r, [("bare", [p - d, p - q, p + d, p + q])])
    for a in (.4, 2.3, 3.6, 5.1):
        fissure(r, rnd, (math.cos(a) * .36, math.sin(a) * .36, .042), a, .2, .025)


@piece("cracks")
def cracks(r):
    r.joint("Torso")
    rnd = random.Random(9)
    for i in range(6):
        a = i * 1.047 + rnd.uniform(-.3, .3)
        fissure(r, rnd, (math.cos(a) * .03, math.sin(a) * .03, .016), a, rnd.uniform(.32, .55), .05)
    n = 9
    chip = loop(rnd, n, .085, .02, rough=.3)
    raw(r, [("bare", [chip[i], chip[(i + 1) % n], Vector((0, 0, .02))]) for i in range(n)])


@piece("glass")
def glass(r):
    """A star in a lens or a visor."""
    r.joint("Torso")
    rnd = random.Random(12)
    for i in range(8):
        a = i * .785 + rnd.uniform(-.2, .2)
        fissure(r, rnd, (math.cos(a) * .02, math.sin(a) * .02, .02), a, rnd.uniform(.2, .42), .026, "pale", .02, "pale", i % 2 == 0)
    for k in (.11, .2):
        pts = [Vector((math.cos(a) * k * q, math.sin(a) * k * q, .02)) for a, q in ((j * .785 + .2, rnd.uniform(.85, 1.15)) for j in range(8))]
        for i in range(8):
            if rnd.random() < .7:
                a, b = pts[i], pts[(i + 1) % 8]
                q = (b - a).cross(Vector((0, 0, 1))).normalized() * .006
                raw(r, [("pale", [a - q, a + q, b + q, b - q])])


# ---------------------------------------------------------------- heavy and critical

@piece("breach")
def breach(r):
    r.joint("Torso")
    rnd = tear(r, 21, .5, 1.12, .92, plates=5)
    drum(r, .34, .1, (0, .02, .05), (0, 0, 18), 2)
    r.rod("st", (-.24, -.17, .05), (.2, -.2, .06), .024, n=5, bevel=0)
    r.tube("rub", [(-.26, .1, .02), (-.1, .19, .08), (.1, .18, .07), (.25, .08, .02)], .026, n=5, steps=3)


@piece("ruin")
def ruin(r):
    """Wide open, with the drive inside."""
    r.joint("Torso")
    rnd = tear(r, 33, .74, 1.12, .95, n=28, lip=.13, open_=.74, cracks=3, buckle=.03, plates=7)
    drum(r, .62, .13, (0, .06, .0), (0, 0, 14), 3)
    r.cyl("brass", .08, .1, (.37, .17, .03), (0, 90, 14), n=10, bevel=0)
    r.rod("st", (-.42, -.2, .05), (.36, -.27, .07), .035, n=6, bevel=0)
    r.rod("cr", (-.3, -.33, .05), (.2, -.36, .05), .022, n=5, bevel=0)
    r.tube("rub", [(-.44, .1, .02), (-.3, .32, .08), (.04, .36, .08), (.38, .3, .03)], .034, n=5, steps=3)
    r.tube("copper", [(.4, -.1, .04), (.34, -.24, .16), (.24, -.36, .13)], .014, n=4, steps=2)
    r.tube("copper", [(.4, -.1, .04), (.42, -.26, .19), (.38, -.4, .2)], .014, n=4, steps=2)
    # a slab of plate bent right back
    raw(r, [("p", [Vector(p) for p in f]) for f in (((-.6, .1, .08), (-.42, .34, .13), (-.62, .46, .17), (-.74, .24, .12)),)])
    raw(r, [("torn", [Vector((p[0], p[1], p[2] - .035)) for p in f][::-1]) for f in (((-.6, .1, .08), (-.42, .34, .13), (-.62, .46, .17), (-.74, .24, .12)),)])
    bend(r, 2.6, .07)  # lifted, so that the dark inside stays above the plate


@piece("gash")
def gash(r):
    """Split plating with the struts showing."""
    r.joint("Torso")
    tear(r, 47, .5, 1.45, .56, lip=.15, open_=.64, cracks=4)
    for i in range(4):
        x = -.33 + i * .2
        r.rod("st", (x, -.15, .035), (x + .14, .15, .045), .02, n=4, bevel=0)
    r.rod("cr", (-.42, .03, .05), (.42, -.02, .05), .03, n=6, bevel=0)
    r.box("g", (.16, .07, .03), (.02, .05, .07), (0, 0, 8), bevel=0)


@piece("piston")
def piston(r):
    """A leg with its armour gone: the piston that carries it."""
    r.joint("Torso")
    tear(r, 58, .5, .74, 1.05, lip=.17, open_=.74, cracks=2)
    r.rod("inner", (0, .34, .09), (0, .08, .09), .13, n=10, bevel=0)
    r.rod("cr", (0, .1, .09), (0, -.3, .09), .07, n=10, bevel=0)
    r.rod("brass", (0, -.2, .09), (0, -.29, .09), .13, n=10, bevel=0)
    r.rod("st", (0, .12, .09), (0, .05, .09), .15, n=10, bevel=0)
    r.tube("rub", [(.17, .3, .03), (.21, .06, .1), (.17, -.26, .04)], .026, n=5, steps=3)
    r.box("g", (.035, .2, .03), (-.17, .06, .06), bevel=0)
    bend(r, 1.1, .06)


@piece("cable")
def cable(r):
    """A severed line: it comes out of its socket, hangs, and ends in bare copper."""
    r.joint("Torso")
    rnd = random.Random(7)
    r.cyl("st", .15, .1, (0, 0, .03), n=10, bevel=.015)
    r.cyl("inner", .115, .09, (0, 0, .1), n=10, bevel=0)
    path = [(0, 0, .1), (.02, -.03, .3), (.05, -.24, .4), (.09, -.46, .36)]
    r.tube("rub", path, .085, n=8, steps=4)
    r.tube("g", [(x + .055, y - .02, z + .06) for x, y, z in path], .02, n=4, steps=4)
    end = Vector(path[-1])
    way = (end - Vector(path[-2])).normalized()
    for i in range(9):  # the braid, frayed
        a = i * .698
        out = Vector((math.cos(a), 0, math.sin(a)))
        r.tube("torn", [tuple(end + out * .07 - way * .05), tuple(end + out * .11 + way * .05), tuple(end + out * .16 + way * rnd.uniform(.08, .16))], .017, n=3, steps=1)
    for i in range(8):
        a = i * .785 + .3
        out = Vector((math.cos(a), 0, math.sin(a)))
        l = rnd.uniform(.2, .36)
        r.tube("copper", [tuple(end + out * .03), tuple(end + out * .06 + way * l * .5), tuple(end + out * rnd.uniform(.08, .2) + way * l + Vector((0, -.05, 0)))], .013, n=3, steps=2)


def rounded(name, make):
    def fn(r):
        make(r)
        bend(r, .95)
    piece(name)(fn)


for _name, _make in (("cracksround", cracks), ("breachround", breach), ("gashround", gash), ("dentround", dent)):
    rounded(_name, _make)


@piece("ice")
def ice(r):
    """Frozen armour, broken: blocks and splinters."""
    r.joint("Torso")
    rnd = random.Random(17)
    for i in range(7):
        a, k = i * .9, .1 + .055 * i
        s = rnd.uniform(.13, .23)
        r.box("ice", (s, s * rnd.uniform(.9, 1.5), s * rnd.uniform(.9, 1.4)), (math.cos(a) * k, math.sin(a) * k, .05), (rnd.uniform(-40, 40), rnd.uniform(-40, 40), rnd.uniform(0, 90)), bevel=0, taper=(.45, .6), shift=(.03, .02))
    for i in range(5):
        a = i * 1.257 + .4
        r.loft("ice", [(0, .11, .09), (.3, .012, .012)], (math.cos(a) * .3, math.sin(a) * .3, .0), (-math.sin(a) * 50, math.cos(a) * 50, 0), corner=.3, n=1, bevel=0)
    for i in range(4):
        fissure(r, rnd, (0, 0, .02), i * 1.57 + .5, .55, .035, "pale", .016, "pale")


@piece("oil")
def oil(r):
    """What runs out of a burst seal."""
    r.joint("Torso")
    for x, l, w in ((0, .78, .085), (.11, .5, .055), (-.1, .34, .06), (.19, .27, .035)):
        r.ball("oil", w * 1.15, (x, -.03, .012), (1.1, 1.3, .5), u=8, v=5)
        r.loft("oil", [(0, w * 1.5, .05), (l * .6, w * .8, .045), (l, w * .6, .05)], (x, 0, .012), (90, 0, 0), corner=.8, n=2, bevel=0)
        r.ball("oil", w * .62, (x, -l, .02), (1, 1.5, .8), u=7, v=5)


@piece("scrap")
def scrap(r):
    """What flies off: a torn bit of plate."""
    r.joint("Torso")
    top = [Vector(p) for p in ((-.2, -.12, .02), (-.03, -.19, .0), (.19, -.1, .05), (.13, .06, .06), (.2, .17, .1), (-.02, .13, .03), (-.17, .19, .02))]
    low = [p - Vector((0, 0, .05)) for p in top]
    mid = Vector((0, 0, .03))
    n = len(top)
    raw(r, [("p", [top[i], top[(i + 1) % n], mid]) for i in range(n)] + [("pd", [low[(i + 1) % n], low[i], mid - Vector((0, 0, .05))]) for i in range(n)] + [("pe", [low[i], low[(i + 1) % n], top[(i + 1) % n], top[i]]) for i in range(n)])
