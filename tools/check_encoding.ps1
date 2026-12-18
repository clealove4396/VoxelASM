# check_encoding.ps1 - fail if any tracked text file is not valid UTF-8 without BOM,
#                      or contains a U+FFFD replacement char (a sign of a bad round trip).
#
# Why: a PowerShell 5.1 `Set-Content` (default ANSI/CP936 on a local Windows
# machine) once rewrote UTF-8 text as GBK and silently lost bytes. This guard
# makes that impossible to commit unnoticed. `git` is required (we scan tracked
# files); build.ps1 checks for it up front.
#
# Usage:  ./tools/check_encoding.ps1          # scans the repo, exit 1 on problems
#         ./tools/check_encoding.ps1 -Quiet
param([switch]$Quiet)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)

# repo-relative paths, from git when available, otherwise a filesystem walk
$files = @()
if (Test-Path (Join-Path $root '.git')) {
    Push-Location $root
    try { $files = @(& git ls-files) } finally { Pop-Location }
}
if (-not $files -or $files.Count -eq 0) {
    $files = Get-ChildItem $root -Recurse -File |
        ForEach-Object { $_.FullName.Substring($root.Length + 1) }
}

$textExt = @('.md', '.ps1', '.py', '.asm', '.txt', '.json', '.yml', '.yaml', '.gitignore', '.gitattributes')
$skipDir = @('.git\', 'build\', 'logs\', 'assets\', 'tools\nasm')

$strict = New-Object System.Text.UTF8Encoding($false, $true)
$problems = @()
$checked = 0

foreach ($rel in $files) {
    $rel = $rel -replace '/', '\'
    if ($rel -match '^\.tools\\') { continue }
    $skip = $false
    foreach ($d in $skipDir) { if ($rel.StartsWith($d)) { $skip = $true; break } }
    if ($skip) { continue }

    $ext = [System.IO.Path]::GetExtension($rel).ToLower()
    $base = [System.IO.Path]::GetFileName($rel).ToLower()
    if (($textExt -notcontains $ext) -and ($textExt -notcontains $base)) { continue }

    $path = Join-Path $root $rel
    if (-not (Test-Path $path)) { continue }
    $bytes = [System.IO.File]::ReadAllBytes($path)
    $checked++

    if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) {
        $problems += "$rel : has a UTF-8 BOM"
        continue
    }
    try {
        $text = $strict.GetString($bytes)
    } catch {
        $problems += "$rel : not valid UTF-8 ($($_.Exception.InnerException.Message))"
        continue
    }
    if ($text.IndexOf([char]0xFFFD) -ge 0) {
        $problems += "$rel : contains U+FFFD (mojibake)"
    }
}

if ($problems.Count -gt 0) {
    Write-Host "encoding check FAILED ($($problems.Count) file(s), $checked scanned):" -ForegroundColor Red
    foreach ($p in $problems) { Write-Host "  $p" -ForegroundColor Red }
    Write-Host ""
    Write-Host "Fix: rewrite the file as UTF-8 (no BOM). In PowerShell use"
    Write-Host '  [System.IO.File]::WriteAllText($path, $text, [System.Text.UTF8Encoding]::new($false))'
    Write-Host "never Set-Content without -Encoding utf8." -ForegroundColor Yellow
    exit 1
}

if (-not $Quiet) { Write-Host "encoding OK ($checked files)" }
exit 0
