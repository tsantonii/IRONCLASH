"""Pictures of the moves, frame by frame, for review: blender -b --factory-startup --python sheets.py -- OUT [names...]
Upper line of each pair: from the side (it faces left). Lower: straight from the front, as the opponent sees it. Right arm and leg red,
left ones blue. Also prints what lint() finds. PNG per move."""
import bpy, math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Matrix, Quaternion, Vector
import motion, moves
try:
    import finishes
except ImportError:
    finishes = None

args = sys.argv[sys.argv.index("--") + 1:]
out, names = args[0], args[1:]
fps = 30
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = "BLENDER_WORKBENCH"
sh = scene.display.shading
sh.light = "STUDIO"; sh.color_type = "MATERIAL"; sh.show_cavity = True; sh.show_object_outline = True
sh.show_shadows = False
scene.view_settings.view_transform = "Standard"
world = bpy.data.worlds.new("w"); scene.world = world; world.color = (0.82, 0.84, 0.88)
sh.background_type = "WORLD"

def mat(name, c):
    m = bpy.data.materials.new(name); m.diffuse_color = (*c, 1); return m
M = dict(body=mat("b", (.42, .45, .5)), dark=mat("d", (.2, .22, .26)), r=mat("r", (.8, .2, .15)), l=mat("l", (.15, .4, .85)), glow=mat("g", (.2, 1, .9)), rd=mat("rd", (.5, .16, .13)), ld=mat("ld", (.12, .26, .5)), floor=mat("f", (.62, .64, .68)))
ROLE = dict(Hips="dark", Torso="body", Head="dark", UpperArmR="rd", ForearmR="r", UpperArmL="ld", ForearmL="l", ThighR="rd", ShinR="r", ThighL="ld", ShinL="l")

def box(name, size, m):
    me = bpy.data.meshes.new(name)
    x, y, z = (s / 2 for s in size)
    v = [(a, b, c) for a in (-x, x) for b in (-y, y) for c in (-z, z)]
    me.from_pydata(v, [], [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)])
    me.materials.append(m); return me
MESH = {n: (box(n, s, M[ROLE[n]]), Vector(mid)) for n, _p, _j, s, mid in motion.PARTS}
EXTRA = [("Head", box("visor", (.9, .28, .12), M["glow"]), Vector((0, .6, -.55))), ("Torso", box("core", (.55, .55, .15), M["glow"]), Vector((0, 1.05, -.75))), ("Torso", box("plate", (2.2, 1.2, .12), M["body"]), Vector((0, 1.05, -.72)))]
FLOOR = box("floor", (5.4, .04, 3), M["floor"])
TO = Matrix(((-1, 0, 0), (0, 0, 1), (0, 1, 0)))  # Roblox -> Blender

def place(coll, clip, t, origin, yaw):
    rot, root = clip.sample(t)
    turn = Quaternion((0, 1, 0), math.radians(yaw))
    w = motion.world(rot, root)
    for n, (me, mid) in MESH.items():
        p, q = w[n]; put(coll, me, p, q, mid, turn, origin)
    for n, me, mid in EXTRA:
        p, q = w[n]; put(coll, me, p, q, mid, turn, origin)

def put(coll, me, p, q, mid, turn, origin):
    o = bpy.data.objects.new("x", me); coll.objects.link(o)
    pos = turn @ (p + q @ mid)
    m = TO @ (turn @ q).to_matrix() @ TO.transposed()
    # mesh is in Roblox axes too: turn it once more
    m3 = TO @ (turn @ q).to_matrix()
    if m3.determinant() < 0: pass
    o.matrix_world = Matrix.Translation(TO @ pos + origin) @ m3.to_4x4()

cam = bpy.data.cameras.new("c"); cam.type = "ORTHO"; co = bpy.data.objects.new("c", cam); scene.collection.objects.link(co); scene.camera = co
every = {}
for mod in (moves, finishes):
    if mod: every.update(mod.MOVES)
for name in (names or every):
    clip = motion.Clip(name, every[name])
    if clip.kind == 'Attack': clip = motion.Clip(name, dict(every[name], Fit=True))  # the game's leg IK does this
    found, peak = motion.lint(clip)
    print("LINT", name, f"{clip.length:.2f}s", "; ".join(found[:8]) or "clean")
    if clip.length <= 0.5: step = 1 / 30
    elif clip.length <= 1.05: step = 2 / 30
    elif clip.length <= 2.5: step = 0.1
    else: step = 0.1
    ts = []; t = 0.0
    while t < clip.length + 1e-4: ts.append(min(t, clip.length)); t += step
    if clip.strike and not any(abs(x - clip.strike) < .005 for x in ts): ts = sorted(ts + [clip.strike])
    coll = bpy.data.collections.new(name); scene.collection.children.link(coll)
    wideclip = clip.length > 2.5; cols = 10 if wideclip else 9; W, Hh = (8.6, 7.4) if wideclip else (6.4, 7.2)
    rows = math.ceil(len(ts) / cols)
    for i, t in enumerate(ts):
        c, r = i % cols, i // cols
        for k, yaw in enumerate((90, 200)):  # Blender's view looks along +Y; Roblox -Z is towards the camera
            origin = Vector((c * W + (-1.2 if wideclip and k == 0 and every[name].get("Down") else 0), 0, -(r * 2 + k) * Hh))
            # facing: front of the robot is Blender -Y = towards the camera at yaw 0
            place(coll, clip, t, origin, -90 if k == 0 else 0)
            f = bpy.data.objects.new("f", FLOOR); coll.objects.link(f)
            f.matrix_world = Matrix.Translation(origin + Vector((0, 0, -.02 + 0))) @ TO.to_4x4()
        cu = bpy.data.curves.new("t", "FONT"); cu.body = f"{t:.2f}" + (" HIT" if clip.strike and abs(t - clip.strike) < .005 else ""); cu.size = .8
        o = bpy.data.objects.new("t", cu); coll.objects.link(o); o.rotation_euler = (math.pi / 2, 0, 0); o.location = (c * W - 2.6, -3, -(r * 2) * Hh + 5.9); cu.materials.append(M["dark"])
    wide, high = cols * W, rows * 2 * Hh
    scene.render.resolution_x = 1700; scene.render.resolution_y = int(1700 * high / wide)
    cam.ortho_scale = max(wide, high)
    co.location = (wide / 2 - W / 2, -60, 6.6 - high / 2); co.rotation_euler = (math.pi / 2, 0, 0); cam.clip_end = 200
    scene.render.filepath = os.path.join(out, name + ".png")
    bpy.ops.render.render(write_still=True)
    for o in list(coll.objects): bpy.data.objects.remove(o)
    bpy.data.collections.remove(coll)
