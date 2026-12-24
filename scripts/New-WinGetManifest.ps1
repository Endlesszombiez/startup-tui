#requires -Version 5.1
[CmdletBinding()]
param(
    [string]$Repository = 'Endlesszombiez/startup-tui'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$version = [IO.File]::ReadAllText((Join-Path $root 'VERSION')).Trim()
if ($version -notmatch '^\d+\.\d+\.\d+$') { throw 'Invalid VERSION.' }
if ($Repository -notmatch '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$') { throw 'Invalid GitHub repository.' }
$id = 'Endlesszombiez.StartupTUI'
$schemaVersion = '1.28.0'
$archive = Join-Path $root "artifacts\startup-tui-$version-windows.zip"
$hash = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash
$destination = Join-Path $root "artifacts\winget\manifests\e\Endlesszombiez\StartupTUI\$version"
[IO.Directory]::CreateDirectory($destination) | Out-Null
$schemaRoot = "https://aka.ms/winget-manifest"
$baseUrl = "https://github.com/$Repository"
$manifests = @{
    "$id.yaml" = @"
# yaml-language-server: `$schema=$schemaRoot.version.$schemaVersion.schema.json

PackageIdentifier: $id
PackageVersion: $version
DefaultLocale: en-US
ManifestType: version
ManifestVersion: $schemaVersion
"@
    "$id.installer.yaml" = @"
# yaml-language-server: `$schema=$schemaRoot.installer.$schemaVersion.schema.json

PackageIdentifier: $id
PackageVersion: $version
InstallerType: zip
NestedInstallerType: portable
NestedInstallerFiles:
- RelativeFilePath: startup-tui.exe
  PortableCommandAlias: startup-tui
ArchiveBinariesDependOnPath: true
UpgradeBehavior: uninstallPrevious
Commands:
- startup-tui
MinimumOSVersion: 10.0.17763.0
Installers:
- Architecture: neutral
  InstallerUrl: $baseUrl/releases/download/v$version/startup-tui-$version-windows.zip
  InstallerSha256: $hash
ManifestType: installer
ManifestVersion: $schemaVersion
"@
    "$id.locale.en-US.yaml" = @"
# yaml-language-server: `$schema=$schemaRoot.defaultLocale.$schemaVersion.schema.json

PackageIdentifier: $id
PackageVersion: $version
PackageLocale: en-US
Publisher: Endlesszombiez
PublisherUrl: https://github.com/Endlesszombiez
PublisherSupportUrl: $baseUrl/issues
PackageName: startup-tui
PackageUrl: $baseUrl
License: MIT
LicenseUrl: $baseUrl/blob/v$version/LICENSE
ShortDescription: A terminal UI for managing Windows startup programs.
Description: |-
  Browse, search, enable, and disable Registry Run entries and Startup folder
  items for your account or all users. Saves original approval data before
  changes. All-user changes require running the app as administrator.
  Uses Windows PowerShell 5.1, included with Windows. Does not manage services,
  scheduled tasks, RunOnce entries, or packaged application startup tasks.
Moniker: startup-tui
Tags:
- startup
- terminal
- tui
- windows
- powershell
ReleaseNotesUrl: $baseUrl/releases/tag/v$version
ManifestType: defaultLocale
ManifestVersion: $schemaVersion
"@
}
foreach ($name in $manifests.Keys) {
    [IO.File]::WriteAllText((Join-Path $destination $name), (($manifests[$name].Trim() -replace "`r?`n", "`r`n") + "`r`n"), (New-Object Text.UTF8Encoding($false)))
}
Write-Output $destination
