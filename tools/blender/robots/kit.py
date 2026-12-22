"""
IRONCLASH mesh robot kit (Blender 5.x). Owner: Person 2 (Combat).

Helpers that build bevelled hard-surface geometry on the combat rig's joints. A robot file (practice_dummy.py, ...)
calls them; build.py turns the result into game data, GLB files and previews.

Conventions (same as ../combat_rig.py): 1 unit = 1 stud, the robot faces -Y, up is +Z, its LEFT is +X.
Everything is placed relative to a joint. UpperArm, Forearm, Thigh and Shin are modelled once, for the left side
(+X = outward); the game mirrors them for the right.

Every face has a paint slot (Robot.paint): a colour and a group. Groups become separate meshes:
  armour  painted plates        metal  bare mechanical parts        shine  polished gold, titanium, chrome
  glow / glow2 / glow3  neon, coloured by the game
What a group looks like in the game (painted, weathered, stone, carbon...) is the robot's `finish`, see materials.py.
"""
import bmesh
import math
from mathutils import Matrix, Vector, Euler, noise
from mathutils.bvhtree import BVHTree

JOINTS = ("Hips", "Torso", "Head", "UpperArm", "Forearm", "Thigh", "Shin")
SIDED = ("UpperArm", "Forearm", "Thigh", "Shin")

# Body templates: where the joints sit (left side, relative to the parent joint). Leg lengths never change, so feet
# meet the ground in every animation.
TEMPLATES = {
    # name: shoulder x, shoulder z, head y, head z, hip x
    n: {"Hips": (0, 0, 2.6), "Torso": (0, 0, .35), "Head": (0, hy, hz), "UpperArm": (ax, 0, az), "Forearm": (0, 0, -.95),
        "Thigh": (lx, 0, -.3), "Shin": (0, 0, -1.1)}
    for n, ax, az, hy, hz, lx in (
        ("Light", 1.26, 1.58, 0, 1.92, .44), ("Athletic", 1.34, 1.6, 0, 1.92, .46), ("Standard", 1.5, 1.6, 0, 1.95, .55),
        ("Heavy", 1.7, 1.62, -.06, 1.93, .62), ("Titan", 1.86, 1.62, -.12, 1.9, .68))
}
PARENT = {"Hips": None, "Torso": "Hips", "Head": "Torso", "UpperArm": "Torso", "Forearm": "UpperArm", "Thigh": "Hips", "Shin": "Thigh"}


def rad(rot):
    return Euler([math.radians(a) for a in rot], "XYZ").to_matrix().to_4x4()


def rrect(w, d, corner, n):
    """Rounded rectangle, counter-clockwise from above. corner 0..1; n points per corner (1 = sharp)."""
    hw, hd = w / 2, d / 2
    r = min(hw, hd) * corner
    if r < 1e-4 or n < 2:
        return [(hw, -hd), (hw, hd), (-hw, hd), (-hw, -hd)]
    out = []
    for cx, cy, a0 in ((hw - r, -hd + r, -90), (hw - r, hd - r, 0), (-hw + r, hd - r, 90), (-hw + r, -hd + r, 180)):
        for i in range(n):
            a = math.radians(a0 + 90 * i / (n - 1))
            out.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return out


class Robot:
    def __init__(self, name, template, paint, glow, glow2=None, grime=.0, glow3=None, finish=None):
        self.name, self.template, self.grime = name, template, grime
        self.slots = list(paint)
        self.paint = paint  # slot: (group, (r, g, b) sRGB 0..1)
        self.glow, self.glow2, self.glow3, self.finish = glow, glow2, glow3, finish or {}
        self.meshes = {}
        self.at = None

    # ---- plumbing
    def joint(self, name):
        """Where the next shapes go. "ForearmL" or "ForearmR" (any arm or leg joint) adds to one side only; both are still
        modelled as if they were the left one, +X outward."""
        assert name in JOINTS or (name[:-1] in SIDED and name[-1] in "LR"), name
        self.at = name
        if name not in self.meshes:
            bm = bmesh.new()
            bm.faces.layers.int.new("edge")
            self.meshes[name] = bm
        return self

    def _add(self, bm, slot, loc=(0, 0, 0), rot=(0, 0, 0), bevel=.03, segs=1, mir=False, sharp=28):
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        edge = bm.faces.layers.int.new("edge")
        if bevel > 0:
            edges = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > math.radians(sharp)]
            if edges:
                made = bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=segs, profile=.65, affect="EDGES", clamp_overlap=True)
                for f in made["faces"]:
                    f[edge] = 1
        index = self.slots.index(slot)
        for f in bm.faces:
            f.material_index = index
        bm.transform(Matrix.Translation(loc) @ rad(rot))
        self._join(bm)
        if mir:
            bm.transform(Matrix.Scale(-1, 4, (1, 0, 0)))
            bmesh.ops.reverse_faces(bm, faces=bm.faces)
            self._join(bm)
        bm.free()

    def _join(self, bm):
        out = self.meshes[self.at]
        le, ls = out.faces.layers.int["edge"], bm.faces.layers.int["edge"]
        verts = {v: out.verts.new(v.co) for v in bm.verts}
        for f in bm.faces:
            if f.calc_area() < 1e-7:
                continue
            try:
                g = out.faces.new([verts[v] for v in f.verts])
            except ValueError:
                continue
            g.material_index, g[le] = f.material_index, f[ls]

    # ---- shapes
    def box(self, slot, size, loc=(0, 0, 0), rot=(0, 0, 0), bevel=.03, taper=(1, 1), shift=(0, 0), **kw):
        """A block whose top can be narrower (taper x, y) and moved (shift x, y)."""
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1)
        for v in bm.verts:
            top = v.co.z > 0
            v.co = Vector((v.co.x * size[0] * (taper[0] if top else 1) + (shift[0] if top else 0),
                           v.co.y * size[1] * (taper[1] if top else 1) + (shift[1] if top else 0), v.co.z * size[2]))
        self._add(bm, slot, loc, rot, bevel, **kw)

    def loft(self, slot, secs, loc=(0, 0, 0), rot=(0, 0, 0), bevel=.03, corner=.4, n=3, cap=True, **kw):
        """Skin over rounded rectangles stacked up +Z: (z, width, depth[, centre x, centre y[, corner]])."""
        bm = bmesh.new()
        rings = []
        for s in secs:
            cx, cy = (s[3], s[4]) if len(s) > 4 else (0, 0)
            c = s[5] if len(s) > 5 else corner
            rings.append([bm.verts.new((x + cx, y + cy, s[0])) for x, y in rrect(s[1], s[2], max(c, .02), n)])
        k = len(rings[0])
        for a, b in zip(rings, rings[1:]):
            for i in range(k):
                bm.faces.new((a[i], a[(i + 1) % k], b[(i + 1) % k], b[i]))
        if cap:
            bm.faces.new(rings[0][::-1])
            bm.faces.new(rings[-1])
        self._add(bm, slot, loc, rot, bevel, **kw)

    def poly(self, slot, pts, thick, loc=(0, 0, 0), rot=(0, 0, 0), bevel=.025, tip=1.0, **kw):
        """A flat plate: outline in X/Z, thickness along Y. tip < 1 makes the front (-Y) face smaller."""
        bm = bmesh.new()
        cx, cz = sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts)
        a = [bm.verts.new((cx + (x - cx) * tip, -thick / 2, cz + (z - cz) * tip)) for x, z in pts]
        b = [bm.verts.new((x, thick / 2, z)) for x, z in pts]
        k = len(pts)
        bm.faces.new(a)
        bm.faces.new(b[::-1])
        for i in range(k):
            bm.faces.new((a[i], b[i], b[(i + 1) % k], a[(i + 1) % k]))
        self._add(bm, slot, loc, rot, bevel, **kw)

    def panel(self, slot, rows, thick=.08, loc=(0, 0, 0), rot=(0, 0, 0), bevel=.025, **kw):
        """Curved armour: a grid of points (outside surface) given thickness inwards."""
        bm = bmesh.new()
        rows = [[Vector(p) for p in r] for r in rows]
        h, w = len(rows), len(rows[0])
        mid = sum((p for r in rows for p in r), Vector()) / (h * w)
        nor = [[None] * w for _ in range(h)]
        total = Vector()
        for i in range(h):
            for j in range(w):
                du = rows[i][min(j + 1, w - 1)] - rows[i][max(j - 1, 0)]
                dv = rows[min(i + 1, h - 1)][j] - rows[max(i - 1, 0)][j]
                nor[i][j] = du.cross(dv).normalized()
                total += nor[i][j]
        sign = 1 if total.dot(kw.pop("out", Vector((mid.x, mid.y, 0)))) >= 0 else -1
        top = [[bm.verts.new(p) for p in r] for r in rows]
        low = [[bm.verts.new(rows[i][j] - nor[i][j] * sign * thick) for j in range(w)] for i in range(h)]
        for i in range(h - 1):
            for j in range(w - 1):
                bm.faces.new((top[i][j], top[i][j + 1], top[i + 1][j + 1], top[i + 1][j]))
                bm.faces.new((low[i][j], low[i + 1][j], low[i + 1][j + 1], low[i][j + 1]))
        rim = [(0, j) for j in range(w)] + [(i, w - 1) for i in range(1, h)] + [(h - 1, j) for j in range(w - 2, -1, -1)] + [(i, 0) for i in range(h - 2, 0, -1)]
        for (a, b), (c, d) in zip(rim, rim[1:] + rim[:1]):
            bm.faces.new((top[a][b], low[a][b], low[c][d], top[c][d]))
        self._add(bm, slot, loc, rot, bevel, sharp=40, **kw)

    def cyl(self, slot, r, h, loc=(0, 0, 0), rot=(0, 0, 0), n=12, bevel=.02, r2=None, **kw):
        """Cylinder along Z (rot turns it): r at the bottom, r2 at the top."""
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=n, radius1=r, radius2=r if r2 is None else r2, depth=h)
        self._add(bm, slot, loc, rot, bevel, sharp=50, **kw)

    def ball(self, slot, r, loc=(0, 0, 0), scale=(1, 1, 1), rot=(0, 0, 0), u=12, v=8, **kw):
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=u, v_segments=v, radius=r)
        bm.transform(Matrix.Diagonal((*scale, 1)))
        self._add(bm, slot, loc, rot, 0, **kw)

    def ring(self, slot, R, r, loc=(0, 0, 0), rot=(0, 0, 0), n=16, m=6, **kw):
        bm = bmesh.new()
        rings = []
        for i in range(n):
            a = 2 * math.pi * i / n
            rings.append([bm.verts.new(((R + r * math.cos(b)) * math.cos(a), (R + r * math.cos(b)) * math.sin(a), r * math.sin(b)))
                          for b in (2 * math.pi * j / m for j in range(m))])
        for i in range(n):
            for j in range(m):
                bm.faces.new((rings[i][j], rings[(i + 1) % n][j], rings[(i + 1) % n][(j + 1) % m], rings[i][(j + 1) % m]))
        self._add(bm, slot, loc, rot, 0, **kw)

    def tube(self, slot, pts, r, n=6, steps=4, **kw):
        """A cable or pipe through points."""
        p = [Vector(q) for q in pts]
        path = []
        for i in range(len(p) - 1):
            a, b, c, d = p[max(i - 1, 0)], p[i], p[i + 1], p[min(i + 2, len(p) - 1)]
            for s in range(steps):
                t = s / steps
                path.append(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
        path.append(p[-1])
        bm = bmesh.new()
        rings, side = [], None
        for i, q in enumerate(path):
            t = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
            side = (side - t * side.dot(t)).normalized() if side else t.orthogonal().normalized()
            up = t.cross(side)
            rings.append([bm.verts.new(q + (side * math.cos(a) + up * math.sin(a)) * r) for a in (2 * math.pi * j / n for j in range(n))])
        for a, b in zip(rings, rings[1:]):
            for j in range(n):
                bm.faces.new((a[j], a[(j + 1) % n], b[(j + 1) % n], b[j]))
        bm.faces.new(rings[0][::-1])
        bm.faces.new(rings[-1])
        self._add(bm, slot, bevel=0, **kw)

    def rod(self, slot, a, b, r, n=8, bevel=.01, **kw):
        a, b = Vector(a), Vector(b)
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=n, radius1=r, radius2=r, depth=(b - a).length)
        bm.transform(Matrix.Translation((a + b) / 2) @ (b - a).to_track_quat("Z", "Y").to_matrix().to_4x4())
        self._add(bm, slot, bevel=bevel, sharp=50, **kw)

    def piston(self, a, b, r=.06, body="dark", shaft="chrome", **kw):
        """Hydraulic cylinder: thick body from a, thin bright shaft to b."""
        a, b = Vector(a), Vector(b)
        m = a.lerp(b, .55)
        self.rod(body, a, m, r, **kw)
        self.rod(shaft, m, b, r * .5, n=6, bevel=0, **kw)

    def bolt(self, loc, rot=(90, 0, 0), r=.05, slot="chrome", **kw):
        self.cyl(slot, r, r * .8, loc, rot, n=6, bevel=r * .25, **kw)

    def strap(self, slot, pts, width, thick=.05, samples=14, lift=.012, **kw):
        """A band laid on the front of what this joint has so far; pts are (x, z)."""
        tree = BVHTree.FromBMesh(self.meshes[self.at])
        p = [Vector((x, 0, z)) for x, z in pts]
        length = sum((b - a).length for a, b in zip(p, p[1:]))
        line = []
        for i in range(samples + 1):
            d = length * i / samples
            for a, b in zip(p, p[1:]):
                l = (b - a).length
                if d <= l + 1e-6:
                    line.append(a.lerp(b, min(1, d / l)))
                    break
                d -= l
        rows = []
        for i, q in enumerate(line):
            t = (line[min(i + 1, samples)] - line[max(i - 1, 0)]).normalized()
            side = Vector((-t.z, 0, t.x)) * width / 2
            row = []
            for s in (-1, 0, 1):
                at = q + side * s
                hit = tree.ray_cast(Vector((at.x, -6, at.z)), Vector((0, 1, 0)))[0]
                row.append([at.x, hit.y if hit else None, at.z])
            rows.append(row)
        flat = [c[1] for r in rows for c in r if c[1] is not None]
        for r in rows:
            ys = [c[1] for c in r if c[1] is not None]
            for c in r:
                c[1] = (min(ys) if ys else max(flat))
        ys = [r[1][1] for r in rows]
        for i, r in enumerate(rows):  # smooth along the band, never below the surface
            y = min(ys[i], sum(ys[max(0, i - 1):i + 2]) / len(ys[max(0, i - 1):i + 2])) - lift - thick
            for c in r:
                c[1] = y
        self.panel(slot, rows, thick + .03, bevel=.012, out=Vector((0, -1, 0)), **kw)

    # ---- shared mechanical components
    def bellows(self, slot, r, z0, z1, count, depth=.9):
        """A ribbed flexible section (waist, neck)."""
        secs, step = [], (z1 - z0) / (count * 2)
        for i in range(count * 2 + 1):
            w = r * (2 if i % 2 else 1.68)
            secs.append((z0 + step * i, w, w * depth))
        self.loft(slot, secs, bevel=0, corner=.95, n=4)

    def hinge(self, r, width, loc=(0, 0, 0), cap="trim", core="dark"):
        """A round joint across X with a bright cap and bolt on its outer side."""
        self.cyl(core, r, width, loc, (0, 90, 0), n=14, bevel=.03)
        for s in (-1, 1):
            at = (loc[0] + s * (width / 2 + .015), loc[1], loc[2])
            self.cyl(cap, r * .72, .06, at, (0, 90, 0), n=12, bevel=.02)
            self.cyl("chrome", r * .3, .05, (at[0] + s * .035, at[1], at[2]), (0, 90, 0), n=6, bevel=.01)

    # ---- paint details (flat faces floating just above a surface: two triangles each, no bevel)
    def decal(self, slot, pts, loc=(0, 0, 0), rot=(0, 0, 0), **kw):
        """A painted shape: outline in X/Z facing -Y."""
        bm = bmesh.new()
        edge = bm.faces.layers.int.new("edge")
        f = bm.faces.new([bm.verts.new((x, 0, z)) for x, z in pts])
        f.normal_update()
        flip = f.normal.y > 0
        if flip:
            f.normal_flip()
        f[edge] = 0
        f.material_index = self.slots.index(slot)
        bm.transform(Matrix.Translation(loc) @ rad(rot))
        self._join(bm)
        if kw.get("mir"):
            bm.transform(Matrix.Scale(-1, 4, (1, 0, 0)))
            bmesh.ops.reverse_faces(bm, faces=bm.faces)
            self._join(bm)
        bm.free()

    def mark(self, slot, text, height, loc, rot=(0, 0, 0)):
        """Stencilled number. Kept apart so that the right-hand copy isn't mirror writing."""
        self.marks = getattr(self, "marks", {})
        self.marks.setdefault(self.at, []).append((slot, text, height, loc, rot))

    def draw_marks(self, side):
        for joint, marks in getattr(self, "marks", {}).items():
            self.at = joint
            for slot, text, h, loc, rot in marks:
                if side == "R":
                    loc, rot = (-loc[0], loc[1], loc[2]), (rot[0], -rot[1], -rot[2])
                frame = Matrix.Translation(loc) @ rad(rot)
                w, t = h * .58, h * .17
                step = w + h * .2
                for i, ch in enumerate(text):
                    ox = (i - (len(text) - 1) / 2) * step
                    for x0, z0, x1, z1 in SEGMENTS[ch]:
                        a, b = (ox + (x0 - .5) * (w - t) - t / 2, (z0 - .5) * (h - t) - t / 2), (ox + (x1 - .5) * (w - t) + t / 2, (z1 - .5) * (h - t) + t / 2)
                        bm = bmesh.new()
                        bm.faces.layers.int.new("edge")
                        f = bm.faces.new([bm.verts.new((x, 0, z)) for x, z in ((a[0], a[1]), (b[0], a[1]), (b[0], b[1]), (a[0], b[1]))])
                        f.material_index = self.slots.index(slot)
                        bm.transform(frame)
                        self._join(bm)
                        bm.free()


# Strokes of each digit, bottom-left to top-right, in a unit box.
_S = {"t": (0, 1, 1, 1), "m": (0, .5, 1, .5), "b": (0, 0, 1, 0), "ul": (0, .5, 0, 1), "ur": (1, .5, 1, 1), "ll": (0, 0, 0, .5), "lr": (1, 0, 1, .5)}
SEGMENTS = {d: [_S[s] for s in segs.split()] for d, segs in {
    "0": "t b ul ur ll lr", "1": "ur lr", "2": "t ur m ll b", "3": "t m b ur lr", "4": "ul m ur lr", "5": "t ul m lr b",
    "6": "t ul m ll lr b", "7": "t ur lr", "8": "t m b ul ur ll lr", "9": "t m b ul ur lr"}.items()}


def _scuff(self, slot, w, h, loc=(0, 0, 0), rot=(0, 0, 0), seed=1, n=11, **kw):
    """A ragged patch of rust or bare metal, w x h, with a few chips next to it."""
    import random
    rnd = random.Random(seed)
    pts = []
    for i in range(n):
        a = 2 * math.pi * i / n
        k = rnd.uniform(.38, 1) if i % 2 else rnd.uniform(.75, 1)
        pts.append((math.cos(a) * w / 2 * k, math.sin(a) * h / 2 * k))
    self.decal(slot, pts, loc, rot, **kw)
    turn = rad(rot)
    for _ in range(2):
        a, s = rnd.uniform(0, 6.28), rnd.uniform(.05, .1)
        at = Vector(loc) + turn @ Vector((math.cos(a) * w * .6, 0, math.sin(a) * h * .62))
        self.decal(slot, [(-s, -s * .4), (s * .7, -s * .5), (s, s * .3), (-s * .3, s * .6)], at, rot, **kw)


Robot.scuff = _scuff
