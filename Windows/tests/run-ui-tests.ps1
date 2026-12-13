# -----------------------------------------------------------------------------
# AELibrary/Windows/tests/run-ui-tests.ps1 - compile and gate the headless AethUI
# tests against the local Windows compiler.  Each test is compiled with
# /format:exe, executed, and byte-compared with its .expect file.
# -----------------------------------------------------------------------------
$ErrorActionPreference = 'Stop'

$testsDir = $PSScriptRoot
$repoRoot = Resolve-Path (Join-Path $testsDir '..\..\..')
$compiler = Join-Path $repoRoot 'Aethelium\build\output\aethelc.exe'
$outDir = Join-Path $env:TEMP 'aethui-ui-tests'
New-Item -ItemType Directory -Force -Path $outDir | Out-Null

if (-not (Test-Path $compiler)) {
    Write-Output "FAIL compiler not found: $compiler"
    exit 2
}

$tests = @('UiLayoutTest', 'UiPaintTest', 'UiEventTest', 'UiWidgetTest', 'UiCoreTest')
$failed = 0
foreach ($name in $tests) {
    $source = Join-Path $testsDir "$name.ae"
    $exe = Join-Path $outDir "$name.exe"
    $expectedPath = Join-Path $testsDir "$name.expect"
    & $compiler $source /format:exe /o:$exe | Out-Null
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $exe)) {
        Write-Output "COMPILE FAIL $name"
        $failed = $failed + 1
        continue
    }
    $actual = & $exe
    $code = $LASTEXITCODE
    if ($code -ne 0) {
        Write-Output "RUN FAIL $name (exit $code)"
        $failed = $failed + 1
        continue
    }
    $expected = Get-Content $expectedPath
    $diff = Compare-Object -ReferenceObject $expected -DifferenceObject $actual
    if ($diff.Count -ne 0) {
        Write-Output "DIFF FAIL $name ($($diff.Count) lines)"
        $diff | Select-Object -First 12 | Format-Table -AutoSize | Out-String | Write-Output
        $failed = $failed + 1
        continue
    }
    Write-Output "PASS $name"
}
if ($failed -ne 0) {
    Write-Output "RESULT FAIL $failed"
    exit 1
}
Write-Output 'RESULT PASS'
exit 0
