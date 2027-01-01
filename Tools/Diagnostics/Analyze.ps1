<#
.SYNOPSIS
Reads Olsen Forever diagnostic records saved by /reload or logout.
.DESCRIPTION
Reads quoted OF1 records as data. Defaults to the latest saved session and
its latest profiling run. -Run selects metrics only. Event summaries cover
the retained part of the session. -Trace prints that trace in order and
any possible late bid links, without changing the recorded trace IDs.
All ID arguments are numbers. -Top limits each event summary to 10 by default.
Every report starts with the retained logins and reloads, and the per-module
load and startup times of the selected session, or the latest one recorded.
A login or reload made while profiling also shows the addons with slow
frames in its first ten seconds in the world, and a timeline per second.
.EXAMPLE
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\Tools\Diagnostics\Analyze.ps1 -Path 'C:\captures\OlsenForever.lua'
.EXAMPLE
.\Tools\Diagnostics\Analyze.ps1 -Path 'C:\captures\OlsenForever.lua' -Session 12 -Run 2
.EXAMPLE
.\Tools\Diagnostics\Analyze.ps1 -Path 'C:\captures\OlsenForever.lua' -Session 12 -Trace 42
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory, Position=0)][string]$Path,
    [long]$Session,
    [long]$Run,
    [long]$Trace,
    [ValidateRange(1,5000)][int]$Top = 10
)
$ErrorActionPreference = 'Stop'

# SavedVariables may reorder keys. Always use stored IDs and sequence numbers.
# Accept only the recorder's compact strings, never evaluate Lua or print raw lines.
$file = Get-Item -LiteralPath $Path
$contents = [IO.File]::ReadAllText($file.FullName)
$records = [regex]::Matches($contents, '"(OF1\|[A-Za-z0-9_.|+-]{1,512})"')
$sessions = @{}
$runs = @{}
$events = [Collections.Generic.List[object]]::new()
$metrics = [Collections.Generic.List[object]]::new()
$counters = [Collections.Generic.List[object]]::new()
$boots = @{}
$loads = [Collections.Generic.List[object]]::new()
$wowState = @{}
$wow = [Collections.Generic.List[object]]::new()
$windows = @{}
$slow = [Collections.Generic.List[object]]::new()
$seconds = [Collections.Generic.List[object]]::new()
$invalid = 0
function Get-Ms($text) { if ($text) { [double]$text } }
function Test-WaitName($name) {
    # Earlier OF1 captures used the ordinary module name for wait spans.
    return $name -like '*Wait.*' -or $name -in 'Auction.Search','Auction.Browse','Auction.Purchase'
}
foreach ($record in $records) {
    $f = $record.Groups[1].Value.Split('|')
    try {
        $id = [long]$f[2]
        switch ($f[1]) {
            S {
                if ($f.Length -ne 7) { $invalid++; break }
                $sessions[$id] = [pscustomobject]@{
                    Start = [DateTimeOffset]::FromUnixTimeSeconds([long]$f[3]).UtcDateTime
                    Version = $f[4]; Clock = $f[5]; Overwritten = [long]$f[6]
                }
            }
            E {
                if ($f.Length -ne 14) { $invalid++; break }
                $phase = if ($f[11]) { 'end' } elseif ($f[13] -eq 'Start') { 'start' } else { 'event' }
                $events.Add([pscustomobject]@{
                    Session = $id; Seq = [long]$f[3]; At = [double]$f[4]; Level = $f[5]
                    Name = "$($f[6]).$($f[7])"; Trace = [long]$f[8]; Span = [long]$f[9]
                    Wait = Test-WaitName "$($f[6]).$($f[7])"
                    Phase = $phase; Parent = [long]$f[10]; Duration = $(if ($f[11]) { [double]$f[11] })
                    Value = $f[12]; Outcome = $f[13]
                })
            }
            R {
                if ($f.Length -notin 7,10) { $invalid++; break }
                if ($f.Length -eq 10 -and $f[9] -notin '0','1') { $invalid++; break }
                $n = [long]$f[3]
                $runs["$id/$n"] = [pscustomobject]@{
                    Session = $id; Run = $n; Start = [double]$f[4]
                    Duration = [double]$f[5]; Status = $f[6]
                    Filter = $f[7]; Level = $f[8]; Tracing = $f[9]
                }
            }
            M {
                if ($f.Length -ne 12) { $invalid++; break }
                $metrics.Add([pscustomobject]@{
                    Session = $id; Run = [long]$f[3]; Name = "$($f[4]).$($f[5])"
                    Calls = [long]$f[6]; Total = [double]$f[7]; Min = [double]$f[8]
                    Wait = Test-WaitName "$($f[4]).$($f[5])"
                    Max = [double]$f[9]; Self = [double]$f[10]; Slow = [long]$f[11]
                })
            }
            C {
                if ($f.Length -ne 7) { $invalid++; break }
                $counters.Add([pscustomobject]@{
                    Session = $id; Run = [long]$f[3]; Name = "$($f[4]).$($f[5])"
                    Calls = [long]$f[6]
                })
            }
            B {
                if ($f.Length -ne 9) { $invalid++; break }
                $boots[$id] = [pscustomobject]@{
                    Session = $id; Start = [DateTimeOffset]::FromUnixTimeSeconds([long]$f[3]).UtcDateTime
                    Version = $f[4]; Kind = $f[5]; Clock = $f[6]
                    Login = Get-Ms $f[7]; World = Get-Ms $f[8]
                }
            }
            L {
                if ($f.Length -ne 6) { $invalid++; break }
                $loads.Add([pscustomobject]@{
                    Session = $id; Module = $f[3]; Files = Get-Ms $f[4]; Startup = Get-Ms $f[5]
                })
            }
            V {
                if ($f.Length -ne 6) { $invalid++; break }
                $wowState["$id/$($f[3])"] = [pscustomobject]@{ State = $f[4]; Samples = [long]$f[5] }
            }
            W {
                if ($f.Length -ne 18 -or $f[4] -notin 'own','total','other') { $invalid++; break }
                $wow.Add([pscustomobject]@{
                    Session = $id; Run = [long]$f[3]; Kind = $f[4]; Name = $f[5]; Samples = [long]$f[6]
                    Mean = Get-Ms $f[7]; Max = Get-Ms $f[8]; PeakStart = Get-Ms $f[9]; PeakStop = Get-Ms $f[10]
                    Raw = $f[11..17]
                })
            }
            A {
                if ($f.Length -ne 7) { $invalid++; break }
                $windows[$id] = [pscustomobject]@{
                    State = $f[3]; Seconds = [long]$f[4]; Cost = [double]$f[5]; Skipped = [long]$f[6]
                }
            }
            P {
                if ($f.Length -ne 14 -or $f[3] -notin 'own','total','other') { $invalid++; break }
                $slow.Add([pscustomobject]@{
                    Session = $id; Kind = $f[3]; Name = $f[4]
                    PeakStart = Get-Ms $f[5]; PeakStop = Get-Ms $f[6]; Raw = $f[7..13]
                })
            }
            T {
                if ($f.Length -ne 10) { $invalid++; break }
                $seconds.Add([pscustomobject]@{ Session = $id; Second = [long]$f[3]; Raw = $f[4..9] })
            }
            default { $invalid++ }
        }
    } catch { $invalid++ }
}
if ($invalid) { Write-Warning "Skipped $invalid invalid diagnostic records." }
function Format-Ms($n, $digits = 1) { if ($null -eq $n) { '-' } else { "{0:F$digits}" -f $n } }
if ($boots.Count) {
    # Startup records are kept for the last ten logins and reloads, even quiet ones.
    'Recent logins and reloads (ms from the first Olsen Forever file)'
    '  Session  Started (UTC)         Kind      Version   To login  To world  Suite files  Suite startup  First 10 s'
    foreach ($b in $boots.Values | Sort-Object Session) {
        $mine = @($loads | Where-Object Session -eq $b.Session)
        $files = ($mine | Where-Object { $null -ne $_.Files } | Measure-Object Files -Sum).Sum
        $startup = ($mine | Where-Object { $null -ne $_.Startup } | Measure-Object Startup -Sum).Sum
        # While profiling: frames over 50 ms for the whole game and all addons after entering the world.
        $first = ''
        $w = $windows[$b.Session]
        if ($w) {
            $game = $slow | Where-Object { $_.Session -eq $b.Session -and $_.Name -eq 'WholeGame' } | Select-Object -First 1
            $all = $slow | Where-Object { $_.Session -eq $b.Session -and $_.Name -eq 'AllAddOns' } | Select-Object -First 1
            $first = if ($game -and $all) { 'game {0}, addons {1} over 50 ms' -f $game.Raw[3],$all.Raw[3] } else { '' }
            if ($w.State -ne 'Done') { $first = "$($w.State) $first".Trim() }
        }
        '{0,9}  {1,-20}  {2,-8}  {3,-8} {4,9} {5,9} {6,12} {7,14}  {8}' -f $b.Session,$b.Start.ToString('u'),
            $b.Kind,$b.Version,(Format-Ms $b.Login),(Format-Ms $b.World),(Format-Ms $files),(Format-Ms $startup 2),$first
    }
    $pick = if ($PSBoundParameters.ContainsKey('Session') -and $boots.ContainsKey($Session)) { $Session }
        else { ($boots.Keys | Sort-Object)[-1] }
    "Modules in session $pick ($($boots[$pick].Kind)). Files: first file to ADDON_LOADED. Startup: PLAYER_LOGIN work."
    '       Files    Startup  Module'
    foreach ($l in $loads | Where-Object Session -eq $pick) {
        '{0,12} {1,10}  {2}' -f (Format-Ms $l.Files),(Format-Ms $l.Startup 2),$l.Module
    }
    'To login and To world include other addons and the game loading after Olsen Forever.'
    'Startup - means the module started but its login code stopped before finishing, usually on a Lua error.'
    $w = $windows[$pick]
    if ($w) {
        ''
        $cost = '{0:F2}' -f $w.Cost
        "First seconds in the world, session ${pick}: $($w.State), $($w.Seconds) s read, $cost ms spent reading the game's profiler."
        if ($w.State -in 'Off','Unavailable') { "The game's addon profiler was $($w.State.ToLower()), so nothing was read." }
        if ($w.State -eq 'Cut') { 'Cut means a reload, logout or the end of profiling came first.' }
        if ($w.Skipped) { "$($w.Skipped) loaded addons left out: their names hold characters the saved format cannot." }
        $rows = @($slow | Where-Object Session -eq $pick)
        if ($rows.Count) {
            'Frames over 5, 10, 50, 100, 500 ms and 1 s in the window. "rose to" is the worst frame since the game'
            'started counting, reached in the window. "earlier" means it came before; the game keeps it across'
            'reloads, so it is usually from an earlier reload or the first login.'
            '     >5   >10   >50  >100  >500   >1s  Worst frame          Addon'
            foreach ($r in $rows) {
                $worst = if ($null -ne $r.PeakStop -and $null -ne $r.PeakStart -and $r.PeakStop -gt $r.PeakStart) {
                    'rose to {0:F1}' -f $r.PeakStop } elseif ($null -ne $r.PeakStop) { 'earlier {0:F1}' -f $r.PeakStop } else { '-' }
                $c = $r.Raw | ForEach-Object { if ($_) { $_ } else { '-' } }
                '{0,7}{1,6}{2,6}{3,6}{4,6}{5,6}  {6,-19}  {7}' -f $c[1],$c[2],$c[3],$c[4],$c[5],$c[6],$worst,$r.Name
            }
            'The game charges time to the addon whose frame received the event. Other addons: the ten slowest.'
        }
        $timeline = @($seconds | Where-Object Session -eq $pick | Sort-Object Second)
        if ($timeline.Count) {
            'Each second: frames over 10, 50 and 100 ms'
            '  Second   Game >10  >50 >100   Addons >10  >50 >100'
            foreach ($t in $timeline) {
                $c = $t.Raw | ForEach-Object { if ($_) { $_ } else { '-' } }
                '{0,8}   {1,8} {2,4} {3,4}   {4,10} {5,4} {6,4}' -f $t.Second,$c[0],$c[1],$c[2],$c[3],$c[4],$c[5]
            }
        }
    }
    ''
}
if (!$sessions.Count) {
    if ($boots.Count) { 'No saved event sessions. Warnings, traces or profiles appear here after /reload.'; return }
    throw 'No saved OF1 sessions found. Use /reload or log out after recording.'
}
$ids = @($sessions.Keys | Sort-Object)
if (!$PSBoundParameters.ContainsKey('Session')) { $Session = $ids[-1] }
if (!$sessions.ContainsKey($Session)) {
    if ($boots.ContainsKey($Session)) { "No saved event session for session $Session. It recorded only its startup."; return }
    throw "Choose a retained session from $($ids -join ', ')." }
$s = $sessions[$Session]
$available = @($runs.Values | Where-Object Session -eq $Session | Sort-Object Run)
# A matched wait is timestamped at response entry, before the result scan.
$history = @($events | Where-Object Session -eq $Session | Sort-Object At,Seq)
"Retained sessions  $($ids -join ', ')"
"Session $Session  $($s.Start.ToString('u'))  v$($s.Version)  clock $($s.Clock)"
"Events retained $($history.Count)  overwritten $($s.Overwritten)"

function Format-TraceEvent($e) {
    $line = '{0,12:F3} ms  {1,-7} T{2} P{3} parent {4}  {5}' -f $e.At,$e.Level,$e.Trace,$e.Span,$e.Parent,$e.Name
    if ($null -ne $e.Duration) { $line += '  {0:F3} ms' -f $e.Duration }
    if ($e.Value) { $line += "  value $($e.Value)" }
    if ($e.Outcome) { $line += "  $($e.Outcome)" }
    $line
}

# Match only earlier attempts in this session. Keep auction IDs as decimal
# strings to avoid rounding them. A repeated ID never gives a unique match.
$traceOnly = $PSBoundParameters.ContainsKey('Trace')
function Get-BidCandidate {
    $attempts = @{}
    foreach ($e in $history) {
        if ($e.Name -notin 'Auction.BidAttemptID','Auction.UnmatchedBidSuccess') { continue }
        $key = $e.Value
        $valid = $key -match '^[1-9][0-9]*$'
        if ($e.Name -eq 'Auction.BidAttemptID') {
            if (!$valid) { continue }
            if (!$attempts[$key]) { $attempts[$key] = @{ First = $e; Count = 0; Relevant = $false } }
            $attempts[$key].Count++
            if ($e.Trace -eq $Trace) { $attempts[$key].Relevant = $true }
            continue
        }
        $match = $attempts[$key]
        if ($traceOnly -and $e.Trace -ne $Trace -and !$match.Relevant) { continue }
        $prefix = '{0:F3} ms  T{1} P{2}' -f $e.At,$e.Trace,$e.Span
        if (!$valid) { "$prefix  no usable auction ID" }
        elseif (!$match) { "$prefix  auction $key  no earlier retained attempt" }
        elseif ($match.Count -gt 1) { "$prefix  auction $key  ambiguous ($($match.Count) earlier attempts)" }
        else {
            $bid = $match.First
            "$prefix  auction $key  candidate T$($bid.Trace) P$($bid.Span) at $($bid.At) ms"
        }
    }
}
function Show-BidCandidates {
    $links = @(Get-BidCandidate)
    if (!$links.Count) { return }
    'Unmatched bid confirmations in this session. A shared ID suggests a possible link only. Check mail to verify delivery.'
    if ($traceOnly) { $links } else { $links | Select-Object -Last $Top }
}

if ($traceOnly) {
    $timeline = @($history | Where-Object Trace -eq $Trace)
    if (!$timeline.Count) { throw "No retained events for trace $Trace in session $Session." }
    $root = $timeline | Where-Object { $_.Span -eq $Trace -and $_.Parent } | Select-Object -First 1
    if ($root) {
        $cause = $history | Where-Object Span -eq $root.Parent | Select-Object -First 1
        if ($cause) { "Triggered by T$($cause.Trace) P$($root.Parent)  $($cause.Name)" }
        else { "Parent P$($root.Parent) is outside the retained events." }
    }
    foreach ($e in $timeline) { Format-TraceEvent $e }
    Show-BidCandidates
    return
}

if ($available.Count) {
    "Profiling runs     $($available.Run -join ', ')"
    if (!$PSBoundParameters.ContainsKey('Run')) { $Run = $available[-1].Run }
}
$r = $runs["$Session/$Run"]
if ($r) {
    "Run $Run  $($r.Status)  start $($r.Start) ms  duration $($r.Duration) ms"
    if ($r.Filter) {
        $mode = if ($r.Tracing -eq '1') { 'on' } else { 'off' }
        "Filter $($r.Filter)  logging $($r.Level)  tracing $mode"
    } else { 'Settings unavailable for this older run.' }
    'Totals include nested work and can overlap. Slow counts spans of at least 5 ms.'
    $rows = $metrics | Where-Object { $_.Session -eq $Session -and $_.Run -eq $Run } | Sort-Object Total -Descending
    foreach ($wait in $false,$true) {
        $group = @($rows | Where-Object Wait -eq $wait)
        if (!$group.Count) { continue }
        if ($wait) { 'Asynchronous waits (ms)' } else { 'Local work (ms)' }
        '   Calls  Calls/s     Total      Self      Mean       Min       Max   Slow  Operation'
        foreach ($m in $group) {
            $mean = if ($m.Calls) { $m.Total / $m.Calls } else { '-' }
            $rate = if ($r.Duration) { $m.Calls * 1000 / $r.Duration } else { '-' }
            '{0,8} {1,8:F2} {2,9:F3} {3,9:F3} {4,9:F3} {5,9:F3} {6,9:F3} {7,6}  {8}' -f
                $m.Calls,$rate,$m.Total,$m.Self,$mean,$m.Min,$m.Max,$m.Slow,$m.Name
        }
    }
    'Counters'
    foreach ($c in $counters | Where-Object { $_.Session -eq $Session -and $_.Run -eq $Run } | Sort-Object Calls -Descending) {
        '{0,8}  {1}' -f $c.Calls,$c.Name
    }
    # The game's own addon profiler, read during the run. CPU is the recent average
    # per frame, sampled once a second. Frames over N ms count only this run.
    $state = $wowState["$Session/$Run"]
    if ($state -and $state.State -ne 'on') { "WoW profiler $($state.State) during this run." }
    $wrows = @($wow | Where-Object { $_.Session -eq $Session -and $_.Run -eq $Run })
    if ($wrows.Count) {
        "WoW profiler  $($state.Samples) samples, one a second. CPU per frame in ms. Frames over 5/10/50/100 ms in this run."
        '   CPU mean    CPU max  >5ms >10ms >50ms >100ms  Peak (since login)  Addon'
        function Format-Count($text) { if ($text) { $text } else { '-' } }
        foreach ($kind in 'own','total','other') {
            $group = @($wrows | Where-Object Kind -eq $kind)
            if (!$group.Count) { continue }
            if ($kind -eq 'other') { 'Busiest other addons (mean counts seconds they were not sampled as zero)' }
            foreach ($w in $group | Sort-Object Mean -Descending) {
                $peak = if ($null -eq $w.PeakStop) { '-' }
                    elseif ($null -ne $w.PeakStart -and $w.PeakStop -gt $w.PeakStart) { 'rose to {0:F2}' -f $w.PeakStop }
                    else { 'unchanged {0:F2}' -f $w.PeakStop }
                '{0,11} {1,10} {2,5} {3,5} {4,5} {5,6}  {6,-18}  {7}' -f (Format-Ms $w.Mean 3),(Format-Ms $w.Max 3),
                    (Format-Count $w.Raw[1]),(Format-Count $w.Raw[2]),(Format-Count $w.Raw[3]),(Format-Count $w.Raw[4]),$peak,$w.Name
            }
        }
    }
} elseif ($PSBoundParameters.ContainsKey('Run')) {
    throw "Run $Run is unavailable in session $Session."
} else {
    'No profiling run in this session.'
}
if (!$history.Count) { return }
'Most frequent events in this session'
$history | Group-Object Name,Phase | Sort-Object Count -Descending | Select-Object -First $Top |
    ForEach-Object { '{0,8}  {1}' -f $_.Count,$_.Name }
$spans = $history | Where-Object { $null -ne $_.Duration } | Sort-Object Duration -Descending
foreach ($wait in $false,$true) {
    $group = @($spans | Where-Object Wait -eq $wait | Select-Object -First $Top)
    if (!$group.Count) { continue }
    if ($wait) { 'Longest asynchronous waits in this session' } else { 'Longest local operations in this session' }
    foreach ($e in $group) { Format-TraceEvent $e }
}
Show-BidCandidates
'Latest warnings and errors in this session'
$history | Where-Object { $_.Level -in 'warning','warn','error' } | Select-Object -Last $Top |
    ForEach-Object { Format-TraceEvent $_ }
$settings = @($history | Where-Object { $_.Name -like 'Diagnostics.*' })
if ($settings.Count) {
    'Recording settings changes in this session'
    foreach ($e in $settings) {
        $line = '{0,12:F3} ms  {1,-22} {2}' -f $e.At,$e.Name.Substring(12),$e.Outcome
        if ($e.Value) { $line += "  run $($e.Value)" }
        $line
    }
}
