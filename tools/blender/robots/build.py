"""
Builds the mesh robots: geometry -> game data (Luau), GLB files, a .blend and preview pictures.

  blender --background --factory-startup --python build.py -- [names...] [--preview DIR] [--export]

--export writes  src/ReplicatedStorage/Shared/Combat/MeshRobots/<Name>.luau  and  assets/robots/mesh/<Name>.{glb,blend}
Adding a robot: copy practice_dummy.py, add it to ROBOTS, run with --preview, then with --export.
"""
import bpy, bmesh, sys, os, math, struct, base64, importlib
import numpy as np
from mathutils import Matrix, Vector, noise
from mathutils.bvhtree import BVHTree
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import kit

ROBOTS = {"PracticeDummy": "practice_dummy", "NeonViper": "neon_viper", "BlockBoss": "block_boss"}
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
GROUPS = ("armour", "metal", "glow", "glow2")
MAX_TRIANGLES = 14000  # a whole robot, both arms and legs
RAYS = [Vector((math.cos(a) * math.sqrt(1 - z * z), math.sin(a) * math.sqrt(1 - z * z), z))
        for i in range(20) for z in [(i + .5) / 20] for a in [i * 2.399963]]


def lin(c):
    return tuple(v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4 for v in c)


def sides(r):
    """Finished bmeshes by rig joint name: the right side is the left one mirrored, numbers excepted."""
    out = {}
    plain = {j: bm.copy() for j, bm in r.meshes.items()}
    r.draw_marks("L")
    for j, bm in r.meshes.items():
        out[j + "L" if j in kit.SIDED else j] = bm
    r.meshes = {}
    for j in kit.SIDED:
        bm = plain[j]
        bm.transform(Matrix.Scale(-1, 4, (1, 0, 0)))
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
        r.meshes[j] = bm
    marks = r.marks if hasattr(r, "marks") else {}
    r.marks = {j: m for j, m in marks.items() if j in kit.SIDED}
    r.draw_marks("R")
    for j, bm in r.meshes.items():
        out[j + "R"] = bm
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
                    c = c.lerp((c * 1.7).lerp(Vector((.86, .8, .72)), .5), .42 if group == "armour" else .16 * 1.5)
                patch = noise.noise(v.co * 2.3 + Vector((f.material_index * 7.1, 0, 0)))
                c *= 1 + r.grime * patch
                c *= 1 - .62 * occlusion(v, n)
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


def export(r, meshes):
    import zstandard
    rows, blob, total = [], b"", 0
    for joint, groups in meshes.items():
        for g, tris in groups.items():
            data, c, s, n = pack(tris)
            rows.append('\t\t{ Joint = "%s", Group = "%s", At = %d, Bytes = %d, Centre = Vector3.new(%.4f, %.4f, %.4f), Size = Vector3.new(%.4f, %.4f, %.4f) },'
                        % (joint, g, len(blob), len(data), *c, *s))
            blob += data
            total += n
    text = base64.b64encode(zstandard.ZstdCompressor(level=19).compress(blob)).decode()
    joints = []
    for j, p in kit.TEMPLATES[r.template].items():
        for side, x in ((("L", 1), ("R", -1)) if j in kit.SIDED else (("", 1),)):
            q = game((p[0] * x, p[1], p[2]))
            joints.append("\t\t%s%s = Vector3.new(%.3f, %.3f, %.3f)," % (j, side, *(v + 0.0 for v in q)))
    glow2 = "Color3.fromRGB(%d, %d, %d)" % r.glow2 if r.glow2 else "nil"
    chunks = [text[i:i + 180000] for i in range(0, len(text), 180000)]
    assert len(chunks) == 1, "over Studio's 200,000 character script limit: simplify the robot"
    out = os.path.join(REPO, "src", "ReplicatedStorage", "Shared", "Combat", "MeshRobots", r.name + ".luau")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    with open(out, "w", newline="\n") as f:
        f.write("--!strict\n-- %s: mesh robot, %d triangles. Made by tools/blender/robots/build.py; don't edit by hand.\n\nreturn {\n" % (r.name, total))
        f.write('\tTemplate = "%s",\n\tTriangles = %d,\n\tGlow = Color3.fromRGB(%d, %d, %d),\n\tGlow2 = %s,\n' % (r.template, total, *r.glow, glow2))
        f.write("\tJoints = {\n%s\n\t},\n\tMeshes = {\n%s\n\t},\n\tData = \"%s\",\n}\n" % ("\n".join(joints), "\n".join(rows), text))
    print("EXPORT", r.name, "triangles", total, "meshes", len(rows), "chars", len(text))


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
        b.inputs["Metallic"].default_value = {"armour": .35, "metal": .7}.get(g, 0)
        b.inputs["Roughness"].default_value = {"armour": .48, "metal": .38}.get(g, .5)
        if g.startswith("glow"):
            tint = (*lin([v / 255 for v in (r.glow2 if g == "glow2" and r.glow2 else r.glow)]), 1)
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
        for g, tris in groups.items():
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
    s.render.resolution_x, s.render.resolution_y = 760, 860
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
    folder = args[args.index("--preview") + 1] if "--preview" in args else None
    names = [a for a in args if a in ROBOTS] or list(ROBOTS)
    for name in names:
        r = importlib.import_module(ROBOTS[name]).build()
        meshes = {j: shade(r, bm) for j, bm in sides(r).items()}
        total = sum(len(t) for g in meshes.values() for t in g.values())
        print("ROBOT", name, total, {j: sum(len(t) for t in g.values()) for j, g in meshes.items() if not j.endswith("R")})
        assert total <= MAX_TRIANGLES, "too heavy"
        empties = scene(r, meshes)
        if "--export" in args:
            export(r, meshes)
            out = os.path.join(REPO, "assets", "robots", "mesh")
            os.makedirs(out, exist_ok=True)
            bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out, name + ".blend"), compress=True)
            bpy.ops.export_scene.gltf(filepath=os.path.join(out, name + ".glb"), export_format="GLB", export_yup=True)
        if folder:
            preview(r, empties, folder)


main()
