"""
IRONCLASH sounds and music, made from nothing but maths (no samples, no third-party audio).

Run:  blender --background --python tools/audio/make_sounds.py
      (Blender is only used for its Python with numpy and its audio file writer.)

Writes  assets/audio/{ui,world,combat}.ogg          many short sounds each, one after another
        assets/audio/{music_hub,music_fight}.ogg    seamless loops
        src/ReplicatedStorage/Config/SoundRegions.luau   where each sound starts and ends

Upload the five files to Roblox, then put their asset ids in Config/Sounds.luau (Sheets).
Each sound is built for one moment of the game: bench tools and relays for the interface, plate steel,
servos and hydraulics for the robots, an arc welder for the stations.
"""

import os
import numpy as np
import aud

SR = 44100
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "audio")
rng = np.random.default_rng(2026)

# ---------------------------------------------------------------- building blocks


def t_(sec):
    return np.arange(int(sec * SR)) / SR


def noise(sec):
    return rng.standard_normal(int(sec * SR))


def band(x, lo=None, hi=None, slope=0.35):
    """Smooth band-pass in the frequency domain."""
    n = len(x)
    f = np.fft.rfftfreq(n, 1 / SR)
    g = np.ones_like(f)
    lf = np.log2(np.maximum(f, 1))
    if lo:
        g *= 1 / (1 + np.exp(-(lf - np.log2(lo)) / (slope * 0.4)))
    if hi:
        g *= 1 / (1 + np.exp((lf - np.log2(hi)) / (slope * 0.4)))
    return np.fft.irfft(np.fft.rfft(x) * g, n)


def env(sec, attack=0.002, decay=0.2, curve=1.0):
    t = t_(sec)
    a = np.clip(t / max(attack, 1e-5), 0, 1)
    return a * np.exp(-np.maximum(t - attack, 0) / decay) ** curve


def sweep(f0, f1, sec, curve=1.0):
    """Sine gliding from f0 to f1."""
    u = np.linspace(0, 1, int(sec * SR)) ** curve
    f = f0 * (f1 / f0) ** u
    return np.sin(2 * np.pi * np.cumsum(f) / SR)


def saw(f, sec, detune=0.0):
    p = np.cumsum(np.full(int(sec * SR), f * (1 + detune))) / SR + rng.random()
    return 2 * (p % 1) - 1


METAL = [1.0, 2.756, 5.404, 8.933, 13.34, 18.64]  # a free steel bar
PLATE = [1.0, 1.52, 2.03, 2.71, 3.46, 4.18, 5.32, 6.51]  # sheet steel: crowded and rough
BELL = [0.5, 1.0, 1.183, 1.506, 2.0, 2.514, 3.011, 4.17]


def modal(f, sec, decay, ratios=METAL, bright=0.6, spread=0.004):
    t = t_(sec)
    out = np.zeros_like(t)
    for i, r in enumerate(ratios):
        fr = f * r * (1 + rng.uniform(-spread, spread))
        if fr > 17000:
            continue
        out += bright**i * np.exp(-t / (decay / (1 + i * 0.45))) * np.sin(2 * np.pi * fr * t + rng.uniform(0, 6.28))
    return out * np.clip(t / 0.0008, 0, 1)


def mix(*layers):
    """Layers are (signal, gain[, delay seconds])."""
    n = max(len(l[0]) + int((l[2] if len(l) > 2 else 0) * SR) for l in layers)
    out = np.zeros(n)
    for l in layers:
        d = int((l[2] if len(l) > 2 else 0) * SR)
        out[d : d + len(l[0])] += l[0] * l[1]
    return out


def room(x, wet=0.18, size=0.35, dark=4500):
    """A short, dark hall: convolution with decaying noise."""
    ir = band(noise(size * 2.2), 180, dark) * np.exp(-t_(size * 2.2) / (size / 2.4))
    ir /= np.sqrt(np.sum(ir**2))
    n = len(x) + len(ir)
    y = np.fft.irfft(np.fft.rfft(x, n) * np.fft.rfft(ir, n), n)
    return np.pad(x, (0, len(ir))) + wet * y


def drive(x, k=1.5):
    return np.tanh(x * k) / np.tanh(k)


def finish(x, peak=0.8, fade=0.02):
    x = np.asarray(x, float)
    x = x - np.mean(x)
    x = x / (np.max(np.abs(x)) + 1e-9) * peak
    # Cut the silent tail, then fade the last bit so nothing clicks.
    loud = np.nonzero(np.abs(x) > 0.004)[0]
    x = x[: loud[-1] + 1].copy() if len(loud) else x
    n = min(int(fade * SR), len(x) // 2)
    x[-n:] *= np.linspace(1, 0, n)
    m = min(24, len(x))
    x[:m] *= np.linspace(0, 1, m)
    return x


def servo(f0, f1, sec, grit=0.35):
    """An electric joint: whining gear tone with a buzz that follows the speed."""
    n = int(sec * SR)
    u = np.linspace(0, 1, n)
    f = f0 + (f1 - f0) * np.sin(u * np.pi) ** 0.7
    ph = 2 * np.pi * np.cumsum(f) / SR
    tone = np.sin(ph) + 0.5 * np.sin(2.01 * ph) + 0.3 * np.sin(5.03 * ph)
    return (tone + grit * band(noise(sec), 1500, 7000)) * np.sin(u * np.pi) ** 0.6


def arc(sec, rate=95, tone=100):
    """Electric arc: mains buzz chopping bright noise, with random crackle."""
    n = int(sec * SR)
    t = np.arange(n) / SR
    chop = np.abs(np.sin(2 * np.pi * tone * t)) ** 3
    x = band(noise(sec), 900, 9000) * (0.35 + chop)
    crack = np.zeros(n)
    for k in rng.integers(0, max(n - 900, 1), int(rate * sec)):
        m = rng.integers(60, 700)
        crack[k : k + m] += rng.standard_normal(m) * np.exp(-np.arange(m) / (m / 5)) * rng.uniform(0.4, 1.6)
    buzz = np.sign(np.sin(2 * np.pi * tone * t)) * 0.25 + np.sin(2 * np.pi * tone * 2 * t) * 0.3
    return x * 0.5 + band(crack, 1200, 11000) * 0.7 + band(buzz, 80, 1800) * 0.35


def thud(f=70, sec=0.3, decay=0.08):
    t = t_(sec)
    return np.sin(2 * np.pi * (f * t + f * 0.09 * (1 - np.exp(-t * 28)))) * env(sec, 0.001, decay)


def hiss(sec, lo=2500, hi=11000, decay=0.12):
    return band(noise(sec), lo, hi) * env(sec, 0.004, decay)


SHEETS = {"Ui": [], "World": [], "Combat": []}
GAIN = {}


def add(sheet, name, x, peak=0.8, loop=False):
    if loop:  # crossfade the end into the start, no trimming
        n = int(0.25 * SR)
        x = np.asarray(x, float)
        head, tail = x[:n].copy(), x[-n:].copy()
        x = x[:-n]
        w = np.linspace(0, 1, n)
        x[:n] = head * np.sqrt(w) + tail * np.sqrt(1 - w)
        x = x / np.max(np.abs(x)) * peak
    else:
        x = finish(x, peak)
    SHEETS[sheet].append((name, x))


# ---------------------------------------------------------------- interface: bench tools and relays


def ui_sounds():
    def relay(f, body=0.5):
        return mix((modal(f, 0.09, 0.012, METAL, 0.5), 0.8), (hiss(0.03, 3000, 9000, 0.004), 0.5), (thud(190, 0.06, 0.014), body))

    add("Ui", "Hover", mix((modal(2300, 0.05, 0.008), 0.5), (hiss(0.02, 5000, 12000, 0.003), 0.3)), 0.22)
    add("Ui", "Click", relay(1450), 0.55)
    add("Ui", "Tab", mix((relay(1750, 0.3), 1), (relay(2150, 0.2), 0.6, 0.035)), 0.45)
    add("Ui", "ToggleOn", mix((relay(1100), 1), (modal(1650, 0.16, 0.05), 0.5, 0.05)), 0.5)
    add("Ui", "ToggleOff", mix((relay(1300), 1), (modal(820, 0.16, 0.045), 0.6, 0.05)), 0.5)
    add("Ui", "Confirm", room(mix((relay(1200), 0.8), (modal(660, 0.4, 0.13), 0.5, 0.03), (modal(990, 0.5, 0.16), 0.55, 0.1)), 0.15), 0.6)
    add("Ui", "Cancel", mix((relay(900), 0.8), (sweep(520, 300, 0.13) * env(0.13, 0.004, 0.06), 0.4)), 0.45)
    add("Ui", "Error", mix(*[(band(saw(118, 0.1) + saw(121, 0.1), 90, 1500) * env(0.1, 0.004, 0.07), 0.8, d) for d in (0, 0.13)], (relay(500), 0.5)), 0.5)
    # A steel shutter slides open / shut.
    add("Ui", "Open", room(mix((band(noise(0.26), 500, 4200) * np.sin(np.linspace(0, np.pi, int(0.26 * SR))) ** 2, 0.5), (servo(240, 520, 0.24, 0.1), 0.18), (relay(980), 0.8, 0.2)), 0.12), 0.5)
    add("Ui", "Close", room(mix((band(noise(0.18), 400, 3200) * np.linspace(1, 0, int(0.18 * SR)) ** 1.2, 0.45), (servo(420, 220, 0.16, 0.1), 0.15), (relay(700, 0.9), 0.9, 0.13)), 0.12), 0.5)
    # Money: a handful of nuts and washers.
    coins = [(modal(rng.uniform(2300, 4300), 0.3, rng.uniform(0.03, 0.07)), rng.uniform(0.4, 0.9), d) for d in (0, 0.045, 0.08, 0.14, 0.19)]
    add("Ui", "Coins", room(mix(*coins), 0.12), 0.5)
    add("Ui", "Sell", room(mix(*coins, (modal(880, 0.5, 0.18), 0.5, 0.22), (modal(1320, 0.5, 0.2), 0.45, 0.29)), 0.15), 0.55)
    # Salvage: a press comes down and crushes the plate.
    crush = band(noise(0.45), 300, 5000) * env(0.45, 0.01, 0.14) * (0.5 + 0.5 * np.abs(np.sin(2 * np.pi * 23 * t_(0.45))))
    add("Ui", "Salvage", room(drive(mix((thud(62, 0.5, 0.12), 1.1), (crush, 0.7), (modal(310, 0.6, 0.11, PLATE, 0.8), 0.5, 0.02)), 1.6), 0.15), 0.7)
    # A part clicks home: slide, latch, motor wakes.
    add("Ui", "Equip", room(mix((servo(180, 360, 0.16), 0.25), (modal(720, 0.35, 0.07, PLATE), 0.6, 0.15), (thud(120, 0.2, 0.05), 0.8, 0.15), (relay(1500), 0.7, 0.23)), 0.14), 0.65)
    add("Ui", "Unequip", room(mix((relay(1200), 0.7), (modal(540, 0.3, 0.06, PLATE), 0.5, 0.03), (servo(330, 170, 0.18), 0.22, 0.05)), 0.12), 0.55)
    # Upgrade: three ratchet teeth, then a bright rising ring.
    up = [(relay(1000 + i * 180), 0.8, i * 0.07) for i in range(3)]
    add("Ui", "Upgrade", room(mix(*up, *[(modal(f, 0.9, 0.3, METAL, 0.35), 0.45, 0.24 + i * 0.075) for i, f in enumerate((523, 659, 784, 1047))]), 0.22, 0.5), 0.7)
    # Repair: two hammer taps and a weld.
    tap = mix((modal(980, 0.25, 0.06), 0.8), (thud(150, 0.12, 0.03), 0.7))
    add("Ui", "Repair", room(mix((tap, 0.9), (tap, 0.7, 0.13), (arc(0.32) * env(0.32, 0.01, 0.2), 0.35, 0.27), (modal(880, 0.6, 0.2), 0.35, 0.55)), 0.15), 0.65)
    add("Ui", "Lock", mix((relay(700, 1), 1), (relay(1500, 0.4), 0.8, 0.07)), 0.5)
    # Announcement: two far-off factory horns.
    horn = lambda f, s: band(sum(saw(f, s, d) for d in (-0.004, 0, 0.005)), 100, 1700) * np.clip(np.minimum(t_(s) / 0.05, (s - t_(s)) / 0.2), 0, 1)
    add("Ui", "Announce", room(mix((horn(174.6, 0.5), 0.5), (horn(261.6, 0.8), 0.5, 0.26), (modal(1047, 0.9, 0.3), 0.2, 0.26)), 0.35, 0.8), 0.55)
    add("Ui", "Gift", room(mix((band(noise(0.22), 2500, 9000) * env(0.22, 0.03, 0.06), 0.35), *[(modal(f, 1.0, 0.35, BELL, 0.45), 0.4, 0.15 + i * 0.08) for i, f in enumerate((784, 988, 1175, 1568))]), 0.3, 0.7), 0.6)
    # Capsule: rattles, then one reveal per rarity tier. Each tier adds something; none pretends to be higher.
    rattle = [(mix((modal(rng.uniform(500, 1100), 0.12, 0.025, PLATE), 0.7), (thud(140, 0.08, 0.02), 0.5)), rng.uniform(0.4, 1), d) for d in np.cumsum(rng.uniform(0.045, 0.075, 7))]
    add("Ui", "CapsuleShake", mix(*rattle), 0.5)
    pop = mix((thud(95, 0.3, 0.07), 1), (hiss(0.4, 1800, 9000, 0.09), 0.55), (relay(900, 1), 0.7))
    chords = {1: (392,), 2: (392, 523), 3: (440, 554, 659), 4: (466, 587, 698, 932), 5: (523, 659, 784, 1047, 1319)}
    for tier, notes in chords.items():
        layers = [(pop, 0.9)] + [(modal(f, 1.1 + tier * 0.25, 0.25 + tier * 0.09, METAL, 0.4), 0.42, 0.07 + i * 0.07) for i, f in enumerate(notes)]
        if tier >= 4:
            layers.append((band(noise(1.6), 3500, 12000) * env(1.6, 0.35, 0.4), 0.12, 0.05))
            layers.append((thud(46, 1.0, 0.3), 0.9))
        if tier == 5:
            layers.append((sum(horn(f, 1.5) for f in (131, 196, 262)), 0.22, 0.12))
        add("Ui", "Reveal%d" % tier, room(mix(*layers), 0.2 + tier * 0.03, 0.4 + tier * 0.12), 0.6 + tier * 0.05)
    add("Ui", "BatchTick", mix((pop, 0.5), (modal(1175, 0.25, 0.07), 0.5, 0.02)), 0.4)


# ---------------------------------------------------------------- world: welding, drones, wind


def world_sounds():
    add("World", "WeldLoop", arc(3.2, 70), 0.5, loop=True)
    for i, f in enumerate((1.0, 1.15, 0.88)):
        burst = arc(0.24, 160, 120 * f) * env(0.24, 0.002, 0.09)
        add("World", "WeldTap%d" % (i + 1), room(mix((burst, 0.8), (modal(1300 * f, 0.18, 0.04), 0.25), (thud(130 * f, 0.1, 0.025), 0.5)), 0.08), 0.6)
    add("World", "WeldCrit", room(mix((arc(0.5, 260, 140) * env(0.5, 0.002, 0.18), 0.8), (modal(1568, 0.8, 0.25, METAL, 0.4), 0.4, 0.03), (modal(2093, 0.8, 0.25, METAL, 0.35), 0.35, 0.1), (thud(80, 0.3, 0.08), 0.8)), 0.2), 0.75)
    add("World", "ScrapDrop", room(mix(*[(modal(rng.uniform(600, 1600), 0.3, rng.uniform(0.03, 0.08), PLATE), rng.uniform(0.4, 0.9), d) for d in (0, 0.05, 0.12, 0.2, 0.24)]), 0.14), 0.45)
    add("World", "GearOn", room(mix((modal(480, 0.25, 0.05, PLATE), 0.6), (thud(170, 0.12, 0.03), 0.7), (modal(1900, 0.1, 0.02), 0.3, 0.05)), 0.1), 0.45)
    # Building starts: drill, ratchet. Building done: hoist, clank, chord.
    drill = servo(210, 260, 0.7, 0.8) * (0.7 + 0.3 * np.sign(np.sin(2 * np.pi * 31 * t_(0.7))))
    add("World", "BuildStart", room(mix((drill, 0.35), (modal(700, 0.3, 0.06, PLATE), 0.7, 0.68), (thud(100, 0.25, 0.06), 0.9, 0.68)), 0.16), 0.6)
    done = [(modal(f, 1.4, 0.45, METAL, 0.4), 0.4, 0.28 + i * 0.09) for i, f in enumerate((440, 554, 659, 880))]
    add("World", "BuildDone", room(mix((servo(150, 380, 0.3), 0.25), (thud(58, 0.6, 0.16), 1, 0.25), (modal(360, 0.7, 0.15, PLATE, 0.75), 0.5, 0.25), *done), 0.3, 0.7), 0.75)
    n = int(3.0 * SR)
    t = np.arange(n) / SR
    rotor = sum(a * np.sin(2 * np.pi * f * t + 0.6 * np.sin(2 * np.pi * w * t)) for f, a, w in ((178, 1, 1), (183, 0.8, 4 / 3), (356, 0.5, 2), (534, 0.25, 5 / 3)))
    add("World", "DroneLoop", rotor * 0.4 + band(noise(3.0), 700, 4000) * 0.25, 0.4, loop=True)
    gust = band(noise(6.0), 160, 900) * (0.55 + 0.45 * np.sin(2 * np.pi * np.arange(int(6 * SR)) / SR / 6 * 2 - 1)) + band(noise(6.0), 900, 2600) * 0.12
    add("World", "WindLoop", gust, 0.4, loop=True)
    add("World", "StatueSwing", band(noise(0.3), 250, 1800) * np.sin(np.linspace(0, np.pi, int(0.3 * SR))) ** 3 + 0.12 * servo(140, 300, 0.3), 0.35)


# ---------------------------------------------------------------- fights: steel, servos, hydraulics


def combat_sounds():
    def crowd(sec, vowel, swell, rough=1.0, voices=46, pitch=1.0):
        """Many buzzy voices through vowel resonances; reads as people, not hiss."""
        n = int(sec * SR)
        tt = np.arange(n) / SR
        out = np.zeros(n)
        for _ in range(voices):
            f = rng.uniform(105, 330) * pitch
            glide = 1 + 0.12 * np.sin(2 * np.pi * rng.uniform(0.2, 0.9) * tt + rng.uniform(0, 6.3)) + 0.02 * np.sin(2 * np.pi * rng.uniform(4, 7) * tt)
            ph = np.cumsum(f * glide) / SR + rng.random()
            start = rng.uniform(0, 0.25) * sec
            life = np.clip((tt - start) / 0.12, 0, 1) * np.clip((sec - tt) / (0.35 * sec), 0, 1)
            out += (2 * (ph % 1) - 1) * life * rng.uniform(0.4, 1)
        air = noise(sec) * rough * 3
        shaped = sum(g * band(out + air, f * 0.82, f * 1.22, 0.3) for f, g in vowel)
        return shaped * swell(np.linspace(0, 1, n))

    AH = ((730, 1), (1090, 0.6), (2440, 0.25))
    OH = ((500, 1), (850, 0.6), (2300, 0.12))
    rise = lambda u: np.minimum(u / 0.18, 1) * np.minimum((1 - u) / 0.55, 1) ** 1.3
    wave = lambda u: np.sin(u * np.pi) ** 1.4

    # Ring bell: struck three times, real bell partials.
    strike = lambda g: mix((modal(520, 1.9, 0.75, BELL, 0.72, 0.001), g), (modal(2900, 0.08, 0.01), 0.3 * g))
    add("Combat", "Bell", room(mix((strike(1), 1), (strike(0.9), 1, 0.27), (strike(1), 1, 0.54)), 0.2, 0.6), 0.7)
    add("Combat", "RoundEnd", room(mix((strike(1), 1), (strike(1), 1, 0.42)), 0.2, 0.6), 0.65)

    # Swings: air pushed aside, with the joint motor inside.
    for i, (lo, hi, sec) in enumerate(((500, 3200, 0.17), (420, 2700, 0.19), (600, 3800, 0.15))):
        u = np.linspace(0, 1, int(sec * SR))
        add("Combat", "Swing%d" % (i + 1), band(noise(sec), lo, hi) * np.sin(u * np.pi) ** 3 * 0.6 + servo(260 + 40 * i, 620, sec) * 0.1, 0.35)
    u = np.linspace(0, 1, int(0.4 * SR))
    add("Combat", "SwingHeavy", band(noise(0.4), 160, 1500) * np.sin(u**1.6 * np.pi) ** 2 * 0.8 + servo(110, 330, 0.4) * 0.2, 0.5)
    add("Combat", "SwingTitan", mix((servo(60, 240, 0.55, 0.6), 0.45), (band(noise(0.55), 90, 1100) * np.linspace(0, 1, int(0.55 * SR)) ** 3, 0.9)), 0.6)

    # Jabs: quick, thin plate. Crosses: thicker. Heavies: the whole chassis. Four takes of the common ones.
    for i in range(4):
        f = (430, 480, 395, 520)[i]
        add("Combat", "Jab%d" % (i + 1), room(drive(mix((modal(f, 0.28, 0.045, PLATE, 0.78), 0.7), (thud(135 + 9 * i, 0.16, 0.035), 1), (hiss(0.07, 1800, 9000, 0.012), 0.6)), 1.4), 0.1, 0.2), 0.6)
    for i in range(3):
        f = (300, 335, 270)[i]
        add("Combat", "Cross%d" % (i + 1), room(drive(mix((modal(f, 0.45, 0.085, PLATE, 0.82), 0.7), (thud(96 + 6 * i, 0.25, 0.06), 1.2), (hiss(0.1, 1400, 8000, 0.018), 0.6), (modal(2100 + 170 * i, 0.12, 0.02), 0.25, 0.012)), 1.7), 0.13, 0.28), 0.72)
    for i in range(3):
        f = (182, 205, 164)[i]
        debris = [(modal(rng.uniform(1400, 3400), 0.2, 0.03), rng.uniform(0.08, 0.2), rng.uniform(0.09, 0.4)) for _ in range(5)]
        add("Combat", "Heavy%d" % (i + 1), room(drive(mix((modal(f, 0.9, 0.17, PLATE, 0.86), 0.75), (thud(58 + 4 * i, 0.5, 0.13), 1.5), (hiss(0.22, 700, 7000, 0.05), 0.7), *debris), 2.2), 0.18, 0.4), 0.88)
    # Critical: a hard, tuned ring on top of the hit.
    add("Combat", "Crit", room(mix((modal(1245, 0.9, 0.26, METAL, 0.55), 0.7), (modal(1865, 0.7, 0.2, METAL, 0.5), 0.45, 0.015), (hiss(0.18, 4000, 13000, 0.04), 0.5), (thud(75, 0.25, 0.07), 0.7)), 0.22), 0.6)
    add("Combat", "TitanHit", room(drive(mix((thud(38, 1.3, 0.38), 1.7), (modal(120, 1.5, 0.32, PLATE, 0.88), 0.7), (hiss(0.6, 200, 5000, 0.14), 0.9), (sweep(240, 45, 0.5) * env(0.5, 0.002, 0.2), 0.7)), 2.6), 0.28, 0.8), 0.98)
    add("Combat", "InfernoHit", room(mix((thud(66, 0.5, 0.13), 1.2), (band(noise(0.9), 180, 2600) * env(0.9, 0.05, 0.24) * (0.7 + 0.3 * band(noise(0.9), None, 26) / 0.06), 0.8), (modal(230, 0.5, 0.1, PLATE, 0.8), 0.45)), 0.18), 0.85)
    # Dodge: a pneumatic side-step. Block: forearm plates meeting, dead and tight.
    for i in range(2):
        add("Combat", "Dodge%d" % (i + 1), mix((hiss(0.24, 1500 + 300 * i, 7500, 0.07), 0.6), (servo(320, 760 + 90 * i, 0.2), 0.2), (thud(110, 0.1, 0.025), 0.4, 0.15)), 0.5)
        add("Combat", "Block%d" % (i + 1), room(drive(mix((modal(620 + 70 * i, 0.22, 0.032, PLATE, 0.8), 0.8), (modal(933 + 60 * i, 0.3, 0.06, METAL, 0.5), 0.45), (thud(150, 0.12, 0.03), 0.9)), 1.6), 0.1, 0.2), 0.62)
    add("Combat", "Stagger", room(mix((modal(150, 1.0, 0.24, PLATE, 0.8) * (1 + 0.5 * np.sin(2 * np.pi * 9 * t_(1.0))), 0.6), (servo(300, 120, 0.6, 0.7), 0.22, 0.05), (thud(80, 0.15, 0.04), 0.7, 0.3), (thud(74, 0.15, 0.04), 0.7, 0.52)), 0.18), 0.6)
    for i in range(3):
        add("Combat", "Step%d" % (i + 1), room(mix((thud(84 + 8 * i, 0.2, 0.045), 1), (modal(260 + 30 * i, 0.2, 0.04, PLATE), 0.4), (servo(170, 290, 0.14), 0.12)), 0.12), 0.45)
    # Knock-out: impact, a falling chassis, then the power dying.
    down = sweep(330, 28, 1.5, 0.7) * env(1.5, 0.02, 0.7) * (0.75 + 0.25 * np.sign(np.sin(2 * np.pi * np.linspace(22, 5, int(1.5 * SR)) * t_(1.5))))
    fall = mix((thud(48, 0.7, 0.2), 1.6), (modal(140, 1.2, 0.3, PLATE, 0.88), 0.8), (hiss(0.3, 500, 6000, 0.07), 0.7))
    add("Combat", "KO", room(drive(mix((fall, 1), (fall, 0.6, 0.62), (down, 0.4, 0.2), *[(modal(rng.uniform(900, 2600), 0.3, 0.05), 0.16, d) for d in (0.72, 0.8, 0.93, 1.1)]), 2), 0.28, 0.8), 0.98)

    # Abilities, one voice each.
    s = 0.9
    add("Combat", "Overdrive", room(mix((servo(120, 900, s, 0.3), 0.35), (band(saw(55, s) + saw(82.5, s), 60, 1600) * np.linspace(0.1, 1, int(s * SR)) ** 1.5, 0.5), (modal(880, 0.5, 0.15), 0.5, 0.75)), 0.2), 0.7)
    add("Combat", "ReinforcedGuard", room(mix(*[(mix((modal(f, 0.4, 0.08, PLATE, 0.8), 0.8), (thud(110, 0.15, 0.04), 1)), 0.9, d) for f, d in ((420, 0), (350, 0.12), (280, 0.24))], (modal(560, 1.0, 0.35, METAL, 0.3), 0.35, 0.26)), 0.2), 0.72)
    beat = mix((thud(62, 0.2, 0.06), 1), (thud(56, 0.22, 0.07), 0.8, 0.14))
    add("Combat", "AdrenalineSurge", room(mix((beat, 1.1), (beat, 1.2, 0.36), (hiss(0.6, 900, 6000, 0.2), 0.3, 0.4), (sweep(300, 900, 0.4) * env(0.4, 0.2, 0.12), 0.3, 0.42)), 0.18), 0.75)
    add("Combat", "CriticalProtocol", room(mix(*[(sweep(f, f, 0.06) * env(0.06, 0.003, 0.04), 0.5, i * 0.075) for i, f in enumerate((988, 988, 1319, 1976))], (servo(500, 1300, 0.3, 0.1), 0.12), (modal(1976, 0.6, 0.18), 0.3, 0.24)), 0.2), 0.55)
    zap = arc(0.7, 420, 60) * env(0.7, 0.003, 0.18)
    add("Combat", "EmpBurst", room(mix((sweep(2400, 60, 0.5, 0.6) * env(0.5, 0.004, 0.2), 0.7), (zap, 0.7), (thud(44, 0.8, 0.22), 1.3)), 0.3, 0.7), 0.85)
    add("Combat", "TitanCharge", room(mix((servo(45, 180, 0.8, 0.5), 0.5), (sweep(60, 160, 0.8) * np.linspace(0, 1, int(0.8 * SR)) ** 2, 0.9), (modal(220, 0.5, 0.1, PLATE), 0.6, 0.76)), 0.2), 0.78)
    flame = band(noise(1.0), 140, 2200) * env(1.0, 0.09, 0.32)
    add("Combat", "InfernoDrive", room(mix((modal(1700, 0.06, 0.01), 0.6), (flame, 0.9, 0.05), (sweep(70, 120, 0.8) * env(0.8, 0.1, 0.3), 0.6, 0.05)), 0.2), 0.75)
    add("Combat", "AbilityGeneric", room(mix((servo(200, 640, 0.4), 0.35), (modal(740, 0.7, 0.2), 0.5, 0.28), (thud(90, 0.2, 0.05), 0.7, 0.28)), 0.2), 0.65)
    add("Combat", "Burn", band(noise(0.5), 300, 3800) * env(0.5, 0.05, 0.14), 0.35)

    # Boss and mechanic moments.
    growl = band(saw(41, 1.4) + saw(43.3, 1.4) + saw(61.7, 1.4), 40, 900) * (0.6 + 0.4 * np.sin(2 * np.pi * 27 * t_(1.4)))
    add("Combat", "Enrage", room(drive(mix((growl * np.sin(np.linspace(0, np.pi, len(growl))) ** 0.7, 0.9), (sweep(180, 90, 1.2) * env(1.2, 0.1, 0.5), 0.5), (servo(90, 300, 1.1, 0.8), 0.25)), 2.4), 0.25, 0.7), 0.85)
    add("Combat", "ArmorUp", room(mix(*[(modal(f, 0.6, 0.14, PLATE, 0.82), 0.7, i * 0.09) for i, f in enumerate((240, 300, 360, 450))], (thud(70, 0.4, 0.1), 1.2, 0.27)), 0.22), 0.75)
    shards = [(modal(rng.uniform(900, 3600), 0.4, rng.uniform(0.03, 0.09), PLATE), rng.uniform(0.2, 0.5), rng.uniform(0.02, 0.6)) for _ in range(13)]
    add("Combat", "ArmorBreak", room(drive(mix((thud(66, 0.4, 0.11), 1.2), (hiss(0.3, 1000, 9000, 0.07), 0.7), *shards), 1.6), 0.22), 0.85)
    add("Combat", "SecondWind", room(mix((servo(50, 420, 0.8, 0.4), 0.35), *[(modal(f, 0.9, 0.3, METAL, 0.35), 0.4, 0.35 + i * 0.1) for i, f in enumerate((392, 494, 587))], (beat, 0.9, 0.3)), 0.25), 0.72)
    add("Combat", "Overcharged", room(mix((arc(0.8, 300, 90) * np.linspace(0.2, 1, int(0.8 * SR)), 0.5), (sweep(110, 880, 0.8) * np.linspace(0, 1, int(0.8 * SR)), 0.35), (thud(60, 0.4, 0.1), 1, 0.76)), 0.22), 0.72)

    # Crowd.
    add("Combat", "CrowdCheer", room(crowd(2.6, AH, rise, 0.9), 0.35, 0.9), 0.6)
    add("Combat", "CrowdRoar", room(crowd(3.2, AH, rise, 1.4, 60, 1.12), 0.4, 1.0), 0.75)
    add("Combat", "CrowdOoh", room(crowd(1.5, OH, wave, 0.35, 40, 0.95), 0.35, 0.8), 0.5)
    add("Combat", "CrowdGasp", room(crowd(0.8, AH, lambda u: np.minimum(u / 0.35, 1) * np.minimum((1 - u) / 0.3, 1), 2.6, 24, 1.2), 0.3, 0.7), 0.42)

    # Result stings, in the fight music's key (D minor / D major).
    brass = lambda f, sec: band(sum(saw(f, sec, d) for d in (-0.005, 0.001, 0.006)), 90, 2600) * np.clip(np.minimum(t_(sec) / 0.03, (sec - t_(sec)) / 0.25), 0, 1)
    win = [(brass(f, 0.26), 0.35, d) for f, d in ((293.7, 0), (293.7, 0.17), (370, 0.34), (440, 0.51))] + [(brass(f, 1.5), 0.3, 0.72) for f in (293.7, 370, 440, 587.3)]
    add("Combat", "Victory", room(mix(*win, (thud(73, 0.6, 0.18), 1.1, 0.72), (modal(1175, 1.4, 0.5), 0.3, 0.72)), 0.3, 0.8), 0.78)
    lose = [(brass(f, 0.5), 0.3, d) for f, d in ((220, 0), (207.7, 0.34))] + [(brass(f, 1.5), 0.3, 0.7) for f in (146.8, 174.6, 220)]
    add("Combat", "Defeat", room(mix(*lose, (sweep(180, 40, 1.4) * env(1.4, 0.05, 0.6), 0.4, 0.7)), 0.3, 0.8), 0.65)


# ---------------------------------------------------------------- music


def hz(m):
    return 440 * 2 ** ((m - 69) / 12)


class Loop:
    """A stereo loop: anything that rings past the end wraps round to the start, so the seam is silent."""

    def __init__(self, bpm, bars):
        self.beat = 60 / bpm
        self.n = int(round(self.beat * 4 * bars * SR))
        self.buf = np.zeros((self.n, 2))
        self.send = np.zeros((self.n, 2))

    def put(self, x, beat, gain=1.0, pan=0.0, wet=0.0):
        i = (int(round(beat * self.beat * SR)) + np.arange(len(x))) % self.n
        l, r = gain * np.cos((pan + 1) * np.pi / 4), gain * np.sin((pan + 1) * np.pi / 4)
        np.add.at(self.buf, (i, 0), x * l)
        np.add.at(self.buf, (i, 1), x * r)
        if wet:
            np.add.at(self.send, (i, 0), x * l * wet)
            np.add.at(self.send, (i, 1), x * r * wet)

    def render(self, size=1.8, dark=3800, peak=0.7):
        out = self.buf.copy()
        for ch in range(2):
            ir = band(noise(size * 2), 200, dark) * np.exp(-t_(size * 2) / (size / 2.2))
            ir = ir[: self.n] / np.sqrt(np.sum(ir**2))
            # Circular convolution keeps the loop seamless.
            out[:, ch] += np.fft.irfft(np.fft.rfft(self.send[:, ch]) * np.fft.rfft(ir, self.n), self.n)
        out = np.tanh(out / np.max(np.abs(out)) * 1.15)
        return out / np.max(np.abs(out)) * peak


def pad(m, sec, cut):
    x = sum(saw(hz(m), sec, d) for d in (-0.0045, -0.0015, 0.002, 0.005))
    t = t_(sec)
    return band(x, 90, cut) * np.clip(t / 1.1, 0, 1) * np.clip((sec - t) / 1.6, 0, 1)


def pluck(m, sec=1.6, decay=0.35):
    t = t_(sec)
    f = hz(m)
    return (np.sin(2 * np.pi * f * t + 1.6 * np.exp(-t / 0.09) * np.sin(2 * np.pi * f * 2 * t)) + 0.25 * np.sin(2 * np.pi * f * 3 * t) * np.exp(-t / 0.12)) * env(sec, 0.004, decay)


def music_hub():
    """The workshop after hours in winter: slow warm chords, a soft bell tune, small tools keeping time."""
    L = Loop(74, 24)
    chords = [
        (50, (57, 62, 65, 69)), (46, (58, 62, 65, 70)), (53, (57, 60, 65, 69)), (48, (55, 60, 64, 67)),
        (50, (57, 62, 65, 72)), (46, (58, 62, 65, 69)), (43, (55, 58, 62, 70)), (45, (57, 61, 64, 69)),
    ]
    tune = {
        0: ((0, 74), (1.5, 77), (3, 76), (4, 72), (6, 69)), 1: ((0, 70), (2, 74), (3.5, 77), (5, 74)),
        2: ((0, 72), (1.5, 76), (3, 77), (4.5, 81), (6.5, 79)), 3: ((0, 76), (2, 72), (4, 74), (5.5, 76)),
        4: ((0, 77), (1.5, 81), (3, 79), (4, 77), (6, 74)), 5: ((0, 74), (2, 77), (3.5, 82), (5.5, 81)),
        6: ((0, 79), (1.5, 77), (3, 74), (5, 70)), 7: ((0, 73), (2, 76), (4, 81), (6, 76)),
    }
    for c in range(12):  # two bars per chord
        root, notes = chords[c % 8]
        at = c * 8
        full = 4 <= c < 10
        for i, m in enumerate(notes):
            L.put(pad(m, L.beat * 8 + 1.4, 1500 if full else 1050), at, 0.085, (-0.6, -0.2, 0.25, 0.6)[i], 0.5)
        bass = np.sin(2 * np.pi * hz(root - 12) * t_(L.beat * 3.4)) + 0.35 * np.sin(2 * np.pi * hz(root) * t_(L.beat * 3.4))
        for b in (0, 4):
            L.put(bass * env(L.beat * 3.4, 0.03, 1.1), at + b, 0.32)
        if c % 12 not in (0, 11):
            for b, m in tune[c % 8]:
                L.put(pluck(m), at + b, 0.13, 0.35 * np.sin(b * 1.7), 0.6)
                if full:
                    L.put(pluck(m + 12, 1.2, 0.18), at + b + 0.02, 0.03, -0.4, 0.8)
        # Arpeggio in the fuller middle.
        if full:
            for k in range(16):
                L.put(pluck(notes[(k * 3) % 4] + 12, 0.7, 0.12), at + k * 0.5, 0.045, 0.7 * np.sin(k * 0.9), 0.5)
        # Tools: a soft kick, brushed steel, a small anvil far away.
        if c >= 2:
            for b in (0, 2.5, 4, 6.5):
                L.put(thud(52, 0.35, 0.09), at + b, 0.3)
            for b in np.arange(0, 8, 0.5):
                L.put(hiss(0.08, 5000, 12000, 0.012), at + b + (0.04 if b % 1 else 0), 0.035 if b % 1 else 0.02, 0.3)
            for b in (2, 6):
                L.put(band(noise(0.25), 1200, 6000) * env(0.25, 0.004, 0.05), at + b, 0.06, -0.1, 0.4)
        L.put(modal(1175 if c % 2 else 880, 1.2, 0.3, METAL, 0.3), at + 7, 0.02, -0.7, 0.9)
    return L.render(2.4, 3600, 0.62)


def music_fight():
    """The ring: a driving machine beat in D minor with a hydraulic bass and hammered stabs."""
    L = Loop(138, 32)
    roots = (38, 38, 41, 36, 38, 38, 34, 36)
    kick = drive(thud(47, 0.32, 0.1) + 0.3 * hiss(0.32, 2000, 7000, 0.004), 2)
    clank = mix((modal(410, 0.25, 0.05, PLATE, 0.8), 0.6), (band(noise(0.22), 900, 7000) * env(0.22, 0.001, 0.06), 0.9))
    hat = hiss(0.06, 7000, 14000, 0.012)
    riff = (0, 0, 12, 0, 0, 10, 0, 7, 0, 0, 12, 0, 3, 5, 7, 10)
    for bar in range(32):
        at = bar * 4
        root = roots[bar % 8]
        part = bar // 8
        thin = part == 2 and bar % 8 < 6  # the breakdown
        for b in ((0, 2) if thin else (0, 0.75, 2, 2.75) if bar % 2 else (0, 1.5, 2, 3.5)):
            L.put(kick, at + b, 0.5)
        if not thin:
            for b in (1, 3):
                L.put(clank, at + b, 0.3, 0.05, 0.15)
        for k in range(8):
            L.put(hat, at + k * 0.5, 0.05 if k % 2 else 0.09, 0.35)
        for k, step in enumerate(riff):
            f = hz(root + step - (12 if step >= 12 and thin else 0))
            d = L.beat * 0.24
            x = band(saw(f, d) + 0.6 * saw(f, d, 0.006) + 0.8 * np.sin(2 * np.pi * f / 2 * t_(d)), 45, 380 + 1500 * abs(np.sin((bar * 16 + k) * np.pi / 64)))
            L.put(drive(x * env(d, 0.003, 0.12), 1.6), at + k * 0.25, 0.2 if thin else 0.26)
        if part >= 1 and not thin:
            for b in ((0, 1.5, 3) if bar % 4 != 3 else (0, 0.75, 1.5, 2.25, 3)):
                for m, p in ((root + 24, -0.5), (root + 31, 0), (root + 36, 0.5)):
                    L.put(band(saw(hz(m), 0.22) + saw(hz(m), 0.22, 0.008), 200, 3000) * env(0.22, 0.003, 0.08), at + b, 0.06, p, 0.35)
        if part in (1, 3):
            line = ((0, 74), (1, 77), (1.5, 76), (2.5, 74), (3, 69)) if bar % 2 == 0 else ((0, 72), (1, 74), (2, 77), (3, 81 if part == 3 else 79))
            for b, m in line:
                L.put(band(saw(hz(m), 0.4) + saw(hz(m), 0.4, 0.007), 300, 3400) * env(0.4, 0.008, 0.16), at + b, 0.075, 0.15, 0.4)
        if thin and bar % 2 == 0:
            for i, m in enumerate((root + 24, root + 27, root + 31)):
                L.put(pad(m, L.beat * 8, 1700), at, 0.07, (-0.6, 0, 0.6)[i], 0.6)
        if bar % 8 == 7:  # fill into the next part
            for k in range(8):
                L.put(clank, at + 2 + k * 0.25, 0.1 + 0.025 * k, -0.3 + 0.08 * k, 0.2)
    return L.render(0.9, 5000, 0.7)


# ---------------------------------------------------------------- writing


def write(name, data):
    data = np.asarray(data, np.float32)
    if data.ndim == 1:
        data = data[:, None]
    path = os.path.join(OUT, name + ".ogg")
    snd = aud.Sound.buffer(np.ascontiguousarray(data), SR)
    channels = aud.CHANNELS_STEREO if data.shape[1] == 2 else aud.CHANNELS_MONO
    snd.write(path, SR, channels, aud.FORMAT_FLOAT32, aud.CONTAINER_OGG, aud.CODEC_VORBIS, 160000 if data.shape[1] == 2 else 128000)
    back = aud.Sound.file(path).data()
    print("AUDIO %-12s %6.1fs %5d KB peak %.2f read back %.1fs" % (name, len(data) / SR, os.path.getsize(path) // 1024, np.max(np.abs(data)), len(back) / SR))


def main():
    os.makedirs(OUT, exist_ok=True)
    ui_sounds()
    world_sounds()
    combat_sounds()
    lines = [
        "--!strict",
        "-- SoundRegions",
        "-- GENERATED by tools/audio/make_sounds.py: do not edit by hand.",
        "-- Where each sound is inside its sheet: { Sheet, start second, end second, Loop? }.",
        "",
        "return {",
    ]
    for sheet, items in SHEETS.items():
        gap = np.zeros(int(0.12 * SR))
        parts, at = [gap], len(gap)
        for name, x in items:
            loop = name.endswith("Loop")
            lines.append('\t%s = { Sheet = "%s", Start = %.4f, Stop = %.4f%s },' % (name, sheet, at / SR, (at + len(x)) / SR, ", Loop = true" if loop else ""))
            parts += [x, gap]
            at += len(x) + len(gap)
        write(sheet.lower(), np.concatenate(parts))
        print("AUDIO %s: %d sounds" % (sheet, len(items)))
    lines += ["} :: { [string]: { Sheet: string, Start: number, Stop: number, Loop: boolean? } }", ""]
    with open(os.path.join(ROOT, "src", "ReplicatedStorage", "Config", "SoundRegions.luau"), "w", encoding="utf-8", newline="\r\n") as f:
        f.write("\n".join(lines))
    write("music_hub", music_hub())
    write("music_fight", music_fight())


main()
