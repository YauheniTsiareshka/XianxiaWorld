# Compile a test roster in a disposable, isolated Godot project. Never edit the game in place.
param([Parameter(Mandatory=$true)][string]$Godot, [switch]$Compact)
$scenario = if ($Compact) { "compact" } else { "expanded" }
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$project = Join-Path ([System.IO.Path]::GetTempPath()) ("crane-roster-" + [guid]::NewGuid().ToString("N"))
$tests = Join-Path $project "tests"
New-Item -ItemType Directory -Path $tests -Force | Out-Null
Get-ChildItem -LiteralPath $root -File -Filter '*.gd' | Copy-Item -Destination $project
Copy-Item -LiteralPath (Join-Path $root "crane_roster.gd") -Destination (Join-Path $project "default_settlements.gd")
Copy-Item -LiteralPath (Join-Path $PSScriptRoot "${scenario}_roster.gd.txt") -Destination (Join-Path $project "crane_roster.gd")
Copy-Item -LiteralPath (Join-Path $PSScriptRoot "check_hundred_days.gd") -Destination $tests
Copy-Item -LiteralPath (Join-Path $PSScriptRoot "${scenario}_region.gd.txt") -Destination (Join-Path $tests "check.gd")
Set-Content -LiteralPath (Join-Path $project "project.godot") -Value 'config_version=5'
$log = Join-Path $project "check.log"
& $Godot --headless --quit-after 1500 --path $project --log-file $log --script res://tests/check.gd
if ($LASTEXITCODE -ne 0 -or (Select-String -LiteralPath $log -Pattern 'ERROR:|FAIL:' -Quiet) -or
    -not (Select-String -LiteralPath $log -Pattern "PASS: $scenario region" -Quiet)) {
    throw "Failed. See $log"
}
