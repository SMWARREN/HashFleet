# Offline WinUI test. This creates its own loopback fixture and uses a fresh temporary roster.
param([Parameter(Mandatory)][string]$Executable)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'ui_helpers.ps1')
$token = [guid]::NewGuid().ToString().ToUpperInvariant()
function Fill($key, $text) {
    (Wait-Control $key).GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue($text)
}
function Launch {
    $script:p = Start-Process -FilePath $Executable -ArgumentList @('--roster-fixture',$token) -PassThru
    for ($i = 0; $i -lt 80 -and !$p.MainWindowHandle.ToInt64(); $i++) {
        Start-Sleep -Milliseconds 125
        $p.Refresh()
        if ($p.HasExited) { throw "Preview exited: $($p.ExitCode)" }
    }
    $script:root = [System.Windows.Automation.AutomationElement]::FromHandle($p.MainWindowHandle)
    Press 'roster.open'
    Expect-Text 'Loopback test'
}
function Close-Preview {
    if ($p -and !$p.HasExited) {
        [void]$p.CloseMainWindow()
        if (!$p.WaitForExit(5000)) { throw 'Preview did not exit' }
    }
}
$lab = Start-Job -ScriptBlock {
    $ErrorActionPreference = 'Stop'
    $s = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,18388)
    $s.ExclusiveAddressUse = $true
    $s.Start()
    'ready'
    $reads = 0
    try {
        while ($true) {
            if (!$s.Pending()) { Start-Sleep -Milliseconds 30; continue }
            $client = $s.AcceptTcpClient()
            $client.ReceiveTimeout = 3000
            try {
                $stream = $client.GetStream()
                $reader = [IO.StreamReader]::new($stream)
                $line = $reader.ReadLine()
                $line
                if ($line -notlike 'GET /api/system/info HTTP*') { throw 'Not an info GET' }
                while ($reader.ReadLine()) {}
                $reads++
                $mac = if ($reads -eq 4) { '02:00:00:00:00:89' } else { '02:00:00:00:00:88' }
                $body = @{macAddr=$mac;boardVersion='virtual-gamma';version='roster-test-1';hashRate=1234;temp=48;power=19;stratumUser='sensitive-fixture';ssid='sensitive-fixture'} | ConvertTo-Json -Compress
                $crlf = [Environment]::NewLine
                $head = if ($reads -eq 5) { '302 Found' + $crlf + 'Location: http://127.0.0.1:18388/redirect' } else { '200 OK' }
                $data = [Text.Encoding]::ASCII.GetBytes("HTTP/1.1 $head" + $crlf + 'Content-Type: application/json' + $crlf + "Content-Length: $($body.Length)" + $crlf + 'Connection: close' + $crlf + $crlf + $body)
                $stream.Write($data,0,$data.Length)
            } finally { $client.Close() }
        }
    } finally { $s.Stop() }
}
try {
    for ($i = 0; $i -lt 50 -and $lab.ChildJobs[0].Output.Count -lt 1; $i++) { Start-Sleep -Milliseconds 100 }
    if ((Receive-Job $lab) -ne 'ready') { throw 'Fixture unavailable' }
    Launch
    Expect-Text 'No saved miners'
    Press 'roster.add'
    Fill 'roster.name' 'North fixture'
    Fill 'roster.address' 'example.invalid'
    Press 'roster.save'
    Expect-Text 'No request sent'
    Fill 'roster.address' '127.0.0.1:18388'
    Press 'roster.save'
    Expect-Text 'Saved on this PC'
    Expect-Text '1.23 TH/s'
    foreach ($key in @('cooling','pool','connect','fleet.miner.2')) {
        if (Find-Control $key) { throw "Unexpected control: $key" }
    }
    Press 'roster.refresh'
    Expect-Text 'Hardware identity verified'
    Press 'fleet.history'
    Expect-Text '2 samples'
    Press 'metric.Power'
    Expect-Text 'Average 19.0 W'
    Press 'back'
    Press 'fleet.energy'
    Expect-Text '0.46 kWh/day'
    Expect-Text 'Efficiency by miner'
    Expect-Text 'completed miner-minutes'
    Fill 'energy.price' '0.25'
    Press 'energy.price.apply'
    Expect-Text '30 days: 3.42 USD'
    Press 'back'
    Press 'fleet.odds'
    Expect-Text 'Enter difficulty'
    Fill 'odds.difficulty' '100000000000000'
    Press 'odds.difficulty.apply'
    Expect-Text 'chance of at least one block'
    Press 'back'
    'PASS saved fleet trends, energy cost and manual difficulty'
    Press 'history'
    Expect-Text '2 samples'
    Press 'back'
    Press 'diagnostics'
    Press 'diagnostics.category.system'
    Expect-Text 'roster-test-1'
    if (($root.FindAll($scope,$all) | ForEach-Object { $_.Current.Name }) -like '*sensitive-fixture*') { throw 'Private telemetry visible' }
    Press 'back'
    Press 'roster.rename'
    Fill 'roster.name' 'Renamed fixture'
    Press 'roster.save'
    Expect-Text 'Name saved'
    Close-Preview
    'PASS Windows enrollment, manual refresh, private diagnostics, history and rename'
    Launch
    Expect-Text 'Renamed fixture'
    Expect-Text 'No verified reading'
    Press 'fleet.history'
    Expect-Text 'No readings in this window'
    Press 'back'
    Press 'fleet.energy'
    Expect-Text 'Power: Not reported'
    Press 'back'
    Press 'fleet.odds'
    Expect-Text 'Hashrate: Not reported'
    Press 'back'
    'PASS no demo readings after relaunch'
    if (Find-Control 'history') { throw 'Session history leaked across relaunch' }
    Press 'roster.refresh'
    Expect-Text 'Hardware identity verified'
    Press 'roster.refresh'
    Expect-Text 'reading was rejected'
    if (Find-Control 'diagnostics') { throw 'Unverified reading visible' }
    Press 'roster.refresh'
    Expect-Text 'No valid miner response'
    Press 'roster.remove'
    Press 'roster.cancel'
    Expect-Text 'Renamed fixture'
    Press 'roster.remove'
    Press 'roster.confirm'
    Expect-Text 'No saved miners'
    Close-Preview
    Launch
    Expect-Text 'No saved miners'
    Press 'roster.demo'
    Expect-Text 'Demo fleet'
    $requests = @(Receive-Job $lab)
    if ($requests.Count -ne 5 -or ($requests -notlike 'GET /api/system/info HTTP*')) { throw 'Expected exactly five info GETs' }
    'PASS relaunch, changed identity, redirect refusal, removal cancel/confirm, demo separation and no writes'
    Press 'roster.open'
    Press 'roster.add'
    Fill 'roster.name' 'Alert fixture'
    Fill 'roster.address' '127.0.0.1:18388'
    Press 'roster.save'
    Expect-Text 'Saved on this PC'
    Press 'fleet.settings'
    Press 'refresh.15'
    Expect-Text 'Every 15 seconds * Selected'
    Press 'settings.alerts'
    Press 'alerts.edit'
    Fill 'alerts.temperature' '0'
    Fill 'alerts.power' '18'
    Press 'alerts.save'
    Expect-Text 'Enter a whole number'
    Fill 'alerts.temperature' '48'
    Press 'alerts.save'
    Expect-Text 'Alerts saved'
    Press 'activity.overview'
    Press 'dashboard.refresh'
    Expect-Text '1 of 1 verified'
    Expect-Text 'Every 15s on Overview'
    Press 'dashboard.activity'
    Expect-Text 'Temperature reached the alert threshold'
    Expect-Text 'Power reached the alert threshold'
    Press 'activity.event.0'
    Expect-Text 'Alert fixture'
    Press 'fleet.activity'
    Press 'alerts.off'
    Expect-Text 'Thresholds disabled'
    Press 'fleet.settings'
    Press 'refresh.0'
    Press 'settings.overview'
    Expect-Text 'Manual refresh'
    $checks = @(Receive-Job $lab)
    if ($checks.Count -ne 2 -or ($checks -notlike 'GET /api/system/info HTTP*')) { throw 'Expected enrollment and refresh GETs only' }
    'PASS saved refresh, validated thresholds, alert routing, disabling, no writes'
    Press 'fleet.settings'
    Press 'appearance.2'
    Press 'columns.2'
    Press 'settings.essentials'
    Press 'refresh.15'
    Press 'settings.saveDisplay'
    Expect-Text 'Display preferences saved'
    Close-Preview
    Launch
    Expect-Text 'No verified reading'
    Press 'fleet.settings'
    Expect-Text 'Dark * Selected'
    Expect-Text 'Two columns * Selected'
    Expect-Text 'Show full dashboard'
    Expect-Text 'Manual only * Selected'
    Press 'settings.resetDisplay'
    Expect-Text 'Automatic * Selected'
    Expect-Text 'System * Selected'
    Expect-Text 'Switch to essentials'
    if (@(Receive-Job $lab).Count) { throw 'Unexpected network activity on relaunch' }
    'PASS display preferences survive relaunch and reset without saving readings or polling'
} finally {
    Stop-Job $lab
    Remove-Job $lab
    Close-Preview
}
