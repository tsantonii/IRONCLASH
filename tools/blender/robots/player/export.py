"""
Player parts -> game data: src/ServerScriptService/Combat/PartBodies/<id>.luau, each with these sections:
  Full, Lite   the model, and the same with plain edges
  Crack        glowing cracks over its plates     Patch   blotches (rust, moss, frost)
and Anchors: where a finish may grow something.
"""
import os, base64, math, random
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import build as B
import kit
import materials
import player

FOLDER = os.path.join(B.REPO, "src", "ServerScriptService", "Combat", "PartBodies")
INDEX = os.path.join(B.REPO, "src", "ReplicatedStorage", "Shared", "Combat", "MeshRobots", "PartIndex.luau")
# joint, from here, looking this way, and which way the piece should lean
ANCHORS = {
    "Shell": (("UpperArm", (.34, .16, 3), (0, 0, -1), (.3, .1, 1)), ("UpperArm", (.1, -.24, 3), (0, 0, -1), (-.1, -.2, 1)), ("Torso", (.64, -3, 1.6), (0, 1, 0), (.3, -1, .5)), ("Torso", (-.7, -3, 1.0), (0, 1, 0), (-.3, -1, .1))),
    "Skeleton": (("Shin", (.12, -3, -.3), (0, 1, 0), (.2, -1, .6)), ("Thigh", (3, -.1, -.4), (-1, 0, 0), (1, 0, .4)), ("UpperArm", (3, 0, -.44), (-1, 0, 0), (1, 0, .3)), ("Shin", (3, .05, -.6), (-1, 0, 0), (1, 0, .2))),
    "Systems": (("Forearm", (3, .05, -.44), (-1, 0, 0), (1, 0, .4)), ("Forearm", (.04, -3, -.3), (0, 1, 0), (0, -1, .5)), ("Torso", (.52, .22, 5), (0, 0, -1), (.2, .2, 1)), ("Torso", (-.56, -3, .3), (0, 1, 0), (-.4, -1, .2))),
    "Neuroptics": (("Head", (.02, .1, 5), (0, 0, -1), (0, .1, 1)), ("Head", (-.32, .12, 5), (0, 0, -1), (-.5, 0, 1)), ("Head", (.32, .12, 5), (0, 0, -1), (.5, 0, 1)), ("Head", (3, .14, .46), (-1, 0, 0), (1, .2, .2))),
    "Wiring": (("Torso", (.3, .9, 5), (0, 0, -1), (.3, .3, 1)), ("Torso", (-.3, .9, 5), (0, 0, -1), (-.3, .3, 1)), ("Torso", (.0, 5, 1.0), (0, -1, 0), (0, 1, .3)), ("UpperArm", (3, .41, -.45), (-1, 0, 0), (1, .3, 0))),
}


def bodies(meshes, solid=("paint", "base", "fixed", "accent")):
    """The outside of each unmirrored joint: {joint: (BVH, triangles)}."""
    out = {}
    for joint, groups in meshes.items():
        if joint.endswith("R"):
            continue
        tris = [t for g, uses in groups.items() if g in solid for u in uses for t in u[2]]
        if tris:
            out[joint] = BVHTree.FromPolygons([c[0] for t in tris for c in t], [(i, i + 1, i + 2) for i in range(0, len(tris) * 3, 3)]), tris
    return out


def overlay(meshes, seed, kind):
    """Strips or blotches lying on the plates, made once per limb and mirrored."""
    rnd = random.Random(seed)
    out, count = {}, 0
    for joint, (tree, tris) in bodies(meshes, ("paint", "base")).items():
        flat = []
        for t in tris:
            n = (t[1][0] - t[0][0]).cross(t[2][0] - t[0][0])
            if n.length > 1e-6 and n.normalized().z > -.5:
                flat.append((n.length / 2, t, n.normalized()))
        area = sum(f[0] for f in flat)
        if area < .3:
            continue
        faces = []

        def add(a, b, c, n, shade):
            if (b - a).cross(c - a).dot(n) < 0:
                b, c = c, b
            faces.append(tuple((p.copy(), n, (shade,) * 3) for p in (a, b, c)))

        def on(p, n, lift):
            hit, m, _, d = tree.find_nearest(p)
            return (hit + m * lift, m) if hit and m.dot(n) > .55 and d < .08 else (None, None)
        target = min(9, max(3, int(area * (1.5 if kind == "Crack" else 1.8))))
        for _ in range(target * 6):
            if target == 0:
                break
            _, t, n = rnd.choices(flat, [f[0] for f in flat])[0]
            u, v = rnd.random(), rnd.random()
            if u + v > 1:
                u, v = 1 - u, 1 - v
            at = t[0][0] + (t[1][0] - t[0][0]) * u + (t[2][0] - t[0][0]) * v
            made = []
            if kind == "Crack":
                heading = n.orthogonal().normalized()
                heading.rotate(__import__("mathutils").Quaternion(n, rnd.uniform(0, 6.28)))
                steps, wide, rows = rnd.randint(4, 6), rnd.uniform(.026, .044), []
                p, m = on(at, n, .012)
                for i in range(steps + 1):
                    if p is None:
                        break
                    side = m.cross(heading).normalized() * wide * (1 - i / steps) * (.75 + .5 * (i % 2)) * .5
                    rows.append((p - side, p + side, m))
                    heading = (heading + m.cross(heading) * rnd.uniform(.5, 1.0) * (1 if i % 2 else -1)).normalized()
                    p, m = on(p + heading * rnd.uniform(.09, .16), m, .012)
                if len(rows) >= 3:
                    for (a, b, na), (c, d, _) in zip(rows, rows[1:]):
                        made += [(a, b, c, na, 1), (b, d, c, na, 1)]
            else:
                x = n.orthogonal().normalized()
                y = n.cross(x)
                R, k, ring = rnd.uniform(.09, .2), 7, []
                mid, m = on(at, n, .01)
                for i in range(k):
                    a = 2 * math.pi * i / k
                    q = R * (rnd.uniform(.45, 1) if i % 2 else rnd.uniform(.8, 1.1))
                    ring.append(on(at + x * math.cos(a) * q + y * math.sin(a) * q, n, .01)[0])
                if mid and all(ring):
                    s = rnd.uniform(.62, 1)
                    made = [(mid, ring[i], ring[(i + 1) % k], n, s) for i in range(k)]
            if made:
                target -= 1
                for f in made:
                    add(*f)
        if faces:
            count += 1
            out[joint] = {"glow" if kind == "Crack" else "patch": [(count, False, faces)]}
            if joint.endswith("L"):
                flip = [tuple((Vector((-p.x, p.y, p.z)), Vector((-n.x, n.y, n.z)), c) for p, n, c in (t[0], t[2], t[1])) for t in faces]
                out[joint[:-1] + "R"] = {"glow" if kind == "Crack" else "patch": [(count, True, flip)]}
    return out


def anchors(id, meshes):
    out = []
    solid = bodies(meshes, player.GROUPS)
    for joint, start, look, lean in ANCHORS.get(id.split("_")[0], ()):
        key = joint + "L" if joint in kit.SIDED else joint
        hit = None
        if key in solid:
            tree = solid[key][0]
            for dx, dy in ((0, 0), (.12, 0), (-.12, 0), (0, .12), (0, -.12), (.2, .2), (-.2, -.2)):
                o = Vector((dx, dy, 0)) if abs(look[2]) else Vector((dx * abs(look[1]), dx * abs(look[0]), dy))
                hit = tree.ray_cast(Vector(start) + o, Vector(look))[0]
                if hit:
                    break
        if hit:
            out.append((joint, hit, Vector(lean).normalized()))
    return out


def section(meshes):
    import zstandard
    parts, rows, blob, total = {}, [], b"", 0
    for joint, groups in meshes.items():
        for g, uses in groups.items():
            for i, mirrored, tris in uses:
                if not mirrored:
                    data, c, s, n = B.pack(tris)
                    parts[i] = ("\t\t\t\t{ At = %d, Triangles = %d, Centre = %s, Size = %s }," % (len(blob), n, B.vec(c), B.vec(s)), n)
                    blob += data
                total += parts[i][1]
            pts = np.array([B.game(c[0]) for _, _, tris in uses for t in tris for c in t])
            lo, hi = pts.min(0), pts.max(0)
            rows.append('\t\t\t\t{ Joint = "%s", Group = "%s", Use = { %s }, Centre = %s, Size = %s },'
                        % (joint, g, ", ".join(str(-i if m else i) for i, m, _ in uses), B.vec((lo + hi) / 2), B.vec(np.maximum(hi - lo, 1e-3))))
    text = base64.b64encode(zstandard.ZstdCompressor(level=19).compress(blob)).decode()
    return "{\n\t\t\tTriangles = %d,\n\t\t\tChunks = {\n%s\n\t\t\t},\n\t\t\tMeshes = {\n%s\n\t\t\t},\n\t\t\tData = \"%s\",\n\t\t}" % (total, "\n".join(parts[i][0] for i in sorted(parts)), "\n".join(rows), text), total, len(rows)


def rgb(c):
    return "Color3.fromRGB(%d, %d, %d)" % tuple(round(x) for x in c)


def make(id, lite, chunks):
    player.LITE = lite
    r = player.PARTS[id]()
    player.LITE = False
    r.meshes = {j: m for j, m in r.meshes.items() if m is not None}
    return r, chunks(r)


def run(ids, chunks):
    os.makedirs(FOLDER, exist_ok=True)
    for id in ids:
        r, full = make(id, False, chunks)
        sections = {"Full": full}
        if not id.startswith("Extra_"):
            sections["Lite"] = make(id, True, chunks)[1]
        if id.split("_")[0] in ("Skeleton", "Systems", "Neuroptics", "Shell"):
            sections["Crack"], sections["Patch"] = overlay(full, id + "c", "Crack"), overlay(full, id + "p", "Patch")
        finish = r.look["f"]
        assert finish in materials.FINISHES, finish
        look = ["\t\tFinish = \"%s\"," % finish]
        for key, colour in (("Paint", [x * 255 for x in r.refs["paint"]]), ("Base", [x * 255 for x in r.refs["base"]]), ("Accent", r.look.get("a")), ("Glow", r.look.get("g"))):
            if colour:
                look.append("\t\t%s = %s," % (key, rgb(colour)))
        spots = ["\t\t{ Joint = \"%s\", At = %s, Out = %s }," % (j, B.vec(B.game(p)), B.vec(B.game(o))) for j, p, o in anchors(id, full)]
        texts, note = [], []
        for name, meshes in sections.items():
            if meshes:
                text, total, count = section(meshes)
                texts.append("\t\t%s = %s," % (name, text))
                note.append("%s %d/%d" % (name, total, count))
        joints = ""
        if id == "Frame":
            rows = []
            for j, p in kit.TEMPLATES["Player"].items():
                for side, x in ((("L", 1), ("R", -1)) if j in kit.SIDED else (("", 1),)):
                    rows.append("\t\t%s%s = %s," % (j, side, B.vec(B.game((p[0] * x, p[1], p[2])))))
            joints = "\tJoints = {\n%s\n\t},\n" % "\n".join(rows)
        body = "--!strict\n-- %s: player robot part (triangles/meshes: %s). Made by tools/blender/robots/player; don't edit by hand.\n\nreturn {\n\tLook = {\n%s\n\t},\n%s\tAnchors = {%s},\n\tSections = {\n%s\n\t},\n}\n" % (
            id, ", ".join(note), "\n".join(look), joints, "\n%s\n\t" % "\n".join(spots) if spots else "", "\n".join(texts))
        assert len(body) < 195000, id
        with open(os.path.join(FOLDER, id + ".luau"), "w", newline="\n") as f:
            f.write(body)
        print("EXPORT", id, ", ".join(note), "chars", len(body), "anchors", len(spots))


def index():
    import re
    ids = sorted(f[:-5] for f in os.listdir(FOLDER) if f.endswith(".luau"))
    rows = []
    for id in ids:
        with open(os.path.join(FOLDER, id + ".luau")) as f:
            text = f.read()
        look = re.search(r"\tLook = \{\n(.*?)\n\t\},", text, re.S)[1].replace("\n\t\t", " ").strip()
        spots = re.search(r"\tAnchors = \{(.*?)\},\n\tSections", text, re.S)[1].replace("\n\t\t", " ").strip()
        rows.append("\t%s = { %s Anchors = { %s } }," % (id, look, spots))
    with open(INDEX, "w", newline="\n") as f:
        f.write("--!strict\n-- Player robot parts that have a model: their own paint and where finishes may grow something. Made by player/build.py --index; don't edit by hand.\n\nreturn table.freeze({\n%s\n}) :: { [string]: any }\n" % "\n".join(rows))
    print("INDEX", len(ids))
