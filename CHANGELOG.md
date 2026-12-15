# Changelog

## v0.1.0 — first public preview (2026-12-15)

The first public snapshot of VoxelASM: a Minecraft 1.7.10-style voxel sandbox written
from scratch in pure x86-64 assembly (NASM) for Windows, with no CRT and no game engine.

**Platform**

- x64 Windows executable, ~176 KB, links against `kernel32` only; Win32, OpenGL 1.1 and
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
- 6-slot hotbar/inventory, 12 crafting recipes with a workbench gate, two-row recipe UI.
- Apples and porkchops heal; natural regeneration, fall damage, death and respawn; armour.
- Pigs, cows and zombies with wandering, hunting, biting, daylight burning, knockback,
  death drops and fleeing when hit; night spawning.
- Binary saves with atomic writes, `.bak` backups and migration from older save formats;
  separate single-player, playtest and server saves.
- TCP multiplayer on port 27777 with world/block synchronisation and reconnect.

**Chat and commands**

- `/help`, `/give`, `/tp`, `/time`, `/craft`, all parsed as whole arguments with strict
  error handling and no side effects on bad input.

**Verification**

- `selftest playtest`: deterministic 120-frame run with 100+ assertions covering meshes,
  digging, inventory, crafting, armour, mob AI, saves, commands, weather and day/night.
- `grab` photo mode for reproducible, pixel-verified screenshots (all README screenshots
  are real frames captured with it).
