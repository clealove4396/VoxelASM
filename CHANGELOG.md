# Changelog

## v0.1.1 — docs & public clean-up (2026-12-18)

A maintenance release for the v0.1.0 public preview. Gameplay and the ~177 KB release
binary are unchanged; this release tidies the mirror's docs, version metadata and
public-facing text.

**Docs**

- Bilingual READMEs open with left-aligned shields.io **English / 简体中文** buttons
  instead of plain text language links.
- README and CHANGELOG now agree on the 3×4 crafting panel, workbench gate, 177 KB
  executable and 18-screenshot gallery.
- `tools/README.md` is clean again: readable table rows and tool paths, no stray control
  characters, and the bundled NASM 2.16.03 executable checksum recorded
  (`a93276636266516421cc9b422f47476c21f7a2949f1ae251556b2f1d33a3be04`).

**Public clean-up**

- LICENSE copyright credits the VoxelASM contributors instead of a personal handle.
- Screenshot legal notes refer to textures from a separately installed Minecraft 1.7.10
  client; no author-local paths, emails, credentials or private-repository references are
  included in the published tree.
- Version metadata is aligned with the `v0.1.1` release tag (the `v0.1.0` tag remains the
  first public preview).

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
