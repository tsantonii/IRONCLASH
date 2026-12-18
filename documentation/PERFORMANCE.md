# Performance notes (world, UI, weather)

Owner: Person 3. Target: smooth on low-end phones and tablets, not just PCs.

## World

- The whole hub and arena are about **320 parts**, all anchored. There are no unions or meshes yet, so physics cost is zero.
- Lights:
  - Only 4 shadow-casting SpotLights (the arena rig).
  - Every other light is a PointLight with `Shadows = false` and a small range.
- Neon strips have `CastShadow = false` and `CanCollide = false`.
- Decoration props have `CanCollide = false`, so they add nothing to collision.
- Season decorations exist only while their season runs. The set is cloned from ServerStorage, so off-season sets cost nothing.
- Future meshes from Blender follow `BLENDER_PIPELINE.md`:
  - triangle budgets per slot
  - `RenderFidelity = Automatic`
  - collision set to `Box` or `Hull` on decorative parts

## Weather (client)

- One particle emitter, on one invisible part that follows the camera at 10 Hz (not every frame).
- Weather changes tween Lighting, Atmosphere and one ColorCorrection over 4 s. Nothing runs per frame after the tween ends.
- Lightning flashes are short tweens a few seconds apart.
- With **Reduce effects** on, there's no lightning and particle rates are lower.
- The **Weather particles** setting can turn particles off completely.
- Ambience uses one AudioPlayer. Volume follows the setting.

## UI

- Screens are built **lazily** the first time they open, and hidden (not destroyed) when closed.
- Animated rarity gradients share **one** Heartbeat connection and pause when Reduce effects is on.
- Countdown timers update once per second, and only while their screen or chip is visible.
- The reveal effects (rays, particles, shake) scale with the rarity tier. Reduce effects keeps the card and title but drops the rest.
- One UIScale per ScreenGui handles every screen size. There's no per-frame layout code.

## Server

- WorldEventService runs two loops (every 30 s and every 60 s), each wrapped in `pcall`. Each loop does a handful of table operations.
- State goes to clients as a few attributes, and only when something changes. There are no per-player remotes.

## How to check

In a playtest:
- Press **Shift+F5** for frame time.
- Use **Ctrl+F6** (MicroProfiler) to look for spikes when weather changes or a reveal plays.
- Use the **Device Emulator** with a low-end phone profile.

Turn on Reduce effects and check that frame time drops during a Divine/Secret reveal.
