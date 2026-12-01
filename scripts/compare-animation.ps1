[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path $PSScriptRoot -Parent
$baseline = Join-Path $root 'build/animation-baseline'
$testDirectory = Join-Path $baseline 'tests/Tomato.Focus.Verification'
# Run precisely the same measurement harness against the PR base; production
# sources in the baseline remain unchanged. No system preferences are modified.
Copy-Item -LiteralPath (Join-Path $root 'tests/Tomato.Focus.Verification/HangingRenderVerification.cs') -Destination $testDirectory -Force
$program = Join-Path $testDirectory 'Program.cs'
$source = [IO.File]::ReadAllText($program)
if (-not $source.Contains('--hanging-render-smoke')) {
    $marker = '            if (mode == "--self-test")'
    if (-not $source.Contains($marker)) { throw 'Baseline verifier entry point changed; update the comparison adapter.' }
    $source = $source.Replace($marker, "            if (mode == `"--hanging-render-smoke`")`n                return HangingRenderVerification.Run();`n" + $marker)
    [IO.File]::WriteAllText($program, $source, [Text.UTF8Encoding]::new($false))
}
& (Join-Path $baseline 'scripts/build.ps1')
$process = Start-Process -FilePath (Join-Path $baseline 'build/Tomato.Verify.exe') -ArgumentList '--hanging-render-smoke' -PassThru
if (-not $process.WaitForExit(120000)) { $process.Kill(); throw 'Baseline animation timed out.' }
Copy-Item -LiteralPath (Join-Path $baseline 'build/hanging-render-smoke-results.txt') -Destination (Join-Path $root 'build/animation-baseline-results.txt') -Force
Get-Content -LiteralPath (Join-Path $root 'build/animation-baseline-results.txt')
if ($process.ExitCode -ne 0) { throw 'Baseline animation failed.' }
