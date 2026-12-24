Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$script:RunPath = 'Software\Microsoft\Windows\CurrentVersion\Run'
$script:ApprovalRoot = 'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved'

function Open-StartupHive {
    param([ValidateSet('CurrentUser', 'LocalMachine')][string]$Hive)
    $view = if ([Environment]::Is64BitOperatingSystem) { 'Registry64' } else { 'Registry32' }
    [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::$Hive, [Microsoft.Win32.RegistryView]::$view)
}

function Get-ApprovalState {
    param($Value)
    if ($null -eq $Value) { return 'Enabled' }
    if ($Value -isnot [byte[]] -or $Value.Length -ne 12) { return 'Unknown' }
    $code = [BitConverter]::ToUInt32($Value, 0)
    if ($code -in 2, 6) { return 'Enabled' }
    if ($code -in 3, 7) { return 'Disabled' }
    return 'Unknown'
}

function New-ApprovalBytes {
    param($Previous, [bool]$Enabled)
    if ((Get-ApprovalState $Previous) -eq 'Unknown') {
        throw 'Unrecognized Windows approval format. Use Windows Settings to manage this entry.'
    }
    $bytes = New-Object byte[] 12
    $family = if ($null -ne $Previous -and $Previous[0] -in 6, 7) { 6 } else { 2 }
    $bytes[0] = if ($Enabled) { $family } else { $family + 1 }
    if (-not $Enabled) {
        [Array]::Copy([BitConverter]::GetBytes([DateTime]::UtcNow.ToFileTimeUtc()), 0, $bytes, 4, 8)
    }
    return ,$bytes
}

function Get-StartupEntry {
    [CmdletBinding()]
    param()
    foreach ($hive in 'CurrentUser', 'LocalMachine') {
        $base = Open-StartupHive $hive
        try {
            $scope = if ($hive -eq 'CurrentUser') { 'You' } else { 'All users' }
            $sources = @([pscustomobject]@{ Path = $script:RunPath; Approval = 'Run'; Source = 'Registry' })
            if ([Environment]::Is64BitOperatingSystem) {
                $sources += [pscustomobject]@{
                    Path = 'Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'
                    Approval = 'Run32'; Source = 'Registry 32-bit'
                }
            }
            foreach ($source in $sources) {
                $key = $base.OpenSubKey($source.Path)
                if ($null -eq $key) { continue }
                $approved = $base.OpenSubKey("$script:ApprovalRoot\$($source.Approval)")
                try {
                    foreach ($name in $key.GetValueNames()) {
                        if ($key.GetValueKind($name) -notin [Microsoft.Win32.RegistryValueKind]::String, [Microsoft.Win32.RegistryValueKind]::ExpandString) { continue }
                        $value = $null
                        if ($null -ne $approved) { $value = $approved.GetValue($name) }
                        [pscustomobject]@{
                            Id = "$hive|$($source.Path)|$name"; Name = $name
                            State = Get-ApprovalState $value; Scope = $scope; Source = $source.Source
                            Command = [string]$key.GetValue($name, '', [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                            Hive = $hive; EntryPath = $source.Path
                            ApprovalPath = "$script:ApprovalRoot\$($source.Approval)"; IsFolder = $false
                        }
                    }
                } finally {
                    if ($null -ne $approved) { $approved.Dispose() }
                    $key.Dispose()
                }
            }
            $folderType = if ($hive -eq 'CurrentUser') { 'Startup' } else { 'CommonStartup' }
            $folder = [Environment]::GetFolderPath([Environment+SpecialFolder]::$folderType)
            if (-not $folder -or -not [IO.Directory]::Exists($folder)) { continue }
            $approved = $base.OpenSubKey("$script:ApprovalRoot\StartupFolder")
            try {
                foreach ($file in Get-ChildItem -LiteralPath $folder -File -Force -ErrorAction Stop) {
                    if ($file.Name -eq 'desktop.ini') { continue }
                    $value = $null
                    if ($null -ne $approved) { $value = $approved.GetValue($file.Name) }
                    [pscustomobject]@{
                        Id = "$hive|$folder|$($file.Name)"; Name = $file.Name
                        State = Get-ApprovalState $value; Scope = $scope; Source = 'Startup folder'
                        Command = $file.FullName; Hive = $hive; EntryPath = $file.FullName
                        ApprovalPath = "$script:ApprovalRoot\StartupFolder"; IsFolder = $true
                    }
                }
            } finally { if ($null -ne $approved) { $approved.Dispose() } }
        } finally { $base.Dispose() }
    }
}

function Set-StartupEntryState {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]$Entry,
        [Parameter(Mandatory)][bool]$Enabled,
        [string]$BackupDirectory = (Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'StartupManager\Backups')
    )
    # Re-read the item so a stale UI row cannot silently change a replacement entry.
    $fresh = @(Get-StartupEntry | Where-Object { $_.Id -eq $Entry.Id })
    if ($fresh.Count -ne 1 -or $fresh[0].Command -cne $Entry.Command) {
        throw 'This startup entry changed or disappeared. Refresh the list and try again.'
    }
    if ($fresh[0].State -ne $Entry.State) { throw 'The enabled state changed elsewhere. Refresh the list and try again.' }
    $action = if ($Enabled) { 'Enable' } else { 'Disable' }
    if (-not $PSCmdlet.ShouldProcess($Entry.Name, $action)) { return }
    $base = Open-StartupHive $Entry.Hive
    $key = $null
    try {
        # Request write access before creating a backup. HKLM normally requires elevation.
        $key = $base.OpenSubKey($Entry.ApprovalPath, $true)
        if ($null -eq $key) { $key = $base.CreateSubKey($Entry.ApprovalPath) }
        $previous = $key.GetValue($Entry.Name)
        if ((Get-ApprovalState $previous) -ne $Entry.State) { throw 'The state changed while preparing the update. Refresh and retry.' }
        $next = New-ApprovalBytes -Previous $previous -Enabled $Enabled
        [IO.Directory]::CreateDirectory($BackupDirectory) | Out-Null
        $backupPath = Join-Path $BackupDirectory (([DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffZ')) + '-' + [guid]::NewGuid().ToString('N') + '.json')
        $backup = [ordered]@{
            Version = 1; CreatedUtc = [DateTime]::UtcNow.ToString('o')
            Hive = $Entry.Hive; RegistryView = if ([Environment]::Is64BitOperatingSystem) { 'Registry64' } else { 'Registry32' }
            Path = $Entry.ApprovalPath; Name = $Entry.Name
            Existed = ($null -ne $previous)
            PreviousBase64 = if ($null -ne $previous) { [Convert]::ToBase64String($previous) } else { $null }
            NewBase64 = [Convert]::ToBase64String($next)
        }
        # No startup value is changed unless the original approval data is saved successfully.
        [IO.File]::WriteAllText($backupPath, (($backup | ConvertTo-Json) -replace "`r?`n", "`r`n"), (New-Object Text.UTF8Encoding($false)))
        $key.SetValue($Entry.Name, $next, [Microsoft.Win32.RegistryValueKind]::Binary)
        $key.Flush()
        if ((Get-ApprovalState ($key.GetValue($Entry.Name))) -ne $(if ($Enabled) { 'Enabled' } else { 'Disabled' })) {
            throw "Windows did not retain the requested state. Original approval data: $backupPath"
        }
        return $backupPath
    } finally {
        if ($null -ne $key) { $key.Dispose() }
        $base.Dispose()
    }
}

Export-ModuleMember -Function Get-StartupEntry, Set-StartupEntryState
