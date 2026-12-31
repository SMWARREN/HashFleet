## Run in an offline disposable Windows VM. The client and miner are both loopback-only.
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
$lab = Start-Job -ScriptBlock {
    $ErrorActionPreference = 'Stop'
    $s = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback,18388)
    $s.ExclusiveAddressUse = $true
    $s.Start()
    'ready'
    $target = 55
    $pool = 'primary.invalid'
    try {
        while ($true) {
            if (!$s.Pending()) { Start-Sleep -Milliseconds 35; continue }
            $client = $s.AcceptTcpClient()
            $client.ReceiveTimeout = 5000
            try {
                $stream = $client.GetStream()
                $reader = [IO.StreamReader]::new($stream)
                $line = $reader.ReadLine()
                $size = 0
                $patch = $null
                while ($header = $reader.ReadLine()) {
                    if ($header -match '^Content-Length: (\d+)') { $size = [int]$Matches[1] }
                }
                if ($size -gt 1024) { throw 'unexpected payload' }
                if ($size -gt 0) {
                    $buf = New-Object char[] $size
                    if ($reader.ReadBlock($buf,0,$size) -ne $size) { throw 'truncated' }
                    $patch = (-join $buf) | ConvertFrom-Json
                }
                if ($line -like 'PATCH /api/system HTTP*' -and $patch.temptarget -eq 54 -and
                    $patch.autofanspeed -eq 1 -and @($patch.PSObject.Properties).Count -eq 2) {
                    $target = 54
                    'cooling'
                } elseif ($line -like 'PUT /api/system/pools/0 HTTP*' -and $patch.stratumURL -ceq 'backup.invalid' -and
                          $patch.stratumPort -eq 3333 -and $patch.stratumUser -ceq 'demo' -and
                          $patch.stratumProtocol -ceq 'SV1' -and $patch.stratumPassword -ceq '*****' -and
                          @($patch.PSObject.Properties).Count -eq 5) {
                    $pool = 'backup.invalid'
                    'pool'
                } elseif ($line -like 'GET /api/system/info HTTP*') {
                    'read'
                } else { throw 'unexpected request' }
                $slot = @{stratumURL=$pool;stratumPort=3333;stratumUser='demo';stratumProtocol='SV1'}
                $body = @{hostname='Virtual Gamma';macAddr='02:00:00:00:00:88';boardVersion='virtual-gamma';version='settings-lab-1';hashRate=1234;temp=48;power=19;autofanspeed=1;temptarget=$target;pools=@($slot);stratumURL=$pool} | ConvertTo-Json -Depth 5 -Compress
                $msg = [Text.Encoding]::ASCII.GetBytes("HTTP/1.1 200 OK`r`nContent-Type: application/json`r`nContent-Length: $($body.Length)`r`nConnection: close`r`n`r`n$body")
                $stream.Write($msg,0,$msg.Length)
            } finally { $client.Close() }
        }
    } finally { $s.Stop() }
}
try {
    for ($i=0; $i -lt 40 -and $lab.ChildJobs[0].Output.Count -lt 1; $i++){ Start-Sleep -Milliseconds 100 }
    if ((Receive-Job $lab) -ne 'ready') {throw 'lab unavailable'}
    Launch
    Expect-Text 'No saved miners'
    Press 'roster.add'
    Fill 'roster.name' 'Virtual Gamma'
    Fill 'roster.address' '127.0.0.1:18388'
    Press 'roster.save'
    Expect-Text 'Cooling target: 55'
    Press 'settings.cooling'
    Fill 'settings.target' '67'
    Press 'settings.review'
    Expect-Text 'Nothing sent.'
    Fill 'settings.target' '54'
    Press 'settings.review'
    Expect-Text 'PATCH http://127.0.0.1:18388/api/system'
    Press 'settings.cancel'
    Expect-Text 'Cancelled.'
    Expect-Text 'Cooling target: 55'
    Press 'settings.cooling'
    Fill 'settings.target' '54'
    Press 'settings.review'
    Expect-Text 'PATCH http://127.0.0.1:18388/api/system'
    Press 'settings.apply'
    Expect-Text 'Settings verified on the miner.'
    Expect-Text 'Cooling target: 54'
    Press 'settings.pool.0'
    Fill 'settings.server' 'backup.invalid'
    Fill 'settings.port' '3333'
    Fill 'settings.worker' 'demo'
    Press 'settings.review'
    Expect-Text 'FULL SLOT REPLACEMENT'
    Expect-Text 'PUT http://127.0.0.1:18388/api/system/pools/0'
    Expect-Text 'backup.invalid'
    Press 'settings.apply'
    Expect-Text 'Settings verified on the miner.'
    # Confirm actual wire state independently of the WinUI status message.
    $check = [Net.WebRequest]::Create('http://127.0.0.1:18388/api/system/info')
    $check.Proxy = $null
    $check.AllowAutoRedirect = $false
    $check.Timeout = 3000
    $response = $check.GetResponse()
    try {
        $info = [IO.StreamReader]::new($response.GetResponseStream()).ReadToEnd() | ConvertFrom-Json
        if ($info.temptarget -ne 54 -or $info.autofanspeed -ne 1 -or $info.pools[0].stratumURL -cne 'backup.invalid') {
            throw 'Simulator did not retain both changes'
        }
    } finally { $response.Close() }
    $events = @(Receive-Job $lab)
    if (($events -join ',') -ne 'read,read,cooling,read,read,pool,read,read') { throw "Unexpected requests: $events" }
    Press 'roster.remove'
    Press 'roster.confirm'
    Expect-Text 'No saved miners'
    'PASS Virtual Gamma: cancelled review sent nothing, 55 to 54 C, slot 0 to backup.invalid, both verified'
} finally {
    if ($p -and !$p.HasExited) { [void]$p.CloseMainWindow() }
    Stop-Job $lab
    Remove-Job $lab
}
