# assets/

Runtime assets are **not** distributed with this repository.

| Path | What it is |
|---|---|
| `atlas.bin` | 128×128 RGBA texture atlas, baked by `tools/make_atlas.ps1` when the eleven textures are present |
| `blocks/` | Optional: 11 block textures unpacked from a Minecraft 1.7.10 client jar |
| `sfx/` | Eight WAV effects, synthesised by `tools/make_sfx.ps1` when missing |
| `client-1.7.10.jar` | Optional: your own Minecraft 1.7.10 client jar |

The atlas baker needs the eleven textures (`grass_top`, `dirt`, `grass_side`, `stone`,
`sand`, `log_oak`, `leaves_oak`, `water_still`, `glass`, `cobblestone`, `planks_oak`).
If they are absent, the game uses the procedurally generated atlas built into
`src/world.asm` and still runs normally.

If you own a Minecraft 1.7.10 client you can extract the textures from it:

```powershell
copy <your client jar> assets\client-1.7.10.jar
python tools\unpack_blocks.py
.\build.ps1
```

Please do not commit Minecraft's asset files or a client jar to this repository.
