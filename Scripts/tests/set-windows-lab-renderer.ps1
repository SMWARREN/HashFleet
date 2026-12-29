# Opt-in workaround for corrupt shared textures in the offline VirtIO 3D lab.
# Never called by the app, installer or release build. Run as the test user.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('Enable','Status','Remove')][string]$Action,
    [Parameter(Mandatory)][string]$Executable,
    [Parameter(Mandatory)][ValidatePattern('^[0-9a-fA-F]{64}$')][string]$Sha256
)
$ErrorActionPreference = 'Stop'
if ($Executable -notmatch '^[A-Za-z]:\\[^*?]+\\Parity-debug-[a-f0-9]{8}-windows-aarch64\\hashfleet-windows\.exe$' -or
    [IO.Path]::GetFullPath($Executable) -cne $Executable) {
    throw 'Expected the absolute path of a staged ARM64 Hash Fleet debug executable.'
}
$root = 'HKCU:\Software\Microsoft\Direct3D'
$key = "$root\Application0"
$owner = 'HashFleetLabSha256'
$behavior = 'ForceWARP=1'

function Test-LabProfile {
    if (!(Test-Path -LiteralPath $key)) { return $false }
    $entry = Get-Item -LiteralPath $key
    if ($entry.SubKeyCount -or $entry.ValueCount -ne 3 -or
        $entry.GetValue($owner) -ine $Sha256 -or $entry.GetValue('Name') -ine $Executable -or
        $entry.GetValue('D3DBehaviors') -cne $behavior) {
        throw 'Existing or modified Direct3D profile. Refusing to change it.'
    }
    return $true
}

$enabled = Test-LabProfile
if ($Action -eq 'Status') {
    if ($enabled) { 'Profile enabled' } else { 'Profile absent' }
    return
}
if (Get-Process hashfleet-windows -ErrorAction SilentlyContinue) {
    throw 'Close Hash Fleet before changing the renderer.'
}
if ($Action -eq 'Remove') {
    # Permit cleanup even after the build has been removed. Do not renumber
    # other profiles or leave a gap in the Direct3D application list.
    if ($enabled) {
        $parent = Get-Item -LiteralPath $root
        if ($parent.SubKeyCount -ne 1 -or $parent.ValueCount) { throw 'Direct3D settings changed.' }
        Remove-Item -LiteralPath $key
        $parent = Get-Item -LiteralPath $root
        if (!$parent.SubKeyCount -and !$parent.ValueCount) { Remove-Item -LiteralPath $root }
    }
    'Profile absent'
    return
}
if ((Get-FileHash -LiteralPath $Executable -Algorithm SHA256).Hash -ine $Sha256) { throw 'Wrong build.' }
$adapters = @(Get-CimInstance Win32_VideoController)
if ($adapters.Count -ne 1 -or $adapters[0].Name -ne 'Red Hat VirtIO GPU 3D controller' -or
    $adapters[0].DriverVersion -ne '100.6.101.58000') { throw 'Not the affected lab driver.' }
if (!$enabled) {
    if (Test-Path -LiteralPath $root) { throw 'Refusing to modify existing Direct3D settings.' }
    $null = New-Item -Path $root
    $entry = New-Item -Path $key
    try {
        $entry.SetValue($owner, $Sha256.ToUpperInvariant())
        $entry.SetValue('Name', $Executable)
        $entry.SetValue('D3DBehaviors', $behavior)
        if (!(Test-LabProfile)) { throw 'Profile verification failed.' }
    } catch {
        if (!$entry.SubKeyCount -and !($entry.GetValueNames() | Where-Object { $_ -notin @($owner,'Name','D3DBehaviors') })) {
            Remove-Item -LiteralPath $key
            $parent = Get-Item -LiteralPath $root
            if (!$parent.SubKeyCount -and !$parent.ValueCount) { Remove-Item -LiteralPath $root }
        }
        throw
    }
}
'Profile enabled'
