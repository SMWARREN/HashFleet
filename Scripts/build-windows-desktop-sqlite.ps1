[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)] [string] $Archive,
    [Parameter(Mandatory = $true)] [string] $OutputDirectory
)

$ErrorActionPreference = 'Stop'
$archivePath = (Resolve-Path -LiteralPath $Archive).Path
$expectedHash = '0A9C8E34352DAD46006AA82836D5383BFF9DC6BC9CE5A60553C05AA30E6AD1F9'
if ((Get-FileHash -LiteralPath $archivePath -Algorithm SHA256).Hash -ne $expectedHash) {
    throw 'Expected the verified SQLite 3.54.1 amalgamation ZIP. No files were extracted.'
}

$clang = (Get-Command clang-cl.exe -CommandType Application).Source
$librarian = Join-Path (Split-Path -Parent $clang) 'llvm-lib.exe'
if (!(Test-Path -LiteralPath $librarian -PathType Leaf)) {
    throw 'Use the native Swift/MSVC build shell with clang-cl.exe and llvm-lib.exe from the same toolchain.'
}

if (Test-Path -LiteralPath $OutputDirectory) {
    throw 'Choose a new, private output directory. Existing build inputs will not be replaced.'
}
$out = (New-Item -ItemType Directory -Path $OutputDirectory).FullName
Expand-Archive -LiteralPath $archivePath -DestinationPath $out
$include = Join-Path $out 'sqlite-amalgamation-3540100'
Push-Location -LiteralPath $out
try {
    & $clang --target=arm64-pc-windows-msvc /nologo /c /O2 /MD /DSQLITE_ENABLE_FTS5 `
        /DSQLITE_ENABLE_SNAPSHOT /DSQLITE_OMIT_LOAD_EXTENSION /Fosqlite3.obj (Join-Path $include 'sqlite3.c')
    if ($LASTEXITCODE -ne 0) { throw 'SQLite ARM64 compilation failed.' }
    & $librarian /nologo /machine:arm64 /out:sqlite3.lib sqlite3.obj
    if ($LASTEXITCODE -ne 0) { throw 'SQLite ARM64 static library creation failed.' }
    Get-FileHash -LiteralPath 'sqlite3.lib' -Algorithm SHA256
} finally {
    Pop-Location
}

Write-Host 'Pass these arguments to the opt-in Windows desktop Swift build:'
Write-Host "-Xcc `"-I$include`" -Xlinker `"/LIBPATH:$out`""
