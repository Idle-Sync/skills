# Context-usage watchdog (UserPromptSubmit + Stop hooks) — PowerShell port for
# native Windows without Git Bash. Behaviour and log format match
# hooks/context-check.sh exactly.
# Reads hook JSON on stdin, measures real token usage from the session
# transcript, and warns user + model when usage crosses the threshold.
# Logs per-project, per-session to $env:CLAUDE_PROJECT_DIR\.claude\hooks\.watchdog-<session-id>.log
# so the context-check skill can read the real number instead of guessing.
# Config: CLAUDE_CONTEXT_WINDOW (explicit override; when unset the window is
# auto-detected: *opus* -> 1000000; *fable* -> 1000000 when the user settings.json
# pins the [1m] long-context model, else 500000; anything else -> 500000).
# CLAUDE_CONTEXT_WARN_PCT (default 70).
# Targets Windows PowerShell 5.1; no PowerShell 7-only syntax.

$ErrorActionPreference = 'Stop'

try {
    $raw = [Console]::In.ReadToEnd()
    if ([string]::IsNullOrWhiteSpace($raw)) { exit 0 }
    $hookInput = $raw | ConvertFrom-Json

    $tp = $hookInput.transcript_path
    if ([string]::IsNullOrWhiteSpace($tp) -or -not (Test-Path -LiteralPath $tp)) { exit 0 }

    $warnPct = 70
    if ($env:CLAUDE_CONTEXT_WARN_PCT) {
        $parsed = 0
        if ([int]::TryParse($env:CLAUDE_CONTEXT_WARN_PCT, [ref]$parsed)) { $warnPct = $parsed }
    }

    # Last assistant turn's usage = current context footprint (input + cache tokens).
    $used = $null
    $model = $null
    $tail = Get-Content -LiteralPath $tp -Tail 400 -ErrorAction SilentlyContinue
    foreach ($line in $tail) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        try { $entry = $line | ConvertFrom-Json } catch { continue }
        if ($entry.type -ne 'assistant') { continue }
        if ($entry.message -and $entry.message.model) { $model = [string]$entry.message.model }
        $u = $null
        if ($entry.message) { $u = $entry.message.usage }
        if ($null -eq $u) { continue }
        $sum = 0
        foreach ($f in @('input_tokens', 'cache_read_input_tokens', 'cache_creation_input_tokens')) {
            $v = $u.$f
            if ($null -ne $v) { $sum += [int64]$v }
        }
        $used = $sum
    }
    if ($null -eq $used) { exit 0 }

    # The transcript model string never carries the "[1m]" long-context marker
    # (a settings-side pin), so for Fable we consult the user settings file.
    $window = [int64]0
    if ($env:CLAUDE_CONTEXT_WINDOW -and [int64]::TryParse($env:CLAUDE_CONTEXT_WINDOW, [ref]$window) -and $window -gt 0) {
        # explicit override in use
    }
    elseif ($model -like '*opus*') { $window = 1000000 }
    elseif ($model -like '*fable*') {
        $window = 500000
        $userSettings = Join-Path $env:USERPROFILE '.claude\settings.json'
        if (Test-Path -LiteralPath $userSettings) {
            $sc = Get-Content -LiteralPath $userSettings -Raw -ErrorAction SilentlyContinue
            if ($sc -and $sc -match '"model"[^,}]*\[1m\]') { $window = 1000000 }
        }
    }
    else { $window = 500000 }

    $pct = [int][math]::Floor(($used * 100) / $window)
    $evName = [string]$hookInput.hook_event_name
    if ([string]::IsNullOrWhiteSpace($evName)) { $evName = '?' }
    if ([string]::IsNullOrWhiteSpace($model)) { $model = 'unknown-model' }

    # Run-log: proves the hook fired even when below threshold (and aids debugging).
    # Per-SESSION file so concurrent sessions never mix lines. Old session logs
    # are pruned after 7 days.
    $sid = [string]$hookInput.session_id
    if ([string]::IsNullOrWhiteSpace($sid)) { $sid = 'unknown' }
    $projRoot = $env:CLAUDE_PROJECT_DIR
    if ([string]::IsNullOrWhiteSpace($projRoot)) { $projRoot = '.' }
    $logDir = Join-Path $projRoot '.claude\hooks'
    try {
        if (-not (Test-Path -LiteralPath $logDir)) {
            New-Item -ItemType Directory -Path $logDir -Force | Out-Null
        }
        $stamp = Get-Date -Format 'yyyy-MM-ddTHH:mm:ss'
        $line = "$stamp $evName $pct% ($used tokens, window $window, $model)"
        Add-Content -LiteralPath (Join-Path $logDir ".watchdog-$sid.log") -Value $line
        $cutoff = (Get-Date).AddDays(-7)
        Get-ChildItem -LiteralPath $logDir -Filter '.watchdog-*.log' -Force -File -ErrorAction SilentlyContinue |
            Where-Object { $_.LastWriteTime -lt $cutoff } |
            Remove-Item -Force -ErrorAction SilentlyContinue
    }
    catch { }

    if ($pct -lt $warnPct) { exit 0 }

    $warn = [char]0x26A0
    $msg = "$warn Context at $pct% (~$used of $window tokens). Finish the current unit of work, update any handoff/progress docs the project uses, and consider starting a fresh session."

    if ($evName -eq 'UserPromptSubmit') {
        $out = @{
            systemMessage      = $msg
            hookSpecificOutput = @{
                hookEventName     = 'UserPromptSubmit'
                additionalContext = $msg
            }
        }
    }
    else {
        $out = @{ systemMessage = $msg }
    }
    $out | ConvertTo-Json -Compress -Depth 6
    exit 0
}
catch {
    # Never break the session over a diagnostics hook.
    exit 0
}
