# Run alongside layout_smoke.ps1 on a disposable Windows desktop. No server,
# miner, normal saved roster, external program or network access is required.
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
    Expect-Text 'Demo fleet'
    $root.GetCurrentPattern([System.Windows.Automation.TransformPattern]::Pattern).Resize(1750,1050)
    Start-Sleep -Milliseconds 600
    $rail = (Wait-Control 'workspace.sidebar').Current.BoundingRectangle
    $button = (Wait-Control 'fleet.refresh').Current.BoundingRectangle
    if ($rail.IsEmpty -or $button.IsEmpty -or $button.Top -lt $rail.Bottom-1 -or $button.Right -gt $rail.Right) {
        throw 'Refresh must be pinned below the scrolling navigation pane'
    }
    $overview = (Wait-Control 'fleet.overview').Current.Name
    if ($overview -notlike '*Overview*3.02 TH/s*selected*') { throw 'No selection or total on Overview' }
    $first = (Wait-Control 'fleet.miner.1').Current.Name
    if ($first -notlike '*Workshop Gamma*gamma-demo.invalid*1.22 TH/s*53*C*') { throw 'Missing name, host, rate or temperature' }
    Search 'office-demo'
    if (Find-Control 'fleet.miner.1') { throw 'Host filter retained another row' }
    Press 'fleet.miner.2'
    if ((Wait-Control 'fleet.miner.2').Current.Name -notlike '*selected*') { throw 'Lost selection' }
    Press 'fleet.refresh'
    Expect-Text 'Miner 2'
    Search ''
    'PASS anchored refresh, overview aggregate, host filter, compact metrics and stable selection'
    Press 'fleet.network'
    Expect-Text 'Local readings only'
    Expect-Text 'Pool connections'
    Expect-Text 'Pool difficulty'
    Press 'network.odds'
    Expect-Text 'Network difficulty'
    Expect-Text 'Odds by miner'
    Press 'fleet.achievements'
    Expect-Text 'Best shares'
    Expect-Text 'Paired share counters'
    Expect-Text 'Blocks reported'
    Press 'fleet.about'
    Press 'about.support'
    Expect-Text 'Report a problem'
    Press 'fleet.backup'
    if (Find-Control 'backup.create') { throw 'Exposed saved roster in demo mode' }
    Press 'backup.open'
    Expect-Text 'Loopback test'
    Press 'roster.add'
    Press 'roster.cancel'
    Press 'fleet.backup'
    Expect-Text 'No local backup yet'
    Press 'roster.demo'
    Expect-Text 'Demo fleet'
    'PASS analytics and management destinations, manual add cancellation and demo isolation'
} finally { if (!$p.HasExited) { [void]$p.CloseMainWindow() } }
