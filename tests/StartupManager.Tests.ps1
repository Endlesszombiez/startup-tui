#requires -Version 5.1
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path (Split-Path $PSScriptRoot -Parent) 'StartupManager.psm1') -Force
$module = Get-Module StartupManager

& $module {
    function Assert-True {
        param([bool]$Condition, [string]$Message)
        if (-not $Condition) { throw "FAIL: $Message" }
        Write-Host "PASS: $Message"
    }
    function Assert-Throws {
        param([scriptblock]$Action, [string]$Pattern, [string]$Message)
        $caught = $false
        try { & $Action | Out-Null } catch {
            if ($_.Exception.Message -notlike $Pattern) { throw }
            $caught = $true
        }
        Assert-True $caught $Message
    }

    Assert-True ((Get-ApprovalState $null) -eq 'Enabled') 'Missing approval means enabled'
    foreach ($code in 2, 3, 6, 7) {
        $original = New-Object byte[] 12
        $original[0] = $code
        $disabled = New-ApprovalBytes $original $false
        $enabled = New-ApprovalBytes $disabled $true
        Assert-True ($disabled.Length -eq 12 -and (Get-ApprovalState $disabled) -eq 'Disabled') "Disable encoding for state $code"
        Assert-True ([BitConverter]::ToInt64($disabled, 4) -gt 0) "Disable timestamp for state $code"
        Assert-True ((Get-ApprovalState $enabled) -eq 'Enabled' -and [BitConverter]::ToInt64($enabled, 4) -eq 0) "Enable encoding for state $code"
        Assert-True (($enabled[0] -band 4) -eq ($code -band 4)) "Preserve state family for $code"
    }
    Assert-True ((Get-ApprovalState ([byte[]]@(2))) -eq 'Unknown') 'Reject malformed binary data'
    Assert-True ((Get-ApprovalState 'text') -eq 'Unknown') 'Reject non-binary data'
    $unknown = New-Object byte[] 12
    $unknown[0] = 9
    Assert-Throws { New-ApprovalBytes $unknown $true } '*Unrecognized*' 'Reject unknown approval states'

    $testPath = 'Software\StartupManagerTests-' + [guid]::NewGuid().ToString('N')
    $backupDir = Join-Path ([IO.Path]::GetTempPath()) ('StartupManagerTests-' + [guid]::NewGuid().ToString('N'))
    $base = Open-StartupHive CurrentUser
    $originalGetter = ${function:Get-StartupEntry}
    try {
        $testKey = $base.CreateSubKey($testPath)
        $testKey.Dispose()
        # Exercise inventory with real binary registry data (PowerShell pipelines can
        # otherwise unwrap byte arrays into object arrays).
        $oldRunPath = $script:RunPath
        $oldApprovalRoot = $script:ApprovalRoot
        try {
            $script:RunPath = "$testPath\Run"
            $script:ApprovalRoot = "$testPath\StartupApproved"
            $run = $base.CreateSubKey($script:RunPath)
            try { $run.SetValue('Inventory fixture', 'test.exe') } finally { $run.Dispose() }
            $approval = $base.CreateSubKey("$script:ApprovalRoot\Run")
            try { $approval.SetValue('Inventory fixture', (New-ApprovalBytes $null $false), [Microsoft.Win32.RegistryValueKind]::Binary) } finally { $approval.Dispose() }
            $inventory = @(Get-StartupEntry | Where-Object { $_.Name -eq 'Inventory fixture' })
            Assert-True ($inventory.Count -eq 1 -and $inventory[0].State -eq 'Disabled') 'Inventory preserves binary approval data'
        } finally {
            $script:RunPath = $oldRunPath
            $script:ApprovalRoot = $oldApprovalRoot
        }
        $script:Fixture = [pscustomobject]@{
            Id = 'test'; Name = 'Disposable test entry'; State = 'Enabled'; Command = 'test.exe'
            Hive = 'CurrentUser'; ApprovalPath = $testPath
        }
        # Inject only the inventory. All mutation code uses real, disposable registry storage.
        function script:Get-StartupEntry { $script:Fixture }
        $entry = $script:Fixture.PSObject.Copy()
        Set-StartupEntryState $entry $false -BackupDirectory $backupDir -WhatIf
        $check = $base.OpenSubKey($testPath)
        try { Assert-True ($null -eq $check.GetValue($entry.Name)) 'WhatIf leaves approval untouched' } finally { $check.Dispose() }
        Assert-True (-not (Test-Path -LiteralPath $backupDir)) 'WhatIf creates no backups'

        $backup = Set-StartupEntryState $entry $false -BackupDirectory $backupDir
        $saved = Get-Content -LiteralPath $backup -Raw | ConvertFrom-Json
        Assert-True (-not $saved.Existed -and $null -eq $saved.PreviousBase64) 'Backup preserves absent approval state'
        $check = $base.OpenSubKey($testPath)
        try { $disabled = $check.GetValue($entry.Name) } finally { $check.Dispose() }
        Assert-True ((Get-ApprovalState $disabled) -eq 'Disabled') 'Registry disable round trip'

        $script:Fixture.State = 'Disabled'
        Assert-Throws { Set-StartupEntryState $entry $true -BackupDirectory $backupDir } '*state changed elsewhere*' 'Reject stale selected state'
        $entry = $script:Fixture.PSObject.Copy()
        $script:Fixture.Command = 'changed.exe'
        Assert-Throws { Set-StartupEntryState $entry $true -BackupDirectory $backupDir } '*changed or disappeared*' 'Reject changed launch command'
        $script:Fixture.Command = 'test.exe'

        $blockedDirectory = Join-Path $backupDir 'not-a-directory'
        [IO.File]::WriteAllText($blockedDirectory, 'test')
        Assert-Throws { Set-StartupEntryState $entry $true -BackupDirectory $blockedDirectory } '*' 'Backup failure stops mutation'
        $check = $base.OpenSubKey($testPath)
        try { Assert-True ((Get-ApprovalState ($check.GetValue($entry.Name))) -eq 'Disabled') 'Approval retained after backup failure' } finally { $check.Dispose() }

        $backup = Set-StartupEntryState $entry $true -BackupDirectory $backupDir
        $saved = Get-Content -LiteralPath $backup -Raw | ConvertFrom-Json
        Assert-True ($saved.PreviousBase64 -eq [Convert]::ToBase64String($disabled)) 'Backup preserves exact previous bytes'
        $check = $base.OpenSubKey($testPath)
        try { Assert-True ((Get-ApprovalState ($check.GetValue($entry.Name))) -eq 'Enabled') 'Registry enable round trip' } finally { $check.Dispose() }
    } finally {
        Set-Item Function:script:Get-StartupEntry $originalGetter
        $base.DeleteSubKeyTree($testPath, $false)
        $base.Dispose()
        if (Test-Path -LiteralPath $backupDir) { Remove-Item -LiteralPath $backupDir -Recurse -Force }
        Remove-Variable Fixture -Scope Script -ErrorAction SilentlyContinue
    }
}
Remove-Module StartupManager
Write-Host 'All tests passed.' -ForegroundColor Green
