#requires -Version 5.1
[CmdletBinding()]
param(
    [ValidateRange(1,100000)][int]$Day,
    [string]$ArchiveDirectory,
    [string]$GodotPath = $env:GODOT_PATH,
    [switch]$Restart
)
$ErrorActionPreference = 'Stop'
if (-not $ArchiveDirectory) {
    $run = Get-ChildItem -LiteralPath (Join-Path $PSScriptRoot 'benchmarks') -Directory -Filter 'brotherhood-1000-*' |
        Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'world/day-0020.sav') } |
        Sort-Object Name -Descending | Select-Object -First 1
    if (-not $run) { throw 'No archived run found.' }
    $ArchiveDirectory = Join-Path $run.FullName 'world'
}
if (-not $Day) {
    Get-ChildItem -LiteralPath $ArchiveDirectory -Filter 'day-*.sav' | Select-Object -ExpandProperty BaseName
    $Day = [int](Read-Host 'Day')
}
$path = Join-Path $ArchiveDirectory ('day-{0:D4}.sav' -f $Day)
$absolute = (Resolve-Path -LiteralPath $path).ProviderPath
$options = @('--script','res://tools/play_archive.gd','--',$absolute)
if ($Restart) { $options += '--restart' }
& (Join-Path $PSScriptRoot 'launch.ps1') -GodotPath $GodotPath -GodotArguments $options
