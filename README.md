# startup-tui

A terminal UI for managing Windows startup programs, built with PowerShell and a small portable executable launcher. MIT licensed. Requires Windows 10/11 and an interactive terminal (Windows Terminal, PowerShell, or a console in VS Code; not PowerShell ISE).

## Download and run

Download the Windows ZIP from [Releases](https://github.com/Endlesszombiez/startup-tui/releases/latest), extract **all files** into a folder, and run:

```powershell
.\startup-tui.exe
```

The launcher uses Windows PowerShell 5.1 and .NET Framework, included with Windows. PowerShell 7 is not required. It applies `-ExecutionPolicy Bypass` only to its child PowerShell process; it does not change your saved execution policy, and organization policies still take precedence. Release assets are unsigned.

### WinGet

The package identifier is `Endlesszombiez.StartupTUI`. **The command below will work after the community manifest submission is accepted into the WinGet catalog.** Until then, use the release ZIP.

```powershell
winget install --exact --id Endlesszombiez.StartupTUI
startup-tui
```

Open a new terminal after installation so it picks up the updated PATH. WinGet manages installation, upgrades, and uninstallation of the portable package. The program itself never adds itself to startup.

### Run from source

Clone this repository and run the script with Windows PowerShell 5.1 or PowerShell 7:

```powershell
.\StartupManager.ps1
```

If your execution policy blocks local scripts, inspect the files first, then run with a policy override scoped to this process:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\StartupManager.ps1
```

- Arrow keys / Page Up / Page Down: select an entry.
- Space: enable or disable the selection after typing `yes`.
- Enter: show full entry details.
- `/`: search names, commands, scopes, and sources. Escape clears the search.
- `R`: refresh. `Q`: quit.

Run PowerShell as administrator when changing all-user entries. The TUI blocks all-user changes in a standard session and shows an administrator hint before asking for confirmation. Close it, open PowerShell with **Run as administrator**, and launch the script again. The script does not automatically elevate. Enabling a startup entry allows its existing command to run at your next sign-in; review the command before enabling unfamiliar entries. Changes do not start or stop a currently running program.

For read-only output, including redirected output:

```powershell
startup-tui --list
startup-tui --json
startup-tui --version
```

When running from source, use `./StartupManager.ps1 -List` or `-Json` instead.

## Coverage and storage

Enumerates current-user and machine Registry `Run` values (including explicit `WOW6432Node` locations on 64-bit Windows), plus files in the current-user and common Startup folders. It updates the corresponding `Explorer\StartupApproved` binary value, leaving the launch command or Startup file in place. This is the mechanism used by Task Manager for these sources; Windows does not provide a supported public API for this binary format. The implementation recognizes states 2/3 and 6/7 and refuses to modify unfamiliar formats. See the [StartupApproved format discussion](https://stackoverflow.com/questions/59847480/nsis-installer-defaults-to-previous-startup-preferences).

The displayed state reflects the approval value for that entry and scope, rather than a guarantee that Windows will launch it. Policies, application settings, or missing executable files can also affect startup. Packaged app startup tasks, scheduled tasks, services, RunOnce, other accounts, and other autorun mechanisms are outside this script's scope. Refresh this list and reopen Task Manager or Settings if either shows a stale state.

Before each change, the original approval data and intended replacement are saved as a JSON file under `%LOCALAPPDATA%\StartupManager\Backups`. If saving fails, the approval value is not changed. Toggle the entry again to reverse the enabled state. The JSON files also retain the exact original bytes (Base64) for manual recovery; there is no automatic backup import. Backups may include startup entry names and registry paths.

## Validation

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\StartupManager.Tests.ps1
.\scripts\Build.ps1
.\tests\Package.Tests.ps1
```

Tests check approval encodings, unknown-format handling, stale-entry rejection, `-WhatIf`, and an enable/disable round trip in a disposable HKCU test key. No real startup setting is modified by the tests.

The build produces a versioned Windows ZIP under `artifacts/` and `SHA256SUMS.txt`. Package tests verify the launcher's version, help, read-only inventory, error exit codes, and archive checksum. See [CONTRIBUTING.md](CONTRIBUTING.md) for release and WinGet submission steps.
