# Windows UI Automation smoke test. Run in a disposable offline desktop, e.g.
# .\layout_smoke.ps1 -Executable C:\path\to\hashfleet-windows.exe
param([Parameter(Mandatory)][string]$Executable)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'ui_helpers.ps1')
$p = Start-Process -FilePath $Executable -PassThru
try {
    for ($i = 0; $i -lt 80 -and !$p.MainWindowHandle.ToInt64(); $i++) {
        Start-Sleep -Milliseconds 125
        $p.Refresh()
        if ($p.HasExited) { throw "Preview exited: $($p.ExitCode)" }
    }
    $root = [System.Windows.Automation.AutomationElement]::FromHandle($p.MainWindowHandle)
    Expect-Text '3.02 TH/s'
    $transform = $root.GetCurrentPattern([System.Windows.Automation.TransformPattern]::Pattern)
    $transform.Move(20,20)
    Start-Sleep -Milliseconds 250
    function Size($width,$height) {
        $transform.Resize($width,$height)
        Start-Sleep -Milliseconds 700
    }
    function Bounds($id) { (Wait-Control $id).Current.BoundingRectangle }
    function Check-Columns($count) {
        $first = Bounds 'dashboard.card.1'
        $rail = Bounds 'fleet.search'
        if ($first.IsEmpty -or $rail.IsEmpty -or $rail.Right -ge $first.Left) { throw 'Sidebar and cards are not side by side' }
        $row = @('dashboard.card.1','dashboard.card.2','dashboard.card.3') | ForEach-Object {
            $rect = Bounds $_
            if (!$rect.IsEmpty -and [Math]::Abs($first.Top-$rect.Top) -lt 2) { $rect }
        }
        if (@($row).Count -ne $count) { throw "Expected $count cards in first row, got $(@($row).Count)" }
        for ($i=1; $i -lt $count; $i++) {
            if ($row[$i-1].Right -ge $row[$i].Left) { throw 'Overlapping cards' }
        }
        "PASS $count dashboard columns beside sidebar"
    }
    # TransformPattern uses physical pixels. XAML breakpoints are logical units.
    Size 3200 1500
    $scale = (Bounds 'workspace.sidebar').Width / 300
    if ($scale -lt 1 -or $scale -gt 2.5) { throw "Unexpected DPI scale $scale" }
    Size (1600*$scale) (820*$scale)
    Check-Columns 3
    Press 'dashboard.card.2'
    Expect-Text 'Office Gamma'
    $actions = Bounds 'diagnostics'
    $sim = Bounds 'connect'
    if ($actions.IsEmpty -or $sim.IsEmpty -or $sim.Left -le $actions.Right) { throw 'Missing detail columns' }
    Press 'diagnostics'
    Expect-Text 'Electrical & clocks'
    if ((Bounds 'fleet.search').Right -ge (Bounds 'diagnostics.category.thermal').Left) { throw 'Lost sidebar on diagnostics' }
    Press 'fleet.overview'
    Size (1200*$scale) (820*$scale)
    Check-Columns 2
    Size (850*$scale) (820*$scale)
    Check-Columns 1
    Press 'workspace.toggle'
    Expect-Text 'Show sidebar'
    if (Find-Control 'fleet.search') { throw 'Hidden sidebar is still interactive' }
    Press 'workspace.toggle'
    Check-Columns 1
    Size (500*$scale) (820*$scale)
    Expect-Text 'Fleet menu'
    Press 'workspace.toggle'
    Expect-Text 'Back to content'
    Press 'fleet.miner.3'
    Expect-Text 'Little Supra'
    Expect-Text 'Fleet menu'
    Size (1600*$scale) (820*$scale)
    Press 'fleet.settings'
    Press 'columns.1'
    Press 'settings.overview'
    Check-Columns 1
    Press 'fleet.settings'
    Press 'columns.0'
    Press 'settings.overview'
    Check-Columns 3
    'PASS compact menu, detail groups, navigation, toggle and session override'
} finally { if (!$p.HasExited) { [void]$p.CloseMainWindow() } }
