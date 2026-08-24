# context-check setup (PowerShell) — idempotent. Installs (or upgrades) the
# context-usage watchdog hook and registers it on UserPromptSubmit + Stop, then
# verifies. For native Windows without Git Bash; on macOS, Linux, WSL and Git
# Bash use scripts/setup.sh instead.
# Safe to run on every skill invocation; a wired machine is left untouched.
#
# Usage:
#   .\setup.ps1                # install/verify for this user (%USERPROFILE%\.claude)
#   .\setup.ps1 -Project       # install/verify for this project ($env:CLAUDE_PROJECT_DIR\.claude)
#   .\setup.ps1 -PruneLegacy   # also delete the pre-per-session shared .watchdog.log
#   .\setup.ps1 -Status        # verify only, never write
#
# Exit codes: 0 = ready, 1 = blocked (see error output).
# Targets Windows PowerShell 5.1; no PowerShell 7-only syntax.

[CmdletBinding()]
param(
    [switch]$Project,
    [switch]$Status,
    [switch]$PruneLegacy
)

$ErrorActionPreference = 'Stop'

function Write-Line { param([string]$Text) Write-Host $Text }
function Fail { param([string]$Text) [Console]::Error.WriteLine("context-check setup: $Text"); exit 1 }

# JSON -> nested hashtables/arrays. Windows PowerShell 5.1 has no
# ConvertFrom-Json -AsHashtable, and PSCustomObject trees are awkward to edit.
function ConvertTo-EditableJson {
    param($Node)
    if ($null -eq $Node) { return $null }
    if ($Node -is [string] -or $Node -is [bool] -or $Node -is [int] -or $Node -is [int64] -or $Node -is [double] -or $Node -is [decimal]) {
        return $Node
    }
    if ($Node -is [System.Collections.IDictionary]) {
        $h = @{}
        foreach ($k in $Node.Keys) { $h[[string]$k] = ConvertTo-EditableJson $Node[$k] }
        return $h
    }
    if ($Node -is [System.Collections.IEnumerable]) {
        $list = New-Object System.Collections.ArrayList
        foreach ($item in $Node) { [void]$list.Add((ConvertTo-EditableJson $item)) }
        return , [object[]]$list.ToArray()
    }
    if ($Node -is [psobject]) {
        $h = @{}
        foreach ($p in $Node.PSObject.Properties) { $h[$p.Name] = ConvertTo-EditableJson $p.Value }
        return $h
    }
    return $Node
}

# --- 1. resolve scope --------------------------------------------------------
$skillDir = Split-Path -Parent $PSScriptRoot
$src = Join-Path $skillDir 'hooks\context-check.ps1'
if (-not (Test-Path -LiteralPath $src)) { Fail "bundled hook missing at $src - reinstall the skill folder intact." }

if ($Project) {
    $projRoot = $env:CLAUDE_PROJECT_DIR
    if ([string]::IsNullOrWhiteSpace($projRoot)) { $projRoot = (Get-Location).Path }
    $root = Join-Path $projRoot '.claude'
}
else {
    $root = Join-Path $env:USERPROFILE '.claude'
}
$dest = Join-Path $root 'hooks\context-check.ps1'
$settings = Join-Path $root 'settings.json'
$scopeName = if ($Project) { 'project' } else { 'global' }

# --- 2. hook script ---------------------------------------------------------
$hookState = ''
if (-not (Test-Path -LiteralPath $dest)) {
    if ($Status) { $hookState = 'MISSING' }
    else {
        $destDir = Split-Path -Parent $dest
        if (-not (Test-Path -LiteralPath $destDir)) { New-Item -ItemType Directory -Path $destDir -Force | Out-Null }
        Copy-Item -LiteralPath $src -Destination $dest -Force
        $hookState = 'installed'
    }
}
else {
    $same = ((Get-FileHash -LiteralPath $src -Algorithm SHA256).Hash -eq (Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash)
    if ($same) { $hookState = 'up-to-date' }
    elseif ($Status) { $hookState = 'STALE (differs from bundled version)' }
    else {
        # Keep a timestamped copy of any local edit.
        $bak = "$dest.bak-" + (Get-Date -Format 'yyyyMMddTHHmmss')
        Copy-Item -LiteralPath $dest -Destination $bak -Force
        Copy-Item -LiteralPath $src -Destination $dest -Force
        $hookState = "upgraded (previous version kept at $bak)"
    }
}

# --- 3. settings.json registration (leaves other hooks intact) --------------
# Exec form: powershell.exe is a real executable, so no shell quoting is involved.
$hookArgs = [object[]]@('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $dest)
$config = @{}
if (Test-Path -LiteralPath $settings) {
    $rawSettings = Get-Content -LiteralPath $settings -Raw
    if (-not [string]::IsNullOrWhiteSpace($rawSettings)) {
        try { $config = ConvertTo-EditableJson ($rawSettings | ConvertFrom-Json) }
        catch { Fail "$settings is not valid JSON - fix it first; refusing to overwrite." }
    }
}
if ($null -eq $config -or -not ($config -is [System.Collections.IDictionary])) { $config = @{} }
if (-not $config.ContainsKey('hooks') -or -not ($config['hooks'] -is [System.Collections.IDictionary])) { $config['hooks'] = @{} }

function Test-Registered {
    param($Config, [string]$EventName, [string]$HookPath)
    $hooks = $Config['hooks']
    if (-not $hooks.ContainsKey($EventName)) { return $false }
    foreach ($matcher in @($hooks[$EventName])) {
        if ($null -eq $matcher -or -not ($matcher -is [System.Collections.IDictionary])) { continue }
        if (-not $matcher.ContainsKey('hooks')) { continue }
        foreach ($h in @($matcher['hooks'])) {
            if ($null -eq $h -or -not ($h -is [System.Collections.IDictionary])) { continue }
            $joined = ''
            if ($h.ContainsKey('args') -and $h['args']) { $joined = (@($h['args']) -join ' ') }
            if ($h.ContainsKey('command') -and $h['command']) { $joined = "$($h['command']) $joined" }
            if ($joined -match [regex]::Escape($HookPath)) { return $true }
        }
    }
    return $false
}

$missing = @()
foreach ($ev in @('UserPromptSubmit', 'Stop')) {
    if (-not (Test-Registered -Config $config -EventName $ev -HookPath $dest)) { $missing += $ev }
}

$regState = ''
if ($missing.Count -eq 0) { $regState = 'already registered (UserPromptSubmit + Stop)' }
elseif ($Status) { $regState = 'NOT registered for: ' + ($missing -join ' ') }
else {
    if (-not (Test-Path -LiteralPath $root)) { New-Item -ItemType Directory -Path $root -Force | Out-Null }
    if (Test-Path -LiteralPath $settings) {
        Copy-Item -LiteralPath $settings -Destination ("$settings.bak-" + (Get-Date -Format 'yyyyMMddTHHmmss')) -Force
    }
    foreach ($ev in $missing) {
        $entry = @{
            type          = 'command'
            command       = 'powershell.exe'
            args          = $hookArgs
            timeout       = 10
            statusMessage = 'Checking context usage'
        }
        $existing = @()
        if ($config['hooks'].ContainsKey($ev) -and $config['hooks'][$ev]) { $existing = @($config['hooks'][$ev]) }
        $config['hooks'][$ev] = [object[]]($existing + @{ hooks = [object[]]@($entry) })
    }
    $json = $config | ConvertTo-Json -Depth 20
    try { $null = $json | ConvertFrom-Json } catch { Fail "refusing to write malformed $settings" }
    $tmp = "$settings.tmp"
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($tmp, $json, $utf8NoBom)
    Move-Item -LiteralPath $tmp -Destination $settings -Force
    $regState = 'registered for: ' + ($missing -join ' ')
}

# --- 4. legacy shared log (pre-per-session versions used one file) ----------
$legacyNote = ''
$projForLog = $env:CLAUDE_PROJECT_DIR
if ([string]::IsNullOrWhiteSpace($projForLog)) { $projForLog = (Get-Location).Path }
foreach ($d in @((Join-Path $root 'hooks'), (Join-Path $projForLog '.claude\hooks'))) {
    $legacy = Join-Path $d '.watchdog.log'
    if (-not (Test-Path -LiteralPath $legacy)) { continue }
    if ($PruneLegacy -and -not $Status) {
        Remove-Item -LiteralPath $legacy -Force
        $legacyNote = "removed legacy shared log $legacy"
    }
    else {
        $kb = [int]((Get-Item -LiteralPath $legacy).Length / 1KB)
        $legacyNote = "legacy shared log present: $legacy (${kb}K) - unused now; re-run with -PruneLegacy to delete"
    }
}

# --- 5. report --------------------------------------------------------------
Write-Line "context-check ($scopeName scope, PowerShell)"
Write-Line "  hook:     $dest - $hookState"
Write-Line "  settings: $settings - $regState"
if ($legacyNote) { Write-Line "  note:     $legacyNote" }

# A machine with Git Bash may also have the .sh hook registered; both write the
# same log, so two lines per event would appear. Flag it rather than guess.
if (Test-Registered -Config $config -EventName 'Stop' -HookPath 'context-check.sh') {
    Write-Line "  note:     the bash hook is also registered - remove one to avoid duplicate log lines."
}

$sid = $env:CLAUDE_CODE_SESSION_ID
$logDir = Join-Path $projForLog '.claude\hooks'
$sessionLog = ''
if ($sid) { $sessionLog = Join-Path $logDir ".watchdog-$sid.log" }
if ($sessionLog -and (Test-Path -LiteralPath $sessionLog)) {
    $last = Get-Content -LiteralPath $sessionLog -Tail 1
    Write-Line "  log:      $sessionLog - $last"
}
else {
    $newest = $null
    if (Test-Path -LiteralPath $logDir) {
        $newest = Get-ChildItem -LiteralPath $logDir -Filter '.watchdog-*.log' -Force -File -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending | Select-Object -First 1
    }
    if ($newest) { Write-Line "  log:      no line for this session yet; newest is $($newest.Name)" }
    else { Write-Line '  log:      none yet - the hook writes its first line on the next prompt or turn end.' }
}

if ($hookState -match 'MISSING|STALE' -or $regState -match 'NOT registered') { exit 1 }
exit 0
