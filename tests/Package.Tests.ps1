#requires -Version 5.1
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$version = [IO.File]::ReadAllText((Join-Path $root 'VERSION')).Trim()
$archive = Join-Path $root "artifacts\startup-tui-$version-windows.zip"
$temporary = Join-Path ([IO.Path]::GetTempPath()) ('startup tui package test ' + [guid]::NewGuid().ToString('N'))

function Assert-True {
    param([bool]$Condition, [string]$Message)
    if (-not $Condition) { throw "FAIL: $Message" }
    Write-Host "PASS: $Message"
}

try {
    Expand-Archive -LiteralPath $archive -DestinationPath $temporary
    $exe = Join-Path $temporary 'startup-tui.exe'
    $actualVersion = & $exe --version
    Assert-True ($LASTEXITCODE -eq 0 -and $actualVersion -eq $version) 'Launcher version matches release'
    $helpText = (& $exe --help) -join "`n"
    Assert-True ($LASTEXITCODE -eq 0 -and $helpText.Contains('--json')) 'Launcher help works'
    $jsonText = (& $exe --json) -join "`n"
    Assert-True ($LASTEXITCODE -eq 0) 'Launcher runs PowerShell from a path containing spaces'
    $parsed = ConvertFrom-Json -InputObject $jsonText
    Assert-True ($jsonText.Trim().StartsWith('[')) 'JSON output is a parseable array'
    # Unknown switches must not be evaluated or forwarded as PowerShell commands.
    $errorOutput = Join-Path $temporary 'stderr.txt'
    $child = Start-Process -FilePath $exe -ArgumentList '--invalid' -Wait -PassThru -NoNewWindow -RedirectStandardError $errorOutput
    Assert-True ($child.ExitCode -eq 2) 'Unknown arguments rejected'
    Remove-Item -LiteralPath (Join-Path $temporary 'StartupManager.ps1')
    $child = Start-Process -FilePath $exe -ArgumentList '--json' -Wait -PassThru -NoNewWindow -RedirectStandardError $errorOutput
    Assert-True ($child.ExitCode -eq 1) 'Missing application files produce a failure exit code'
    $actualHash = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash
    $checksum = [IO.File]::ReadAllText((Join-Path $root 'artifacts\SHA256SUMS.txt'))
    Assert-True ($checksum.StartsWith($actualHash + '  ')) 'Published checksum matches archive'
} finally {
    $tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')
    if ([IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($temporary)) -ne $tempRoot) { throw 'Unexpected test directory.' }
    if (Test-Path -LiteralPath $temporary) { Remove-Item -LiteralPath $temporary -Recurse -Force }
}
Write-Host 'Package tests passed.' -ForegroundColor Green
