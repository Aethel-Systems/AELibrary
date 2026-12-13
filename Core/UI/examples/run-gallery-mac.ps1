# -----------------------------------------------------------------------------
# AELibrary/Core/UI/examples/run-gallery-mac.ps1 - build the gallery on the Mac
# and pull UI/Backend/capture() PNGs for every page (plus one dark page).
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File run-gallery-mac.ps1
#
# Requires the SSH aliases from _tools/env.ps1 (mac, macroot) and the Mac
# toolchain at <macroot>/Aethelium/build/output/aethelc.
# -----------------------------------------------------------------------------
param(
    [string]$OutDir = '',
    [int]$WaitSeconds = 8
)
$ErrorActionPreference = 'Stop'

$examplesDir = $PSScriptRoot
$repoRoot = Resolve-Path (Join-Path $examplesDir '..\..\..\..')
$scratch = if ($OutDir) { $OutDir } else { Join-Path $repoRoot '_scratch' }
New-Item -ItemType Directory -Force -Path $scratch | Out-Null
. (Join-Path $repoRoot '_tools\env.ps1')

$remoteRepo = "$macroot/Aethelium"
$remoteSource = "$remoteRepo/Library/Core/UI/examples/AethUIGallery.ae"
$remoteBinary = '/tmp/AethUIGallery'
$push = Join-Path $repoRoot '_tools\push.ps1'
$ssh = Join-Path $repoRoot '_tools\mac.ps1'
$pull = Join-Path $repoRoot '_tools\pull.ps1'
$source = Join-Path $examplesDir 'AethUIGallery.ae'

& $push -From $source -To $remoteSource
& $push -From (Join-Path $examplesDir 'Platform\Darwin.ae') -To "$remoteRepo/Library/Core/UI/examples/Platform/Darwin.ae"
& $push -From (Join-Path $examplesDir 'Platform\Windows.ae') -To "$remoteRepo/Library/Core/UI/examples/Platform/Windows.ae"

$build = "cd $remoteRepo && rm -f $remoteBinary && ./build/output/aethelc Library/Core/UI/examples/AethUIGallery.ae --format macos -o $remoteBinary > /tmp/gallery-mac-build.log 2>&1; if test -f $remoteBinary; then echo BUILD_OK; else echo BUILD_FAIL; tail -20 /tmp/gallery-mac-build.log; fi; codesign -s - -f $remoteBinary >/dev/null 2>&1"
$result = & $ssh -Cmd $build
$result | ForEach-Object { Write-Output $_ }
if (($result -join "`n") -notmatch 'BUILD_OK') {
    Write-Output 'FAIL mac build'
    exit 2
}

$pages = @(
    @{ Page = 0; Name = 'overview' },
    @{ Page = 1; Name = 'components' },
    @{ Page = 2; Name = 'typography' },
    @{ Page = 3; Name = 'inputs' },
    @{ Page = 4; Name = 'charts' },
    @{ Page = 5; Name = 'about' }
)

foreach ($item in $pages) {
    $name = $item.Name
    $page = $item.Page
    $run = "pkill -f AethUIGallery; sleep 1; rm -f /tmp/gallery-$name.png; (nohup $remoteBinary --page $page --shot > /tmp/gallery-page.log 2>&1 &); sleep $WaitSeconds; pkill -f AethUIGallery; grep capture /tmp/gallery-page.log"
    & $ssh -Cmd $run | ForEach-Object { Write-Output $_ }
    & $pull -From "/tmp/gallery-$name.png" -To (Join-Path $scratch "gallery-$name.png") | Out-Null
}

$runDark = "pkill -f AethUIGallery; sleep 1; rm -f /tmp/gallery-overview.png; (nohup $remoteBinary --page 0 --dark --shot > /tmp/gallery-dark.log 2>&1 &); sleep $WaitSeconds; pkill -f AethUIGallery; grep capture /tmp/gallery-dark.log"
& $ssh -Cmd $runDark | ForEach-Object { Write-Output $_ }
& $pull -From '/tmp/gallery-overview.png' -To (Join-Path $scratch 'gallery-overview-dark.png') | Out-Null

Get-ChildItem $scratch -Filter 'gallery-*.png' |
    Where-Object { $_.Name -match '^(gallery-(overview|components|typography|inputs|charts|about)(-dark)?\.png)$' } |
    Select-Object FullName, Length | Format-Table -AutoSize
Write-Output 'RESULT PASS'
exit 0
