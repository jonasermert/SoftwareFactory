## Software Factory for Windows 10 and 11 x64

This prerelease uses the Flutter desktop client and a private Dart engine. Docker and Python are unnecessary. Close the app and back up your existing profile before testing.

- **SoftwareFactory-Setup-x64.exe** installs for the current user as Software Factory Dart Trial. The installer is unsigned.
- **SoftwareFactory-Windows-x64.zip** contains the portable application. Extract the entire archive and open **SoftwareFactory.exe**. Keep the DLLs, data and engine directories together.
- **SHA256SUMS.txt** contains both checksums. Compare them with `Get-FileHash` in PowerShell.

If Windows reports a missing Visual C++ library, install the [Microsoft x64 runtime](https://aka.ms/vs/17/release/vc_redist.x64.exe).

The default profile is `%LOCALAPPDATA%\SoftwareFactory-Dart`. Keep your previous profile separate and test restoration on a copy. An explicit `FACTORY_STATE` overrides the default. Set an administrator password on first launch. Optional GitHub synchronization is under Projects.

[Setup, backup and troubleshooting](../platforms/windows.md)
