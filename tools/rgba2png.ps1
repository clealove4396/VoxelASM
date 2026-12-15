# rgba2png.ps1 - convert a raw RGBA dump (bottom-up, as glReadPixels returns it)
#               into a PNG.  Usage:
#   ./tools/rgba2png.ps1 -In logs/shot.rgba -Out docs/m6_sky.png [-Width 640] [-Height 360]
param(
    [Parameter(Mandatory=$true)][string]$In,
    [Parameter(Mandatory=$true)][string]$Out,
    [int]$Width = 640,
    [int]$Height = 360
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$raw = [System.IO.File]::ReadAllBytes($In)
$need = $Width * $Height * 4
if ($raw.Length -ne $need) {
    throw ("size mismatch: $In is $($raw.Length) bytes, but ${Width}x${Height}x4 = $need.`n" +
           "The dumps are min(vpW,1280) x min(vpH,720) - pass the real size, e.g. -Width 1264 -Height 681.")
}

$bmp  = New-Object System.Drawing.Bitmap $Width, $Height
$rect = New-Object System.Drawing.Rectangle 0, 0, $Width, $Height
$bd   = $bmp.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::WriteOnly,
                      [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$buf  = New-Object byte[] $need
for ($y = 0; $y -lt $Height; $y++) {
    $sy = $Height - 1 - $y                 # glReadPixels is bottom-up
    for ($x = 0; $x -lt $Width; $x++) {
        $si = ($sy * $Width + $x) * 4
        $di = ($y  * $Width + $x) * 4
        $buf[$di]     = $raw[$si + 2]      # B
        $buf[$di + 1] = $raw[$si + 1]      # G
        $buf[$di + 2] = $raw[$si]          # R
        $buf[$di + 3] = 255
    }
}
[System.Runtime.InteropServices.Marshal]::Copy($buf, 0, $bd.Scan0, $need)
$bmp.UnlockBits($bd)
$bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
"saved $Out ($Width x $Height)"
