# shots.ps1 - regenerate the 27 screenshots in docs/screenshots/ from a built exe.
#
# Requires build\voxelasm.exe (run ..\build.ps1 first).
# With no Minecraft textures in assets/blocks this produces procedural-atlas shots;
# if you own a 1.7.10 client jar, run tools\unpack_blocks.py and rebuild first for the
# textured versions. `docs/screenshots/18-procedural-atlas.png` is the intended
# no-texture shot - the rest look best with real textures. When real textures are installed,
# this script skips 18-procedural-atlas.png so the committed procedural demonstration is preserved.
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$exe  = Join-Path $root 'build\voxelasm.exe'
$conv = Join-Path $PSScriptRoot 'rgba2png.ps1'
$out  = Join-Path $root 'docs\screenshots'
$rf   = Join-Path $root 'logs\grab.rgba'
$saves = @('world.mcsav', 'world.mcsav.bak', 'world.playtest.mcsav', 'world.playtest.mcsav.bak')

if (-not (Test-Path $exe)) { throw "not built: $exe (run build.ps1 first)" }
New-Item -ItemType Directory -Force -Path $out | Out-Null

$shots = @(
    @('01-sun-clouds-treetops',      @('grab','stock','nomobs','nohud','sun')),
    @('02-night-stars-moon',         @('grab','stock','nomobs','nohud','sky')),
    @('03-rain',                     @('grab','stock','nomobs','nohud','look','steady','rain')),
    @('04-snow',                     @('grab','stock','nomobs','nohud','look','steady','snow')),
    @('05-clouds-in-rain',           @('grab','stock','nomobs','nohud','clouds','rain')),
    @('06-clouds-in-snow',           @('grab','stock','nomobs','nohud','clouds','snow')),
    @('07-pond',                     @('grab','stock','nomobs','nohud','look','steady','pond')),
    @('08-block-break-particles',    @('grab','stock','nomobs','nohud','break')),
    @('09-hit-cow',                  @('grab','stock','hit')),
    @('10-cow-flees',                @('grab','stock','flee')),
    @('11-inventory-crafting-panel', @('grab','stock','nomobs','inv')),
    @('12-armor-chat',               @('grab','stock','nomobs','armor','chat')),
    @('13-eat-apple',                @('grab','stock','nomobs','eat')),
    @('14-crafted-tunic',            @('grab','stock','nomobs','craft')),
    @('15-craft-command-reply',      @('grab','stock','nomobs','chat','cmd')),
    @('16-debug-overlay',            @('grab','stock','nomobs','debug')),
    @('17-recipe-list-chat',         @('grab','stock','nomobs','chat','list')),
    @('18-procedural-atlas',         @('grab','nomobs','nohud','hills')),
    @('19-creeper',                  @('grab','stock','creeper')),
    @('20-skeleton',                 @('grab','stock','skeleton')),
    @('21-spider',                   @('grab','stock','spider')),
    @('22-chicken',                  @('grab','stock','chicken')),
    @('23-breath-bubbles',           @('grab','stock','breathfull')),
    @('24-breath-running-out',       @('grab','stock','breath')),
    @('25-hunger-bar',               @('grab','stock','hungry')),
    @('26-half-heart',               @('grab','stock','half')),
    @('27-half-hunger-pip',          @('grab','stock','foodhalf'))
)

# 18 is the no-texture fallback proof. Keep the procedural capture when real textures are installed.
if (Test-Path (Join-Path $root 'assets\blocks\grass_top.png')) {
    $shots = @($shots | Where-Object { $_[0] -ne '18-procedural-atlas' })
}

foreach ($shot in $shots) {
    $name = $shot[0]
    $args = $shot[1]
    foreach ($s in $saves) { Remove-Item (Join-Path $root "logs\$s") -ErrorAction SilentlyContinue }
    Write-Host "capturing $name"
    $p = Start-Process -FilePath $exe -ArgumentList $args -PassThru -Wait
    & powershell -ExecutionPolicy Bypass -File $conv -In $rf -Out (Join-Path $out "$name.png") -Width 1264 -Height 681 | Out-Null
}
foreach ($s in $saves) { Remove-Item (Join-Path $root "logs\$s") -ErrorAction SilentlyContinue }
Write-Host "done: $((Get-ChildItem $out -Filter *.png).Count) screenshots in $out"
