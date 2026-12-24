#requires -Version 5.1
# Bootstrap WinGet only in the disposable GitHub Actions runner.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
if ($env:GITHUB_ACTIONS -ne 'true') { throw 'This bootstrap script is only for GitHub Actions runners.' }
$needsRepair = -not (Get-Command winget -ErrorAction SilentlyContinue)
if (-not $needsRepair) {
    $installedVersion = ((winget --version) -replace '^v', '').Trim()
    $needsRepair = [version]$installedVersion -lt [version]'1.28.0'
}
if ($needsRepair) {
    # Install the signed release bundle directly; some hosted images have a
    # broken pre-provisioned App Installer registration that Repair cannot fix.
    $version = '1.30.320'
    $directory = Join-Path $env:RUNNER_TEMP "startup-tui-winget-$version"
    [IO.Directory]::CreateDirectory($directory) | Out-Null
    $baseUrl = "https://github.com/microsoft/winget-cli/releases/download/v$version"
    $bundle = Join-Path $directory 'Microsoft.DesktopAppInstaller_8wekyb3d8bbwe.msixbundle'
    $dependencyZip = Join-Path $directory 'dependencies.zip'
    $client = New-Object Net.WebClient
    try {
        Write-Host 'Downloading the official signed WinGet bundle.'
        $client.DownloadFile("$baseUrl/Microsoft.DesktopAppInstaller_8wekyb3d8bbwe.msixbundle", $bundle)
        Write-Host 'Downloading WinGet dependencies.'
        $client.DownloadFile("$baseUrl/DesktopAppInstaller_Dependencies.zip", $dependencyZip)
    } finally { $client.Dispose() }
    $dependencyDirectory = Join-Path $directory 'dependencies'
    Expand-Archive -LiteralPath $dependencyZip -DestinationPath $dependencyDirectory -Force
    $dependencies = @(Get-ChildItem -LiteralPath $dependencyDirectory -Recurse -File | Where-Object {
        $_.Extension -in '.appx', '.msix' -and $_.FullName -match '[\\/]x64[\\/]'
    } | Select-Object -ExpandProperty FullName)
    if (-not $dependencies.Count) { throw 'No x64 WinGet dependencies found in the official archive.' }
    Add-AppxPackage -Path $bundle -DependencyPath $dependencies -ForceApplicationShutdown
    $env:PATH += ';' + (Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps')
}
$package = Get-AppxPackage -Name Microsoft.DesktopAppInstaller | Sort-Object Version -Descending | Select-Object -First 1
if ($null -eq $package) { throw 'WinGet package registration was not found.' }
$binaryDirectory = $package.InstallLocation
$executable = Join-Path $binaryDirectory 'winget.exe'
if (-not (Test-Path -LiteralPath $executable)) { throw 'WinGet executable was not found.' }
# Avoid the stale App Execution Alias cached by PowerShell during an update.
& $executable --version
if ($LASTEXITCODE -ne 0) { throw 'WinGet is unavailable on this runner.' }
$verifiedVersion = ((& $executable --version) -replace '^v', '').Trim()
if ([version]$verifiedVersion -lt [version]'1.28.0') { throw 'WinGet 1.28 or newer is required to validate the current schema.' }
$binaryDirectory | Out-File -LiteralPath $env:GITHUB_PATH -Encoding utf8 -Append
