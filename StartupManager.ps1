#requires -Version 5.1
[CmdletBinding()]
param([switch]$List, [switch]$Json)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) { throw 'This script requires Windows.' }
Import-Module (Join-Path $PSScriptRoot 'StartupManager.psm1') -Force

if ($List -or $Json) {
    $entries = @(Get-StartupEntry | Sort-Object Scope, Name)
    if ($Json) { ConvertTo-Json -InputObject $entries -Depth 4 }
    else { $entries | Format-Table State, Scope, Source, Name, Command -AutoSize }
    return
}
if ([Console]::IsInputRedirected -or [Console]::IsOutputRedirected) {
    throw 'The TUI requires an interactive console. Use -List or -Json for redirected output.'
}

function Limit-Text {
    param([AllowEmptyString()][string]$Text, [int]$Width)
    # Registry strings and filenames must never inject terminal control sequences.
    $clean = $Text -replace '[\x00-\x1f\x7f-\x9f]', ' '
    if ($Width -le 0) { return '' }
    if ($clean.Length -gt $Width) {
        if ($Width -le 3) { return $clean.Substring(0, $Width) }
        return $clean.Substring(0, $Width - 3) + '...'
    }
    return $clean
}

function Write-Row {
    param([string]$Text = '', [ConsoleColor]$Color = 'Gray', [switch]$Selected)
    $width = [Math]::Max(1, [Console]::WindowWidth - 1)
    $line = (Limit-Text $Text $width).PadRight($width)
    if ($Selected) { Write-Host $line -ForegroundColor Black -BackgroundColor Cyan }
    else { Write-Host $line -ForegroundColor $Color }
}

function Read-Prompt {
    param([string]$Label)
    [Console]::CursorVisible = $true
    try { Read-Host $Label } finally { [Console]::CursorVisible = $false }
}

$oldForeground = [Console]::ForegroundColor
$oldBackground = [Console]::BackgroundColor
$oldCursor = [Console]::CursorVisible
$selected = 0
$offset = 0
$filter = ''
$message = 'Changes apply at the next sign-in. Select an entry to see its command.'
$items = @(Get-StartupEntry | Sort-Object Scope, Name)
$admin = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

try {
    [Console]::CursorVisible = $false
    while ($true) {
        $visible = @($items | Where-Object { -not $filter -or ($_.Name + ' ' + $_.Command + ' ' + $_.Scope + ' ' + $_.Source).IndexOf($filter, [StringComparison]::OrdinalIgnoreCase) -ge 0 })
        $selected = [Math]::Max(0, [Math]::Min($selected, $visible.Count - 1))
        $height = [Math]::Max(1, [Console]::WindowHeight - 14)
        if ($selected -lt $offset) { $offset = $selected }
        if ($selected -ge $offset + $height) { $offset = $selected - $height + 1 }
        [Console]::Clear()
        Write-Row ' STARTUP / Windows startup manager' Cyan
        $mode = if ($admin) { 'Administrator' } else { 'Standard user (all-user entries require administrator)' }
        Write-Row " $mode" DarkGray
        Write-Row " $($visible.Count) of $($items.Count) entries | Search: $filter"
        Write-Row ''
        Write-Row (' {0,-9} {1,-10} {2,-16} {3}' -f 'STATE', 'SCOPE', 'SOURCE', 'NAME') DarkGray
        for ($row = 0; $row -lt $height; $row++) {
            $index = $offset + $row
            if ($index -lt $visible.Count) {
                $item = $visible[$index]
                $color = if ($item.State -eq 'Enabled') { 'Green' } elseif ($item.State -eq 'Unknown') { 'Yellow' } else { 'DarkGray' }
                Write-Row (' {0,-9} {1,-10} {2,-16} {3}' -f $item.State, $item.Scope, $item.Source, $item.Name) $color -Selected:($index -eq $selected)
            } elseif ($row -eq 0) { Write-Row ' No matching startup entries.' Yellow }
            else { Write-Row '' }
        }
        Write-Row ''
        if ($visible.Count) {
            Write-Row (' Command: ' + $visible[$selected].Command)
            Write-Row (' Location: ' + $visible[$selected].Hive + '\' + $visible[$selected].EntryPath) DarkGray
        } else { Write-Row ''; Write-Row '' }
        Write-Row ''
        $toggleHint = if ($visible.Count -gt 0 -and $visible[$selected].Hive -eq 'LocalMachine' -and -not $admin) {
            'Space Toggle (admin required)'
        } else { 'Space Toggle' }
        Write-Row (" Up/Down Move  PgUp/PgDn Page  $toggleHint  Enter Details") Cyan
        Write-Row ' / Search  Esc Clear search  R Refresh  Q Quit' Cyan
        Write-Row (' ' + $message) Yellow
        $key = [Console]::ReadKey($true)
        $message = ''
        switch ($key.Key) {
            'UpArrow' { $selected = [Math]::Max(0, $selected - 1) }
            'DownArrow' { $selected = [Math]::Min($visible.Count - 1, $selected + 1) }
            'PageUp' { $selected = [Math]::Max(0, $selected - $height) }
            'PageDown' { $selected = [Math]::Min($visible.Count - 1, $selected + $height) }
            'Home' { $selected = 0 }
            'End' { $selected = $visible.Count - 1 }
            'Escape' { $filter = ''; $selected = 0; $offset = 0 }
            'Q' { return }
            'R' {
                try { $items = @(Get-StartupEntry | Sort-Object Scope, Name); $message = 'Startup entries refreshed.' }
                catch { $message = 'Refresh failed: ' + $_.Exception.Message }
            }
            'Enter' {
                if (-not $visible.Count) { break }
                $item = $visible[$selected]
                [Console]::Clear()
                Write-Host 'Startup entry details' -ForegroundColor Cyan
                foreach ($field in 'Name', 'State', 'Scope', 'Source', 'Command', 'EntryPath', 'ApprovalPath') {
                    Write-Host ($field + ': ' + ($item.$field -replace '[\x00-\x1f\x7f-\x9f]', ' '))
                }
                Write-Host "`nPress any key to return."
                $null = [Console]::ReadKey($true)
            }
            'Spacebar' {
                if (-not $visible.Count) { break }
                $item = $visible[$selected]
                if ($item.Hive -eq 'LocalMachine' -and -not $admin) {
                    $message = 'Administrator required: reopen PowerShell as administrator.'
                    break
                }
                if ($item.State -eq 'Unknown') { $message = 'Unknown approval format. Manage this entry in Windows Settings.'; break }
                $enable = $item.State -ne 'Enabled'
                $verb = if ($enable) { 'Enable' } else { 'Disable' }
                Write-Host ''
                $answer = Read-Prompt (Limit-Text ("$verb '$($item.Name)' [$($item.Scope)] at next sign-in? Type yes") ([Math]::Max(20, [Console]::WindowWidth - 12)))
                if ($answer -ine 'yes') { $message = 'Change cancelled.'; break }
                try {
                    $backup = Set-StartupEntryState -Entry $item -Enabled $enable
                    $message = "$verb complete. Backup: $backup"
                    $items = @(Get-StartupEntry | Sort-Object Scope, Name)
                } catch {
                    $message = 'Change failed: ' + $_.Exception.Message
                    if ($item.Hive -eq 'LocalMachine' -and -not $admin) { $message += ' Run PowerShell as administrator to change all-user entries.' }
                    # Show the full error; narrow terminals must not hide actionable details.
                    Write-Host ($message -replace '[\x00-\x1f\x7f-\x9f]', ' ') -ForegroundColor Yellow
                    Write-Host 'Press any key to continue.'
                    $null = [Console]::ReadKey($true)
                }
            }
            default {
                if ($key.KeyChar -eq '/') { $filter = Read-Prompt 'Search'; $selected = 0; $offset = 0 }
            }
        }
    }
} finally {
    [Console]::ForegroundColor = $oldForeground
    [Console]::BackgroundColor = $oldBackground
    [Console]::CursorVisible = $oldCursor
    [Console]::Clear()
}
