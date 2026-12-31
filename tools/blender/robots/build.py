"""
Builds the mesh robots: geometry -> game data (Luau), GLB files, a .blend and preview pictures.

  blender --background --factory-startup --python build.py -- [names or levels, 11-15...] [--preview DIR] [--export [--glb]]
  blender --background --factory-startup --python build.py -- --index      after exporting: rewrites the game's list

--export writes  src/ServerScriptService/Combat/RobotBodies/<Name>.luau  and  assets/robots/mesh/<Name>.blend (and .glb with --glb)
Adding or redesigning a robot: edit its function in roster/, run with --preview, then with --export, then --index.
"""
import bpy, bmesh, sys, os, math, struct, base64
import numpy as np
from mathutils import Matrix, Vector, noise
from mathutils.bvhtree import BVHTree
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import kit
import materials
import roster

ROBOTS = roster.load()
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
BODIES = os.path.join(REPO, "src", "ServerScriptService", "Combat", "RobotBodies")
GROUPS = ("armour", "metal", "shine", "glow", "glow2", "glow3")
FINISH = {"armour": "Painted", "metal": "Brushed", "shine": "Polished"}
MAX_TRIANGLES = 20000  # a whole robot, both arms and legs
RAYS = [Vector((math.cos(a) * math.sqrt(1 - z * z), math.sin(a) * math.sqrt(1 - z * z), z))
        for i in range(20) for z in [(i + .5) / 20] for a in [i * 2.399963]]


def lin(c):
    return tuple(v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4 for v in c)


def solid(r, joint, make):
    """A fresh mesh for `joint`, filled by make()."""
    kept, r.meshes = r.meshes, {}
    r.joint(joint)
    make()
    bm = r.meshes[joint]
    r.meshes = kept
    return bm


def chunks(r):
    """Shaded triangles per rig joint and group: {joint: {group: [(chunk id, mirrored, triangles)]}}. A limb is made once
    and used twice, so the game's data holds it once; numbers and one-sided gear (a shield) come on top."""
    out, count = {}, [0]
    marks = getattr(r, "marks", {})

    def add(joint, bm, *mirrored):
        for g, tris in shade(r, bm).items():
            count[0] += 1
            out.setdefault(joint, {}).setdefault(g, []).append((count[0], False, tris))
            for other in mirrored:
                flip = [tuple((Vector((-p.x, p.y, p.z)), Vector((-n.x, n.y, n.z)), c) for p, n, c in (t[0], t[2], t[1])) for t in tris]
                out.setdefault(other, {}).setdefault(g, []).append((count[0], True, flip))

    def drawn(joint, side):
        kept, r.marks = getattr(r, "marks", {}), {joint: marks[joint]}
        r.draw_marks(side)
        r.marks = kept
    for j in kit.JOINTS:
        if j not in kit.SIDED:
            if j in marks:
                r.at = j
                drawn(j, "L")
            add(j, r.meshes[j])
            continue
        add(j + "L", r.meshes[j], j + "R")
        for side in "LR":
            if j in marks:
                add(j + side, solid(r, j, lambda: drawn(j, side)))
            bm = r.meshes.get(j + side)
            if bm:
                if side == "R":
                    bm.transform(Matrix.Scale(-1, 4, (1, 0, 0)))
                    bmesh.ops.reverse_faces(bm, faces=bm.faces)
                add(j + side, bm)
    return out


def cull(bm):
    """Drops faces that nothing outside the joint can see (pieces overlap a lot inside)."""
    bm.normal_update()
    bm.verts.index_update()
    bm.faces.index_update()
    tree = BVHTree.FromBMesh(bm)
    gone = []
    for f in bm.faces:
        basis = f.normal.to_track_quat("Z", "Y").to_matrix()
        mid = f.calc_center_median()
        spots = [mid] + [v.co.lerp(mid, .12) for v in f.verts]
        if not any(tree.ray_cast(p + f.normal * .004, basis @ d)[0] is None for p in spots for d in RAYS[::2] + RAYS[-1:]):
            gone.append(f)
    bmesh.ops.delete(bm, geom=gone, context="FACES")


def shade(r, bm):
    """Triangles per group: [(positions, normals, colours)] per corner, with occlusion, grime and worn edges baked in."""
    cull(bm)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    bm.normal_update()
    edge = bm.faces.layers.int["edge"]
    bm.verts.index_update()
    bm.faces.index_update()
    tree = BVHTree.FromBMesh(bm)
    dark = {}

    def occlusion(v, n):
        key = (v.index, round(n.x, 1), round(n.y, 1), round(n.z, 1))
        if key not in dark:
            basis = n.to_track_quat("Z", "Y").to_matrix()
            start = v.co + n * .02
            dark[key] = sum(1 for d in RAYS if tree.ray_cast(start, basis @ d, .55)[0]) / len(RAYS)
        return dark[key]
    bm.verts.index_update()
    out = {g: [] for g in GROUPS}
    for f in bm.faces:
        slot = r.slots[f.material_index]
        group, base = r.paint[slot]
        corners = []
        for v in f.verts:
            n = Vector()
            for g in v.link_faces:  # area-weighted: flat faces stay flat, bevels round off
                if g.normal.dot(f.normal) > .87:
                    n += g.normal * g.calc_area()
            n = n.normalized() if n.length > 1e-9 else f.normal
            c = Vector(base) if not group.startswith("glow") else Vector((1, 1, 1))  # the game colours the glow
            if not group.startswith("glow"):
                if f[edge]:
                    c = c.lerp((c * 1.7).lerp(Vector((.86, .8, .72)), .5), .42 if group in ("armour", "paint", "base") else .16 * 1.5)
                patch = noise.noise(v.co * 2.3 + Vector((f.material_index * 7.1, 0, 0)))
                c *= 1 + r.grime * patch
                c *= 1 - .62 * occlusion(v, n)
                ref = getattr(r, "refs", {}).get(group)
                if ref:  # painted by the game: the mesh only holds how light each spot is
                    c = Vector([x / y for x, y in zip(c, ref)])
                    c = c.lerp(Vector((1, 1, 1)) * (.3 * c.x + .6 * c.y + .1 * c.z), .7)  # nearly grey: any colour goes over it
            corners.append((v.co.copy(), n, tuple(min(1, max(0, x)) for x in c)))
        for i in range(1, len(corners) - 1):
            out[group].append((corners[0], corners[i], corners[i + 1]))
    return {g: t for g, t in out.items() if t}


def game(v):
    return (-v[0], v[2], v[1])  # Blender -Y front, Z up -> Roblox -Z front, Y up


def pack(tris):
    """Little-endian: counts (verts, normals, colours, triangles) u16; verts i16 x3 (-2047..2047 fills half the box `size`
    around its centre); normals i8 x3; colours u8 x3; then the triangles' corners as three u16 lists (verts, normals,
    colours), each number stored as "how many back from the newest one" (0 = a new one). That packs to a third."""
    pts = np.array([game(c[0]) for t in tris for c in t])
    lo, hi = pts.min(0), pts.max(0)
    centre, size = (lo + hi) / 2, np.maximum(hi - lo, 1e-3)
    V, N, C, F = {}, {}, {}, []
    for t in tris:
        keys = [tuple(int(x) for x in np.round((np.array(game(c[0])) - centre) / size * 4094).clip(-2047, 2047)) for c in t]
        if len(set(keys)) < 3:
            continue  # squashed flat by the rounding
        row = [(V.setdefault(k, len(V)), N.setdefault(tuple(int(round(x * 63)) for x in game(n)), len(N)),
                C.setdefault(tuple(int(round(x * 255 / 3)) * 3 for x in c), len(C))) for k, (_, n, c) in zip(keys, t)]
        F.append([x[0] for x in row] + [x[1] for x in row] + [x[2] for x in row])
    data = struct.pack("<4H", len(V), len(N), len(C), len(F))
    data += np.array(list(V), "<i2").tobytes() + np.array(list(N), "i1").tobytes() + np.array(list(C), "u1").tobytes()
    for k in (0, 3, 6):
        top, codes = 0, []
        for f in F:
            for i in f[k:k + 3]:
                codes.append(top - i)
                top = max(top, i + 1)
        data += np.array(codes, "<u2").tobytes()
    return data, centre, size, len(F)


def vec(v):
    return "Vector3.new(%.4f, %.4f, %.4f)" % tuple(x + 0.0 for x in v)


def export(r, meshes):
    import zstandard
    parts, rows, blob, total = {}, [], b"", 0
    for joint, groups in meshes.items():
        for g, uses in groups.items():
            for i, mirrored, tris in uses:
                if not mirrored:
                    data, c, s, n = pack(tris)
                    parts[i] = ("\t\t{ At = %d, Triangles = %d, Centre = %s, Size = %s }," % (len(blob), n, vec(c), vec(s)), n)
                    blob += data
                total += parts[i][1]
            pts = np.array([game(c[0]) for _, _, tris in uses for t in tris for c in t])
            lo, hi = pts.min(0), pts.max(0)
            rows.append('\t\t{ Joint = "%s", Group = "%s", Use = { %s }, Centre = %s, Size = %s },'
                        % (joint, g, ", ".join(str(-i if m else i) for i, m, _ in uses), vec((lo + hi) / 2), vec(np.maximum(hi - lo, 1e-3))))
    text = base64.b64encode(zstandard.ZstdCompressor(level=19).compress(blob)).decode()
    joints = []
    for j, p in kit.TEMPLATES[r.template].items():
        for side, x in ((("L", 1), ("R", -1)) if j in kit.SIDED else (("", 1),)):
            joints.append("\t\t%s%s = %s," % (j, side, vec(game((p[0] * x, p[1], p[2])))))
    finish = {**FINISH, **r.finish}
    assert set(finish.values()) <= materials.FINISHES, finish
    used = {g for groups in meshes.values() for g in groups}
    looks = ["\t\t%s = Color3.fromRGB(%d, %d, %d)," % (g, *getattr(r, g)) if g.startswith("glow") else '\t\t%s = "%s",' % (g, finish[g]) for g in GROUPS if g in used]
    assert len(text) < 185000, "over Studio's 200,000 character script limit: simplify the robot"
    os.makedirs(BODIES, exist_ok=True)
    with open(os.path.join(BODIES, r.name + ".luau"), "w", newline="\n") as f:
        f.write("--!strict\n-- %s: mesh robot, %d triangles. Made by tools/blender/robots/build.py; don't edit by hand.\n\nreturn {\n" % (r.name, total))
        f.write('\tTemplate = "%s",\n\tTriangles = %d,\n\tLooks = {\n%s\n\t},\n' % (r.template, total, "\n".join(looks)))
        f.write("\tJoints = {\n%s\n\t},\n\tChunks = {\n%s\n\t},\n\tMeshes = {\n%s\n\t},\n\tData = \"%s\",\n}\n"
                % ("\n".join(joints), "\n".join(parts[i][0] for i in sorted(parts)), "\n".join(rows), text))
    print("EXPORT", r.name, "triangles", total, "meshes", len(rows), "chars", len(text))


def index():
    """The game's list of bodies: Shared/Combat/MeshRobots/Index.luau."""
    names = sorted((f[:-5] for f in os.listdir(BODIES) if f.endswith(".luau")), key=lambda n: ROBOTS[n][0])
    path = os.path.join(REPO, "src", "ReplicatedStorage", "Shared", "Combat", "MeshRobots", "Index.luau")
    with open(path, "w", newline="\n") as f:
        f.write("--!strict\n-- Characters with a modelled body, and their campaign level. Made by build.py --index; don't edit by hand.\n\nreturn table.freeze({\n%s\n}) :: { [string]: number }\n"
                % "\n".join("\t%s = %d," % (n, ROBOTS[n][0]) for n in names))
    print("INDEX", len(names))


def scene(r, meshes):
    """Blender objects parented at their joints, vertex-coloured, one material per group."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mats = {}
    for g in GROUPS:
        m = bpy.data.materials.new(r.name + "_" + g)
        m.use_nodes = True
        nt = m.node_tree
        b = nt.nodes["Principled BSDF"]
        a = nt.nodes.new("ShaderNodeVertexColor")
        a.layer_name = "Col"
        nt.links.new(a.outputs[0], b.inputs["Base Color"])
        b.inputs["Metallic"].default_value = {"armour": .35, "metal": .7, "shine": .9}.get(g, 0)
        b.inputs["Roughness"].default_value = {"armour": .48, "metal": .38, "shine": .25}.get(g, .5)
        if g.startswith("glow"):
            tint = (*lin([v / 255 for v in (getattr(r, g, None) or (255, 255, 255))]), 1)
            nt.links.remove(b.inputs["Base Color"].links[0])
            b.inputs["Base Color"].default_value = b.inputs["Emission Color"].default_value = tint
            b.inputs["Emission Strength"].default_value = 3
        mats[g] = m
    empties = {}
    t = kit.TEMPLATES[r.template]
    for j in kit.JOINTS:
        for side, x in ((("L", 1), ("R", -1)) if j in kit.SIDED else (("", 1),)):
            e = bpy.data.objects.new(j + side, None)
            bpy.context.scene.collection.objects.link(e)
            e.empty_display_size = .15
            p = kit.PARENT[j]
            if p:
                e.parent = empties[p + side if p in kit.SIDED else p]
            e.location = (t[j][0] * x, t[j][1], t[j][2])
            empties[j + side] = e
    for joint, groups in meshes.items():
        for g, uses in groups.items():
            tris = [t for u in uses for t in u[2]]
            me = bpy.data.meshes.new("%s_%s_%s" % (r.name, joint, g))
            me.from_pydata([tuple(c[0]) for tri in tris for c in tri], [], [(i, i + 1, i + 2) for i in range(0, len(tris) * 3, 3)])
            col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
            col.data.foreach_set("color", [x for tri in tris for c in tri for x in (*lin(c[2]), 1)])
            me.shade_smooth()
            me.normals_split_custom_set([tuple(c[1]) for tri in tris for c in tri])
            me.materials.append(mats[g])
            o = bpy.data.objects.new(me.name, me)
            bpy.context.scene.collection.objects.link(o)
            o.parent = empties[joint]
    return empties


def preview(r, empties, folder):
    pose = {"UpperArmL": (-14, -24, 0), "UpperArmR": (-14, 24, 0), "ForearmL": (-38, 12, 0), "ForearmR": (-38, -12, 0),
            "ThighL": (-6, -10, 0), "ThighR": (-6, 10, 0), "ShinL": (8, 4, 0), "ShinR": (8, -4, 0)}
    for n, a in pose.items():
        empties[n].rotation_euler = [math.radians(v) for v in a]
    s = bpy.context.scene
    s.render.engine = "BLENDER_EEVEE"
    s.view_settings.view_transform = "Standard"
    s.render.resolution_x, s.render.resolution_y = 520, 620
    w = bpy.data.worlds.new("w")
    s.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (.05, .055, .07, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 1.6
    for loc, power, size, col in (((-4, -6, 8), 520, 3, (1, .95, .9)), ((6, -3, 4), 220, 4, (.8, .88, 1)), ((2, 6, 7), 700, 2, (1, .85, .7)), ((-6, 4, 5), 420, 2, (.8, .9, 1))):
        d = bpy.data.lights.new("l", "AREA")
        d.energy, d.size, d.color = power, size, col
        o = bpy.data.objects.new("l", d)
        s.collection.objects.link(o)
        o.location = loc
        o.rotation_euler = (Vector((0, 0, 3)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, -.06))
    floor = bpy.data.materials.new("floor")
    floor.diffuse_color = (.05, .05, .06, 1)
    floor.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (.05, .05, .06, 1)
    bpy.context.active_object.data.materials.append(floor)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    s.collection.objects.link(cam)
    s.camera = cam
    cam.data.lens = 60
    for tag, loc in (("front", (3.6, -13.2, 3.6)), ("back", (-6.5, 11.5, 5))):
        cam.location = loc
        cam.rotation_euler = (Vector((0, 0, 3.05)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        s.render.filepath = os.path.join(folder, r.name + "_" + tag + ".png")
        bpy.ops.render.render(write_still=True)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if "--index" in args:
        return index()
    folder = args[args.index("--preview") + 1] if "--preview" in args else None
    levels = set()
    for a in args:
        if a[0].isdigit():
            lo, _, hi = a.partition("-")
            levels |= set(range(int(lo), int(hi or lo) + 1))
    names = [n for n, (level, _) in ROBOTS.items() if n in args or level in levels] or list(ROBOTS)
    for name in names:
        r = ROBOTS[name][1]()
        meshes = chunks(r)
        total = sum(len(u[2]) for g in meshes.values() for us in g.values() for u in us)
        print("ROBOT", ROBOTS[name][0], name, total, {j: sum(len(u[2]) for us in g.values() for u in us) for j, g in meshes.items() if not j.endswith("R")})
        assert total <= MAX_TRIANGLES, name + " is too heavy: %d" % total
        empties = scene(r, meshes)
        if "--export" in args:
            export(r, meshes)
            out = os.path.join(REPO, "assets", "robots", "mesh")
            os.makedirs(out, exist_ok=True)
            bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out, name + ".blend"), compress=True)
            if "--glb" in args:  # for other apps or an upload; not kept in git
                bpy.ops.export_scene.gltf(filepath=os.path.join(out, name + ".glb"), export_format="GLB", export_yup=True)
        if folder:
            preview(r, empties, folder)


if __name__ == "__main__":
    main()
