param(
    [Parameter(Mandatory = $true)][string] $Executable,
    [switch] $DiscoveryTests,
    [string] $ConsoleHarness
)

$ErrorActionPreference = 'Stop'
$Executable = (Resolve-Path -LiteralPath $Executable).Path
$utf8 = New-Object System.Text.UTF8Encoding($false, $true)
$fixture = '{"hostname":"bitaxe-fixture","hashRate":"1420.5","power":19.25,"temp":51.5,"fixtureCounter":9007199254740993,"fixtureNullable":null,"sharesAccepted":16,"bestDiff":"124M"}'
$fixtureAppData = Join-Path ([IO.Path]::GetTempPath()) ('hashfleet-cli-test-' + [Guid]::NewGuid().ToString('N'))

function Assert($Condition, [string] $Message) {
    if (-not $Condition) { throw $Message }
}

function Start-Cli([string] $Arguments, [string] $DiscoveryProxy, [string] $Program = $Executable, [string] $LabRelay) {
    $start = New-Object System.Diagnostics.ProcessStartInfo
    $start.FileName = $Program
    $start.Arguments = $Arguments
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardInput = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $start.StandardOutputEncoding = $utf8
    $start.StandardErrorEncoding = $utf8
    # An RGB-capable terminal hint must not override the redirected-output guard.
    $start.EnvironmentVariables.Remove('NO_COLOR')
    $start.EnvironmentVariables.Remove('HTTP_PROXY')
    $start.EnvironmentVariables.Remove('ALL_PROXY')
    $start.EnvironmentVariables.Remove('HASHFLEET_LAB_RELAY')
    $start.EnvironmentVariables['WT_SESSION'] = 'f2409255-628a-4cdd-bd23-a112a3bd9f05'
    $start.EnvironmentVariables['NO_PROXY'] = '127.0.0.1'
    $start.EnvironmentVariables['LOCALAPPDATA'] = $fixtureAppData
    if ($DiscoveryProxy) { $start.EnvironmentVariables['HTTP_PROXY'] = $DiscoveryProxy }
    if ($LabRelay) { $start.EnvironmentVariables['HASHFLEET_LAB_RELAY'] = $LabRelay }
    $process = [Diagnostics.Process]::Start($start)
    $process.StandardInput.Close()
    @{ Process = $process; Out = $process.StandardOutput.ReadToEndAsync(); Err = $process.StandardError.ReadToEndAsync() }
}

function Stop-Cli($Run) {
    if ($null -ne $Run) {
        if (-not $Run.Process.HasExited) { $Run.Process.Kill() }
        $Run.Process.Dispose()
    }
}

function Read-Cli($Run, [int] $ExpectedExit) {
    Assert ($Run.Process.WaitForExit(12000)) 'HashFleet did not finish within 12 seconds.'
    $out = $Run.Out.GetAwaiter().GetResult()
    $err = $Run.Err.GetAwaiter().GetResult()
    $exit = $Run.Process.ExitCode
    Assert ($exit -eq $ExpectedExit) "Expected exit $ExpectedExit, got $exit. stderr: $err"
    Assert (-not $out.Contains([string][char]27)) 'Redirected output emitted terminal controls.'
    @{ Out = $out; Err = $err }
}

function Invoke-Cli([string] $Arguments, [int] $ExpectedExit, [string] $DiscoveryProxy) {
    $run = Start-Cli $Arguments $DiscoveryProxy
    try { Read-Cli $run $ExpectedExit } finally { Stop-Cli $run }
}

function Start-Loopback {
    $listener = New-Object System.Net.Sockets.TcpListener([Net.IPAddress]::Loopback, 0)
    $listener.Start()
    $listener
}

function Send-Fixture($Listener, [string] $Status, [string] $Body, [string] $Location,
    [string] $Path = '/api/system/info', [string] $Method = 'GET', [string] $ExpectedHostname, [string] $LabMarker) {
    $connection = $Listener.AcceptTcpClientAsync()
    Assert ($connection.Wait(8000)) "HashFleet did not send $Method $Path to the loopback fixture."
    $client = $connection.GetAwaiter().GetResult()
    try {
        $stream = $client.GetStream()
        $stream.ReadTimeout = 3000
        $reader = New-Object System.IO.StreamReader($stream, [Text.Encoding]::ASCII)
        try {
            $pattern = '^' + $Method + ' ' + [regex]::Escape($Path) + ' HTTP/1\.[01]$'
            Assert (($reader.ReadLine()) -cmatch $pattern) "Expected only $Method $Path."
            $headers = @()
            $endOfHeaders = $false
            for ($i = 0; $i -lt 48; $i++) {
                $line = $reader.ReadLine()
                if ($null -eq $line) { break }
                if ($line -eq '') { $endOfHeaders = $true; break }
                $headers += $line
            }
            Assert $endOfHeaders 'Missing end of fixture request headers.'
            Assert (($headers -match '^(Cookie|Authorization):').Count -eq 0) 'Unexpected credentials sent to the fixture.'
            if ($Method -ceq 'PATCH') {
                Assert (($headers -match '^Content-Type:\s*application/json\s*$').Count -eq 1) 'PATCH was not JSON.'
                $size = @($headers -match '^Content-Length:\s*[1-9][0-9]{0,3}\s*$')
                Assert ($size.Count -eq 1) 'PATCH had no bounded content length.'
                $length = [int]($size[0].Split(':', 2)[1].Trim())
                $buffer = New-Object char[] $length
                Assert ($reader.ReadBlock($buffer, 0, $length) -eq $length) 'Incomplete PATCH body.'
                $patch = ConvertFrom-Json (-join $buffer)
                Assert (@($patch.PSObject.Properties).Count -eq 1 -and $patch.hostname -ceq $ExpectedHostname) 'PATCH did not contain just the staged hostname.'
            }
            $data = $utf8.GetBytes($Body)
            $redirect = if ($Location) { "Location: $Location`r`n" } else { '' }
            $marker = if ($LabMarker) { "X-HashFleet-Lab: $LabMarker`r`n" } else { '' }
            $head = [Text.Encoding]::ASCII.GetBytes("HTTP/1.1 $Status`r`nContent-Type: application/json`r`nContent-Length: $($data.Length)`r`n${redirect}${marker}Connection: close`r`n`r`n")
            $stream.Write($head, 0, $head.Length)
            $stream.Write($data, 0, $data.Length)
            $stream.Flush()
        } finally { $reader.Dispose() }
    } finally { $client.Dispose() }
}

function Invoke-Status([string] $Options, [int] $ExpectedExit, [string] $Status, [string] $Body, [string] $Location) {
    $listener = Start-Loopback
    $run = $null
    try {
        $run = Start-Cli "status $Options 127.0.0.1:$($listener.LocalEndpoint.Port)"
        Send-Fixture $listener $Status $Body $Location
        $result = Read-Cli $run $ExpectedExit
        Assert (-not $listener.Pending()) 'An unexpected second request reached the fixture.'
        Assert ($result.Err -eq '') 'Status unexpectedly wrote to stderr.'
        $result.Out
    } finally {
        Stop-Cli $run
        $listener.Stop()
    }
}

Assert ((Invoke-Cli '--help' 0).Out -match 'Windows preview: HTTP discovery') 'Windows help did not describe discovery.'
Assert ((Invoke-Cli '--help' 0).Out -match 'hashfleet scan') 'Windows help did not list the explicit scan command.'
Assert ((Invoke-Cli 'logo' 0).Out -match 'HASH FLEET') 'Monochrome logo is missing.'
Assert ((Invoke-Cli 'status --json --details' 64).Err -match 'alternative output formats') 'Conflicting flags were not explained.'
Assert ((Invoke-Cli 'scan 127.0.0.1' 64).Err -match 'takes no miner hosts') 'Explicit scan accepted a miner host.'
Assert ((Invoke-Cli 'scan --lab --json' 69).Err -match 'HASHFLEET_LAB_RELAY') 'Lab scan did not refuse missing setup.'
Assert ((Invoke-Cli 'watch --demo' 64).Err -match 'interactive terminal') 'A redirected demo did not reject a pipe.'
$settingsPipe = Start-Loopback
try {
    $blocked = Invoke-Cli "settings 127.0.0.1:$($settingsPipe.LocalEndpoint.Port)" 64
    Assert ($blocked.Out -eq '' -and $blocked.Err -match 'settings need an interactive terminal' -and -not $settingsPipe.Pending()) 'Redirected settings did not stop before networking.'
} finally { $settingsPipe.Stop() }
Write-Output 'PASS: help, monochrome logo, invalid flags, and non-interactive demo/settings refusal'

$json = Invoke-Status '--json' 0 '200 OK' $fixture
$miner = ($json | ConvertFrom-Json).miners[0]
Assert ($miner.info.hashRate -eq '1420.5' -and $miner.info.power -eq 19.25) 'The shared status path lost the firmware measurements.'
Assert ($miner.info.fixtureCounter -eq 9007199254740993L) 'The raw 64-bit counter changed.'
Assert ($null -ne $miner.info.PSObject.Properties['fixtureNullable'] -and $null -eq $miner.info.fixtureNullable) 'An explicit null firmware field was lost.'
$detail = Invoke-Status '--details' 0 '200 OK' $fixture
Assert ($detail -match '1/1 online' -and $detail -match 'ONLINE' -and $detail.Contains(([string][char]0x00B0 + 'C'))) 'The detailed status table is missing expected rows or UTF-8.'
Write-Output 'PASS: real loopback HTTP, shared status JSON, exact raw counters and nulls, and UTF-8 details'

$offline = (Invoke-Status '--json' 1 '503 Service Unavailable' '{"error":"fixture offline"}' | ConvertFrom-Json).miners[0]
Assert ($offline.error -match 'fixture offline' -and $null -eq $offline.info) 'An HTTP failure did not remain offline.'
$target = Start-Loopback
try {
    foreach ($status in '301 Moved Permanently', '302 Found', '307 Temporary Redirect', '308 Permanent Redirect') {
        $code = $status.Split(' ')[0]
        foreach ($location in '/must-not-be-called', "http://127.0.0.1:$($target.LocalEndpoint.Port)/must-not-be-called") {
            $redirect = (Invoke-Status '--json' 1 $status '{"error":"fixture redirect"}' $location | ConvertFrom-Json).miners[0]
            Assert ($redirect.error -match $code -and -not $target.Pending()) "The CLI followed or hid the HTTP $code redirect."
        }
    }
} finally { $target.Stop() }
Write-Output 'PASS: offline exit code and same-origin and cross-origin HTTP 301/302/307/308 redirect refusal'

$proxy = Start-Loopback
try {
    $blocked = Invoke-Cli 'status --json' 69 "http://127.0.0.1:$($proxy.LocalEndpoint.Port)"
    Assert ($blocked.Out -eq '' -and $blocked.Err -match 'Automatic discovery needs .* no HTTP proxy' -and -not $proxy.Pending()) 'No-host status did not refuse automatic discovery with a proxy.'
} finally { $proxy.Stop() }
Write-Output 'PASS: no-host discovery refuses a configured HTTP proxy before sending a request'

$saved = Start-Loopback
$lab = Start-Loopback
$run = $null
$labRun = $null
try {
    $directory = Join-Path $fixtureAppData 'HashFleet'
    $file = Join-Path $directory 'fleet.json'
    [void][IO.Directory]::CreateDirectory($directory)
    $device = @{ id = [Guid]::NewGuid().ToString(); name = 'Saved fixture'; address = "127.0.0.1:$($saved.LocalEndpoint.Port)" }
    [IO.File]::WriteAllText($file, (ConvertTo-Json -InputObject @($device) -Compress), $utf8)
    $run = Start-Cli 'status --json' 'http://127.0.0.1:1'
    Send-Fixture $saved '200 OK' $fixture
    $result = Read-Cli $run 0
    $miners = ($result.Out | ConvertFrom-Json).miners
    Assert ($miners.Count -eq 1 -and $miners[0].device.name -eq $device.name -and $miners[0].device.id -eq $device.id) 'No-host status did not use the saved device.'
    Assert (-not $saved.Pending()) 'Unexpected repeat request to the configured miner.'

    $labPort = $lab.LocalEndpoint.Port
    $labRelay = "127.0.0.1:${labPort}-${labPort}"
    $before = [IO.File]::ReadAllText($file)
    $labRun = Start-Cli 'scan --lab --json' '' $Executable $labRelay
    Send-Fixture $lab '200 OK' $fixture -LabMarker 'prerelease-read-only'
    $found = Read-Cli $labRun 0
    $miners = ($found.Out | ConvertFrom-Json).miners
    Assert ($found.Err -eq '' -and $miners.Count -eq 1 -and $miners[0].device.name -eq 'bitaxe-fixture') 'Lab scan did not discover its marked virtual miner.'
    Assert (-not $saved.Pending() -and -not $lab.Pending() -and [IO.File]::ReadAllText($file) -ceq $before) 'Lab scan reused or modified the saved fleet.'

    foreach ($invalid in '{', '[] padded', (ConvertTo-Json -InputObject @($device, $device) -Compress), (' ' * 65537)) {
        [IO.File]::WriteAllText($file, $invalid, $utf8)
        $failure = Invoke-Cli 'status --json' 1 'http://127.0.0.1:1'
        Assert ($failure.Out -eq '' -and $failure.Err -match 'fleet\.json.*Automatic discovery was not run') 'Invalid inventory fell through instead of stopping.'
    }
    $override = Invoke-Status '--json' 0 '200 OK' $fixture | ConvertFrom-Json
    Assert ($override.miners.Count -eq 1 -and $override.miners[0].device.address -match '^127\.0\.0\.1:') 'An explicit host did not override the saved fleet.'
    [IO.File]::WriteAllText($file, '[]', $utf8)
    $empty = (Invoke-Cli 'status --json' 0 'http://127.0.0.1:1').Out | ConvertFrom-Json
    Assert ($empty.miners.Count -eq 0) 'An intentionally empty saved fleet did not disable automatic discovery.'
} finally {
    Stop-Cli $run
    Stop-Cli $labRun
    $saved.Stop()
    $lab.Stop()
    if ([IO.Directory]::Exists($fixtureAppData)) { [IO.Directory]::Delete($fixtureAppData, $true) }
}
Write-Output 'PASS: saved fleet, explicit host override, empty fleet and invalid file handling'

if ($DiscoveryTests) {
    $minerListener = Start-Loopback
    $nonMiner = Start-Loopback
    $redirectTarget = Start-Loopback
    $run = $null
    try {
        $start = New-Object System.Diagnostics.ProcessStartInfo
        $start.FileName = (Get-Command swift.exe -ErrorAction Stop).Source
        $start.WorkingDirectory = (Get-Location).ProviderPath
        $start.Arguments = 'test --skip-build --filter windowsLoopbackDiscovery'
        $start.UseShellExecute = $false
        $start.CreateNoWindow = $true
        $start.RedirectStandardOutput = $true
        $start.RedirectStandardError = $true
        $start.EnvironmentVariables.Remove('HTTP_PROXY')
        $start.EnvironmentVariables.Remove('ALL_PROXY')
        $start.EnvironmentVariables['NO_PROXY'] = '127.0.0.1'
        $start.EnvironmentVariables['HASHFLEET_WINDOWS_DISCOVERY_PORTS'] = "$($minerListener.LocalEndpoint.Port),$($nonMiner.LocalEndpoint.Port)"
        $process = [Diagnostics.Process]::Start($start)
        $run = @{ Process = $process; Out = $process.StandardOutput.ReadToEndAsync(); Err = $process.StandardError.ReadToEndAsync() }

        Send-Fixture $minerListener '200 OK' $fixture
        Send-Fixture $nonMiner '302 Found' '{}' "http://127.0.0.1:$($redirectTarget.LocalEndpoint.Port)/do-not-follow"
        foreach ($path in '/api/status', '/api/telemetry', '/v2/device/info') {
            Send-Fixture $nonMiner '404 Not Found' '{}' '' $path
        }
        Assert ($process.WaitForExit(12000)) 'The discovery fixture test did not finish.'
        $report = $run.Out.GetAwaiter().GetResult() + "`n" + $run.Err.GetAwaiter().GetResult()
        Assert ($process.ExitCode -eq 0 -and $report -match 'windowsLoopbackDiscovery\(\) passed') "Discovery fixture test did not pass: $report"
        Assert (-not $minerListener.Pending() -and -not $nonMiner.Pending() -and -not $redirectTarget.Pending()) 'Unexpected discovery request or redirect.'
    } finally {
        Stop-Cli $run
        $minerListener.Stop()
        $nonMiner.Stop()
        $redirectTarget.Stop()
    }
    Write-Output 'PASS: native subnet planning and loopback-only HTTP discovery, known fallback paths, and redirect refusal'
}

if ($ConsoleHarness) {
    $ConsoleHarness = (Resolve-Path -LiteralPath $ConsoleHarness).Path
    # This virtual 601a exists only on a fresh guest loopback socket. Do not use the saved fleet.
    $virtualGamma = @{
        hostname = 'virtual-gamma'; boardVersion = '601a'; ASICModel = 'BM1370'
        frequency = 500; coreVoltage = 1100; hashRate = 1420; power = 19.25; temp = 51.5
        autofanspeed = 1; fanspeed = 60; minFanSpeed = 15; temptarget = 60
    }
    $baseline = ConvertTo-Json -InputObject $virtualGamma -Compress
    foreach ($scenario in 'cancel', 'conflict', 'redirect', 'save') {
        $listener = Start-Loopback
        $sink = Start-Loopback
        $run = $null
        try {
            $port = $listener.LocalEndpoint.Port
            $run = Start-Cli ('"{0}" {1} {2}' -f $Executable, $port, $scenario) '' $ConsoleHarness
            Send-Fixture $listener '200 OK' $baseline
            if ($scenario -eq 'conflict') {
                $changed = $virtualGamma.Clone()
                $changed.hostname = 'virtual-gamma-changed-elsewhere'
                Send-Fixture $listener '200 OK' (ConvertTo-Json -InputObject $changed -Compress)
            } elseif ($scenario -ne 'cancel') {
                Send-Fixture $listener '200 OK' $baseline
                $nextName = 'virtual-gamma-updated'
                if ($scenario -eq 'redirect') {
                    Send-Fixture $listener '307 Temporary Redirect' '{}' "http://127.0.0.1:$($sink.LocalEndpoint.Port)/must-not-be-called" '/api/system' 'PATCH' $nextName
                } else {
                    Send-Fixture $listener '200 OK' '{}' '' '/api/system' 'PATCH' $nextName
                    $updated = $virtualGamma.Clone()
                    $updated.hostname = $nextName
                    Send-Fixture $listener '200 OK' (ConvertTo-Json -InputObject $updated -Compress)
                }
            }
            $result = Read-Cli $run 0
            Assert ($result.Out -match 'PASS:' -and $result.Err -eq '') "ConPTY settings fixture did not pass: $($result.Out)"
            Assert (-not $listener.Pending() -and -not $sink.Pending()) "Unexpected repeat request, write, or redirect in settings/$scenario."
            Write-Output $result.Out.Trim()
        } catch {
            if ($null -ne $run -and $run.Process.WaitForExit(2000)) {
                Write-Warning $run.Err.GetAwaiter().GetResult()
            }
            throw
        } finally {
            Stop-Cli $run
            $listener.Stop()
            $sink.Stop()
        }
    }
}
