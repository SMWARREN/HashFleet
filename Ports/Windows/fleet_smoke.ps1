# Windows UI Automation smoke test. Run in a disposable offline desktop, e.g.
# .\fleet_smoke.ps1 -Executable C:\path\to\hashfleet-windows.exe
param([Parameter(Mandatory)][string]$Executable)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes
$scope = [System.Windows.Automation.TreeScope]::Descendants
$all = [System.Windows.Automation.Condition]::TrueCondition
function Find-Control($key) {
    $condition = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::AutomationIdProperty, $key)
    $root.FindFirst($scope, $condition)
}
function Wait-Control($key) {
    for ($i = 0; $i -lt 40; $i++) {
        $el = Find-Control $key
        if ($el) { return $el }
        Start-Sleep -Milliseconds 125
    }
    throw "Missing control: $key"
}
function Press($key) {
    (Wait-Control $key).GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    Start-Sleep -Milliseconds 180
}
function Search($text) {
    (Wait-Control 'fleet.search').GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue($text)
    Start-Sleep -Milliseconds 180
}
function Expect-Text($expected) {
    for ($i = 0; $i -lt 15; $i++) {
        $labels = $root.FindAll($scope,$all) | ForEach-Object { $_.Current.Name }
        if ($labels -like "*$expected*") { return }
        Start-Sleep -Milliseconds 150
    }
    throw "Missing text: $expected"
}
$p = Start-Process -FilePath $Executable -PassThru
try {
    for ($i = 0; $i -lt 80 -and !$p.MainWindowHandle.ToInt64(); $i++) {
        Start-Sleep -Milliseconds 125
        $p.Refresh()
        if ($p.HasExited) { throw "Preview exited: $($p.ExitCode)" }
    }
    $root = [System.Windows.Automation.AutomationElement]::FromHandle($p.MainWindowHandle)
    Expect-Text '3.02 TH/s'
    Expect-Text '50.8 W'
    Press 'fleet.sort'
    Expect-Text 'Sort: Name'
    Search 'supra'
    if (Find-Control 'fleet.miner.1') { throw 'Filter retained the wrong miner' }
    Press 'fleet.miner.3'
    Expect-Text 'Miner 3'
    Expect-Text '638 GH/s'
    Expect-Text '12.4 W'
    Search 'none'
    Expect-Text 'No matching miners'
    Search ''
    Press 'fleet.miner.2'
    Expect-Text 'Miner 2'
    Expect-Text '1.16 TH/s'
    'PASS fleet totals, sort, filter, empty, clear and device identity'
    Press 'history'
    Press 'history.1m'
    Expect-Text '7 samples'
    Expect-Text 'Hashing 18 of last 24 hours'
    Press 'metric.Temperature'
    Expect-Text '1 sample'
    Expect-Text 'One observation'
    Expect-Text '56.0'
    Press 'metric.Hashrate'
    Press 'history.24h'
    Expect-Text '4 missing'
    Expect-Text '2 at zero'
    Press 'back'
    Press 'fleet.history'
    Expect-Text 'Demo fleet'
    Press 'history.5h'
    Expect-Text 'Last 5 hours'
    Press 'metric.Power'
    Expect-Text '50.8 W'
    if (Find-Control 'metric.Temperature') { throw 'Fleet temperatures cannot be added' }
    Press 'back'
    'PASS per-miner and aggregate charts and hourly activity'
    Press 'diagnostics'
    Press 'diagnostics.category.thermal'
    Expect-Text '56 '
    Press 'diagnostics.category.system'
    Expect-Text 'Demo fixture'
    Press 'back'
    Press 'fleet.energy'
    Expect-Text '1.22 kWh/day'
    Press 'back'
    Press 'fleet.odds'
    Press 'odds.365'
    Expect-Text '365 days'
    Press 'back'
    'PASS selected diagnostics, energy estimate and odds periods'
    Press 'fleet.reports'
    Expect-Text 'Miner 3'
    Press 'report.save'
    Expect-Text 'Saved: '
    $label = $root.FindAll($scope,$all) | ForEach-Object { $_.Current.Name } | Where-Object { $_ -like 'Saved: *' } | Select-Object -First 1
    $path = $label.Substring(7)
    if ([IO.Path]::GetFileName($path) -notmatch '^HashFleet-demo-[0-9a-f-]{36}\.csv$') { throw 'Unexpected export file' }
    $data = Get-Content -LiteralPath $path -Raw
    if ($data -match 'Workshop|Office|Supra|\.invalid|stratum' -or @($data | ConvertFrom-Csv).Count -ne 3) { throw 'Unsafe or incomplete export' }
    Press 'back'
    Expect-Text 'Miner 2'
    'PASS anonymous three-row CSV and return navigation'
} finally {
    if (!$p.HasExited) { [void]$p.CloseMainWindow() }
}
