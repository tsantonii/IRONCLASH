"""
Builds the player parts: geometry -> game data and preview pictures. Run it in Blender:

  blender -b --factory-startup --python player/build.py -- [ids or categories...] [--preview DIR] [--export]
  ... -- --sets DIR [Mk1 Apex ...]         whole robots, one line each
  ... -- --mix DIR N                       N random mixes
"""
import bpy, sys, os, math, random
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import build as B
import kit
import player
from mathutils import Matrix, Vector
B.GROUPS = player.GROUPS
CATS = ("Skeleton", "Systems", "Neuroptics", "Wiring", "Shell")
RARITY = {"Mk1": (225, 235, 240), "Apex": (255, 90, 240), "Vector": (90, 255, 120), "Bastion": (110, 255, 110), "Obsidian": (200, 80, 255), "Solar": (170, 80, 240), "Winter": (70, 150, 255)}
REST = {}
for j in kit.JOINTS:
    t = kit.TEMPLATES["Player"]
    for side, x in ((("L", 1), ("R", -1)) if j in kit.SIDED else (("", 1),)):
        p = kit.PARENT[j]
        base = REST[p + side if p in kit.SIDED else p] if p else Vector()
        REST[j + side] = base + Vector((t[j][0] * x, t[j][1], t[j][2]))
done = {}


def shaded(id):
    if id not in done:
        r = player.PARTS[id]()
        for j in kit.JOINTS:
            r.meshes.setdefault(j, None)
        r.meshes = {j: m for j, m in r.meshes.items() if m is not None}
        done[id] = (r, chunks(r))
        n = sum(len(u[2]) for g in done[id][1].values() for us in g.values() for u in us)
        print("PART", id, "triangles", n, "meshes", sum(len(g) for g in done[id][1].values()))
    return done[id]


def chunks(r):
    out, count = {}, 0
    for j in kit.JOINTS:
        if j not in r.meshes:
            continue
        for g, tris in B.shade(r, r.meshes[j]).items():
            count += 1
            sided = j in kit.SIDED
            out.setdefault(j + "L" if sided else j, {}).setdefault(g, []).append((count, False, tris))
            if sided:
                flip = [tuple((Vector((-p.x, p.y, p.z)), Vector((-n.x, n.y, n.z)), c) for p, n, c in (t[0], t[2], t[1])) for t in tris]
                out.setdefault(j + "R", {}).setdefault(g, []).append((count, True, flip))
    return out


# ---------------------------------------------------------------- pictures
MATS = {}


def material(group, tint):
    key = (group, tint)
    if key not in MATS:
        m = MATS[key] = bpy.data.materials.new("%s" % group)
        m.use_nodes = True
        nt = m.node_tree
        b = nt.nodes["Principled BSDF"]
        a = nt.nodes.new("ShaderNodeVertexColor")
        a.layer_name = "Col"
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type, mix.blend_type = "RGBA", "MULTIPLY"
        mix.inputs[0].default_value = 1
        nt.links.new(a.outputs[0], mix.inputs[6])
        mix.inputs[7].default_value = (*B.lin(tint), 1)
        nt.links.new(mix.outputs[2], b.inputs["Base Color"])
        b.inputs["Metallic"].default_value = {"paint": .35, "base": .35, "fixed": .5}.get(group, .1)
        b.inputs["Roughness"].default_value = .45
        if group in ("glow", "lit"):
            b.inputs["Emission Color"].default_value = (*B.lin(tint), 1)
            b.inputs["Emission Strength"].default_value = 2.2
        if group == "ice":
            b.inputs["Alpha"].default_value = .8
    return MATS[key]


def tint(r, group, rarity):
    own = r.look.get("a"), r.look.get("g")
    if group in ("paint", "base"):
        return r.refs[group]
    if group == "accent":
        return tuple(v / 255 for v in (own[0] or rarity))
    if group == "glow":
        return tuple(v / 255 for v in (own[1] or [x * .85 + 255 * .15 for x in rarity]))
    return (.72, .9, 1) if group == "ice" else (1, 1, 1)


def place(ids, at, rarity, pose=None):
    """Puts parts in the scene in the rest pose or another; `pose` = joint: rotation (degrees)."""
    frames = {}
    for j in kit.JOINTS:
        t = kit.TEMPLATES["Player"][j]
        for side, x in ((("L", 1), ("R", -1)) if j in kit.SIDED else (("", 1),)):
            p = kit.PARENT[j]
            base = frames[p + side if p in kit.SIDED else p] if p else Matrix.Translation(at)
            frames[j + side] = base @ Matrix.Translation((t[0] * x, t[1], t[2])) @ kit.rad((pose or {}).get(j + side, (0, 0, 0)))
    for id in ids:
        r, meshes = shaded(id)
        for joint, groups in meshes.items():
            for g, uses in groups.items():
                tris = [t for u in uses for t in u[2]]
                me = bpy.data.meshes.new(id)
                me.from_pydata([tuple(c[0]) for tri in tris for c in tri], [], [(i, i + 1, i + 2) for i in range(0, len(tris) * 3, 3)])
                col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
                col.data.foreach_set("color", [x for tri in tris for c in tri for x in (*B.lin(c[2]), 1)])
                me.shade_smooth()
                me.normals_split_custom_set([tuple(c[1]) for tri in tris for c in tri])
                me.materials.append(material(g, tint(r, g, rarity)))
                o = bpy.data.objects.new(me.name, me)
                bpy.context.scene.collection.objects.link(o)
                o.matrix_world = frames[joint]


def stage(width, height, centre, size, res, view):
    s = bpy.context.scene
    s.render.engine = "BLENDER_EEVEE"
    s.view_settings.view_transform = "Standard"
    s.render.resolution_x, s.render.resolution_y = res
    w = bpy.data.worlds.new("w")
    s.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (.05, .055, .07, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 2.2
    for rot, power, col in (((50, 0, -35), 3.4, (1, .96, .92)), ((65, 0, 50), 1.5, (.8, .88, 1)), ((-60, 0, 160), 2.2, (.9, .92, 1))):
        d = bpy.data.lights.new("l", "SUN")
        d.energy, d.color, d.angle = power, col, .1
        o = bpy.data.objects.new("l", d)
        s.collection.objects.link(o)
        o.rotation_euler = [math.radians(a) for a in rot]
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    s.collection.objects.link(cam)
    s.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = size
    d = Vector(view).normalized()
    cam.location = Vector(centre) + d * 60
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()


GUARD = {"UpperArmL": (-16, -12, 0), "UpperArmR": (-16, 12, 0), "ForearmL": (-42, 10, 0), "ForearmR": (-42, -10, 0), "ThighL": (-7, -7, 0), "ThighR": (-7, 7, 0), "ShinL": (9, 4, 0), "ShinR": (9, -4, 0), "Torso": (4, 0, 0)}


def robots(rows, path, view=(-.42, -1, .14), pose=GUARD, gap=4.6, cols=8, size=300):
    """rows: lists of part ids. Side by side, or in several lines, each turned to the camera the same way."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    MATS.clear()
    d = Vector(view).normalized()
    side = Vector((-d.y, d.x, 0)).normalized()
    up = d.cross(side)
    lines = math.ceil(len(rows) / cols)
    cols = min(cols, len(rows))
    for i, (ids, rarity) in enumerate(rows):
        place(ids, side * ((i % cols - (cols - 1) / 2) * gap) - up * (i // cols) * 7.2, rarity, pose)
    stage(0, 0, Vector((0, 0, 3)) - up * (lines - 1) * 3.6, max(cols * gap, lines * 7.2) if cols * gap * size >= 0 else 0, (int(cols * size), int(lines * 7.2 / gap * size)), view)
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def sheet(ids, path, cols=6):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    MATS.clear()
    view = Vector((-.5, -1, .28)).normalized()
    side = Vector((-view.y, view.x, 0)).normalized()
    up = view.cross(side)
    cat = ids[0].split("_")[0]
    cell, mid = {"Skeleton": (5.2, (0, 0, 2.2)), "Systems": (4.4, (0, 0, 4)), "Neuroptics": (2.3, (0, 0, 5.6)), "Wiring": (5.0, (0, 0, 3.4)), "Shell": (4.4, (0, 0, 4.2))}[cat]
    lines = math.ceil(len(ids) / cols)
    for i, id in enumerate(ids):
        line = id.split("_")[1]
        place([id] + (["WiringStand"] if cat == "Wiring" else []), side * ((i % cols - (cols - 1) / 2) * cell) - up * ((i // cols - (lines - 1) / 2) * cell) - Vector(mid), RARITY.get(line, (70, 130, 255)))
    stage(0, 0, (0, 0, 0), cell * max(cols, lines), (cols * 290, lines * 290), view)
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    player.load()
    opt = lambda k, n=1: args[args.index(k) + n] if k in args else None
    ids = [i for i in player.PARTS if any(a == i or i.startswith(a + "_") for a in args)]
    if "--sets" in args:
        lines = [a for a in args[args.index("--sets") + 2:]] or list(RARITY)
        for tag, view in (("front", (-.42, -1, .14)), ("back", (.5, 1, .2))):
            robots([(["Frame"] + [c + "_" + l for c in CATS], RARITY[l]) for l in lines], os.path.join(opt("--sets"), "sets_%s.png" % tag), view)
    if "--mix" in args:
        rnd = random.Random(int(opt("--mix", 3) or 1) if len(args) > args.index("--mix") + 3 else 1)
        rows = []
        for _ in range(int(opt("--mix", 2))):
            pick = [rnd.choice([i for i in player.PARTS if i.startswith(c + "_")]) for c in CATS]
            print("MIX", *pick)
            rows.append((["Frame"] + pick, rnd.choice(list(RARITY.values()))))
        robots(rows, os.path.join(opt("--mix"), "mix.png"))
    if "--preview" in args:
        for c in CATS:
            mine = [i for i in ids if i.startswith(c + "_")]
            if mine:
                sheet(mine, os.path.join(opt("--preview"), c + ".png"))
    if "--export" in args:
        from player import export
        export.run(ids or list(player.PARTS), chunks)
    if "--index" in args:
        from player import export
        export.index()


if __name__ == "__main__":
    main()
