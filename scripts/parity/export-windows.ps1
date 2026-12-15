$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Set-Location (Join-Path $PSScriptRoot '../..')
$root = (Get-Location).Path
$framework = Join-Path $env:WINDIR 'Microsoft.NET/Framework64/v4.0.30319'
New-Item -ItemType Directory -Force build/parity | Out-Null
$arguments = @('/nologo', '/target:exe', ('/out:' + (Join-Path $root 'build\parity\Probe.exe')), '/reference:System.dll', '/reference:System.Core.dll',
    ('/reference:' + (Join-Path $framework 'WPF/WindowsBase.dll')), ('/reference:' + (Join-Path $framework 'WPF/PresentationCore.dll')),
    (Join-Path $root 'scripts\parity\Probe.cs'))
foreach ($name in @('HangingMotion', 'BranchReturn', 'VineProjection', 'TomatoAttachment', 'BudBite', 'TravelTiming')) {
    $arguments += Join-Path $root "src\Tomato.Focus\Domain\$name.cs"
}
& (Join-Path $framework 'csc.exe') $arguments
if ($LASTEXITCODE -ne 0) { throw 'Parity probe compilation failed' }
& ./build/parity/Probe.exe tests/platform-parity.csv build/parity/windows.csv
if ($LASTEXITCODE -ne 0) { throw 'Parity probe failed' }
