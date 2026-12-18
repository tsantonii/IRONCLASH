# Getting code from this repo into Roblox Studio

**The key fact:** GitHub and Roblox Studio don't talk to each other. Editing a `.luau` file here changes nothing in Studio, and editing a script in Studio changes nothing here. We have to move code between them ourselves, either by hand (now) or with Rojo (recommended next step).

## Option A: by hand (what we do today)

**Repo → Studio**
1. Find the file's folder, e.g. `src/ServerScriptService/World/WeatherService.luau`.
2. In Studio's Explorer, go to the same place: ServerScriptService → World. Create the folder if it's missing.
3. Insert the matching script type. The file name tells you which:
   - `Name.server.luau` → **Script**
   - `Name.client.luau` → **LocalScript**
   - `Name.luau` → **ModuleScript**
4. Name it exactly like the file, without the extension, and paste in the code.

**Studio → Repo**
If you change code in Studio, paste it back into the matching file before you commit. **The repo is the source of truth.** Code that exists only in Studio is invisible to the team and can be lost.

**What stays in the place file and not in Git:** maps, terrain, built Parts, lighting and uploaded meshes. Back these up by saving the place, and share models as `.rbxm` files in `assets/` when needed.

## Studio places

| Place | Who edits | Purpose |
|---|---|---|
| `IRONCLASH (Main)` | Person 1 publishes | Integrated game built from `main` |
| `IRONCLASH Dev – Person N` | Person N only | Your own sandbox for building and testing |

Make your dev place with File → Save to Roblox As → new place (or copy the main place). Never test unfinished work in the main place.

## Option B: Rojo (recommended, needs team agreement)

Rojo syncs the `src/` folder into Studio live, which removes all of the copy-pasting above. `default.project.json` in the repo root already contains the proposed mapping. **It does nothing until Rojo is installed.**

Setup (each developer, once):
1. Install Rokit from github.com/rojo-rbx/rokit. It's a tool manager for Roblox projects.
2. In the IRONCLASH folder, run `rokit add rojo-rbx/rojo`. This creates `rokit.toml` so everyone uses the same Rojo version. One person commits it.
3. Install the Rojo plugin in Studio (run `rojo plugin install`, or get it from the Creator Store).
4. To work: run `rojo serve` in the IRONCLASH folder, open **your own dev place**, and click Connect in the Rojo plugin.

Rojo rules:
- Connect Rojo only to **your own dev place**. Never connect two people's Rojo servers to the same place.
- While Rojo is connected, edit code in your editor, not in Studio. Rojo overwrites Studio's copy.
- Rojo syncs code (`src/`) only. Maps still live in the place file.
