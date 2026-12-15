# make_sfx.ps1 - generate the eight little PCM sounds the game needs, so the
#                repo stays free of binary audio assets. 16-bit mono, 22050 Hz.
#   dig.wav   - short filtered noise burst, the sound of breaking a block
#   place.wav - low thump with a quick decay
#   step.wav  - very short, very quiet noise tick
param([string]$OutDir = 'assets\sfx')
$ErrorActionPreference = 'Stop'
# resolve against the repo, not against whatever directory invoked the build:
# .NET file APIs use the process CWD, so a relative default wrote the wavs into
# the caller's tree whenever build.ps1 was started from elsewhere
if (-not [IO.Path]::IsPathRooted($OutDir)) {
    $OutDir = Join-Path (Split-Path $PSScriptRoot -Parent) $OutDir
}
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$rate = 22050

function Write-Wav {
    param([string]$Path, [double[]]$Samples)
    $ms = New-Object System.IO.MemoryStream
    $bw = New-Object System.IO.BinaryWriter($ms)
    $dataLen = $Samples.Count * 2
    $bw.Write([Text.Encoding]::ASCII.GetBytes('RIFF'))
    $bw.Write([int32](36 + $dataLen))
    $bw.Write([Text.Encoding]::ASCII.GetBytes('WAVE'))
    $bw.Write([Text.Encoding]::ASCII.GetBytes('fmt '))
    $bw.Write([int32]16)
    $bw.Write([int16]1)          # PCM
    $bw.Write([int16]1)          # mono
    $bw.Write([int32]$rate)
    $bw.Write([int32]($rate * 2))
    $bw.Write([int16]2)
    $bw.Write([int16]16)
    $bw.Write([Text.Encoding]::ASCII.GetBytes('data'))
    $bw.Write([int32]$dataLen)
    foreach ($s in $Samples) {
        $v = [int16]([Math]::Max([int16]::MinValue, [Math]::Min([int16]::MaxValue, [int]($s * 32000))))
        $bw.Write($v)
    }
    $bw.Flush()
    [IO.File]::WriteAllBytes($Path, $ms.ToArray())
    $bw.Dispose()
}

$rng = New-Object System.Random 20261214
$n = [int]($rate * 0.11)
$dig = New-Object double[] $n
$lp = 0.0
for ($i = 0; $i -lt $n; $i++) {
    $t = $i / $n
    $noise = $rng.NextDouble() * 2.0 - 1.0
    $lp = $lp * 0.55 + $noise * 0.45          # crude low pass: less hiss, more dirt
    $dig[$i] = $lp * [Math]::Pow(1.0 - $t, 3.0) * 0.55
}
Write-Wav (Join-Path $OutDir 'dig.wav') $dig

$n = [int]($rate * 0.08)
$place = New-Object double[] $n
for ($i = 0; $i -lt $n; $i++) {
    $t = $i / $n
    $f = 190.0 * (1.0 - 0.45 * $t)
    $s = [Math]::Sin(2.0 * [Math]::PI * $f * ($i / $rate))
    $place[$i] = $s * [Math]::Pow(1.0 - $t, 4.0) * 0.6
}
Write-Wav (Join-Path $OutDir 'place.wav') $place

$n = [int]($rate * 0.05)
$step = New-Object double[] $n
for ($i = 0; $i -lt $n; $i++) {
    $t = $i / $n
    $noise = $rng.NextDouble() * 2.0 - 1.0
    $step[$i] = $noise * [Math]::Pow(1.0 - $t, 6.0) * 0.18
}
Write-Wav (Join-Path $OutDir 'step.wav') $step

# ---- M33: monster and damage sounds
#   hit.wav    - short punchy thump for a landed swing on a mob
#   hurt.wav   - the player taking damage: a quick descending buzz
#   zombie.wav - a low growl, played now and then while zombies hunt
#   death.wav  - a longer descending thump when something dies
$n = [int]($rate * 0.07)
$hit = New-Object double[] $n
$lp = 0.0
for ($i = 0; $i -lt $n; $i++) {
    $t = $i / $n
    $noise = $rng.NextDouble() * 2.0 - 1.0
    $lp = $lp * 0.35 + $noise * 0.65
    $hit[$i] = $lp * [Math]::Pow(1.0 - $t, 2.0) * 0.7
}
Write-Wav (Join-Path $OutDir 'hit.wav') $hit

$n = [int]($rate * 0.18)
$hurt = New-Object double[] $n
for ($i = 0; $i -lt $n; $i++) {
    $t = $i / $n
    $f = 420.0 - 260.0 * $t
    $s = [Math]::Sin(2.0 * [Math]::PI * $f * ($i / $rate))
    $sq = [Math]::Sign($s) * 0.35 + $s * 0.65        # buzzy, like a grunt
    $hurt[$i] = $sq * [Math]::Pow(1.0 - $t, 1.5) * 0.55
}
Write-Wav (Join-Path $OutDir 'hurt.wav') $hurt

$n = [int]($rate * 0.40)
$zombie = New-Object double[] $n
for ($i = 0; $i -lt $n; $i++) {
    $t = $i / $n
    $f = 96.0 + 18.0 * [Math]::Sin(2.0 * [Math]::PI * 5.0 * $t)
    $s = [Math]::Sin(2.0 * [Math]::PI * $f * ($i / $rate))
    $harm = [Math]::Sin(2.0 * [Math]::PI * $f * 2.02 * ($i / $rate)) * 0.3
    $env = [Math]::Sin([Math]::PI * $t)               # fade in and out
    $zombie[$i] = ($s + $harm) * $env * 0.42
}
Write-Wav (Join-Path $OutDir 'zombie.wav') $zombie

$n = [int]($rate * 0.30)
$death = New-Object double[] $n
for ($i = 0; $i -lt $n; $i++) {
    $t = $i / $n
    $f = 220.0 - 170.0 * $t
    $s = [Math]::Sin(2.0 * [Math]::PI * $f * ($i / $rate))
    $death[$i] = $s * [Math]::Pow(1.0 - $t, 2.0) * 0.65
}
Write-Wav (Join-Path $OutDir 'death.wav') $death

# ---- M61: thunder.wav - a low rumbling roll played on a lightning flash while
#   it rains. Heavy double low-pass on noise so it is a rumble, not a hiss,
#   with a fast attack and a slow decay.
$n = [int]($rate * 0.90)
$thunder = New-Object double[] $n
$lp = 0.0
$lp2 = 0.0
for ($i = 0; $i -lt $n; $i++) {
    $t = $i / $n
    $noise = $rng.NextDouble() * 2.0 - 1.0
    $lp = $lp * 0.94 + $noise * 0.06
    $lp2 = $lp2 * 0.80 + $lp * 0.20
    $env = [Math]::Pow(1.0 - $t, 1.8) * (0.35 + 0.65 * [Math]::Exp(-6.0 * $t))
    $thunder[$i] = $lp2 * $env * 3.4
}
Write-Wav (Join-Path $OutDir 'thunder.wav') $thunder

"sfx: $((Get-ChildItem $OutDir -Filter *.wav | Measure-Object).Count) wave files in $OutDir"
