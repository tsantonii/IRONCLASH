"""The curves of Shared/Combat/RobotMotion.luau (Prepare, Sample) and the ground fit of CosmeticAnimations.Compile, in
Python, so that what Blender shows is what the game plays. Change them together.

Everything here is in Roblox space: X right, Y up, -Z the robot's front. Poses are in degrees, as in the Luau lists.
"""
import math
from mathutils import Matrix, Quaternion, Vector

JOINTS = {
    "H": "Hips", "T": "Torso", "N": "Head", "UL": "UpperArmL", "UR": "UpperArmR", "FL": "ForearmL", "FR": "ForearmR",
    "TL": "ThighL", "TR": "ThighR", "SL": "ShinL", "SR": "ShinR",
}
# name: (parent, joint from the parent's joint, size, middle from the joint). From RobotAnimations.Parts.
PARTS = [
    ("Hips", None, (0, 2.6, 0), (1.9, 0.7, 1.0), (0, 0, 0)),
    ("Torso", "Hips", (0, 0.35, 0), (2.5, 1.9, 1.4), (0, 0.95, 0)),
    ("Head", "Torso", (0, 1.95, 0), (1.15, 1.0, 1.05), (0, 0.55, 0)),
    ("UpperArmR", "Torso", (1.55, 1.65, 0), (0.65, 1.0, 0.65), (0, -0.45, 0)),
    ("ForearmR", "UpperArmR", (0, -0.95, 0), (0.85, 1.15, 0.85), (0, -0.55, 0)),
    ("UpperArmL", "Torso", (-1.55, 1.65, 0), (0.65, 1.0, 0.65), (0, -0.45, 0)),
    ("ForearmL", "UpperArmL", (0, -0.95, 0), (0.85, 1.15, 0.85), (0, -0.55, 0)),
    ("ThighR", "Hips", (0.55, -0.3, 0), (0.75, 1.05, 0.75), (0, -0.5, 0)),
    ("ShinR", "ThighR", (0, -1.1, 0), (0.85, 1.2, 1.1), (0, -0.6, -0.1)),
    ("ThighL", "Hips", (-0.55, -0.3, 0), (0.75, 1.05, 0.75), (0, -0.5, 0)),
    ("ShinL", "ThighL", (0, -1.1, 0), (0.85, 1.2, 1.1), (0, -0.6, -0.1)),
]

LEADS = {
    "Attack": dict(Hips=0.05, ThighL=0.05, ThighR=0.05, ShinL=0.05, ShinR=0.05, Torso=0.028, Head=0.028, UpperArmL=0.01, UpperArmR=0.01),
    "Loop": dict(Hips=0.035, ThighL=0.02, ThighR=0.02, ShinL=0.02, ShinR=0.02, Torso=0.01, Head=-0.035, ForearmL=-0.035, ForearmR=-0.035),
    "Fall": dict(Torso=-0.02, Head=-0.07, UpperArmL=-0.05, UpperArmR=-0.06, ForearmL=-0.09, ForearmR=-0.1),
    "Act": dict(Hips=0.03, ThighL=0.02, ThighR=0.02, ShinL=0.02, ShinR=0.02, Torso=0.015, Head=-0.015, ForearmL=-0.015, ForearmR=-0.015),
}

STAND = {
    "H": (0, 0, 0), "T": (-2, 0, 0), "N": (0, 0, 0), "UL": (10, 0, -12), "UR": (10, 0, 12), "FL": (25, 0, 0), "FR": (25, 0, 0),
    "TL": (6, 0, -5), "TR": (6, 0, 5), "SL": (-9, 0, 3), "SR": (-9, 0, -3),
}


def euler(a):
    """CFrame.Angles(x, y, z) = turn about X, then its own Y, then its own Z. A fourth number turns the whole thing about
    the vertical first (falls and spins)."""
    x, y, z = (math.radians(v) for v in a[:3])
    q = Quaternion((1, 0, 0), x) @ Quaternion((0, 1, 0), y) @ Quaternion((0, 0, 1), z)
    if len(a) > 3:
        q = Quaternion((0, 1, 0), math.radians(a[3])) @ q
    return q


def log(q):
    q = q.normalized()
    if q.w < 0:
        q = -q
    s = math.sqrt(max(0.0, 1 - q.w * q.w))
    if s < 1e-6:
        return Vector((0, 0, 0))
    return Vector((q.x, q.y, q.z)) * (2 * math.atan2(s, q.w) / s)


def exp(v):
    a = v.length
    return Quaternion((1, 0, 0, 0)) if a < 1e-6 else Quaternion(v / a, a)


def world(rot, root=(0, 0, 0)):
    """{part: (position, rotation)}"""
    out = {}
    for name, parent, joint, _size, _mid in PARTS:
        if parent:
            pp, pq = out[parent]
            out[name] = (pp + pq @ Vector(joint), pq @ rot[name])
        else:
            out[name] = (Vector(joint) + Vector(root), rot[name].copy())
    return out


ANKLE_Y, BOOT = -.92, .28  # RobotMotion.AnkleY, .Boot


def flat(up):
    """RobotMotion.Flat(up, 0)."""
    return min(1.0, max(0.0, (up - .3) / .3))


def lowest(rot):
    low, which = 1e9, None
    w = world(rot)
    for name, _parent, _joint, size, mid in PARTS:
        p, q = w[name]
        m = q.to_matrix()
        reach = (abs(m[1][0]) * size[0] + abs(m[1][1]) * size[1] + abs(m[1][2]) * size[2]) / 2
        y = (p + q @ Vector(mid)).y - reach
        if name.startswith("Shin"):  # the boot turns at the ankle and lies flat under a shin that is upright enough
            y += ((p + q @ Vector((0, ANKLE_Y, 0))).y - BOOT - y) * flat(m[1][1])
        if y < low:
            low, which = y, name
    return low, which


GROUND = lowest({j: Quaternion() for j in JOINTS.values()})[0]


def through(a, b):
    return 0.0 if a * b <= 0 else 2 * a * b / (a + b)


class Clip:
    def __init__(self, name, move):
        self.name = name
        keys = move["Keys"]
        self.times = [k[0] for k in keys]
        self.flow = [len(k) > 2 and k[2] == "flow" for k in keys]
        self.loop = move.get("Loop", False)
        self.kind = move.get("Kind", "Loop" if self.loop else "Fall" if move.get("Down") else "Act")
        self.strike = move.get("Strike")
        self.fit = move.get("Fit", False)
        self.length = self.times[-1]
        self.tracks = {j: [euler(k[1].get(s, STAND[s])) for k in keys] for s, j in JOINTS.items()}
        self.root = []
        for i, k in enumerate(keys):
            at = Vector(k[1].get("At", (0, 0, 0)))
            if not self.fit:
                at.y += GROUND - lowest({j: t[i] for j, t in self.tracks.items()})[0]
            self.root.append(at)
        self._prepare()

    def _tangents(self, steps):
        t, n = self.times, len(self.times)
        out = []
        for i in range(n):
            before = steps[i - 1] / (t[i] - t[i - 1]) if i > 0 else steps[n - 2] / (t[n - 1] - t[n - 2]) if self.loop else None
            after = steps[i] / (t[i + 1] - t[i]) if i < n - 1 else steps[0] / (t[1] - t[0]) if self.loop else None
            if before is None or after is None:
                out.append(Vector((0, 0, 0)))
            elif self.strike and abs(t[i] - self.strike) < 0.02:
                out.append(before * 0.85)
            elif self.flow[i]:
                out.append((before + after) / 2)
            else:
                out.append(Vector([through(before[k], after[k]) for k in range(3)]))
        return out

    def _prepare(self):
        n = len(self.times)
        self.steps = {j: [log(q[i].inverted() @ q[i + 1]) for i in range(n - 1)] for j, q in self.tracks.items()}
        self.speed = {j: self._tangents(s) for j, s in self.steps.items()}
        self.rootstep = [self.root[i + 1] - self.root[i] for i in range(n - 1)]
        self.rootspeed = self._tangents(self.rootstep)

    def _at(self, t, lead):
        t += lead
        t = t % self.length if self.loop else min(max(t, 0), self.length)
        i = 0
        while i < len(self.times) - 2 and self.times[i + 1] <= t:
            i += 1
        dt = self.times[i + 1] - self.times[i]
        s = min(max((t - self.times[i]) / dt, 0), 1)
        s2, s3 = s * s, s * s * s
        return i, dt, s3 - 2 * s2 + s, 3 * s2 - 2 * s3, s3 - s2

    def sample(self, t):
        leads = LEADS.get(self.kind, {})
        rot = {}
        for j, keys in self.tracks.items():
            i, dt, h10, h01, h11 = self._at(t, leads.get(j, 0))
            v = self.speed[j]
            rot[j] = keys[i] @ exp(v[i] * (dt * h10) + self.steps[j][i] * h01 + v[i + 1] * (dt * h11))
        i, dt, h10, h01, h11 = self._at(t, leads.get("Hips", 0))
        root = self.root[i] + self.rootspeed[i] * (dt * h10) + self.rootstep[i] * h01 + self.rootspeed[i + 1] * (dt * h11)
        if self.fit:
            root = root + Vector((0, GROUND - lowest(rot)[0], 0))
        return rot, root


def lint(clip, fps=60):
    """What can be checked by numbers. Returns a list of findings."""
    out = []
    n = int(clip.length * fps)
    last, lastv, peak = None, None, {}
    for f in range(n + 1):
        rot, root = clip.sample(f / fps)
        for shin, thigh in (("ShinL", "L"), ("ShinR", "R")):
            bend = math.degrees(log(rot[shin]).x)
            if bend > 6:
                out.append((f / fps, f"knee {thigh} bends the wrong way by {bend:.0f}"))
        for arm in ("ForearmL", "ForearmR"):
            v = log(rot[arm])
            if math.degrees(v.x) < -12 and abs(math.degrees(v.z)) < 40:
                out.append((f / fps, f"{arm} bends backwards by {math.degrees(-v.x):.0f}"))
        head = math.degrees(log(rot["Head"]).length)
        if head > 75:
            out.append((f / fps, f"head turned {head:.0f} against the chest"))
        if not clip.fit:
            gap = root.y - (GROUND - lowest(rot)[0])
            if gap < -0.14:
                out.append((f / fps, f"{-gap:.2f} below the floor"))
        # hands through the body
        w = world(rot, root)
        tp, tq = w["Torso"]
        for arm in ("ForearmL", "ForearmR"):
            p, q = w[arm]
            hand = tq.inverted() @ ((p + q @ Vector((0, -0.9, 0))) - tp)
            if abs(hand.x) < 1.0 and 0.1 < hand.y < 1.8 and abs(hand.z) < 0.55:
                out.append((f / fps, f"{arm} is inside the chest"))
        if last:
            for j, q in rot.items():
                v = math.degrees(log(last[j].inverted() @ q).length) * fps
                peak[j] = max(peak.get(j, 0), v)
        last = rot
    seen, short = set(), []
    for t, text in out:
        key = text.split(" by ")[0].split(" turned ")[0] + str(int(t / 0.25))
        if key not in seen:
            seen.add(key)
            short.append(f"{t:.2f}s {text}")
    return short, peak
