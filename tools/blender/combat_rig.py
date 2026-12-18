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


objects = build()
build_animations(objects)
bpy.context.scene.frame_start = 0
bpy.context.scene.frame_end = 40
print("IRONCLASH combat rig built with animations:", list(bpy.data.objects["CombatRobot"]["animations"]))
