# wushi_female ped - cloud build script (runs on a GitHub-hosted Windows runner)
# Steps:
#   1. Convert the 3 CodeWalker XML files to binary .ydd / .yft / .ytd with GTAExtractor
#      (a .NET 8 CLI that uses the CodeWalker API - conversion is identical to CodeWalker).
#   2. Pack the 4 binaries (+ .ymt) into streamedpeds.rpf, then pack dlc.rpf.
#   3. Round-trip verify: extract dlc.rpf again and check the 4 binaries are inside
#      with valid RSC7 headers.
# The .ymt is already binary; peds.meta / content.xml / setup2.xml are plain XML.
# Nothing here needs GTA V installed. Output RPFs are OPEN encryption.
#
# ASSUMPTIONS (from GTAExtractor's own docs, gta5-mods.com/tools/gta-extractor):
#   - `GTAExtractor.exe <file.ydd.xml>` rebuilds the binary next to the XML.
#   - `GTAExtractor.exe <folder>` rebuilds the folder into an .rpf of the same name.
#   - All files are created in their original location.
# If the folder-rebuild behaviour differs, the script fails loudly with a listing
# of what was actually produced, instead of guessing.
# This script has NOT been run on a Windows runner yet - it is a prepared payload.

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest
$LASTEXITCODE = 0  # StrictMode errors on first read of $LASTEXITCODE; pre-define it.

$RepoRoot = (Get-Location).Path
$WorkDir  = Join-Path $RepoRoot "work"
$OutDir   = Join-Path $RepoRoot "out"
$ExtDir   = Join-Path $env:RUNNER_TEMP "GTAExtractor"

function Write-Step($msg) { Write-Host "`n=== $msg ===" -ForegroundColor Cyan }

function Get-Extractor {
    $exe = Get-ChildItem -Path $ExtDir -Recurse -Filter "GTAExtractor.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($exe) { return @{ Kind = "exe"; Path = $exe.FullName } }
    $dll = Get-ChildItem -Path $ExtDir -Recurse -Filter "GTAExtractor.dll" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($dll) { return @{ Kind = "dll"; Path = $dll.FullName } }
    throw "GTAExtractor not found under $ExtDir. Contents: $(Get-ChildItem -Recurse $ExtDir -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)"
}

function Invoke-Extractor($Target, $Extractor) {
    Write-Host "GTAExtractor <- $Target"
    # NOTE: do NOT use `& exe` + $LASTEXITCODE here. On the runner the exe can
    # be a GUI-subsystem binary, in which case `&` returns immediately and
    # $LASTEXITCODE is never set (StrictMode then aborts). Start-Process
    # -Wait -PassThru always yields a real exit code.
    if ($Extractor.Kind -eq "exe") {
        $proc = Start-Process -FilePath $Extractor.Path -ArgumentList "`"$Target`"" -Wait -PassThru -NoNewWindow
        $code = $proc.ExitCode
    } else {
        $proc = Start-Process -FilePath "dotnet" -ArgumentList "`"$($Extractor.Path)`" `"$Target`"" -Wait -PassThru -NoNewWindow
        $code = $proc.ExitCode
    }
    if ($code -ne 0) { throw "GTAExtractor failed (exit $code) on: $Target" }
}

function Test-Magic($Path, [byte[]]$Expected, $Label) {
    if (-not (Test-Path $Path)) { throw "MISSING: $Label ($Path)" }
    $bytes = [System.IO.File]::ReadAllBytes($Path)
    if ($bytes.Length -lt 4) { throw "TOO SMALL: $Label ($Path, $($bytes.Length) bytes)" }
    for ($i = 0; $i -lt 4; $i++) {
        if ($bytes[$i] -ne $Expected[$i]) {
            $got = [System.Text.Encoding]::ASCII.GetString($bytes, 0, 4)
            throw "BAD MAGIC: $Label ($Path) - expected $([System.Text.Encoding]::ASCII.GetString($Expected)), got '$got'"
        }
    }
    Write-Host "OK: $Label - $($bytes.Length) bytes"
}

$RSC7 = [byte[]]@(0x52, 0x53, 0x43, 0x37)  # "RSC7" (literal ASCII bytes)
# RPF7 version is a little-endian DWORD 0x52504637 ("RPF7"), so on disk the
# first 4 bytes read as ASCII "7FPR". (Verified: run #3 produced a valid
# streamedpeds.rpf whose first bytes are "7FPR"; the old check wrongly
# expected ASCII "RPF7" and failed a good file.)
$RPF7 = [byte[]]@(0x37, 0x46, 0x50, 0x52)  # "7FPR" on disk = DWORD 0x52504637

# ---------------------------------------------------------------- setup
Write-Step "Setup"
$Extractor = Get-Extractor
Write-Host "Extractor: $($Extractor.Kind) $($Extractor.Path)"
New-Item -ItemType Directory -Force -Path $WorkDir, $OutDir | Out-Null

# Copy sources into work/ (keep the wushi_female/ DDS folder beside the .ytd.xml)
Copy-Item (Join-Path $RepoRoot "source\codewalker_source\*") $WorkDir -Recurse -Force
Copy-Item (Join-Path $RepoRoot "source\peds.meta")      $WorkDir -Force
Copy-Item (Join-Path $RepoRoot "source\content.xml")    $WorkDir -Force
Copy-Item (Join-Path $RepoRoot "source\setup2.xml")     $WorkDir -Force
Get-ChildItem $WorkDir -Recurse | Select-Object FullName, Length

# ------------------------------------------------- 1. XML -> binary
Write-Step "1. Convert XML to binary (.ydd / .yft / .ytd)"
foreach ($xml in @("wushi_female.ydd.xml", "wushi_female.yft.xml", "wushi_female.ytd.xml")) {
    Invoke-Extractor (Join-Path $WorkDir $xml) $Extractor
}
Test-Magic (Join-Path $WorkDir "wushi_female.ydd") $RSC7 "wushi_female.ydd"
Test-Magic (Join-Path $WorkDir "wushi_female.yft") $RSC7 "wushi_female.yft"
Test-Magic (Join-Path $WorkDir "wushi_female.ytd") $RSC7 "wushi_female.ytd"
Test-Magic (Join-Path $WorkDir "wushi_female.ymt") $RSC7 "wushi_female.ymt (pre-built)"

# ------------------------------------------- 2. Build streamedpeds.rpf
Write-Step "2. Build streamedpeds.rpf"
$StreamDir = Join-Path $WorkDir "streamedpeds_rpf"
New-Item -ItemType Directory -Force -Path $StreamDir | Out-Null
foreach ($f in @("wushi_female.yft", "wushi_female.ymt", "wushi_female.ydd", "wushi_female.ytd")) {
    Copy-Item (Join-Path $WorkDir $f) $StreamDir -Force
}
$before = Get-ChildItem $WorkDir -Filter "*.rpf" -Recurse | Select-Object -ExpandProperty FullName
Invoke-Extractor $StreamDir $Extractor
$after = Get-ChildItem $WorkDir -Filter "*.rpf" -Recurse | Select-Object -ExpandProperty FullName
$newRpf = $after | Where-Object { $_ -notin $before } | Select-Object -First 1
if (-not $newRpf) {
    throw "No new .rpf appeared after rebuilding folder $StreamDir. Files now present: $($after -join ', ')"
}
$StreamRpf = Join-Path $WorkDir "streamedpeds.rpf"
if ($newRpf -ne $StreamRpf) { Move-Item $newRpf $StreamRpf -Force }
Test-Magic $StreamRpf $RPF7 "streamedpeds.rpf"

# ------------------------------------------------- 3. Build dlc.rpf
Write-Step "3. Build dlc.rpf"
$DlcDir = Join-Path $WorkDir "dlc_rpf"
New-Item -ItemType Directory -Force -Path "$DlcDir\x64\data" | Out-Null
New-Item -ItemType Directory -Force -Path "$DlcDir\x64\models\cdimages" | Out-Null
Copy-Item (Join-Path $WorkDir "content.xml") $DlcDir -Force
Copy-Item (Join-Path $WorkDir "setup2.xml")  $DlcDir -Force
Copy-Item (Join-Path $WorkDir "peds.meta")   "$DlcDir\x64\data" -Force
Copy-Item $StreamRpf "$DlcDir\x64\models\cdimages" -Force
$before = Get-ChildItem $WorkDir -Filter "*.rpf" -Recurse | Select-Object -ExpandProperty FullName
Invoke-Extractor $DlcDir $Extractor
$after = Get-ChildItem $WorkDir -Filter "*.rpf" -Recurse | Select-Object -ExpandProperty FullName
$newRpf = $after | Where-Object { $_ -notin $before } | Select-Object -First 1
if (-not $newRpf) {
    throw "No new .rpf appeared after rebuilding folder $DlcDir. Files now present: $($after -join ', ')"
}
$DlcRpf = Join-Path $OutDir "dlc.rpf"
if ($newRpf -ne $DlcRpf) { Move-Item $newRpf $DlcRpf -Force }
Test-Magic $DlcRpf $RPF7 "dlc.rpf"

# --------------------------------------- 4. Round-trip verification
Write-Step "4. Round-trip verify dlc.rpf (extract it again and check contents)"
$VerifyDir = Join-Path $RepoRoot "verify"
New-Item -ItemType Directory -Force -Path $VerifyDir | Out-Null
Copy-Item $DlcRpf $VerifyDir -Force
Invoke-Extractor (Join-Path $VerifyDir "dlc.rpf") $Extractor
$innerRpf = Get-ChildItem $VerifyDir -Recurse -Filter "streamedpeds.rpf" | Select-Object -First 1
if (-not $innerRpf) { throw "streamedpeds.rpf NOT found inside extracted dlc.rpf" }
$innerDir = Join-Path $VerifyDir "streamedpeds_check"
New-Item -ItemType Directory -Force -Path $innerDir | Out-Null
Copy-Item $innerRpf.FullName $innerDir -Force
Invoke-Extractor (Join-Path $innerDir "streamedpeds.rpf") $Extractor
foreach ($f in @("wushi_female.yft", "wushi_female.ymt", "wushi_female.ydd", "wushi_female.ytd")) {
    $p = Get-ChildItem $innerDir -Recurse -Filter $f | Select-Object -First 1
    if (-not $p) { throw "Round-trip check FAILED: $f missing inside streamedpeds.rpf" }
    Test-Magic $p.FullName $RSC7 "round-trip $f"
}
$pedsMeta = Get-ChildItem $VerifyDir -Recurse -Filter "peds.meta" | Select-Object -First 1
if (-not $pedsMeta) { throw "Round-trip check FAILED: peds.meta missing inside dlc.rpf" }
Write-Host "OK: peds.meta present"

Write-Step "DONE"
Write-Host "dlc.rpf: $DlcRpf ($((Get-Item $DlcRpf).Length) bytes)"
Write-Host "Import into GTAV Master -> Resource Mods -> Import MOD, then spawn 'wushi_female' in Menyoo."
