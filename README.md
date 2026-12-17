# windows-scripts

One-click, self-elevating batch scripts for Windows 10/11 setup, runtimes, and policy tweaks. No install dependencies — double-click and go.

## Scripts

| Script | What it does |
|---|---|
| `VCRedist-Install.bat` | Installs all Visual C++ Redistributables (2005–2022, x86+x64) from TechPowerUp mirrors, with verification |
| `DX-Redist-Install.bat` | DirectX End-User Runtime web installer with silent install + fallbacks |
| `winget/` | winget bootstrap helpers (`winget.bat`, `winget.ps1`) |
| `PoliciesChange/EnableGPEDIT.bat` | Enables `gpedit.msc` on Windows Home editions via WinSxS DISM packages |
| `PoliciesChange/EnableSMB1.bat` | Enables SMB 1.0/CIFS optional features (legacy device support) |
| `PoliciesChange/ApplyPrintPolicy.bat` | Applies local print/RPC policy: SMB signing off, print RPC over named pipes, spooler client connections, insecure guest auth, Function Discovery services |

## Usage

Every script self-elevates via UAC — just double-click. Append `-q` for unattended/silent runs.

```
script.bat      ← interactive (pauses at end)
script.bat -q   ← silent, scriptable
```

## Notes

- All scripts verify their work (exit codes `0` ok / `1` fail / `2` reboot needed / `3` partial) and clean up temp files.
- `ApplyPrintPolicy.bat` writes the same registry values the corresponding Group Policies would — do **not** run signing changes on domain controllers.
- `EnableSMB1.bat` enables a legacy, insecure protocol — use only when required.
