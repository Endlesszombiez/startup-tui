First public release of startup-tui.

- Browse and search current-user and all-user Windows startup programs.
- Enable or disable Registry Run entries and Startup folder items with confirmation.
- See full commands and locations before changing an entry.
- Save original approval data before every change.
- View read-only table or JSON output with `--list` and `--json`.
- Show administrator guidance before all-user changes.

Extract the complete Windows ZIP and run `startup-tui.exe` in a terminal.
Requires Windows 10/11 with Windows PowerShell 5.1. No PowerShell 7 installation
is required. To change all-user entries, run your terminal as administrator.

This release includes a portable executable launcher and the readable PowerShell
sources. The launcher uses a process-scoped execution policy override without
changing machine or user policy. Organization policies still take precedence.

WinGet catalog availability depends on acceptance of the separate manifest
submission. Download the ZIP here while that submission is under review.
