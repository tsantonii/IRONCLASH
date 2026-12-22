"""
IRONCLASH combat robot rig and fight animations (Blender 4.x / 5.x).
Owner: Person 2 (Combat).

Builds a boxing robot out of separate parts parented at their joints (no armature), so every joint is a
plain object rotation that maps 1:1 onto a Roblox Motor6D. Each body section shows one component
category: Skeleton (legs and hips), Systems (torso core), Neuroptics (head and visor), Wiring (glowing
cables) and Shell (armour plates). Then keyframes every combat animation as Blender actions.

Run in Blender (Scripting tab, or exec(open(path).read())). It clears the scene first.
Edit poses in Blender afterwards, then run export_combat_animations.py to write the Luau data module.

Conventions: 1 Blender unit = 1 Roblox stud. The robot faces -Y. 30 fps. Every part's rest rotation is
identity and its origin sits on its joint, so animation = rotation (and offset) at the joint.
"""
import bpy
import math
from mathutils import Euler, Vector

FPS = 30

# name: (parent, joint position in world (x, y, z), mesh size (x, y, z), mesh centre offset from joint, category)
# The robot's right side is -X (it faces -Y).
PARTS = {
    "Hips":       (None,        (0.0, 0.0, 2.6),   (1.9, 1.0, 0.7),  (0, 0, 0),       "Skeleton"),
    "Torso":      ("Hips",      (0.0, 0.0, 2.95),  (2.5, 1.4, 1.9),  (0, 0, 0.95),    "Systems"),
    "Head":       ("Torso",     (0.0, 0.0, 4.9),   (1.15, 1.05, 1.0), (0, 0, 0.55),   "Neuroptics"),
    "UpperArmR":  ("Torso",     (-1.55, 0.0, 4.6), (0.65, 0.65, 1.0), (0, 0, -0.45),  "Skeleton"),
    "ForearmR":   ("UpperArmR", (-1.55, 0.0, 3.65), (0.85, 0.85, 1.15), (0, 0, -0.55), "Systems"),
    "UpperArmL":  ("Torso",     (1.55, 0.0, 4.6),  (0.65, 0.65, 1.0), (0, 0, -0.45),  "Skeleton"),
    "ForearmL":   ("UpperArmL", (1.55, 0.0, 3.65), (0.85, 0.85, 1.15), (0, 0, -0.55), "Systems"),
    "ThighR":     ("Hips",      (-0.55, 0.0, 2.3), (0.75, 0.75, 1.05), (0, 0, -0.5),  "Skeleton"),
    "ShinR":      ("ThighR",    (-0.55, 0.0, 1.2), (0.85, 1.1, 1.2),  (0, -0.1, -0.6), "Skeleton"),
    "ThighL":     ("Hips",      (0.55, 0.0, 2.3),  (0.75, 0.75, 1.05), (0, 0, -0.5),  "Skeleton"),
    "ShinL":      ("ThighL",    (0.55, 0.0, 1.2),  (0.85, 1.1, 1.2),  (0, -0.1, -0.6), "Skeleton"),
}

# Decorative pieces (no joints of their own): parent, size, offset from parent joint, category, shape
DECOR = {
    "ChestPlate":  ("Torso", (2.2, 0.25, 1.3), (0, -0.75, 1.05), "Shell", "box"),
    "ShoulderR":   ("UpperArmR", (0.95, 0.95, 0.55), (0, 0, 0.05), "Shell", "box"),
    "ShoulderL":   ("UpperArmL", (0.95, 0.95, 0.55), (0, 0, 0.05), "Shell", "box"),
    "Visor":       ("Head", (0.9, 0.12, 0.28), (0, -0.55, 0.6), "Neuroptics", "glow"),
    "Core":        ("Torso", (0.55, 0.15, 0.55), (0, -0.9, 1.05), "Systems", "glow"),
    "CableR":      ("Torso", (0.12, 0.12, 1.0), (-0.9, -0.72, 0.55), "Wiring", "glow"),
    "CableL":      ("Torso", (0.12, 0.12, 1.0), (0.9, -0.72, 0.55), "Wiring", "glow"),
}

COLORS = {
    "Skeleton": (0.32, 0.34, 0.38, 1),
    "Systems": (0.55, 0.57, 0.6, 1),
    "Neuroptics": (0.25, 0.27, 0.3, 1),
    "Wiring": (0.1, 0.8, 1.0, 1),
    "Shell": (0.75, 0.2, 0.15, 1),
}


def material(name, color, emissive=False):
    mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = color
    bsdf.inputs["Metallic"].default_value = 0.6
    bsdf.inputs["Roughness"].default_value = 0.4
    if emissive:
        bsdf.inputs["Emission Color"].default_value = color
        bsdf.inputs["Emission Strength"].default_value = 4.0
    return mat


def box(name, size, location, mat, bevel=0.08):
    bpy.ops.mesh.primitive_cube_add(size=1, location=location)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    mod = obj.modifiers.new("Bevel", "BEVEL")
    mod.width = bevel
    mod.segments = 2
    obj.data.materials.append(mat)
    return obj


def build():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    for action in list(bpy.data.actions):
        bpy.data.actions.remove(action)
    scene = bpy.context.scene
    scene.render.fps = FPS

    mats = {c: material("IC_" + c, col, emissive=(c == "Wiring")) for c, col in COLORS.items()}
    glow = material("IC_Glow", (0.1, 0.85, 1.0, 1), emissive=True)

    root = bpy.data.objects.new("CombatRobot", None)
    scene.collection.objects.link(root)
    root.empty_display_type = "ARROWS"

    objects = {}
    for name, (parent, joint, size, offset, category) in PARTS.items():
        # The pivot is an empty at the joint; the visible mesh is its child, offset to its centre.
        pivot = bpy.data.objects.new(name, None)
        scene.collection.objects.link(pivot)
        pivot.empty_display_size = 0.25
        pivot["category"] = category
        pivot["size"] = list(size)
        pivot["offset"] = list(offset)
        objects[name] = pivot
        mesh = box(name + "_Mesh", size, Vector(joint) + Vector(offset), mats[category])
        mesh.parent = pivot
        mesh.matrix_parent_inverse.identity()
        mesh.location = Vector(offset)
    for name, (parent, joint, *_rest) in PARTS.items():
        pivot = objects[name]
        if parent:
            pivot.parent = objects[parent]
            pivot.location = Vector(joint) - Vector(PARTS[parent][1])
        else:
            pivot.parent = root
            pivot.location = Vector(joint)
        pivot.rotation_mode = "QUATERNION"
        pivot["rest"] = list(pivot.location)
    for name, (parent, size, offset, category, shape) in DECOR.items():
        mat = glow if shape == "glow" else mats[category]
        obj = box(name, size, (0, 0, 0), mat, bevel=0.03 if shape == "glow" else 0.06)
        obj.parent = objects[parent]
        obj.matrix_parent_inverse.identity()
        obj.location = Vector(offset)
        obj["category"] = category
        obj["decor"] = True
    return objects


# Pose helpers. Angles in degrees, Euler XYZ in the part's parent frame (rest = 0).
# X rotation swings forward/back (negative X = forward/up for arms and legs), Z twists, Y tilts sideways.
GUARD = {
    "UpperArmR": (-55, 0, -20), "ForearmR": (-95, 0, 10),
    "UpperArmL": (-55, 0, 20), "ForearmL": (-95, 0, -10),
    "ThighR": (-12, 0, 0), "ShinR": (18, 0, 0), "ThighL": (-12, 0, 0), "ShinL": (18, 0, 0),
    "Hips": (0, 0, 0), "Torso": (6, 0, 0), "Head": (-4, 0, 0),
}
HIPS_DROP = (0, 0, -0.12)


def pose(**overrides):
    p = dict(GUARD)
    p.update(overrides)
    return p


def key(objects, frame, p, offsets=None):
    for name, obj in objects.items():
        rot = p.get(name, (0, 0, 0))
        obj.rotation_quaternion = Euler([math.radians(a) for a in rot], "XYZ").to_quaternion()
        obj.keyframe_insert("rotation_quaternion", frame=frame)
    hips = objects["Hips"]
    base = Vector(PARTS["Hips"][1])
    off = Vector(HIPS_DROP) + Vector((offsets or {}).get("Hips", (0, 0, 0)))
    hips.location = base + off
    hips.keyframe_insert("location", frame=frame)


def action(objects, name, frames, loop=False):
    """frames: list of (frame, pose, offsets). Creates one Blender action holding every part's channels."""
    # Blender 4.4+/5.x: an action is assigned per object; use one action per object named "<Anim>|<Part>"
    # and record the list of animations on the root for the exporter.
    for obj in objects.values():
        obj.animation_data_create()
        act = bpy.data.actions.new(name + "|" + obj.name)
        act.use_fake_user = True
        obj.animation_data.action = act
    for frame, p, offsets in frames:
        key(objects, frame, p, offsets)
    for obj in objects.values():
        act = obj.animation_data.action
        act["anim"] = name
        act["loop"] = loop
        act["length"] = frames[-1][0] / FPS
        act["frames"] = [f for f, _p, _o in frames]
        obj.animation_data.action = None
    root = bpy.data.objects["CombatRobot"]
    anims = list(root.get("animations", []))
    anims.append(name)
    root["animations"] = anims


def build_animations(objects):
    F = lambda **k: pose(**k)  # noqa: E731
    # Idle: guard, bounce on the knees, slight sway. Loops.
    action(objects, "Idle", [
        (0, F(), {}),
        (15, F(Torso=(8, 0, 3), ThighR=(-18, 0, 0), ShinR=(26, 0, 0), ThighL=(-18, 0, 0), ShinL=(26, 0, 0)), {"Hips": (0, 0, -0.1)}),
        (30, F(), {}),
    ], loop=True)
    # Walk (entrance): legs swing, arms in guard. Loops.
    action(objects, "Walk", [
        (0, F(ThighR=(-35, 0, 0), ShinR=(20, 0, 0), ThighL=(25, 0, 0), ShinL=(35, 0, 0), Torso=(8, 0, -6)), {}),
        (12, F(ThighR=(25, 0, 0), ShinR=(35, 0, 0), ThighL=(-35, 0, 0), ShinL=(20, 0, 0), Torso=(8, 0, 6)), {"Hips": (0, 0, 0.08)}),
        (24, F(ThighR=(-35, 0, 0), ShinR=(20, 0, 0), ThighL=(25, 0, 0), ShinL=(35, 0, 0), Torso=(8, 0, -6)), {}),
    ], loop=True)
    # Jab: fast straight right.
    action(objects, "Jab", [
        (0, F(), {}),
        (4, F(UpperArmR=(-88, 0, -5), ForearmR=(-5, 0, 0), Torso=(10, 0, 22), Head=(-6, 0, -10)), {"Hips": (0, -0.35, 0)}),
        (6, F(UpperArmR=(-90, 0, -5), ForearmR=(-2, 0, 0), Torso=(10, 0, 25)), {"Hips": (0, -0.4, 0)}),
        (11, F(), {}),
    ])
    # Cross: left straight (used for combos and alternating punches).
    action(objects, "Cross", [
        (0, F(), {}),
        (5, F(UpperArmL=(-88, 0, 5), ForearmL=(-5, 0, 0), Torso=(10, 0, -28), Head=(-6, 0, 10)), {"Hips": (0, -0.4, 0)}),
        (7, F(UpperArmL=(-90, 0, 5), ForearmL=(-2, 0, 0), Torso=(10, 0, -30)), {"Hips": (0, -0.45, 0)}),
        (12, F(), {}),
    ])
    # Heavy: wind-up then a big right hook.
    action(objects, "Heavy", [
        (0, F(), {}),
        (7, F(UpperArmR=(-30, 0, -60), ForearmR=(-110, 0, 0), Torso=(4, 0, -35), Hips=(0, 0, -10)), {"Hips": (0, 0.2, -0.1)}),
        (12, F(UpperArmR=(-85, 0, 30), ForearmR=(-40, 0, 0), Torso=(14, 0, 40), Hips=(0, 0, 12)), {"Hips": (0, -0.55, -0.05)}),
        (15, F(UpperArmR=(-88, 0, 35), ForearmR=(-30, 0, 0), Torso=(16, 0, 45)), {"Hips": (0, -0.6, -0.05)}),
        (22, F(), {}),
    ])
    # Titan: both fists overhead, then slam down.
    action(objects, "Titan", [
        (0, F(), {}),
        (10, F(UpperArmR=(-175, 0, -10), ForearmR=(-20, 0, 0), UpperArmL=(-175, 0, 10), ForearmL=(-20, 0, 0), Torso=(-12, 0, 0), Head=(-10, 0, 0)), {"Hips": (0, 0.15, 0.25)}),
        (16, F(UpperArmR=(-70, 0, -10), ForearmR=(-10, 0, 0), UpperArmL=(-70, 0, 10), ForearmL=(-10, 0, 0), Torso=(35, 0, 0), ThighR=(-40, 0, 0), ShinR=(60, 0, 0), ThighL=(-40, 0, 0), ShinL=(60, 0, 0)), {"Hips": (0, -0.6, -0.45)}),
        (22, F(UpperArmR=(-65, 0, -10), ForearmR=(-10, 0, 0), UpperArmL=(-65, 0, 10), ForearmL=(-10, 0, 0), Torso=(32, 0, 0), ThighR=(-40, 0, 0), ShinR=(60, 0, 0), ThighL=(-40, 0, 0), ShinL=(60, 0, 0)), {"Hips": (0, -0.6, -0.45)}),
        (30, F(), {}),
    ])
    # Dodge: sidestep and lean away.
    action(objects, "Dodge", [
        (0, F(), {}),
        (5, F(Torso=(4, 25, 0), Head=(0, 10, 0), ThighR=(-20, 0, -15), ThighL=(-5, 0, 10)), {"Hips": (0.7, 0.15, -0.15)}),
        (9, F(Torso=(4, 22, 0), Head=(0, 8, 0), ThighR=(-20, 0, -15), ThighL=(-5, 0, 10)), {"Hips": (0.75, 0.15, -0.15)}),
        (14, F(), {}),
    ])
    # Block: forearms crossed in front of the face, crouch.
    action(objects, "Block", [
        (0, F(), {}),
        (3, F(UpperArmR=(-80, 0, 25), ForearmR=(-100, 0, 35), UpperArmL=(-80, 0, -25), ForearmL=(-100, 0, -35), Torso=(14, 0, 0), Head=(10, 0, 0), ThighR=(-25, 0, 0), ShinR=(40, 0, 0), ThighL=(-25, 0, 0), ShinL=(40, 0, 0)), {"Hips": (0, 0.2, -0.2)}),
        (8, F(UpperArmR=(-80, 0, 25), ForearmR=(-100, 0, 35), UpperArmL=(-80, 0, -25), ForearmL=(-100, 0, -35), Torso=(14, 0, 0), Head=(10, 0, 0), ThighR=(-25, 0, 0), ShinR=(40, 0, 0), ThighL=(-25, 0, 0), ShinL=(40, 0, 0)), {"Hips": (0, 0.25, -0.2)}),
        (13, F(), {}),
    ])
    # Hit: head and torso snap back.
    action(objects, "Hit", [
        (0, F(), {}),
        (3, F(Torso=(-14, 0, 8), Head=(-20, 0, 10), UpperArmR=(-40, 0, -30), UpperArmL=(-40, 0, 30)), {"Hips": (0, 0.3, 0)}),
        (9, F(), {"Hips": (0, 0.15, 0)}),
    ])
    # Stagger: knocked back, arms flung out, stumbles.
    action(objects, "Stagger", [
        (0, F(), {}),
        (4, F(Torso=(-28, 0, 12), Head=(-25, 10, 0), UpperArmR=(-20, 0, -70), ForearmR=(-30, 0, 0), UpperArmL=(-20, 0, 70), ForearmL=(-30, 0, 0), ThighR=(20, 0, 0), ThighL=(-30, 0, 0)), {"Hips": (0, 0.9, 0.05)}),
        (10, F(Torso=(-10, 0, 5), ThighR=(-30, 0, 0), ShinR=(40, 0, 0), ThighL=(5, 0, 0)), {"Hips": (0, 1.1, -0.15)}),
        (18, F(), {"Hips": (0, 0.5, 0)}),
    ])
    # KO: falls backwards and stays down (does not loop; the last frame is held).
    action(objects, "KO", [
        (0, F(), {}),
        (6, F(Torso=(-25, 0, 10), Head=(-30, 0, 15), UpperArmR=(-10, 0, -60), UpperArmL=(-10, 0, 60), ThighR=(-50, 0, 0), ShinR=(70, 0, 0), ThighL=(-50, 0, 0), ShinL=(70, 0, 0), Hips=(-15, 0, 0)), {"Hips": (0, 0.6, -0.6)}),
        (18, F(Torso=(-10, 0, 0), Head=(-15, 0, 20), UpperArmR=(-170, 0, -30), ForearmR=(0, 0, 0), UpperArmL=(-170, 0, 30), ForearmL=(0, 0, 0), ThighR=(-80, 0, 0), ShinR=(20, 0, 0), ThighL=(-70, 0, 0), ShinL=(30, 0, 0), Hips=(-80, 0, 0)), {"Hips": (0, 1.6, -2.0)}),
        (40, F(Torso=(-10, 0, 0), Head=(-15, 0, 25), UpperArmR=(-170, 0, -35), ForearmR=(0, 0, 0), UpperArmL=(-170, 0, 35), ForearmL=(0, 0, 0), ThighR=(-80, 0, 0), ShinR=(20, 0, 0), ThighL=(-70, 0, 0), ShinL=(30, 0, 0), Hips=(-88, 0, 0)), {"Hips": (0, 1.7, -2.05)}),
    ])
    # Victory: both arms up, bounce. Loops.
    action(objects, "Victory", [
        (0, F(UpperArmR=(-170, 0, -25), ForearmR=(-20, 0, 0), UpperArmL=(-170, 0, 25), ForearmL=(-20, 0, 0), Torso=(-8, 0, 0), Head=(-15, 0, 0)), {}),
        (12, F(UpperArmR=(-165, 0, -35), ForearmR=(-45, 0, 0), UpperArmL=(-165, 0, 35), ForearmL=(-45, 0, 0), Torso=(-12, 0, 0), Head=(-20, 0, 0)), {"Hips": (0, 0, 0.35)}),
        (24, F(UpperArmR=(-170, 0, -25), ForearmR=(-20, 0, 0), UpperArmL=(-170, 0, 25), ForearmL=(-20, 0, 0), Torso=(-8, 0, 0), Head=(-15, 0, 0)), {}),
    ], loop=True)
    # Defeat: drops to a knee, head down (last frame held).
    action(objects, "Defeat", [
        (0, F(), {}),
        (14, F(Torso=(30, 0, 0), Head=(35, 0, 0), UpperArmR=(-10, 0, -10), ForearmR=(-10, 0, 0), UpperArmL=(-10, 0, 10), ForearmL=(-10, 0, 0), ThighR=(-90, 0, 0), ShinR=(90, 0, 0), ThighL=(0, 0, 0), ShinL=(90, 0, 0)), {"Hips": (0, 0.1, -1.0)}),
        (30, F(Torso=(34, 0, 0), Head=(40, 0, 0), UpperArmR=(-8, 0, -8), ForearmR=(-10, 0, 0), UpperArmL=(-8, 0, 8), ForearmL=(-10, 0, 0), ThighR=(-90, 0, 0), ShinR=(90, 0, 0), ThighL=(0, 0, 0), ShinL=(90, 0, 0)), {"Hips": (0, 0.1, -1.05)}),
    ])
    # Charge: ability power-up, arms flexed out, crouch.
    action(objects, "Charge", [
        (0, F(), {}),
        (6, F(UpperArmR=(-10, 0, -80), ForearmR=(-90, 0, 0), UpperArmL=(-10, 0, 80), ForearmL=(-90, 0, 0), Torso=(-6, 0, 0), Head=(-12, 0, 0), ThighR=(-30, 0, 10), ShinR=(45, 0, 0), ThighL=(-30, 0, -10), ShinL=(45, 0, 0)), {"Hips": (0, 0, -0.3)}),
        (14, F(UpperArmR=(-10, 0, -85), ForearmR=(-95, 0, 0), UpperArmL=(-10, 0, 85), ForearmL=(-95, 0, 0), Torso=(-8, 0, 0), Head=(-14, 0, 0), ThighR=(-30, 0, 10), ShinR=(45, 0, 0), ThighL=(-30, 0, -10), ShinL=(45, 0, 0)), {"Hips": (0, 0, -0.32)}),
        (20, F(), {}),
    ])


def build_signature_moves(objects):
    """Variants for campaign characters (Shared/Combat/Characters.luau). Same names as the moves above plus a
    suffix. A punch must land on the same frame as the move it replaces: Jab 4, Cross 5, Heavy 12."""
    F = lambda **k: pose(**k)  # noqa: E731
    # Arms: X swings forward (-), Y lifts out to the side (right +, left -).
    LOW = dict(ThighR=(-38, 0, 0), ShinR=(58, 0, 0), ThighL=(-38, 0, 0), ShinL=(58, 0, 0))
    STAND = dict(ThighR=(-3, 4, 0), ShinR=(5, 0, 0), ThighL=(-3, -4, 0), ShinL=(5, 0, 0))
    DANGLE = dict(ThighR=(-14, 3, 0), ShinR=(38, 0, 0), ThighL=(4, -3, 0), ShinL=(46, 0, 0))

    # ---- Idles (loop)
    def brawl(t, y):
        return F(UpperArmR=(-35, 38, 0), ForearmR=(-85, 0, 30), UpperArmL=(-35, -38, 0), ForearmL=(-85, 0, -30), Torso=(16, t, t), Head=(-12, -t, 0), **LOW), {"Hips": (y, 0, -0.32)}
    action(objects, "IdleBrawler", [(0, *brawl(-5, -0.12)), (18, *brawl(5, 0.12)), (36, *brawl(-5, -0.12))], loop=True)

    def swagger(s):
        return F(UpperArmR=(-8 + 6 * s, 16, 0), ForearmR=(-24, 0, 0), UpperArmL=(-8 - 6 * s, -16, 0), ForearmL=(-24, 0, 0), Torso=(-4, 5 * s, 7 * s), Head=(-6, -6 * s, 0), Hips=(0, -4 * s, 0), **STAND), {"Hips": (0.12 * s, 0, 0.08)}
    action(objects, "IdleSwagger", [(0, *swagger(-1)), (20, *swagger(1)), (40, *swagger(-1))], loop=True)

    def beast(b):
        return F(UpperArmR=(-22 - 8 * b, 18, 0), ForearmR=(-30, 0, 0), UpperArmL=(-22 + 8 * b, -18, 0), ForearmL=(-30, 0, 0), Torso=(38 + 4 * b, 0, 5 * b), Head=(-34, 0, 9 * b), **LOW), {"Hips": (0, 0.15, -0.36 - 0.05 * b)}
    action(objects, "IdleBeast", [(0, *beast(-1)), (12, *beast(0.4)), (24, *beast(1)), (36, *beast(0)), (48, *beast(-1))], loop=True)

    def floating(b):
        return F(UpperArmR=(-18, 42 + 6 * b, 0), ForearmR=(-32, 0, 0), UpperArmL=(-18, -42 - 6 * b, 0), ForearmL=(-32, 0, 0), Torso=(2, 0, 3 * b), Head=(-2, 0, -3 * b), **DANGLE), {"Hips": (0, 0, 0.62 + 0.14 * b)}
    action(objects, "IdleFloat", [(0, *floating(-1)), (24, *floating(1)), (48, *floating(-1))], loop=True)

    def puppet(s, d):
        return F(UpperArmR=(-70 if s > 0 else -15, 24, 0), ForearmR=(-20 if s > 0 else -80, 0, 0), UpperArmL=(-15 if s > 0 else -70, -24, 0), ForearmL=(-80 if s > 0 else -20, 0, 0), Torso=(8, 9 * s, 0), Head=(10, 20 * s, 0), ThighR=(-30 if s > 0 else -4, 0, 0), ShinR=(46 if s > 0 else 8, 0, 0), ThighL=(-4 if s > 0 else -30, 0, 0), ShinL=(8 if s > 0 else 46, 0, 0)), {"Hips": (0.1 * s, 0, d)}
    action(objects, "IdlePuppet", [(0, *puppet(1, 0.02)), (9, *puppet(1, 0.1)), (15, *puppet(-1, 0.02)), (24, *puppet(-1, 0.1)), (30, *puppet(1, 0.02))], loop=True)

    def monk(b):
        return F(UpperArmR=(-62 - 3 * b, 0, 34), ForearmR=(-72, 0, 0), UpperArmL=(-62 - 3 * b, 0, -34), ForearmL=(-72, 0, 0), Torso=(0, 0, 0), Head=(6 + 2 * b, 0, 0), ThighR=(-30, 14, 0), ShinR=(46, 0, 0), ThighL=(-30, -14, 0), ShinL=(46, 0, 0)), {"Hips": (0, 0, -0.1 - 0.05 * b)}
    action(objects, "IdleMonk", [(0, *monk(-1)), (26, *monk(1)), (52, *monk(-1))], loop=True)

    def regal(b):
        return F(UpperArmR=(14, 26, 0), ForearmR=(-62, 0, 50), UpperArmL=(-46, -12, 0), ForearmL=(-88 - 5 * b, 0, -30), Torso=(-7 - b, 0, -6), Head=(-8, 0, 6 + 3 * b), **STAND), {"Hips": (0, 0, 0.09)}
    action(objects, "IdleRegal", [(0, *regal(-1)), (28, *regal(1)), (56, *regal(-1))], loop=True)

    # ---- Walks (loop)
    action(objects, "WalkStomp", [
        (0, F(UpperArmR=(20, 28, 0), ForearmR=(-40, 0, 0), UpperArmL=(-40, -28, 0), ForearmL=(-50, 0, 0), ThighR=(-62, 0, 0), ShinR=(58, 0, 0), ThighL=(14, 0, 0), ShinL=(8, 0, 0), Torso=(12, -7, -9)), {"Hips": (0.12, 0, 0.05)}),
        (8, F(UpperArmR=(0, 28, 0), ForearmR=(-40, 0, 0), UpperArmL=(0, -28, 0), ForearmL=(-50, 0, 0), ThighR=(-22, 0, 0), ShinR=(16, 0, 0), ThighL=(22, 0, 0), ShinL=(26, 0, 0), Torso=(20, 0, 0)), {"Hips": (0, 0, -0.14)}),
        (16, F(UpperArmR=(-40, 28, 0), ForearmR=(-50, 0, 0), UpperArmL=(20, -28, 0), ForearmL=(-40, 0, 0), ThighR=(14, 0, 0), ShinR=(8, 0, 0), ThighL=(-62, 0, 0), ShinL=(58, 0, 0), Torso=(12, 7, 9)), {"Hips": (-0.12, 0, 0.05)}),
        (24, F(UpperArmR=(0, 28, 0), ForearmR=(-40, 0, 0), UpperArmL=(0, -28, 0), ForearmL=(-50, 0, 0), ThighR=(22, 0, 0), ShinR=(26, 0, 0), ThighL=(-22, 0, 0), ShinL=(16, 0, 0), Torso=(20, 0, 0)), {"Hips": (0, 0, -0.14)}),
        (32, F(UpperArmR=(20, 28, 0), ForearmR=(-40, 0, 0), UpperArmL=(-40, -28, 0), ForearmL=(-50, 0, 0), ThighR=(-62, 0, 0), ShinR=(58, 0, 0), ThighL=(14, 0, 0), ShinL=(8, 0, 0), Torso=(12, -7, -9)), {"Hips": (0.12, 0, 0.05)}),
    ], loop=True)

    def strut(s):
        return F(UpperArmR=(26 * s, 12, 0), ForearmR=(-20, 0, 0), UpperArmL=(-26 * s, -12, 0), ForearmL=(-20, 0, 0), ThighR=(-30 * s, 0, 0), ShinR=(8 if s > 0 else 34, 0, 0), ThighL=(30 * s, 0, 0), ShinL=(34 if s > 0 else 8, 0, 0), Torso=(-6, 6 * s, -10 * s), Head=(-6, -6 * s, 8 * s), Hips=(0, -5 * s, 0)), {"Hips": (0.08 * s, 0, 0.06)}
    action(objects, "WalkSwagger", [(0, *strut(1)), (13, *strut(-1)), (26, *strut(1))], loop=True)

    def glide(b):
        return F(UpperArmR=(24, 34, 0), ForearmR=(-18, 0, 0), UpperArmL=(24, -34, 0), ForearmL=(-18, 0, 0), Torso=(22, 0, 3 * b), Head=(-18, 0, 0), ThighR=(18, 2, 0), ShinR=(30, 0, 0), ThighL=(30, -2, 0), ShinL=(36, 0, 0)), {"Hips": (0, 0, 0.6 + 0.08 * b)}
    action(objects, "WalkFloat", [(0, *glide(-1)), (15, *glide(1)), (30, *glide(-1))], loop=True)

    # ---- Quick punches: land on frame 4 (right) and 5 (left)
    action(objects, "JabPalm", [
        (0, F(), {}),
        (4, F(UpperArmR=(-86, -6, 0), ForearmR=(-3, 0, 0), UpperArmL=(20, -20, 0), ForearmL=(-100, 0, 0), Torso=(4, 0, 34), Head=(0, 0, -30), **LOW), {"Hips": (0, -0.5, -0.3)}),
        (7, F(UpperArmR=(-88, -6, 0), ForearmR=(0, 0, 0), UpperArmL=(20, -20, 0), ForearmL=(-100, 0, 0), Torso=(4, 0, 36), Head=(0, 0, -32), **LOW), {"Hips": (0, -0.5, -0.32)}),
        (12, F(), {}),
    ])
    action(objects, "JabClaw", [
        (0, F(UpperArmR=(-140, 30, 0), ForearmR=(-40, 0, 0), Torso=(0, 0, -14)), {}),
        (4, F(UpperArmR=(-72, -14, 0), ForearmR=(-22, 0, 0), Torso=(26, 0, 26), Head=(-20, 0, -14)), {"Hips": (0, -0.5, -0.15)}),
        (7, F(UpperArmR=(-34, -26, 0), ForearmR=(-20, 0, 0), Torso=(32, 0, 32), Head=(-24, 0, -16)), {"Hips": (0, -0.5, -0.2)}),
        (12, F(), {}),
    ])
    action(objects, "JabHook", [
        (0, F(UpperArmR=(-60, 60, 0), Torso=(6, 0, -18)), {}),
        (4, F(UpperArmR=(-84, 24, 24), ForearmR=(-52, 0, 40), Torso=(8, 6, 34), Head=(-4, 0, -20)), {"Hips": (0, -0.35, -0.05)}),
        (6, F(UpperArmR=(-84, 8, 44), ForearmR=(-60, 0, 44), Torso=(8, 6, 44), Head=(-4, 0, -26)), {"Hips": (0, -0.35, -0.05)}),
        (12, F(), {}),
    ])
    action(objects, "CrossUppercut", [
        (0, F(UpperArmL=(10, -8, 0), ForearmL=(-105, 0, 0), Torso=(18, 0, 16), **LOW), {"Hips": (0, 0, -0.4)}),
        (5, F(UpperArmL=(-104, 6, 0), ForearmL=(-62, 0, 0), Torso=(-10, 0, -26), Head=(-14, 0, 14)), {"Hips": (0, -0.5, 0.2)}),
        (8, F(UpperArmL=(-140, 8, 0), ForearmL=(-48, 0, 0), Torso=(-16, 0, -30), Head=(-18, 0, 14)), {"Hips": (0, -0.5, 0.32)}),
        (14, F(), {}),
    ])
    action(objects, "CrossClaw", [
        (0, F(UpperArmL=(-140, -30, 0), ForearmL=(-40, 0, 0), Torso=(0, 0, 14)), {}),
        (5, F(UpperArmL=(-72, 14, 0), ForearmL=(-22, 0, 0), Torso=(26, 0, -28), Head=(-20, 0, 14)), {"Hips": (0, -0.5, -0.15)}),
        (8, F(UpperArmL=(-34, 26, 0), ForearmL=(-20, 0, 0), Torso=(32, 0, -34), Head=(-24, 0, 16)), {"Hips": (0, -0.5, -0.2)}),
        (13, F(), {}),
    ])
    action(objects, "CrossElbow", [
        (0, F(Torso=(6, 0, 20)), {}),
        (5, F(UpperArmL=(-92, -10, -30), ForearmL=(-135, 0, 0), Torso=(12, 0, -50), Head=(-4, 0, 34)), {"Hips": (0, -0.85, -0.05)}),
        (8, F(UpperArmL=(-92, 0, -46), ForearmL=(-135, 0, 0), Torso=(12, 0, -60), Head=(-4, 0, 40)), {"Hips": (0, -0.85, -0.05)}),
        (14, F(), {}),
    ])

    # ---- Big punches: land on frame 12
    action(objects, "HeavyHammer", [
        (0, F(), {}),
        (7, F(UpperArmR=(-185, 14, 0), ForearmR=(-30, 0, 0), UpperArmL=(-40, -34, 0), Torso=(-16, 0, -20), Head=(-6, 0, 10)), {"Hips": (0, 0.25, 0.2)}),
        (12, F(UpperArmR=(-78, -4, 0), ForearmR=(-8, 0, 0), UpperArmL=(10, -34, 0), Torso=(34, 0, 22), Head=(-22, 0, -10), **LOW), {"Hips": (0, -0.6, -0.4)}),
        (16, F(UpperArmR=(-62, -6, 0), ForearmR=(-8, 0, 0), UpperArmL=(14, -34, 0), Torso=(40, 0, 24), Head=(-24, 0, -10), **LOW), {"Hips": (0, -0.6, -0.45)}),
        (24, F(), {}),
    ])
    # Turns once all the way round; keys are close enough together that every turn goes the right way.
    action(objects, "HeavySpin", [
        (0, F(), {}),
        (4, F(UpperArmR=(-50, 40, 0), Hips=(0, 0, -110), Torso=(6, 0, -16)), {"Hips": (0, 0, -0.1)}),
        (8, F(UpperArmR=(-70, 80, 0), ForearmR=(-20, 0, 0), Hips=(0, 0, -220), Torso=(6, 0, -16)), {"Hips": (0, -0.2, 0)}),
        (12, F(UpperArmR=(-84, 66, 0), ForearmR=(-6, 0, 0), Hips=(0, 0, -305), Torso=(8, 0, 4), Head=(-4, 0, -40)), {"Hips": (0, -0.6, 0)}),
        (16, F(UpperArmR=(-84, 20, 0), ForearmR=(-10, 0, 0), Hips=(0, 0, -350), Torso=(8, 0, 20)), {"Hips": (0, -0.5, 0)}),
        (24, F(Hips=(0, 0, -360)), {}),
    ])
    action(objects, "HeavyKick", [
        (0, F(), {}),
        (7, F(ThighR=(-70, 0, 0), ShinR=(110, 0, 0), ThighL=(-4, 0, 0), ShinL=(8, 0, 0), Torso=(-8, 0, -22), Hips=(0, 0, -18)), {"Hips": (0, 0.1, 0.1)}),
        (12, F(ThighR=(-104, 0, 0), ShinR=(6, 0, 0), ThighL=(8, 0, 0), ShinL=(4, 0, 0), Torso=(-26, 0, 14), Head=(18, 0, 0), UpperArmR=(10, 40, 0), Hips=(-6, 0, 20)), {"Hips": (0, -0.65, 0.1)}),
        (15, F(ThighR=(-106, 0, 0), ShinR=(3, 0, 0), ThighL=(8, 0, 0), ShinL=(4, 0, 0), Torso=(-28, 0, 14), Head=(18, 0, 0), UpperArmR=(10, 40, 0), Hips=(-6, 0, 22)), {"Hips": (0, -0.7, 0.1)}),
        (24, F(), {}),
    ])
    action(objects, "HeavyHeadbutt", [
        (0, F(), {}),
        (7, F(UpperArmR=(30, 34, 0), ForearmR=(-30, 0, 0), UpperArmL=(30, -34, 0), ForearmL=(-30, 0, 0), Torso=(-24, 0, 0), Head=(-26, 0, 0)), {"Hips": (0, 0.4, 0)}),
        (12, F(UpperArmR=(46, 30, 0), ForearmR=(-20, 0, 0), UpperArmL=(46, -30, 0), ForearmL=(-20, 0, 0), Torso=(58, 0, 0), Head=(16, 0, 0), ThighR=(-52, 0, 0), ShinR=(44, 0, 0), ThighL=(30, 0, 0), ShinL=(20, 0, 0)), {"Hips": (0, -1.1, -0.35)}),
        (15, F(UpperArmR=(46, 30, 0), ForearmR=(-20, 0, 0), UpperArmL=(46, -30, 0), ForearmL=(-20, 0, 0), Torso=(62, 0, 0), Head=(18, 0, 0), ThighR=(-52, 0, 0), ShinR=(44, 0, 0), ThighL=(30, 0, 0), ShinL=(20, 0, 0)), {"Hips": (0, -1.15, -0.38)}),
        (24, F(), {}),
    ])
    action(objects, "HeavyDouble", [
        (0, F(), {}),
        (7, F(UpperArmR=(30, 12, 0), ForearmR=(-120, 0, 0), UpperArmL=(30, -12, 0), ForearmL=(-120, 0, 0), Torso=(-8, 0, 0), **LOW), {"Hips": (0, 0.3, -0.35)}),
        (12, F(UpperArmR=(-88, -6, 0), ForearmR=(-3, 0, 0), UpperArmL=(-88, 6, 0), ForearmL=(-3, 0, 0), Torso=(16, 0, 0), Head=(-14, 0, 0), ThighR=(-46, 0, 0), ShinR=(40, 0, 0), ThighL=(28, 0, 0), ShinL=(14, 0, 0)), {"Hips": (0, -0.8, -0.2)}),
        (16, F(UpperArmR=(-90, -6, 0), ForearmR=(0, 0, 0), UpperArmL=(-90, 6, 0), ForearmL=(0, 0, 0), Torso=(18, 0, 0), Head=(-14, 0, 0), ThighR=(-46, 0, 0), ShinR=(40, 0, 0), ThighL=(28, 0, 0), ShinL=(14, 0, 0)), {"Hips": (0, -0.85, -0.2)}),
        (24, F(), {}),
    ])

    # ---- Taunts, at the end of the walk to the ring (under a second)
    def beat(r, l):
        return F(UpperArmR=(-52 if r else -30, 44 if not r else 12, 0), ForearmR=(-112, 0, 50 if r else 20), UpperArmL=(-52 if l else -30, -44 if not l else -12, 0), ForearmL=(-112, 0, -50 if l else -20), Torso=(-10, 0, 6 if r else -6), Head=(-18, 0, 0), **LOW), {"Hips": (0, 0, -0.25)}
    action(objects, "TauntBeat", [(0, F(), {}), (5, *beat(1, 0)), (9, *beat(0, 1)), (13, *beat(1, 0)), (17, *beat(0, 1)), (24, F(), {})])
    action(objects, "TauntPoint", [
        (0, F(), {}),
        (7, F(UpperArmR=(-90, 0, 0), ForearmR=(0, 0, 0), UpperArmL=(16, -30, 0), ForearmL=(-80, 0, 40), Torso=(-4, 0, 16), Head=(-8, 0, -14), **STAND), {"Hips": (0, 0, 0.1)}),
        (16, F(UpperArmR=(-94, 0, 0), ForearmR=(0, 0, 0), UpperArmL=(16, -30, 0), ForearmL=(-80, 0, 40), Torso=(-6, 0, 18), Head=(-12, 0, -16), **STAND), {"Hips": (0, 0, 0.1)}),
        (24, F(), {}),
    ])
    action(objects, "TauntRoar", [
        (0, F(), {}),
        (6, F(Torso=(34, 0, 0), Head=(10, 0, 0), UpperArmR=(-20, 10, 0), UpperArmL=(-20, -10, 0), **LOW), {"Hips": (0, 0, -0.4)}),
        (11, F(Torso=(-20, 0, 0), Head=(-34, 0, 0), UpperArmR=(20, 62, 0), ForearmR=(-40, 0, 0), UpperArmL=(20, -62, 0), ForearmL=(-40, 0, 0), **LOW), {"Hips": (0, 0, -0.2)}),
        (18, F(Torso=(-22, 0, 4), Head=(-36, 0, -6), UpperArmR=(20, 66, 0), ForearmR=(-44, 0, 0), UpperArmL=(20, -66, 0), ForearmL=(-44, 0, 0), **LOW), {"Hips": (0, 0, -0.22)}),
        (25, F(), {}),
    ])
    action(objects, "TauntBow", [
        (0, F(), {}),
        (9, F(UpperArmR=(-42, 0, 40), ForearmR=(-95, 0, 0), UpperArmL=(26, -50, 0), ForearmL=(-10, 0, 0), Torso=(48, 0, 0), Head=(14, 0, 0), ThighR=(-6, 0, 0), ShinR=(6, 0, 0), ThighL=(24, 0, 0), ShinL=(8, 0, 0)), {"Hips": (0, 0.2, 0)}),
        (16, F(UpperArmR=(-42, 0, 40), ForearmR=(-95, 0, 0), UpperArmL=(26, -54, 0), ForearmL=(-10, 0, 0), Torso=(50, 0, 0), Head=(14, 0, 0), ThighR=(-6, 0, 0), ShinR=(6, 0, 0), ThighL=(24, 0, 0), ShinL=(8, 0, 0)), {"Hips": (0, 0.2, 0)}),
        (24, F(), {}),
    ])
    action(objects, "TauntSpin", [
        (0, F(), {}),
        (6, F(UpperArmR=(0, 70, 0), ForearmR=(0, 0, 0), UpperArmL=(0, -70, 0), ForearmL=(0, 0, 0), Hips=(0, 0, 120), **STAND), {"Hips": (0, 0, 0.2)}),
        (12, F(UpperArmR=(0, 80, 0), ForearmR=(0, 0, 0), UpperArmL=(0, -80, 0), ForearmL=(0, 0, 0), Hips=(0, 0, 240), **STAND), {"Hips": (0, 0, 0.3)}),
        (18, F(UpperArmR=(0, 40, 0), UpperArmL=(0, -40, 0), Hips=(0, 0, 360), **STAND), {"Hips": (0, 0, 0.1)}),
        (24, F(Hips=(0, 0, 360)), {}),
    ])

    # ---- Winning (loop)
    def flex(b):
        return F(UpperArmR=(0, 92 + 5 * b, 0), ForearmR=(0, 112 + 8 * b, 0), UpperArmL=(0, -92 - 5 * b, 0), ForearmL=(0, -112 - 8 * b, 0), Torso=(-6, 0, 12 * b), Head=(-6, 0, 10 * b), **STAND), {"Hips": (0, 0, 0.05)}
    action(objects, "VictoryFlex", [(0, *flex(-1)), (10, *flex(-0.7)), (20, *flex(1)), (30, *flex(0.7)), (40, *flex(-1))], loop=True)

    def dance(s):
        return F(UpperArmR=(-150 if s > 0 else -20, 20, 0), ForearmR=(-30, 0, 0), UpperArmL=(-20 if s > 0 else -150, -20, 0), ForearmL=(-30, 0, 0), Torso=(0, 14 * s, 0), Head=(0, -16 * s, 0), Hips=(0, -8 * s, 0), ThighR=(-36 if s > 0 else 0, 8, 0), ShinR=(50 if s > 0 else 6, 0, 0), ThighL=(0 if s > 0 else -36, -8, 0), ShinL=(6 if s > 0 else 50, 0, 0)), {"Hips": (0.28 * s, 0, 0.05)}
    action(objects, "VictoryDance", [(0, *dance(1)), (9, *dance(-1)), (18, *dance(1)), (27, *dance(-1)), (36, *dance(1))], loop=True)

    def bow(d):
        return F(UpperArmR=(-42, 0, 40), ForearmR=(-95, 0, 0), UpperArmL=(20, -50, 0), ForearmL=(-10, 0, 0), Torso=(-4 + 50 * d, 0, 0), Head=(-4 + 16 * d, 0, 0), **STAND), {"Hips": (0, 0.2 * d, 0.05)}
    action(objects, "VictoryBow", [(0, *bow(0)), (14, *bow(1)), (30, *bow(1)), (44, *bow(0)), (60, *bow(0))], loop=True)

    def roar(b):
        return F(Torso=(-18 - 3 * b, 0, 5 * b), Head=(-32, 0, -7 * b), UpperArmR=(16, 60 + 6 * b, 0), ForearmR=(-44, 0, 0), UpperArmL=(16, -60 - 6 * b, 0), ForearmL=(-44, 0, 0), **LOW), {"Hips": (0, 0, -0.24 - 0.05 * b)}
    action(objects, "VictoryRoar", [(0, *roar(-1)), (8, *roar(1)), (16, *roar(-1)), (24, *roar(1)), (32, *roar(-1))], loop=True)

    def rise(b):
        return F(UpperArmR=(-30, 66 + 10 * b, 0), ForearmR=(-14, 0, 0), UpperArmL=(-30, -66 - 10 * b, 0), ForearmL=(-14, 0, 0), Torso=(-10, 0, 0), Head=(-22, 0, 0), **DANGLE), {"Hips": (0, 0, 1.1 + 0.2 * b)}
    action(objects, "VictoryRise", [(0, *rise(-1)), (22, *rise(1)), (44, *rise(-1))], loop=True)

    # ---- Knocked out (last frame held)
    DOWN = dict(UpperArmR=(-168, 14, 0), ForearmR=(-14, 0, 0), UpperArmL=(-150, -26, 0), ForearmL=(-30, 0, 0), ThighR=(4, 4, 0), ShinR=(8, 0, 0), ThighL=(2, -6, 0), ShinL=(14, 0, 0), Torso=(4, 0, 0), Head=(-6, 0, 24))
    action(objects, "KOForward", [
        (0, F(), {}),
        (7, F(Torso=(-16, 0, 6), Head=(-24, 0, 8), UpperArmR=(-10, 30, 0), UpperArmL=(-10, -30, 0), ThighR=(-50, 0, 0), ShinR=(96, 0, 0), ThighL=(-50, 0, 0), ShinL=(96, 0, 0)), {"Hips": (0, 0.2, -0.75)}),
        (14, F(Torso=(20, 0, 0), Head=(24, 0, 0), UpperArmR=(-10, 14, 0), ForearmR=(-14, 0, 0), UpperArmL=(-10, -14, 0), ForearmL=(-14, 0, 0), ThighR=(-4, 0, 0), ShinR=(92, 0, 0), ThighL=(-4, 0, 0), ShinL=(92, 0, 0)), {"Hips": (0, 0.1, -1.1)}),
        (24, F(Hips=(84, 0, 0), **DOWN), {"Hips": (0, -0.9, -1.95)}),
        (40, F(Hips=(88, 0, 0), **DOWN), {"Hips": (0, -0.95, -2.0)}),
    ])
    action(objects, "KOSpin", [
        (0, F(), {}),
        (5, F(Hips=(0, 0, 110), Torso=(-10, 12, 0), Head=(-10, 20, 0), UpperArmR=(0, 60, 0), UpperArmL=(0, -60, 0)), {"Hips": (0, 0.4, 0.05)}),
        (10, F(Hips=(0, 0, 220), Torso=(-6, -12, 0), Head=(0, -20, 0), UpperArmR=(0, 70, 0), UpperArmL=(0, -70, 0)), {"Hips": (0, 0.8, -0.05)}),
        (16, F(Hips=(-20, 0, 320), Torso=(-14, 0, 0), UpperArmR=(0, 50, 0), UpperArmL=(0, -50, 0), ThighR=(-50, 0, 0), ShinR=(70, 0, 0), ThighL=(-50, 0, 0), ShinL=(70, 0, 0)), {"Hips": (0, 1.1, -0.7)}),
        (26, F(Hips=(-82, 0, 360), Torso=(-8, 0, 0), Head=(-12, 0, -26), UpperArmR=(-30, 84, 0), ForearmR=(-8, 0, 0), UpperArmL=(-30, -84, 0), ForearmL=(-8, 0, 0), ThighR=(-8, 14, 0), ShinR=(10, 0, 0), ThighL=(-30, -10, 0), ShinL=(50, 0, 0)), {"Hips": (0, 1.6, -2.0)}),
        (40, F(Hips=(-88, 0, 360), Torso=(-8, 0, 0), Head=(-12, 0, -30), UpperArmR=(-30, 88, 0), ForearmR=(-8, 0, 0), UpperArmL=(-30, -88, 0), ForearmL=(-8, 0, 0), ThighR=(-6, 14, 0), ShinR=(10, 0, 0), ThighL=(-30, -10, 0), ShinL=(50, 0, 0)), {"Hips": (0, 1.65, -2.03)}),
    ])


objects = build()
build_animations(objects)
build_signature_moves(objects)
bpy.context.scene.frame_start = 0
bpy.context.scene.frame_end = 60
print("IRONCLASH combat rig built with animations:", list(bpy.data.objects["CombatRobot"]["animations"]))
