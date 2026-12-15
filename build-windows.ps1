<#
.SYNOPSIS
  Build and package the native Windows Win32 OrbPet portable release (CGO_ENABLED=0).
.EXAMPLE
  .\build-windows.ps1
  .\build-windows.ps1 -Arch arm64
#>
[CmdletBinding()]
param(
    [ValidateSet("amd64", "arm64")]
    [string]$Arch = "amd64"
)

$ErrorActionPreference = "Stop"

$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$Dist = Join-Path $Root "dist"
$PkgName = "OrbPet-windows-$Arch"
$Stage = Join-Path $Dist $PkgName
$ZipPath = Join-Path $Dist "$PkgName.zip"

$GoCmd = Get-Command go -ErrorAction SilentlyContinue
if (-not $GoCmd) {
    throw "Go 1.24+ toolchain not found in PATH."
}

if (Test-Path $Stage) { Remove-Item -Recurse -Force $Stage }
if (Test-Path $ZipPath) { Remove-Item -Force $ZipPath }

New-Item -ItemType Directory -Force -Path (Join-Path $Stage "assets\sprites") | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $Stage "assets\sounds") | Out-Null

Push-Location (Join-Path $Root "windows")
try {
    $env:GOOS = "windows"
    $env:GOARCH = $Arch
    $env:CGO_ENABLED = "0"
    & $GoCmd.Source build -trimpath -ldflags="-H=windowsgui -s -w" -o (Join-Path $Stage "OrbPet.exe") ./cmd/orbpet
    if ($LASTEXITCODE -ne 0) {
        throw "go build failed with exit code $LASTEXITCODE"
    }
} finally {
    Pop-Location
}

Copy-Item (Join-Path $Root "assets\sprites\*") (Join-Path $Stage "assets\sprites")
Copy-Item (Join-Path $Root "assets\sounds\*") (Join-Path $Stage "assets\sounds")
Copy-Item (Join-Path $Root "README.md") (Join-Path $Stage "README.md")
Copy-Item (Join-Path $Root "LICENSE") (Join-Path $Stage "LICENSE")

Compress-Archive -Path (Join-Path $Stage "*") -DestinationPath $ZipPath -Force

Write-Output (Join-Path $Stage "OrbPet.exe")
Write-Output $ZipPath
