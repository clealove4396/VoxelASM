"""unpack_blocks.py - pull the block textures MCASM uses out of a 1.7.10 jar.

The repo does not redistribute Mojang assets: `assets/blocks/*.png` and
`assets/atlas.bin` are generated. If you own a 1.7.10 client jar, this puts the
eleven textures the atlas baker wants into place. Without them the game still
builds and runs on world.asm's procedural atlas.

usage:  python tools/unpack_blocks.py [jar] [outdir]
        defaults: assets/client-1.7.10.jar, assets/blocks
"""
import sys
import zipfile
from pathlib import Path

WANT = [
    "grass_top", "dirt", "grass_side", "stone", "sand", "log_oak",
    "leaves_oak", "water_still", "glass", "cobblestone", "planks_oak",
]


def main(argv):
    root = Path(__file__).resolve().parent.parent
    jar = Path(argv[1]) if len(argv) > 1 else root / "assets" / "client-1.7.10.jar"
    out = Path(argv[2]) if len(argv) > 2 else root / "assets" / "blocks"
    if not jar.exists():
        print(f"no jar at {jar}; nothing to unpack (procedural atlas will be used)")
        return 0
    out.mkdir(parents=True, exist_ok=True)
    got, missing = [], []
    with zipfile.ZipFile(jar) as z:
        names = set(z.namelist())
        for name in WANT:
            # 1.7.10 keeps them under assets/minecraft/textures/blocks/
            entry = f"assets/minecraft/textures/blocks/{name}.png"
            if entry not in names:
                missing.append(name)
                continue
            (out / f"{name}.png").write_bytes(z.read(entry))
            got.append(name)
    print(f"unpacked {len(got)}/{len(WANT)} block textures into {out}")
    if missing:
        print("missing in jar: " + ", ".join(missing))
    return 0 if not missing else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
