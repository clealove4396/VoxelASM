# tools/

Build, asset and verification helpers. Everything here is plain PowerShell/Python
plus one copy of the NASM assembler.

| File | Purpose |
|---|---|
| `nasm-2.16.03/nasm.exe` | Unmodified upstream NASM 2.16.03 win64 binary, from <https://www.nasm.us/pub/nasm/releasebuilds/2.16.03/win64/>. SHA-256: `a93276636266516421cc9b422f47476c21f7a2949f1ae251556b2f1d33a3be04`. License in `nasm-2.16.03/LICENSE` (BSD 2-clause). Only `nasm.exe` is used; the bundled `ndisasm` disassembler is not included. |
| `check_encoding.ps1` | Fails the build if a tracked text file is not UTF-8 without BOM (needs git). |
| `make_atlas.ps1` | Bakes `assets/atlas.bin` from `assets/blocks/*.png` when the eleven 1.7.10 textures are present. |
| `make_item_tiles.py` | Paints the item icons into the baked atlas. |
| `make_sfx.ps1` | Synthesises the eight WAV effects when they are missing. |
| `gen_imports.py` | Regenerates `src/imports.asm` (Win32/OpenGL/winsock function table). |
| `check_tables.py` | 57 static table-size checks, run by every build. |
| `unpack_blocks.py` | Extracts eleven block textures from *your own* Minecraft 1.7.10 client jar. |
| `rgba2png.ps1` | Converts a grab RGBA dump to PNG. |
| `shots.ps1` | Regenerates the 27 screenshots in `docs/screenshots/` from a built exe: 26 textured captures plus the procedural-atlas fallback. When real textures are installed it refreshes the textured captures and keeps the committed `18-procedural-atlas.png`. |

No Minecraft assets are stored here; see `assets/README.md`.
