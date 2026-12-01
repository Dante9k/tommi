[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path $PSScriptRoot -Parent
$exe = Join-Path $root 'build/Tomato.Verify.exe'
$results = Join-Path $root 'build/desktop-results.txt'
'Native desktop checks (isolated state and fake startup registration)' | Set-Content -LiteralPath $results
# Audio hardware and mixed-DPI physical monitors still require target-device testing.
foreach ($mode in @('--render-return', '--focus-smoke', '--settings-smoke', '--language-smoke', '--hanging-smoke', '--hanging-render-smoke', '--hanging-input-smoke', '--hanging-timeout-smoke')) {
    $started = [DateTime]::UtcNow
    $process = Start-Process -FilePath $exe -ArgumentList $mode -PassThru
    if (-not $process.WaitForExit(120000)) {
        $process.Kill()
        throw "Desktop verification timed out: $mode"
    }
    Get-ChildItem -Path (Join-Path $root 'build/*results.txt') | Where-Object LastWriteTimeUtc -ge $started | ForEach-Object { Get-Content -LiteralPath $_.FullName }
    if ($process.ExitCode -ne 0) { throw "Desktop verification failed: $mode (exit $($process.ExitCode))" }
    "PASS $mode" | Tee-Object -FilePath $results -Append
}
Get-Content -LiteralPath (Join-Path $root 'build/hanging-smoke-results.txt')
