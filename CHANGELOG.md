# Changelog

## v0.1.1 — feature update (2026-12-18)

This release brings the public snapshot forward from v0.1.0 to the current playable
build: about **42,000 lines** of x86-64 assembly, a **365,925-byte** (~357 KB)
Windows executable, and 57 static table-size checks. Compared with v0.1.0, the
following player-visible features are new.

**New mobs and items**

- **Sheep and wool**: two sheep join the starting herd. Sheep wander, flee when hit
  and drop wool (block/item id 23), a new placeable, mineable, stackable block with
  its own atlas tile and save/load round-trip.
- **Creeper**: a hostile night-spawned mob that approaches, hisses and lights a
  1.5-second fuse, then explodes; the blast clears nearby non-air/non-water blocks
  and deals up to 8 damage within 4 blocks (armour applies).
- **Skeleton**: a night archer that fires arrows from 12 blocks and closes in from
  14 blocks; arrows hit and damage the player, with armour reductions.
- **Spider**: a fast night melee mob with a lunge attack and bite cooldown.
- **Chicken**: a passive type with its own model and movement, drops nothing;
  chickens also spawn naturally during the day, up to four extra ones.
- The world can now hold up to 16 mobs and starts with 12 (5 pigs, 2 cows, 2 sheep,
  3 zombies). Eight mob types are supported in total.

**Chat commands**

- `/summon <pig|zombie|cow|sheep|creeper|skeleton|spider|chicken>` spawns one mob in
  front of the player and reports `SUMMONED <name>`; bad names, missing arguments and
  a full mob table are rejected without changes.
- `/weather clear|rain|snow` forces the weather; `/weather` rejects anything else
  without changing clocks or flags.
- `/fill <x1> <y1> <z1> <x2> <y2> <z2> <id> [replaceId]` fills a box of up to 512
  blocks; the optional `replaceId` (0 = air only) restricts which existing blocks
  are replaced. All coordinates and ids are strictly validated.
- `/heal` restores health to 20 and resets regeneration; `/clear` empties the hotbar
  and inventory. Both reject extra arguments.
- `/give` now accepts every real item id 1–23 (including wool, tools and armour
  ingredients), remains strict about counts, and rolls back on a full bag.
- `/time` accepts the numeric form and now also names: `day`/`noon` → 0.25,
  `dusk` → 0.50, `night`/`midnight` → 0.75, `dawn` → 0.00. The public numeric
  mapping is retained: 0 = midnight, 50 = noon, 100 = midnight again.
- `/tp` accepts relative coordinates on each axis: `~` (same cell), `~N` and `~-N`,
  based on the player's current floor cell, and can mix them with absolute
  integers. Oversized offsets saturate and clamp to the world.
- `/help` is now a two-line overview covering all commands; invalid input for any
  command reports a specific message and leaves state unchanged.

**Movement, hotbar and inventory quality-of-life**

- **Sprint** with Ctrl+W (1.3× speed) and **sneak** with Shift (0.3× speed, no dry
  jump, edge guard so sneak-walking does not step off a block).
- **Number keys 1–6** select hotbar slots directly; the **mouse wheel** cycles
  non-empty hotbar slots; **middle-click** picks the aimed block into a matching
  hotbar slot.
- **Q** drops one item from the selected slot with a ~40-tick pickup delay;
  **Shift+Q** drops the whole selected stack, leaving the remainder if the drop pool
  is full.
- **Chat history**: Up/Down recalls the last eight submitted inputs and restores the
  draft being typed when returning to the bottom.
- Leather tunics can be repaired with leather; item pickup, hotbar selection and
  drop rules are consistent across keyboard, mouse wheel and middle-click.
- Relative mouse look accumulates movement without a dead zone, recentres at virtual
  desktop edges, and interactive timing uses the high-resolution performance counter
  with `Sleep(0)` instead of a 15.6 ms timer.

**Rendering and world**

- New mob models and animation for sheep, creepers, skeletons, spiders and chickens;
  arrows render in flight and leave hit particles; explosion and damage effects use
  the existing particle pool.
- The procedural texture atlas and item tiles now cover wool and the additional item
  ids; the world remains 80 × 64 × 80 with 16×16 chunk meshing.
- Save files keep the MCASM8 historical magic and remain backward-compatible with
  older layouts; new item/mob fields round-trip through save and load.

**Verification and packaging**

- `selftest playtest` now checks the new mobs, projectiles, commands, movement,
  inventory controls, weather, chat history and relative teleportation; `status=OK`
  gates every probe.
- `tools/check_tables.py` has 57 static checks; the build pipeline still needs only
  NASM, MinGW-w64 `ld` and `kernel32` at link time.
- Four new screenshots (`19-creeper.png`, `20-skeleton.png`, `21-spider.png`,
  `22-chicken.png`) document the new mobs; the gallery has 22 images.
- Public mirror hygiene: local absolute paths were replaced with relative paths,
  window/class/demo text uses the VoxelASM name, LICENSE credits the VoxelASM
  contributors, screenshot notes were made generic, and `tools/README.md`
  records the bundled NASM 2.16.03 checksum.
- Bilingual READMEs were rewritten to describe this feature set instead of the
  v0.1.0 preview.

## v0.1.0 — first public preview (2026-12-15)

The first public snapshot of VoxelASM: a Minecraft 1.7.10-style voxel sandbox written
from scratch in pure x86-64 assembly (NASM) for Windows, with no CRT and no game engine.

**Platform**

- x64 Windows executable, ~177 KB, links against `kernel32` only; Win32, OpenGL 1.1 and
  winsock are resolved at startup with `LoadLibraryA` + `GetProcAddress`.
- Build pipeline: NASM + MinGW-w64 `ld`, with encoding checks, texture-atlas baking,
  generated sound effects and 50 static table-size checks.
- Runs without any Minecraft assets (procedural texture atlas fallback); optional
  Minecraft 1.7.10 textures can be unpacked from the user's own client jar.

**Rendering**

- 16×16 chunk face-culled meshes, 80×64×80 world, sky-light and shadowed faces, fog,
  transparent water and glass, block outline.
- Day/night sky with a blocky sun, moon and stars; drifting cloud layers that turn grey
  and thicker in rain or snow.
- Rain, thunderstorms, lightning and snow, with ground splashes/specks and overcast
  dimming.
- Debris particles for block breaking, mob hits and deaths; floating text toasts.
- HUD: hotbar, hearts, inventory, crafting panel, armour icons, chat scrollback, F3 debug
  overlay; a bitmap font generated into the binary.

**World and gameplay**

- Procedural hills, ponds, beaches and oak trees; 15 block types.
- Digging and placing with tool hardness/durability, mineable checks, item drops and
  pickup.
- 6-slot hotbar plus a 4×4 inventory/crafting panel; 12 recipes in a 3×4 button grid
  (only the stone pick needs a nearby workbench).
- Apples and porkchops heal; natural regeneration, fall damage, death and respawn; armour.
- Pigs, cows and zombies with wandering, hunting, biting, daylight burning, knockback,
  death drops and fleeing when hit; night spawning.
- Binary saves with atomic writes, `.bak` backups and migration from older save formats;
  separate single-player, playtest and server saves.
- TCP multiplayer on port 27777: one peer per server, block/player/chat synchronisation,
  reconnect every 120 frames; mobs are simulated per instance and are not synced.

**Chat and commands**

- `/help`, `/give`, `/tp`, `/time`, `/craft`; numeric arguments are validated over the
  whole line with no side effects on bad input. `/time` uses 0 = midnight, 50 = noon,
  100 = midnight again.

**Verification**

- `selftest playtest`: deterministic 120-frame run with scripted gameplay probes; the
  report goes to `logs\m0.log` and `status=OK` (exit code 0) requires every gated probe
  flag to pass, covering meshes, digging, inventory, crafting, armour, mob AI, saves,
  commands, weather and day/night.
- `grab` photo mode for reproducible, pixel-verified screenshots; it ignores existing
  saves and supports `stock` (demo bag), `nomobs` (hide mobs) and `nohud` (hide the HUD).
  `tools/shots.ps1` regenerates all 18 screenshots.

**Docs**

- Bilingual READMEs (English + 简体中文) with a one-click language switch at the very
  top: two shields.io button badges (English · 简体中文) linking to each README;
  screenshots, architecture notes, NOTICE and license exception documented.
