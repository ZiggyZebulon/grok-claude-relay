#Requires -Version 7.0
# grok-claude-relay setup. Run it in PowerShell 7:  pwsh -File .\setup.ps1
# It checks what's needed, saves your settings, adds a project, and gives you the message to paste into your Grok bot's chat.
# Run it again any time to add another project. It never asks for, reads or stores passwords, keys or logins.
param(
    [string]$ProjectsRoot,
    [string]$ClaudeExe,
    [string]$ClaudeConfigDir,
    [string]$Project,
    [string]$Folder,
    [string]$Bot,
    [string]$Description,
    [switch]$Yes   # accept the defaults without asking (for scripted setups)
)
$ErrorActionPreference = "Stop"
$Root = $PSScriptRoot
$settingsPath = Join-Path $Root "settings.json"
$projectsPath = Join-Path $Root "projects.json"
$Name = '^[a-z0-9][a-z0-9-]{0,39}\z'

function Say([string]$Text, [string]$Color = "Gray") { Write-Host $Text -ForegroundColor $Color }
function Step([string]$Text) { Write-Host ""; Write-Host "== $Text" -ForegroundColor Cyan }
function Stop-Setup([string]$Text) { Write-Host ""; Write-Host $Text -ForegroundColor Red; exit 1 }
function Ask([string]$Question, [string]$Given, [string]$Default) {
    if ($Given) { return $Given.Trim().Trim('"', "'") }
    if ($Yes) { return $Default }
    $answer = "$(Read-Host "$Question$(if ($Default) { " [$Default]" })")".Trim().Trim('"', "'")
    if ($answer) { $answer } else { $Default }
}
function Confirm-Step([string]$Question, [bool]$Default = $true) {
    if ($Yes) { return $Default }
    $answer = "$(Read-Host "$Question $(if ($Default) { '[Y/n]' } else { '[y/N]' })")".Trim()
    if (-not $answer) { return $Default }
    return $answer -match '^(y|yes)$'
}
function Test-Under([string]$Path, [string]$Parent) { $Parent -and "$Path\".StartsWith("$($Parent.TrimEnd('\'))\", [StringComparison]::OrdinalIgnoreCase) }
function Keep($Value, $Default) { if ($null -ne $Value -and "$Value" -ne "") { $Value } else { $Default } }

Say "grok-claude-relay setup" "White"
Say "Lets a Grok bot message Claude Code on this PC about your projects. Nothing here asks for passwords or keys."

# 1. Requirements
Step "1 of 5  Checking what you need"
if (-not $IsWindows) { Stop-Setup "This relay is Windows-only for now." }
Say "PowerShell $($PSVersionTable.PSVersion) OK" "Green"

$existing = if (Test-Path -LiteralPath $settingsPath) { Get-Content -LiteralPath $settingsPath -Raw | ConvertFrom-Json } else { $null }
$found = Keep $existing.claudeExe (Get-Command claude.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
$ClaudeExe = Ask "Path to Claude Code (claude.exe)" $ClaudeExe $found
if (-not $ClaudeExe -or -not (Test-Path -LiteralPath $ClaudeExe -PathType Leaf)) { Stop-Setup "Claude Code (claude.exe) wasn't found. Install it with the native installer from https://code.claude.com, sign in once by running 'claude', then run this setup again." }
if ($ClaudeExe -notlike "*.exe") { Stop-Setup "$ClaudeExe isn't claude.exe. The relay needs the native Claude Code install (claude.exe), not the npm one (claude.ps1 / claude.cmd). Install it from https://code.claude.com." }
$v = & $ClaudeExe --version 2>$null
if ($LASTEXITCODE -ne 0) { Stop-Setup "Claude Code at $ClaudeExe didn't start. Run 'claude' once yourself to check it works." }
Say "Claude Code $v OK" "Green"
Say "Make sure you've signed in to Claude Code at least once (run 'claude' and log in). Bot messages use your Claude plan."

# 2. Settings
Step "2 of 5  Where your projects live"
Say "Claude only works on projects inside this one folder when a bot asks. Pick a folder just for these projects, not your whole user folder."
$defaultRoot = Keep $existing.projectsRoot (Join-Path $HOME "grok-projects")
$ProjectsRoot = [IO.Path]::GetFullPath((Ask "Projects folder" $ProjectsRoot $defaultRoot)).TrimEnd('\')
$homeFull = [IO.Path]::GetFullPath($HOME).TrimEnd('\')
$tooBroad = ($ProjectsRoot.Length -le 3) -or                       # a drive root like D:\
    (Test-Under $homeFull $ProjectsRoot) -or                          # your user folder, or a folder above it like C:\Users
    ($ProjectsRoot -in @([Environment]::GetFolderPath("Desktop"), [Environment]::GetFolderPath("MyDocuments"), "$homeFull\Desktop", "$homeFull\Documents", "$homeFull\OneDrive", $env:OneDrive, $env:OneDriveCommercial)) -or
    (Test-Under $ProjectsRoot $env:SystemRoot) -or (Test-Under $ProjectsRoot $env:ProgramFiles) -or (Test-Under $ProjectsRoot ${env:ProgramFiles(x86)})
if ($tooBroad) { Stop-Setup "$ProjectsRoot is too broad: Claude could reach everything in it. Pick or make a dedicated folder, like $(Join-Path $HOME 'grok-projects')." }
foreach ($cloud in @($env:OneDrive, $env:OneDriveCommercial, "$homeFull\Dropbox", "$homeFull\Google Drive")) {
    if ($cloud -and (Test-Under $Root $cloud)) { Say "Heads-up: this relay folder is inside $cloud, so your message history and settings sync to that cloud. Move the folder elsewhere if you want them to stay on this PC." "Yellow" }
}
if ((Test-Under $Root $ProjectsRoot) -or (Test-Under $ProjectsRoot $Root)) { Stop-Setup "Keep the projects folder and this relay folder ($Root) separate: neither can be inside the other." }
if ($existing.projectsRoot -and $existing.projectsRoot -ne $ProjectsRoot -and (Test-Path -LiteralPath $projectsPath)) {
    Say "Your projects folder was $($existing.projectsRoot). Projects already added there will stop working unless they're inside the new folder." "Yellow"
    if (-not (Confirm-Step "Change it anyway?" $false)) { Stop-Setup "Setup stopped: projects folder unchanged." }
}
if (-not (Test-Path -LiteralPath $ProjectsRoot)) {
    if (Confirm-Step "$ProjectsRoot doesn't exist. Create it?") { New-Item -ItemType Directory $ProjectsRoot | Out-Null } else { Stop-Setup "Setup stopped: no projects folder." }
}

Say ""
Say "Claude config folder: leave blank to use your normal Claude Code settings. Only set it if you keep a separate Claude config (CLAUDE_CONFIG_DIR) for this. Type - to clear a saved one."
$ClaudeConfigDir = Ask "Claude config folder (optional)" $ClaudeConfigDir (Keep $existing.claudeConfigDir "")
if ($ClaudeConfigDir -eq "-") { $ClaudeConfigDir = "" }

$settings = [ordered]@{
    projectsRoot    = $ProjectsRoot
    claudeExe       = $ClaudeExe
    claudeConfigDir = $ClaudeConfigDir
    permissionMode  = Keep $existing.permissionMode "auto"
    maxRunsPerHour  = Keep $existing.maxRunsPerHour 15
    maxRunsPerDay   = Keep $existing.maxRunsPerDay 40
    timeoutMinutes  = Keep $existing.timeoutMinutes 30
    maxTurns        = Keep $existing.maxTurns 50
    python          = Keep $existing.python ""
    bridgePy        = Keep $existing.bridgePy ""
    bridgeConfig    = Keep $existing.bridgeConfig ""
}
$settings | ConvertTo-Json | Set-Content -LiteralPath $settingsPath -Encoding utf8
Say "Saved settings.json" "Green"

# 3. Project
Step "3 of 5  Add a project"
Say "Each project is one folder and one Grok bot. The bot id is a short name you choose for the bot, like 'research-bot'."
$Project = Ask "Project name (lowercase letters, digits, dashes)" $Project ""
if ($Project -cnotmatch $Name) { Stop-Setup "Project names use lowercase letters, digits and dashes, like 'my-site'." }
$Folder = [IO.Path]::GetFullPath((Ask "Project folder" $Folder (Join-Path $ProjectsRoot $Project))).TrimEnd('\')
if (-not (Test-Under $Folder $ProjectsRoot) -or $Folder -eq $ProjectsRoot) { Stop-Setup "The project folder must be a folder inside $ProjectsRoot." }
$Bot = Ask "Bot id" $Bot "$Project-bot"
if ($Bot -cnotmatch $Name) { Stop-Setup "Bot ids use lowercase letters, digits and dashes." }
$dir = $Folder
while ($dir -and (Test-Under $dir $ProjectsRoot)) {
    if ((Test-Path -LiteralPath $dir) -and ((Get-Item -LiteralPath $dir -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) { Stop-Setup "$dir is a link or junction. Use a regular folder for the project." }
    $dir = [IO.Path]::GetDirectoryName($dir)
}
$Description = Ask "What's the project, in a few words (goes in the bot's setup message)" $Description "the $Project project"

$projects = [ordered]@{}
if (Test-Path -LiteralPath $projectsPath) { (Get-Content -LiteralPath $projectsPath -Raw | ConvertFrom-Json -AsHashtable).GetEnumerator() | Sort-Object Key | ForEach-Object { $projects[$_.Key] = $_.Value } }
$state = Join-Path $Root "state\$Project"
foreach ($other in $projects.GetEnumerator()) {
    if ($other.Key -cne $Project -and ((Test-Under $Folder $other.Value.folder) -or (Test-Under $other.Value.folder $Folder))) { Stop-Setup "$Folder overlaps project '$($other.Key)' ($($other.Value.folder)). Each project needs its own separate folder." }
}
if ($projects.Contains($Project)) {
    $old = $projects[$Project]
    if ($old.folder -ne $Folder -or $old.peer -cne $Bot) {
        Say "'$Project' already exists (folder $($old.folder), bot $($old.peer))." "Yellow"
        if (-not (Confirm-Step "Replace it? Its history is set aside and Claude starts a fresh conversation." $false)) { Stop-Setup "Setup stopped: '$Project' unchanged." }
        if (Test-Path -LiteralPath $state) { Move-Item -LiteralPath $state "$state.replaced-$(Get-Date -Format yyyyMMdd-HHmmss)"; Say "Old history moved to $state.replaced-..." }
    }
}
if (-not (Test-Path -LiteralPath $Folder)) { New-Item -ItemType Directory $Folder | Out-Null; Say "Created $Folder" }
$projects[$Project] = [ordered]@{ folder = $Folder; peer = $Bot }
$projects | ConvertTo-Json | Set-Content -LiteralPath $projectsPath -Encoding utf8
$inbox = Join-Path $state "inbox"
New-Item -ItemType Directory -Force $inbox | Out-Null
Say "Added '$Project' (bot '$Bot') to projects.json" "Green"

# 4. Claude's rules
Step "4 of 5  Rules for Claude"
$claudeMd = Join-Path $Folder "CLAUDE.md"
$rules = Get-Content -LiteralPath (Join-Path $Root "templates\claude-rules.md") -Raw
if ((Test-Path -LiteralPath $claudeMd) -and ((Get-Content -LiteralPath $claudeMd -Raw) -match 'Grok bot requests \(grok-claude-relay\)')) {
    Say "$claudeMd already has the Grok bot rules." "Green"
} elseif (Confirm-Step "Add the Grok bot rules to $claudeMd? They tell Claude what a bot may and may not ask for (see templates\claude-rules.md).") {
    Add-Content -LiteralPath $claudeMd $rules -Encoding utf8
    Say "Added the rules to $claudeMd" "Green"
} else {
    Say "Skipped. Without these rules Claude has no limits on what the bot can ask. Add templates\claude-rules.md to the project's CLAUDE.md yourself." "Yellow"
}

$askScript = Join-Path $Root "ask-claude.ps1"
$check = & $askScript -Project $Project -From $Bot -Message "setup check" -DryRun
if ($LASTEXITCODE -ne 0) { Stop-Setup "The relay check failed: $check" }
Say "Relay check passed (nothing was sent to Claude)." "Green"
if (Confirm-Step "Send Claude one real test message now? It uses a little of your Claude plan and takes up to a minute." $false) {
    $reply = & $askScript -Project $Project -From $Bot -Message "Setup test from grok-claude-relay. Reply with exactly: DONE: PONG"
    if ($LASTEXITCODE -eq 0 -and "$reply" -match 'PONG') { Say "Claude replied: $reply" "Green" }
    else { Stop-Setup "The test didn't come back as expected: $reply`nIf it mentions the permission mode, set permissionMode to acceptEdits in settings.json and run setup again." }
}

# 5. The bot's side
Step "5 of 5  Connect your Grok bot"
Say "a) In the Grok desktop app, let this bot run commands on this PC. Choose 'ask me each time' if your version offers it." "White"
Say "   That permission is Grok's, not this relay's: with it, the bot can run any command on this PC, not only ask-claude.ps1." "Yellow"
Say "b) Paste this message into the bot's chat:" "White"
$message = (Get-Content -LiteralPath (Join-Path $Root "templates\bot-setup-message.txt") -Raw).
    Replace("{{DESCRIPTION}}", $Description).Replace("{{SCRIPT}}", $askScript).
    Replace("{{PROJECT}}", $Project).Replace("{{BOT}}", $Bot).Replace("{{INBOX}}", $inbox).Replace("{{FOLDER}}", $Folder)
Say ""
Write-Host $message
try { Set-Clipboard $message; Say "(Copied to your clipboard.)" "Green" } catch { }
Say "c) The bot's first task sends 'Reply with DONE: PONG'. If it tells you Claude replied DONE: PONG, you're set." "White"
Say ""
Say "Optional: to let Claude message the bot too, see 'Optional: Claude messages the bot' in README.md."
Say "Run setup.ps1 again any time to add another project."
