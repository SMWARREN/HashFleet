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
    Press 'fleet.settings'
    Press 'appearance.2'
    Expect-Text 'Dark * Selected'
    Press 'settings.essentials'
    Expect-Text 'Show full dashboard'
    Press 'settings.guide'
    Expect-Text 'Lesson 1 of'
    Press 'guide.next'
    Expect-Text 'Lesson 2 of'
    Press 'guide.previous'
    Expect-Text 'Lesson 1 of'
    Press 'guide.exit'
    Press 'fleet.settings'
    Press 'settings.essentials'
    Press 'settings.overview'
    Press 'dashboard.card.1'
    foreach ($id in @('detail.conditions','detail.hashrateTrend','detail.activity','detail.shares','detail.pool')) {
        [void](Wait-Control $id)
    }
    Press 'fleet.activity'
    if (Find-Control 'alerts.edit') { throw 'Sample alert configuration leaked' }
    Press 'activity.sample.1'
    Expect-Text 'Mining activity'
    Press 'back'
    'PASS dark appearance, essentials, guided lessons, miner readings and activity history'
    Press 'fleet.reports'
    Press 'report.pdf'
    Expect-Text 'Saved: '
    $label = $root.FindAll($scope,$all) | ForEach-Object { $_.Current.Name } | Where-Object { $_ -like 'Saved: *' } | Select-Object -First 1
    $path = $label.Substring(7)
    if ([IO.Path]::GetFileName($path) -notmatch '^HashFleet-demo-[0-9a-f-]{36}\.pdf$') { throw 'Unexpected export file' }
    $pdf = [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($path))
    if (!$pdf.StartsWith('%PDF-1.4') -or !$pdf.TrimEnd().EndsWith('%%EOF') -or $pdf -notmatch 'Miner 3' -or
        $pdf -notmatch 'DEMO / SIMULATED READINGS' -or $pdf -match 'Workshop|Office|Supra|\.invalid|stratum') {
        throw 'Unsafe or incomplete PDF'
    }
    'PASS private PDF with three demo rows'
} finally { if (!$p.HasExited) { [void]$p.CloseMainWindow() } }
