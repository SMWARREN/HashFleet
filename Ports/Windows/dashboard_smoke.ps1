# UI Automation only. No network or pre-existing user roster is required.
param([Parameter(Mandatory)][string]$Executable)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'ui_helpers.ps1')
$p = Start-Process -FilePath $Executable -ArgumentList @('--roster-fixture',[guid]::NewGuid().ToString()) -PassThru
try {
    for ($i = 0; $i -lt 80 -and !$p.MainWindowHandle.ToInt64(); $i++) {
        Start-Sleep -Milliseconds 125
        $p.Refresh()
        if ($p.HasExited) { throw "Preview exited: $($p.ExitCode)" }
    }
    $root = [System.Windows.Automation.AutomationElement]::FromHandle($p.MainWindowHandle)
    Expect-Text 'Simulated readings'
    if ((Wait-Control 'dashboard.rate').Current.Name -ne '3.02 TH/s') { throw 'Unexpected fleet total' }
    Expect-Text 'Power: 50.8 W'
    Expect-Text 'Hashrate by miner'
    Expect-Text '7 samples'
    Press 'dashboard.range.1h'
    Expect-Text 'Last hour'
    Press 'dashboard.range.5h'
    Expect-Text 'Last 5 hours'
    Press 'dashboard.range.History'
    Expect-Text 'Last 5 hours'
    Press 'back'
    if ((Wait-Control 'dashboard.range.5h').Current.Name -notlike '*selected*') { throw 'Lost history range' }
    Press 'dashboard.range.1m'
    'PASS hero totals, comparison, chart windows, history handoff and return'
    Press 'dashboard.more.1'
    Expect-Text '4,200 RPM'
    Expect-Text 'Fewer readings for Workshop Gamma'
    Press 'dashboard.more.1'
    Expect-Text 'More readings for Workshop Gamma'
    Press 'dashboard.sort'
    Expect-Text 'Sort: Name'
    $little = (Wait-Control 'dashboard.card.3').Current
    $office = (Wait-Control 'dashboard.card.2').Current
    if ($little.Name -notlike '*Little Supra*638 GH/s*' -or $little.BoundingRectangle.Top -gt $office.BoundingRectangle.Top -or
        ($little.BoundingRectangle.Top -eq $office.BoundingRectangle.Top -and $little.BoundingRectangle.Left -ge $office.BoundingRectangle.Left)) {
        throw 'Sorting lost the original card identity or position'
    }
    Search 'office'
    if ((Wait-Control 'dashboard.rate').Current.Name -ne '3.02 TH/s') { throw 'Search changed the fleet total' }
    Press 'dashboard.action.3'
    Expect-Text 'Little Supra'
    Press 'back'
    Press 'dashboard.card.3'
    Expect-Text 'Miner 3'
    Press 'fleet.overview'
    Press 'dashboard.columns'
    Press 'columns.2'
    Press 'settings.overview'
    Expect-Text 'Sample miners'
    'PASS disclosure, sort identity, filtered totals, card history and layout shortcuts'
    Press 'dashboard.mode'
    Expect-Text 'Loopback test'
    Press 'fleet.overview'
    Expect-Text 'No saved miners'
    if ((Find-Control 'dashboard.card.1') -or (Find-Control 'dashboard.rate') -or (Find-Control 'dashboard.summary')) {
        throw 'Sample data crossed into the saved roster'
    }
    Press 'dashboard.add'
    Press 'roster.cancel'
    Press 'fleet.overview'
    Press 'dashboard.mode'
    Expect-Text 'Simulated readings'
    'PASS disposable empty roster, no sample leak, cancel and return to demo'
} finally { if (!$p.HasExited) { [void]$p.CloseMainWindow() } }
