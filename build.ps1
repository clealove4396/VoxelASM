# VoxelASM build script  (NASM + MinGW-w64 ld, no CRT)
#  1. encoding guard, texture atlas/item icons, sound effects, import table,
#     57 static table-size checks
#  2. assemble every src\*.asm
#  3. link with kernel32 only - all other APIs are resolved at runtime
$ErrorActionPreference = 'Stop'

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    throw "git not found: the encoding guard uses 'git ls-files'. Install Git for Windows and make sure git.exe is on PATH."
}
$root  = Split-Path -Parent $MyInvocation.MyCommand.Path
$nasm  = Join-Path $root 'tools\nasm-2.16.03\nasm.exe'
# ---- where is MinGW-w64?  Set VOXELASM_MINGW to the install root (the folder
#      that contains bin\ld.exe), or put ld.exe on PATH.
$mingw = $env:VOXELASM_MINGW
if (-not $mingw) {
    $ldOnPath = Get-Command ld.exe -ErrorAction SilentlyContinue
    if ($ldOnPath) { $mingw = Split-Path -Parent (Split-Path -Parent $ldOnPath.Source) }
}
if (-not $mingw) {
    throw "MinGW-w64 not found: put ld.exe on PATH or set `$env:VOXELASM_MINGW to the MinGW-w64 root (the folder containing bin\ld.exe)"
}
$ld    = Join-Path $mingw 'bin\ld.exe'
$lib   = Join-Path $mingw 'x86_64-w64-mingw32\lib'

if (-not (Test-Path $nasm)) { throw "nasm not found: $nasm" }
if (-not (Test-Path $ld))   { throw "ld not found: $ld" }
if (-not (Test-Path (Join-Path $lib 'libkernel32.a'))) {
    throw "MinGW-w64 import library missing: expected $(Join-Path $lib 'libkernel32.a'). VOXELASM_MINGW must point at a MinGW-w64 root that has x86_64-w64-mingw32/lib/libkernel32.a."
}

New-Item -ItemType Directory -Force -Path (Join-Path $root 'build') | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $root 'logs')  | Out-Null

# -1. encoding guard: every tracked text file must be UTF-8 without BOM
& (Join-Path $root 'tools\check_encoding.ps1') -Quiet
if ($LASTEXITCODE -ne 0) { throw "encoding check failed (see tools/check_encoding.ps1)" }

# 0. bake the texture atlas from the 1.7.10 PNGs (if present)
$atlasTool = Join-Path $root 'tools\make_atlas.ps1'
if (Test-Path $atlasTool) { & $atlasTool | Out-Null }
# 0a. M37: paint the item icons (stick / wood pick) into the baked atlas;
#     a missing atlas is fine (item tiles are skipped)
& python (Join-Path $root 'tools\make_item_tiles.py') | Out-Null

# 0b. the M10 sounds are generated, not checked in: make them once if any is
#     missing or obviously broken (a truncated file must not be trusted)
$sfxDir = Join-Path $root 'assets\sfx'
$sfxOk = $true
foreach ($n in @('dig.wav', 'place.wav', 'step.wav', 'hit.wav', 'hurt.wav', 'zombie.wav', 'death.wav', 'thunder.wav')) {
    $p = Join-Path $sfxDir $n
    if (-not (Test-Path $p) -or (Get-Item $p).Length -lt 100) { $sfxOk = $false }
}
if (-not $sfxOk) {
    & (Join-Path $root 'tools\make_sfx.ps1') | Out-Null
}

# 1. import table (written UTF-8, no BOM, LF - Set-Content would emit CRLF and
#    every build would then show a spurious diff in src\imports.asm)
$imports = & python (Join-Path $root 'tools\gen_imports.py')
if ($LASTEXITCODE -ne 0) { throw "gen_imports.py failed (exit $LASTEXITCODE); src\imports.asm left untouched" }
$importsText = ($imports -join "`n") -replace "`r", ""
if ($importsText.Length -lt 1000) {
    throw "gen_imports.py produced only $($importsText.Length) characters; refusing to overwrite src\imports.asm"
}
$importsTmp = Join-Path $root 'src\imports.asm.tmp'
[IO.File]::WriteAllText($importsTmp, $importsText + "`n", [Text.UTF8Encoding]::new($false))
Move-Item -Force $importsTmp (Join-Path $root 'src\imports.asm')

# 1b. M62: static table-size checks (declarations vs loops vs bounds). This is
#     the build-time guard for the classic duplicated-length bug: M57 added
#     block ids 14/15 in ~20 places but left `census[]` declared with 14
#     entries, so counting them wrote past the array into `written` and
#     `saveSelBlock`. Cheap regex checks, no assembly needed.
& python (Join-Path $root 'tools\check_tables.py') | Out-Null
if ($LASTEXITCODE -ne 0) {
    & python (Join-Path $root 'tools\check_tables.py')
    throw "check_tables.py failed: table sizes are inconsistent (see above)"
}

# 2. assemble
$srcs = Get-ChildItem (Join-Path $root 'src') -Filter *.asm
$objs = @()
foreach ($s in $srcs) {
    $obj = Join-Path $root ("build\" + $s.BaseName + '.obj')
    & $nasm -f win64 -o $obj $s.FullName
    if ($LASTEXITCODE -ne 0) { throw "nasm failed: $($s.Name)" }
    $objs += $obj
}

# 3. link
$out = Join-Path $root 'build\voxelasm.exe'
$ldArgs = @('-o', $out) + $objs + @(
    "--library-path=$lib",
    '-lkernel32',
    '--subsystem', 'windows', '-e', '_start'
)
& $ld @ldArgs
if ($LASTEXITCODE -ne 0) { throw "ld failed" }

$f = Get-Item $out
"built: {0}  {1} bytes" -f $f.FullName, $f.Length
