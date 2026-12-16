#Requires -Version 7.0
# Optional: Claude (in a session you started) messages a project's Grok bot, through the claude-grok-bridge webhook client,
# and logs it so the project's background runs can answer "yes, Claude sent <id>" if the bot asks.
# Kinds: note (FYI, no reply needed), ask (a question; the bot answers with one ask-claude.ps1 call),
#        tell (a task you typed; -OwnerWords must carry your exact words).
param(
    [Parameter(Mandatory)][string]$Project,
    [Parameter(Mandatory)][ValidateSet("tell", "note", "ask")][string]$Kind,
    [Parameter(Mandatory)][string]$Text,
    [Parameter(Mandatory)][string]$Subject,
    [string]$OwnerWords
)
$ErrorActionPreference = "Stop"
$Root = $PSScriptRoot
$MaxPerHour = 10
function Finish([int]$Code, [string]$Msg) { Write-Output $Msg; exit $Code }

if ($env:GROK_RELAY_BOT_RUN) { Finish 1 "REFUSED runs started by a bot don't message bots" }
if ($Project -cnotmatch '^[a-z0-9][a-z0-9-]{0,39}\z') { Finish 1 "REFUSED project name must be lowercase letters, digits, dashes" }
$settingsPath = Join-Path $Root "settings.json"
$projectsPath = Join-Path $Root "projects.json"
if (-not (Test-Path -LiteralPath $settingsPath) -or -not (Test-Path -LiteralPath $projectsPath)) { Finish 1 "REFUSED the relay isn't set up: run setup.ps1 first" }
$cfg = Get-Content -LiteralPath $settingsPath -Raw | ConvertFrom-Json
if (-not $cfg.python -or -not $cfg.bridgePy) { Finish 1 "REFUSED Claude-to-bot messages aren't set up: see 'Optional: Claude messages the bot' in README.md" }
$projects = Get-Content -LiteralPath $projectsPath -Raw | ConvertFrom-Json -AsHashtable
if (-not $projects.ContainsKey($Project)) { Finish 1 "REFUSED '$Project' is not in projects.json" }
$peer = $projects[$Project].peer
if ($Kind -eq "tell" -and -not "$OwnerWords".Trim()) { Finish 1 "REFUSED tell needs -OwnerWords (the user's exact words)" }

$state = Join-Path $Root "state\$Project"
$sentLog = Join-Path $state "sent.log"
if (Test-Path -LiteralPath $sentLog) {
    $now = Get-Date
    $logTime = (Get-Item -LiteralPath $sentLog).LastWriteTime
    $recent = @(Get-Content -LiteralPath $sentLog | Where-Object { $_.Trim() } | ForEach-Object { try { [datetime]($_ | ConvertFrom-Json).at } catch { $logTime } } | Where-Object { ($now - $_).TotalMinutes -lt 60 })
    if ($recent.Count -ge $MaxPerHour) { Finish 1 "REFUSED $MaxPerHour messages for '$Project' in the last hour: each one costs the bot a run. Wait or tell the user." }
}

if ($cfg.bridgeConfig) { $env:GROK_BRIDGE_CONFIG = $cfg.bridgeConfig }
$bridgeArgs = @("-I", $cfg.bridgePy, $Kind, "--to=$peer", "--subject=$Subject", "--ref=project=$Project")
if ($OwnerWords) { $bridgeArgs += "--owner-words=$OwnerWords" }
$bridgeArgs += @("--", $Text)   # after "--", text that starts with "-" stays text
$out = & $cfg.python @bridgeArgs
$code = $LASTEXITCODE
Write-Output $out
if ("$out" -match "SENT id=(\S+)") {
    New-Item -ItemType Directory -Force $state | Out-Null
    $record = [ordered]@{ at = (Get-Date).ToString("o"); id = $Matches[1]; to = $peer; kind = $Kind; subject = $Subject; text = $Text }
    Add-Content -LiteralPath $sentLog ($record | ConvertTo-Json -Compress)
}
exit $code
