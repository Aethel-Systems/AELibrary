# -----------------------------------------------------------------------------
# AELibrary/Core/UI/examples/run-gallery.ps1 - build the AethUI Gallery and
# capture its screenshot set.
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File run-gallery.ps1
#
# The helper launches each run detached (cmd /c start), waits for the first
# frames, crops the real window out of the desktop, and closes the process with
# _tools/winclose.ps1.  Outputs:
#
#   <repo>\_scratch\gallery-overview.png     --page 0 --shot
#   <repo>\_scratch\gallery-components.png   --page 1 --shot
#   <repo>\_scratch\gallery-charts.png       --page 4 --shot
#   <repo>\_scratch\gallery-demo.png         --demo --shot (overview at ~1.2 s)
#   <repo>\_scratch\gallery-demo-components.png  (demo at ~3.2 s)
# -----------------------------------------------------------------------------
param(
    [string]$OutDir = '',
    [switch]$NoBuild,
    [int]$WaitMs = 2200
)
$ErrorActionPreference = 'Stop'

$examplesDir = $PSScriptRoot
$repoRoot = Resolve-Path (Join-Path $examplesDir '..\..\..\..')
$compiler = Join-Path $repoRoot 'Aethelium\build\output\aethelc.exe'
$source = Join-Path $examplesDir 'AethUIGallery.ae'
$scratch = if ($OutDir) { $OutDir } else { Join-Path $repoRoot '_scratch' }
New-Item -ItemType Directory -Force -Path $scratch | Out-Null
$exe = Join-Path $scratch 'AethUIGallery.exe'
$closeHelper = Join-Path $repoRoot '_tools\winclose.ps1'

if (-not (Test-Path $compiler)) {
    Write-Output "FAIL compiler not found: $compiler"
    exit 2
}

if (-not $NoBuild) {
    & $compiler $source /format:exe /gui /o:$exe 2>&1 | ForEach-Object { Write-Output $_ }
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $exe)) {
        Write-Output 'FAIL gallery build'
        exit 3
    }
    Write-Output "gallery built: $exe"
}

Add-Type -AssemblyName System.Drawing
Add-Type @'
using System;
using System.Runtime.InteropServices;
public class AethGalleryShot {
    [StructLayout(LayoutKind.Sequential)]
    public struct RECT { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll", CharSet=CharSet.Unicode)]
    public static extern IntPtr FindWindow(string className, string windowName);
    [DllImport("user32.dll")]
    public static extern bool GetWindowRect(IntPtr hwnd, out RECT rect);
}
'@

function Capture-Gallery([string]$path) {
    $screen = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $bitmap = New-Object System.Drawing.Bitmap $screen.Width, $screen.Height
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    $graphics.CopyFromScreen($screen.Location, [System.Drawing.Point]::Empty, $screen.Size)
    $hwnd = [AethGalleryShot]::FindWindow($null, 'AethUI Gallery')
    if ($hwnd -ne [IntPtr]::Zero) {
        $rect = New-Object AethGalleryShot+RECT
        if ([AethGalleryShot]::GetWindowRect($hwnd, [ref]$rect)) {
            $w = $rect.Right - $rect.Left
            $h = $rect.Bottom - $rect.Top
            if ($w -gt 200 -and $h -gt 200) {
                $crop = New-Object System.Drawing.Bitmap $w, $h
                $cg = [System.Drawing.Graphics]::FromImage($crop)
                $cg.DrawImage($bitmap, (New-Object System.Drawing.Rectangle 0, 0, $w, $h),
                              (New-Object System.Drawing.Rectangle $rect.Left, $rect.Top, $w, $h),
                              [System.Drawing.GraphicsUnit]::Pixel)
                $cg.Dispose()
                $crop.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
                $crop.Dispose()
                $graphics.Dispose(); $bitmap.Dispose()
                Write-Output "captured $path ($w x $h)"
                return
            }
        }
    }
    $bitmap.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    $graphics.Dispose(); $bitmap.Dispose()
    Write-Output "captured $path (full screen; window not found)"
}

function Close-Gallery() {
    if (Test-Path $closeHelper) {
        & $closeHelper -Name AethUIGallery | Out-Null
    } else {
        Get-Process -Name AethUIGallery -ErrorAction SilentlyContinue | Stop-Process -Force
    }
    Start-Sleep -Milliseconds 250
}

function Start-Gallery([string]$arguments) {
    Close-Gallery
    & cmd.exe /c "start `"`" `"$exe`" $arguments" | Out-Null
}

# --- deterministic page shots -------------------------------------------------
$pages = @(
    @{ Page = 0; File = 'gallery-overview.png' },
    @{ Page = 1; File = 'gallery-components.png' },
    @{ Page = 4; File = 'gallery-charts.png' }
)
foreach ($item in $pages) {
    Start-Gallery "--page $($item.Page) --shot"
    Start-Sleep -Milliseconds $WaitMs
    Capture-Gallery (Join-Path $scratch $item.File)
    Close-Gallery
}

# --- demo mode: capture the first two pages of the automatic cycle -----------
Start-Gallery '--demo --shot'
Start-Sleep -Milliseconds 1200
Capture-Gallery (Join-Path $scratch 'gallery-demo.png')
Start-Sleep -Milliseconds 2000
Capture-Gallery (Join-Path $scratch 'gallery-demo-components.png')
Close-Gallery

Write-Output 'RESULT PASS'
exit 0
