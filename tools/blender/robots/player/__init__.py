"""
The players' own robots: one shared mechanical frame and 74 parts that fit on it (skeleton, systems, neuroptics, wiring,
shell). Any five fit together because every part keeps to the same boundaries. Studs from the joint; front is -Y.

  frame     spine, neck socket, shoulder axles, elbows, wrists, fists, hips, knees, ankles: inside every robot
  skeleton  Hips; Thigh within .47 of its middle; Shin and foot, sole at -1.2; UpperArm within .34, from -.12 to -.82
  systems   Torso within 1.9 wide, front at BELLY (-.56), its own lights between z .16 and .44; module on the Forearm
            from -.08 to -.8, the frame's hand below it stays free. No fists of its own.
  wiring    its lamp on the belly at z .64, cables outside the systems and under the shell, one piece per joint that ends
            at the joint's axle so that it stays connected when the joint turns; back unit behind y BACK (.7)
  shell     a vest round the systems: inside of it 1.94 wide, front from -.58, bottom at z .86 (lamp stays free), outside
            at most 1.13 from the middle (the arm swings there); shoulders on the UpperArm, not further in than -.42
  neuroptics Head from z .1 up, over the frame's neck

Paint slots: p main, b second (both take a finish), pe pd be bd lighter and darker ones; t trim, d dark, dk st cr rub
the frame's metals (these keep their colour); a the rarity's colour or the part's own; g light; ice.
"""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import kit

GROUPS = ("paint", "base", "fixed", "accent", "glow", "ice", "lit")
LITE = False  # True: plain edges and fewer sides, for pictures and robots further away
BELLY, BACK, CHEST = -.56, .7, -.8
kit.TEMPLATES["Player"] = {"Hips": (0, 0, 2.6), "Torso": (0, 0, .35), "Head": (0, 0, 1.95), "UpperArm": (1.55, 0, 1.65),
                           "Forearm": (0, 0, -.95), "Thigh": (.55, 0, -.3), "Shin": (0, 0, -1.1)}
METALS = {"dk": (.13, .13, .14), "st": (.31, .31, .33), "cr": (.66, .66, .68), "rub": (.08, .08, .09)}

# b second, p main, t trim, d dark; a, g: own colours instead of the rarity's; f: finish of the paint
PAINT = {
    "Mk1": dict(b=(118, 106, 96), d=(58, 53, 50), p=(172, 92, 46), t=(160, 160, 158), f="Weathered"),
    "Apex": dict(b=(58, 64, 82), d=(30, 32, 44), p=(62, 84, 158), t=(186, 192, 208), f="Painted"),
    "Vector": dict(b=(128, 136, 144), d=(38, 43, 50), p=(226, 230, 234), t=(90, 200, 220), f="Painted"),
    "Bastion": dict(b=(84, 86, 74), d=(44, 44, 40), p=(100, 114, 60), t=(176, 132, 62), f="Scratched"),
    "Obsidian": dict(b=(58, 55, 68), d=(24, 22, 30), p=(74, 70, 86), t=(120, 114, 136), g=(236, 90, 255), f="Polished"),
    "Solar": dict(b=(200, 142, 44), d=(98, 62, 28), p=(236, 184, 84), t=(255, 226, 150), g=(255, 208, 40), f="Gold"),
    "Winter": dict(b=(138, 162, 192), d=(52, 68, 94), p=(226, 234, 242), t=(196, 46, 52), g=(130, 235, 255), f="Titanium"),
    "Hallow": dict(b=(226, 112, 32), d=(46, 36, 32), p=(74, 52, 92), t=(150, 124, 84), g=(255, 214, 50), f="Scratched"),
    "Tide": dict(b=(196, 156, 98), d=(38, 84, 110), p=(40, 164, 182), t=(236, 226, 200), g=(110, 240, 255), f="Painted"),
    "Malfunction": dict(b=(176, 180, 186), d=(60, 60, 68), p=(214, 78, 66), t=(226, 172, 54), g=(60, 235, 235), f="Painted"),
    "Overgrowth": dict(b=(120, 78, 46), d=(66, 46, 32), p=(92, 138, 54), t=(206, 172, 112), g=(226, 255, 200), a=(98, 170, 52), f="Matte"),
    "Spark": dict(b=(206, 160, 178), d=(98, 44, 64), p=(224, 66, 112), t=(232, 214, 212), g=(255, 120, 190), f="Polished"),
    "Shell_Founders": dict(b=(44, 58, 88), d=(24, 30, 46), p=(34, 52, 98), t=(240, 186, 66), g=(255, 214, 90), a=(240, 186, 66), f="Painted"),
    "DrillSergeant": dict(b=(72, 76, 52), d=(34, 34, 28), p=(92, 104, 52), t=(226, 184, 70), g=(255, 210, 70), f="Painted"),
    "BlockBoss": dict(b=(140, 136, 130), d=(58, 54, 52), p=(226, 126, 34), t=(242, 200, 50), g=(255, 206, 60), f="Scratched"),
    "Warden": dict(b=(132, 88, 66), d=(38, 38, 44), p=(116, 84, 70), t=(170, 176, 190), g=(255, 80, 46), f="Weathered"),
    "Regent": dict(b=(176, 176, 190), d=(54, 40, 72), p=(98, 42, 136), t=(244, 196, 78), g=(255, 130, 235), a=(248, 196, 74), f="Painted"),
    "VoltageQueen": dict(b=(60, 56, 92), d=(28, 26, 46), p=(106, 80, 190), t=(244, 200, 60), g=(255, 214, 40), f="Painted"),
    "Colossus": dict(b=(122, 118, 110), d=(64, 62, 60), p=(146, 142, 132), t=(196, 164, 104), g=(90, 226, 255), f="Stone"),
    "Inferno": dict(b=(92, 52, 44), d=(36, 28, 28), p=(126, 54, 36), t=(178, 174, 170), g=(255, 176, 30), f="Weathered"),
    "TheWall": dict(b=(128, 122, 118), d=(66, 60, 58), p=(164, 74, 52), t=(190, 186, 178), g=(255, 214, 70), f="Stone"),
    "Omega": dict(b=(52, 54, 62), d=(22, 22, 28), p=(200, 40, 44), t=(206, 210, 220), g=(255, 50, 44), f="Painted"),
    "Champion": dict(b=(214, 162, 58), d=(64, 44, 28), p=(178, 32, 36), t=(250, 204, 92), g=(255, 244, 200), f="Polished"),
    "Lodestone": dict(b=(120, 122, 134), d=(50, 46, 52), p=(204, 40, 48), t=(206, 210, 220), g=(255, 96, 220), a=(206, 210, 220), f="Painted"),
    "Ringmaster": dict(b=(58, 34, 38), d=(28, 24, 28), p=(184, 28, 38), t=(250, 244, 230), g=(255, 214, 100), a=(240, 188, 70), f="Painted"),
    "JadeEmperor": dict(b=(30, 104, 74), d=(18, 52, 40), p=(44, 150, 104), t=(240, 192, 84), g=(150, 255, 214), a=(240, 192, 84), f="Polished"),
    "TyrantRex": dict(b=(84, 98, 44), d=(58, 60, 36), p=(112, 128, 56), t=(232, 214, 170), g=(255, 60, 40), a=(180, 166, 104), f="Stone"),
    "BlackSun": dict(b=(40, 34, 54), d=(14, 12, 20), p=(34, 28, 48), t=(255, 176, 50), g=(255, 196, 40), a=(255, 176, 50), f="Polished"),
    "IroncladZero": dict(b=(192, 196, 206), d=(110, 112, 122), p=(238, 238, 242), t=(238, 178, 62), g=(255, 226, 130), a=(238, 178, 62), f="Polished"),
}


def unit(c):
    return tuple(x / 255 for x in c)


def lit(c, k):
    return tuple(min(1, x * k + (.05 if k > 1 else 0)) for x in c)


class Part(kit.Robot):
    """One component (or the frame). Look = PAINT entry."""
    def __init__(self, name, look):
        c = {k: unit(v) if isinstance(v, tuple) else v for k, v in look.items()}
        paint = {k: ("paint" if k[0] == "p" else "base", v) for k, v in dict(p=c["p"], b=c["b"], pe=lit(c["p"], 1.3), be=lit(c["b"], 1.3), pd=lit(c["p"], .68), bd=lit(c["b"], .62)).items()}
        paint.update({k: ("fixed", v) for k, v in dict(METALS, d=c["d"], t=c["t"], td=lit(c["t"], .7), **{k: unit(v) for k, v in look.get("more", {}).items()}).items()})
        paint.update(a=("accent", (1, 1, 1)), ad=("accent", (.66, .66, .66)), g=("glow", (1, 1, 1)), ice=("ice", (1, 1, 1)))
        paint.update({k: ("lit", unit(v)) for k, v in look.get("lit", {}).items()})
        # the names armour.py and parts.py use
        for ours, theirs in dict(p="plate", b="plate2", pe="edge", dk="dark", st="steel", cr="chrome", t="trim", g="glow").items():
            paint[theirs] = paint[ours]
        super().__init__(name, "Player", paint, (255, 255, 255), grime=.2)
        from armour import FRAMES
        import copy
        self.f = copy.copy(FRAMES["Standard"])
        self.look = look
        self.refs = {"accent": (1.25,) * 3, "ice": (1.25,) * 3}
        for group, s in (("paint", "p"), ("base", "b")):
            self.refs[group] = tuple(x * min(1.2, 1 / max(c[s])) for x in c[s])


    def _add(self, bm, slot, loc=(0, 0, 0), rot=(0, 0, 0), bevel=.03, **kw):
        super()._add(bm, slot, loc, rot, 0 if LITE else bevel, **kw)

    def cyl(self, slot, r, h, loc=(0, 0, 0), rot=(0, 0, 0), n=12, **kw):
        super().cyl(slot, r, h, loc, rot, n=max(min(n, 6), n * 5 // 8) if LITE else n, **kw)

    def ball(self, slot, r, loc=(0, 0, 0), scale=(1, 1, 1), rot=(0, 0, 0), u=12, v=8, **kw):
        super().ball(slot, r, loc, scale, rot, u=max(5, u * 5 // 8) if LITE else u, v=max(4, v * 5 // 8) if LITE else v, **kw)

    def ring(self, slot, R, r, loc=(0, 0, 0), rot=(0, 0, 0), n=16, m=6, **kw):
        super().ring(slot, R, r, loc, rot, n=n * 5 // 8 if LITE else n, m=4 if LITE else m, **kw)

    def tube(self, slot, pts, r, n=6, steps=4, **kw):
        super().tube(slot, pts, r, n=min(n, 4) if LITE else n, steps=2 if LITE else steps, **kw)

    def loft(self, slot, secs, loc=(0, 0, 0), rot=(0, 0, 0), bevel=.03, corner=.4, n=3, **kw):
        super().loft(slot, secs, loc, rot, bevel, corner, n=(2 if n > 3 else 1) if LITE else n, **kw)

    def rod(self, slot, a, b, *args, **kw):
        if a[0] == b[0] and a[1] == b[1] and a[2] > b[2]:  # straight down has no "up" to turn by
            a, b = b, a
        super().rod(slot, a, b, *args, **kw)


PARTS = {}  # id: maker


def part(id, look=None, **over):
    """Registers a maker for Category_Line; it gets the Part to fill."""
    def wrap(fn):
        def make():
            key = look or (id if id in PAINT else id.split("_")[1])
            r = Part(id, dict(PAINT.get(key, PAINT.get(LINES.get(id, ""), PAINT["Mk1"])), **over))
            fn(r)
            return r
        PARTS[id] = make
        return fn
    return wrap


LINES = {"Skeleton_Ivy": "Overgrowth", "Wiring_Ivy": "Overgrowth", "Neuroptics_Toaster": "Malfunction", "Systems_WindUp": "Malfunction"}


def load():
    from . import frame, skeletons, systems, neuroptics, wiring, shells, extras  # noqa: F401
    return PARTS
