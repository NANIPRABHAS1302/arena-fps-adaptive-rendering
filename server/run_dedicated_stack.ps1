<#
.SYNOPSIS
Starts the ARENA X Online Lobby Directory (Python HTTP REST on port 8085) and
prints or launches the Godot 4 headless dedicated server for local Windows testing.
#>
param(
    [string]$GodotExe = "",
    [int]$Port = 7777,
    [ValidateSet("SOLO", "DUO", "SQUAD")]
    [string]$Mode = "SOLO",
    [int]$Seed = 42,
    [string]$RoomCode = "ARX-01",
    [int]$DirectoryPort = 8085,
    [int]$AutoStartSec = 10
)

$ProjectRoot = Split-Path -Parent $PSScriptRoot
$DirectoryScript = Join-Path $PSScriptRoot "lobby_directory.py"
$DirectoryUrl = "http://127.0.0.1:$DirectoryPort"

Write-Host "=== ARENA X Dedicated Server Stack (M10) ===" -ForegroundColor Cyan
Write-Host "Project Root : $ProjectRoot"
Write-Host "Directory URL: $DirectoryUrl"
Write-Host "Room Code    : $RoomCode ($Mode, Seed=$Seed, UDP Port=$Port)"
Write-Host ""

# 1. Start Python Lobby Directory in a dedicated PowerShell window
Write-Host "[1/2] Starting Online Lobby Directory on port $DirectoryPort..." -ForegroundColor Green
Start-Process -FilePath "python" -ArgumentList "`"$DirectoryScript`" --port $DirectoryPort" -WorkingDirectory $ProjectRoot

Start-Sleep -Seconds 1

$DedicatedArgs = @(
    "--headless",
    "--path", "`"$ProjectRoot`"",
    "--",
    "--dedicated-server",
    "--port=$Port",
    "--mode=$Mode",
    "--seed=$Seed",
    "--room-code=$RoomCode",
    "--directory-url=$DirectoryUrl",
    "--auto-start-sec=$AutoStartSec",
    "--max-players=10"
)
$ArgString = $DedicatedArgs -join " "

# 2. Launch Godot headless dedicated server if -GodotExe is provided or found on PATH
if ([string]::IsNullOrWhiteSpace($GodotExe)) {
    $Found = Get-Command "godot" -ErrorAction SilentlyContinue
    if ($null -ne $Found) {
        $GodotExe = $Found.Source
    }
}

if (-not [string]::IsNullOrWhiteSpace($GodotExe) -and (Test-Path $GodotExe)) {
    Write-Host "[2/2] Launching Godot Headless Dedicated Server..." -ForegroundColor Green
    Write-Host "Command: `"$GodotExe`" $ArgString" -ForegroundColor DarkGray
    & $GodotExe --headless --path $ProjectRoot -- --dedicated-server "--port=$Port" "--mode=$Mode" "--seed=$Seed" "--room-code=$RoomCode" "--directory-url=$DirectoryUrl" "--auto-start-sec=$AutoStartSec" "--max-players=10"
} else {
    Write-Host "[2/2] Lobby Directory is running. Launch Godot headless server with:" -ForegroundColor Yellow
    Write-Host "  `"<path-to-Godot_v4.7.2_win64_console.exe>`" $ArgString" -ForegroundColor White
    Write-Host ""
    Write-Host "Or re-run this script with: .\server\run_dedicated_stack.ps1 -GodotExe `"C:\path\to\Godot_v4.7.2_win64_console.exe`"" -ForegroundColor DarkGray
}
