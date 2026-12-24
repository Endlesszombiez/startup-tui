#requires -Version 5.1
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$version = [IO.File]::ReadAllText((Join-Path $root 'VERSION')).Trim()
if ($version -notmatch '^\d+\.\d+\.\d+$') { throw 'VERSION must contain a stable major.minor.patch version.' }
$output = Join-Path $root 'artifacts'
$stage = Join-Path $output ('stage-' + [guid]::NewGuid().ToString('N'))
$compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path -LiteralPath $compiler)) { $compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
if (-not (Test-Path -LiteralPath $compiler)) { throw 'The Windows .NET Framework C# compiler was not found.' }
[IO.Directory]::CreateDirectory($stage) | Out-Null
try {
    $assemblyInfo = @"
using System.Reflection;
[assembly: AssemblyTitle("startup-tui")]
[assembly: AssemblyProduct("startup-tui")]
[assembly: AssemblyCompany("Endlesszombiez")]
[assembly: AssemblyDescription("A terminal UI for Windows startup programs")]
[assembly: AssemblyVersion("$version.0")]
[assembly: AssemblyFileVersion("$version.0")]
"@
    $assemblyPath = Join-Path $stage 'AssemblyInfo.cs'
    [IO.File]::WriteAllText($assemblyPath, ($assemblyInfo -replace "`r?`n", "`r`n"))
    $exe = Join-Path $stage 'startup-tui.exe'
    & $compiler /nologo /target:exe /platform:anycpu /optimize+ "/out:$exe" (Join-Path $root 'launcher\Program.cs') $assemblyPath
    if ($LASTEXITCODE -ne 0) { throw 'Launcher compilation failed.' }
    Remove-Item -LiteralPath $assemblyPath
    foreach ($file in 'StartupManager.ps1', 'StartupManager.psm1', 'LICENSE', 'README.md') {
        Copy-Item -LiteralPath (Join-Path $root $file) -Destination $stage
    }
    $archive = Join-Path $output "startup-tui-$version-windows.zip"
    Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $archive -Force
    $hash = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash
    [IO.File]::WriteAllText((Join-Path $output 'SHA256SUMS.txt'), "$hash  $([IO.Path]::GetFileName($archive))`r`n", (New-Object Text.UTF8Encoding($false)))
    Write-Output $archive
} finally {
    # This is the unique staging directory created above, directly beneath artifacts.
    $expectedParent = [IO.Path]::GetFullPath($output).TrimEnd('\')
    if ([IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($stage)) -ne $expectedParent) { throw 'Unexpected staging path.' }
    if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
}
