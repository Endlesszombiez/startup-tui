#requires -Version 5.1
# Bootstrap WinGet only in the disposable GitHub Actions runner.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true') { throw 'This bootstrap script is only for GitHub Actions runners.' }
$needsRepair = -not (Get-Command winget -ErrorAction SilentlyContinue)
if (-not $needsRepair) {
    $installedVersion = ((winget --version) -replace '^v', '').Trim()
    $needsRepair = [version]$installedVersion -lt [version]'1.28.0'
}
if ($needsRepair) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Install-PackageProvider -Name NuGet -Force | Out-Null
    Install-Module -Name Microsoft.WinGet.Client -Repository PSGallery -Force -Scope CurrentUser | Out-Null
    Repair-WinGetPackageManager -AllUsers -Version '1.30.320' -Force
    $env:PATH += ';' + (Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps')
}
winget --version
if ($LASTEXITCODE -ne 0) { throw 'WinGet is unavailable on this runner.' }
$verifiedVersion = ((winget --version) -replace '^v', '').Trim()
if ([version]$verifiedVersion -lt [version]'1.28.0') { throw 'WinGet 1.28 or newer is required to validate the current schema.' }
Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps' | Out-File -LiteralPath $env:GITHUB_PATH -Encoding utf8 -Append
