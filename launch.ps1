#requires -Version 5.1
[CmdletBinding()]
param(
    [string]$GodotPath = $env:GODOT_PATH,
    [string[]]$GodotArguments = @()
)

$ErrorActionPreference = 'Stop'
$gameDirectory = Join-Path $PSScriptRoot 'game'

if (-not (Test-Path -LiteralPath (Join-Path $gameDirectory 'project.godot') -PathType Leaf)) {
    throw "Godot project not found in '$gameDirectory'. Keep launch.ps1 in the project root."
}

if ($GodotPath) {
    if (-not (Test-Path -LiteralPath $GodotPath -PathType Leaf)) {
        throw "Godot executable not found at '$GodotPath'."
    }
    $GodotPath = (Resolve-Path -LiteralPath $GodotPath).ProviderPath
} else {
    $portableRelativePath = '.codex\visualizations\2026\12\08\01a254db-1a37-7ea0-873c-49e686a6bfa1\godot-runtime\Godot_v4.6.1-stable_win64.exe'
    $portableGodot = Join-Path ([Environment]::GetFolderPath('UserProfile')) $portableRelativePath
    if (Test-Path -LiteralPath $portableGodot -PathType Leaf) {
        $GodotPath = $portableGodot
    } else {
        $godotCommand = Get-Command -Name godot.exe, godot4.exe -CommandType Application -ErrorAction SilentlyContinue |
            Select-Object -First 1
        if (-not $godotCommand) {
            throw 'Godot executable not found. Run .\launch.ps1 -GodotPath "C:\path\to\Godot.exe".'
        }
        $GodotPath = $godotCommand.Source
    }
}

& $GodotPath --path $gameDirectory @GodotArguments | Out-Host
exit $LASTEXITCODE
