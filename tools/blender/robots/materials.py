"""
Shared materials: paint slots every robot has, in ready-made tones. Colours are sRGB 0..1, or "#rrggbb".

paint(metal tone, plate=..., plate2=..., edge=..., anything=...) -> slots for kit.Robot. A name on its own is painted
armour; ("metal", colour) bare metal; ("shine", colour) polished. FINISHES are the game's surfaces for a group.
"""
FINISHES = {  # name: used by MeshRobots.luau for the real look; keep the two lists the same
    "Painted", "Brushed", "Matte", "Polished", "Titanium", "Weathered", "Carbon", "Rubber", "Gold", "Stone", "Scratched",
}
METALS = {  # dark (joints, frame), steel, chrome, trim (joint caps)
    "neutral": ((.12, .12, .125), (.28, .28, .29), (.62, .62, .63), (.4, .4, .42)),
    "warm": ((.15, .135, .13), (.3, .27, .25), (.62, .58, .54), (.45, .33, .25)),
    "cold": ((.1, .11, .13), (.24, .27, .31), (.6, .64, .68), (.32, .38, .46)),
    "black": ((.07, .07, .078), (.17, .17, .18), (.5, .5, .52), (.24, .24, .26)),
    "violet": ((.085, .075, .1), (.2, .18, .23), (.56, .53, .6), (.3, .26, .36)),
}
GOLD, TITANIUM, CHROME = ("shine", (.86, .62, .2)), ("shine", (.72, .73, .74)), ("shine", (.8, .8, .82))
BONE, WHITE, BLACK = (.86, .8, .66), (.86, .86, .84), (.1, .098, .1)


def colour(c):
    return tuple(int(c[i:i + 2], 16) / 255 for i in (1, 3, 5)) if isinstance(c, str) else c


def paint(tone="neutral", **slots):
    out = {k: ("metal", c) for k, c in zip(("dark", "steel", "chrome", "trim"), METALS[tone])}
    out.update(glow=("glow", (1, 1, 1)), glow2=("glow2", (1, 1, 1)), glow3=("glow3", (1, 1, 1)), white=("armour", WHITE), black=("armour", BLACK))
    for name, c in slots.items():
        out[name] = (c[0], colour(c[1])) if isinstance(c, tuple) and isinstance(c[0], str) else ("armour", colour(c))
    out.setdefault("plate2", out["plate"])
    out.setdefault("edge", ("armour", tuple(min(1, x * 1.35 + .06) for x in out["plate2"][1])))
    return out
