# Contributing

Open an issue or pull request at https://github.com/Endlesszombiez/startup-tui.
Keep source files on CRLF. The project supports Windows PowerShell 5.1 and
PowerShell 7 on Windows; avoid syntax that requires PowerShell 7.

Run from the repository root:

```powershell
./tests/StartupManager.Tests.ps1
./scripts/Build.ps1
./tests/Package.Tests.ps1
./scripts/New-WinGetManifest.ps1
winget validate --manifest "./artifacts/winget/manifests/e/Endlesszombiez/StartupTUI/$((Get-Content VERSION -Raw).Trim())"
```

Registry tests use unique disposable HKCU keys, never real startup entries.
Package tests only read the actual startup inventory. The launcher uses the
Windows .NET Framework C# compiler; no SDK or downloaded build dependencies
are required.

To release, update `VERSION` and `RELEASE_NOTES.md`, commit the change, and push
a matching `vMAJOR.MINOR.PATCH` tag. GitHub Actions tests, builds, validates,
and publishes the portable ZIP, SHA256 checksums, and WinGet manifest bundle.
Do not replace assets on an existing release: their hashes are part of the
WinGet manifest. Submit each new manifest version to `microsoft/winget-pkgs`
as a separate PR using the generated manifests. Catalog acceptance is handled
by Microsoft. A publisher may need to personally complete Microsoft's CLA.
