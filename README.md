<a href="README.md"><img src="https://img.shields.io/badge/English-1f6feb?style=for-the-badge" alt="English"></a> <a href="README.zh-CN.md"><img src="https://img.shields.io/badge/%E7%AE%80%E4%BD%93%E4%B8%AD%E6%96%87-e05d44?style=for-the-badge" alt="简体中文"></a>

# VoxelASM

**A Minecraft 1.7.10-style voxel sandbox, rewritten from scratch in pure x86-64 assembly.**

Windows x64 · no CRT · no game engine · one ~357 KB executable.

**v0.1.1** — feature update (2026-12-18) · [Changelog](CHANGELOG.md)

![Daytime over the treetops](docs/screenshots/01-sun-clouds-treetops.png)

## Why this exists

Lately it feels like everyone is rewriting Minecraft in Rust. The author thought Rust
wasn't cool enough, so the obvious next step was to rewrite it in **assembly** — no CRT,
no engine, no third-party libraries, just NASM and the Windows API. It turned out to be
*much* slower than expected, but it is playable now: terrain, digging and building,
crafting, mobs, weather, day/night, saving and multiplayer all run on bare x86-64
assembly.

Rust rewrites are great, by the way. This one is just for fun.

## What's inside

- About **42,000 lines of x86-64 assembly** (including a generated ~1,150-line Win32 /
  OpenGL / winsock import table).
- No C/C++ runtime and no third-party libraries: Win32, OpenGL 1.1 and winsock are all
  resolved at startup with `LoadLibraryA` + `GetProcAddress`; the executable links
  against `kernel32` only.
- World **80 × 64 × 80**, meshed in 16×16 chunks; 1280×720 window (1264×681 client area,
  the size of the screenshots).
- `build\voxelasm.exe` is about **357 KB** (365,925 bytes); assets, logs and saves use
  relative paths, so the repo builds and runs from any directory.
- Everything on screen — terrain meshes, sky, clouds, rain and snow, particles, mobs,
  arrows, HUD and the bitmap font — is generated or drawn by assembly code. Sound
  effects are synthesised at build time by `tools/make_sfx.ps1`.

## Features

### Rendering

- Chunked face-culling meshes (16×16 chunks), sky-light and shadowed faces, fog,
  transparent water and glass, block outline.
- Sky: day/night gradient, a blocky sun, a blocky moon, stars; horizontal cloud layers
  that drift with time and turn grey and thicker in rain or snow.
- Weather: rain streaks, ground splashes, thunderstorms and lightning; snowflakes and
  settled snow specks; overcast dimming with edge fade-in/out.
- Particles: 10 debris cubes per broken block, mob hit/death puffs, arrow hits, with
  gravity, shrinking and per-block colours.
- HUD: hotbar, hearts, inventory and crafting panel, armour icons, chat scrollback,
  floating toasts, F3 debug overlay.

### World and gameplay

- Procedural terrain: hills, ponds, beaches, oak trees; **16 block types** (grass, dirt,
  stone, sand, log, leaves, water, glass, planks, cobblestone, workbench, stone bricks,
  sandstone, mossy cobblestone, chiselled sandstone, wool).
- Digging and placing with tool hardness and durability, mineable checks, item drops and
  pickup. Newly dropped items cannot be picked up for about 40 ticks.
- 6-slot hotbar plus a 4×4 inventory panel; 12 crafting recipes in a 3×4 button grid
  (only the stone pick needs a nearby workbench); leather tunic repair with leather.
- Food and health: apples and porkchops heal, natural regeneration, fall damage, death
  and respawn; armour adds extra hit points.
- **Eight mob types**: pigs, cows, sheep, zombies, creepers, skeletons, spiders and
  chickens. Pigs/cows/sheep wander, flee when hit and drop food or wool; zombies hunt
  and burn in daylight; creepers hiss, fuse for 1.5 s and explode; skeletons shoot
  arrows; spiders lunge and bite; passive chickens roam and also spawn naturally during
  the day. Night spawning is capped at 16 mobs.
- **Movement and inventory quality-of-life**: Ctrl+W sprint (1.3×), Shift sneak (0.3×,
  no dry jump, edge guard), number keys 1–6 select hotbar slots, mouse wheel cycles
  non-empty slots, middle-click picks the aimed block into a matching hotbar slot,
  Q drops one selected item and Shift+Q drops the whole selected stack (partial on a full
  drop pool).
- Saving: binary save with atomic write (temp file → rename), `.bak` backup, and a
  loader that also accepts the older MCASM3–7 layouts. Single-player, playtest and server
  saves are kept separate.

### Multiplayer (experimental)

- TCP on port 27777: `server` waits for **one** peer, `connect [ip]` joins (default
  127.0.0.1, retries every 120 frames).

  ```powershell
  .\build\voxelasm.exe server      # in one window
  .\build\voxelasm.exe connect     # in a second window (same machine)
  ```

- Blocks edited on either side, player positions and chat are synchronised. Each side
  simulates its own mobs, so the herds are not synchronised. There is no authentication;
  the server listens on all interfaces, so use it only on a trusted network.

### Chat and commands

- `T` opens chat, which doubles as the debug console: `/help`, `/give`, `/tp`, `/time`,
  `/craft`, `/summon`, `/weather`, `/fill`, `/heal`, `/clear`.
- Numeric arguments are validated over the whole line (digits, optional spaces, then end
  of line); bad input changes no state. Prefix forms without a space such as `/time50`
  or `/give9 7` are accepted where documented.
- `Up`/`Down` recalls the last 8 submitted inputs, preserving and restoring the draft
  being typed.

| Command | Action |
|---|---|
| `/help` | print the two-line command overview |
| `/give <item 1..23> <count>` | add real blocks, items or tools to the inventory (count 1–384; all-or-nothing on a full bag) |
| `/tp <x> <y> <z>` | teleport to cell centres; each axis accepts a non-negative absolute integer or a relative `~`, `~N`, `~-N`, mixed freely; results clamp to the world |
| `/time <0..100 or name>` | day/night progress: `0` = midnight, `50` = noon, `100` = midnight; names `day`/`noon` → 0.25, `dusk` → 0.50, `night`/`midnight` → 0.75, `dawn` → 0.00 |
| `/craft <n or name>` | craft recipe 0–11 or by output name; no argument prints the recipe list |
| `/summon <mob>` | spawn `pig`/`zombie`/`cow`/`sheep`/`creeper`/`skeleton`/`spider`/`chicken` near the player |
| `/weather <clear/rain/snow>` | force clear, rainy or snowy weather |
| `/fill <x1> <y1> <z1> <x2> <y2> <z2> <id> [replaceId]` | fill up to 512 blocks; optional `replaceId` (0 = only air) limits which existing blocks change |
| `/heal` | restore health to 20 and reset regeneration delay; takes no arguments |
| `/clear` | clear the hotbar and inventory; takes no arguments |

### Movement and controls

| Input | Action |
|---|---|
| `W A S D` | move |
| `Ctrl` + `W` | sprint (1.3×) |
| `Shift` | sneak (0.3×, no dry jump, edge guard) |
| `Space` | jump |
| Mouse | look |
| Left button | dig / attack |
| Right button | place / use |
| Middle button | pick aimed block into hotbar |
| Wheel | cycle non-empty hotbar slots |
| `1`–`6` | select hotbar slot directly |
| `Q` / `Shift+Q` | drop one item / drop the selected stack |
| `E` | inventory and crafting panel |
| `T` | chat; `Up`/`Down` browse recent input |
| `ESC` | pause menu (continue / quit — quitting saves) |
| `M` | mute |
| `F3` | debug overlay |

## Screenshots

Real frames from `grab`, captured at 1264×681 (the client area). The block textures are
from a separately installed Minecraft 1.7.10 client — they are **not** distributed with this
repository; see [NOTICE](NOTICE.md) and the legal notes below.

| | |
|---|---|
| ![Night sky with stars and moon](docs/screenshots/02-night-stars-moon.png) | ![Rain](docs/screenshots/03-rain.png) |
| ![Snow](docs/screenshots/04-snow.png) | ![Clouds in the rain](docs/screenshots/05-clouds-in-rain.png) |
| ![Clouds in the snow](docs/screenshots/06-clouds-in-snow.png) | ![Pond and glass tower](docs/screenshots/07-pond.png) |
| ![Block break particles](docs/screenshots/08-block-break-particles.png) | ![Hit a cow](docs/screenshots/09-hit-cow.png) |
| ![Cow fleeing after a hit](docs/screenshots/10-cow-flees.png) | ![Inventory and crafting panel](docs/screenshots/11-inventory-crafting-panel.png) |
| ![Armour and chat](docs/screenshots/12-armor-chat.png) | ![Eating an apple](docs/screenshots/13-eat-apple.png) |
| ![Crafted leather tunic](docs/screenshots/14-crafted-tunic.png) | ![Craft command reply](docs/screenshots/15-craft-command-reply.png) |
| ![F3 debug overlay](docs/screenshots/16-debug-overlay.png) | ![Recipe list in chat](docs/screenshots/17-recipe-list-chat.png) |
| ![Creeper](docs/screenshots/19-creeper.png) | ![Skeleton](docs/screenshots/20-skeleton.png) |
| ![Spider](docs/screenshots/21-spider.png) | ![Chicken](docs/screenshots/22-chicken.png) |

All 22 screenshots (including the procedural-atlas fallback) are in
[`docs/screenshots/`](docs/screenshots/).

## How to play

You start empty-handed on a generated island. Punch a tree to collect logs, craft them
into planks (`/craft 0` or the crafting panel), craft sticks, place a workbench, then
craft a stone pick and start mining. Night brings zombies and other hostile mobs; build a
shelter before dark. Sheep drop wool when hit. The crafting panel lives behind `E`;
every recipe's output is shown on its button.

## Build

Requirements:

- Windows 10/11 x64
- **Git** on `PATH` (the encoding guard scans tracked files)
- PowerShell 5.1+
- Python 3 on `PATH`
- MinGW-w64: `ld.exe` plus `x86_64-w64-mingw32\lib\libkernel32.a` (set `VOXELASM_MINGW` to
  the install root, i.e. the folder that contains `bin\ld.exe`, or put `ld.exe` on `PATH`)
- NASM 2.16 — bundled at `tools/nasm-2.16.03/nasm.exe`, nothing to install

```powershell
$env:VOXELASM_MINGW = 'C:\mingw64'
.\build.ps1
```

Output: `build\voxelasm.exe` (365,925 bytes).

`build.ps1` performs, in order: text-encoding check → bake the texture atlas → generate
item icons → synthesise missing sound effects → generate the import table → 57 table-size
checks → assemble `src/*.asm` with NASM → link with `ld -lkernel32`.

**It builds and runs without any Minecraft assets**: when the 1.7.10 textures are missing
it falls back to the procedural atlas (screenshot 18). If you own a Minecraft 1.7.10
client, you can unpack its block textures for the familiar look:

```powershell
python tools\unpack_blocks.py      # extracts 11 block textures from assets\client-1.7.10.jar
.\build.ps1                        # rebake the atlas
```

> Run the executable from the repository root: it uses relative paths for `assets\` and
> writes to `logs\`.

## Self-test and photo mode

```powershell
.\build\voxelasm.exe selftest                # 120 frames + read back pixels
.\build\voxelasm.exe selftest playtest       # adds the scripted gameplay/save/command checks
.\build\voxelasm.exe grab                    # render 120 frames, write one real frame to logs\grab.rgba
.\build\voxelasm.exe grab stock sun          # noon sun + clouds
.\build\voxelasm.exe grab stock nomobs nohud sun   # same, without mobs or HUD (README hero shot)
.\build\voxelasm.exe grab stock creeper      # creeper close-up
.\build\voxelasm.exe grab stock skeleton     # skeleton close-up
.\build\voxelasm.exe grab stock spider       # spider close-up
.\build\voxelasm.exe grab stock chicken      # chicken close-up
```

`selftest`/`selftest playtest` are GUI-subsystem binaries, so they print nothing to the
console: read `logs\m0.log` (`status=OK|FAIL`, one field per check) and the exit code
(0 = all gated checks passed). The playtest covers meshes, digging/placing, inventory,
crafting, mobs and projectiles, weather, day/night, commands, chat history and saves.

Regenerate all README screenshots:

```powershell
powershell -File tools\shots.ps1      # needs build\voxelasm.exe; real textures optional
```

Convert a single RGBA dump:

```powershell
powershell -File tools\rgba2png.ps1 -In logs\grab.rgba -Out docs\shot.png -Width 1264 -Height 681
```

## Project layout

```
src/
  main.asm        main loop, window/input/GL dispatch, HUD and text, chat commands,
                  photo mode and selftest probes
  world.asm       block table, world array, chunk meshing, raycast/place, terrain
                  generation, save format
  player.asm      player movement/collision/camera, health, inventory
  entity.asm      mob AI and drawing, dropped items, damage, save section
  sky.asm         sky gradient, sun/moon/stars, clouds
  rain.asm        rain, thunderstorms, lightning
  snow.asm        snow
  particles.asm   block/mob/arrow debris particle pool
  net.asm         TCP multiplayer
  imports.asm     generated Win32/OpenGL/winsock import table
tools/            build, atlas, sound, import-table, table-check and screenshot scripts
                  (the bundled NASM lives here too)
assets/           runtime assets (Minecraft's original assets are not distributed here)
docs/             screenshots and architecture notes
build.ps1         one-shot build
```

See [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) for module responsibilities, the
rendering pipeline and the save format.

## Assets and legal notes

- This repository contains **no Minecraft / Mojang asset files** — no client jar, no
  textures, no sound files, no fonts. Sound effects are synthesised by a script; the font
  is a bitmap table generated by code.
- The screenshots in `docs/screenshots/` are in-game captures made with textures from a
  separately installed Minecraft 1.7.10 client. Those textures belong to Mojang; the screenshots are included
  for demonstration only and are **not** covered by the MIT license. They must not be
  reused as texture assets. See [NOTICE](NOTICE.md).
- Without any Minecraft assets the game uses a procedural atlas and runs just the same.
- This is an unofficial fan project, not affiliated with Mojang Studios or Microsoft.
  Minecraft is a trademark of Mojang Studios.

## License

The source code is open source under the [MIT license](LICENSE). Screenshots and any
third-party assets are excluded from that license (see [NOTICE](NOTICE.md)).

## Acknowledgements

- [NASM](https://www.nasm.us/) (BSD license) — the assembler
- MinGW-w64 — the `ld` linker
- Minecraft 1.7.10 — the target and inspiration for this project
