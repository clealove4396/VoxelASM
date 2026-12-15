# make_atlas.ps1 - compose a 128x128 RGBA atlas (8x8 tiles of 16x16, M44) out
#                   of the 1.7.10 block textures.
#   tile 0 grass_top    (0,0)     tile 1 dirt      (16,0)
#   tile 2 grass_side   (32,0)    tile 3 stone     (48,0)
#   tile 4 sand         (0,16)    tile 5 log_side  (16,16)
#   tile 6 log_top      (32,16)   tile 7 leaves    (48,16)
#   tile 8 water        (0,32)    tile 9 glass     (16,32)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$srcDir = Join-Path (Split-Path $root -Parent) 'assets\blocks'
$outFile = Join-Path (Split-Path $root -Parent) 'assets\atlas.bin'

Add-Type -AssemblyName System.Drawing

$TILE = 16
$GRID = 8
$SIZE = $TILE * $GRID

$tiles = @(
    @{ file = 'grass_top.png';  i = 0 },
    @{ file = 'dirt.png';       i = 1 },
    @{ file = 'grass_side.png'; i = 2 },
    @{ file = 'stone.png';      i = 3 },
    @{ file = 'sand.png';       i = 4 },
    @{ file = 'log_oak.png';    i = 5 },
    @{ file = 'log_oak.png';    i = 6 },   # log top: reuse oak log for now
    @{ file = 'leaves_oak.png'; i = 7 },
    @{ file = 'water_still.png'; i = 8 },  # 16x512 animated strip: first frame
    @{ file = 'glass.png';       i = 9 }
    @{ file = 'cobblestone.png'; i = 10 }
    @{ file = 'planks_oak.png';  i = 11 }
)

$atlas = New-Object byte[] ($SIZE * $SIZE * 4)

$missing = @($tiles | Where-Object { -not (Test-Path (Join-Path $srcDir $_.file)) })
if ($missing.Count -gt 0) {
    # The 1.7.10 texture PNGs are not checked in (they are unpacked from the
    # client jar). Without them the game still builds and runs: world.asm
    # falls back to its procedural atlas when assets\atlas.bin is absent.
    Write-Warning ("atlas skipped: missing " + (($missing | ForEach-Object { $_.file } | Select-Object -Unique) -join ', ') + " in $srcDir; procedural fallback will be used")
    exit 0
}

foreach ($t in $tiles) {
    $path = Join-Path $srcDir $t.file
    if (-not (Test-Path $path)) { throw "missing $path" }
    $bmp = [System.Drawing.Bitmap]::FromFile($path)
    if ($bmp.Width -ne 16 -or $bmp.Height -lt 16) { throw "$($t.file) is not 16px wide" }
    $ox = ($t.i % $GRID) * $TILE
    $oy = [math]::Floor($t.i / $GRID) * $TILE
    for ($y = 0; $y -lt $TILE; $y++) {
        for ($x = 0; $x -lt $TILE; $x++) {
            $c = $bmp.GetPixel($x, $y)
            $r = $c.R; $g = $c.G; $b2 = $c.B
            if ($t.file -eq 'grass_top.png') {
                # 1.7.10 grass_top is a grayscale mask; tint it like the plains biome
                $r = [byte]([math]::Min(255, [int]($c.R * 0.55)))
                $g = [byte]([math]::Min(255, [int]($c.G * 0.86)))
                $b2 = [byte]([math]::Min(255, [int]($c.B * 0.45)))
            }
            if ($t.file -eq 'leaves_oak.png') {
                # leaves are a grayscale mask in 1.7.10 too; tint them green
                $r = [byte]([math]::Min(255, [int]($c.R * 0.36)))
                $g = [byte]([math]::Min(255, [int]($c.G * 0.78)))
                $b2 = [byte]([math]::Min(255, [int]($c.B * 0.30)))
            }
            $di = (($oy + $y) * $SIZE + ($ox + $x)) * 4
            $atlas[$di]     = $r
            $atlas[$di + 1] = $g
            $atlas[$di + 2] = $b2
            if ($t.file -in @('glass.png','leaves_oak.png')) { $atlas[$di + 3] = $c.A } else { $atlas[$di + 3] = 255 }
        }
    }
    $bmp.Dispose()
    "packed $($t.file) -> tile $($t.i) at ($ox,$oy)"
}

[System.IO.File]::WriteAllBytes($outFile, $atlas)
"wrote {0} ({1} bytes, {2}x{2})" -f $outFile, $atlas.Length, $SIZE
