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
