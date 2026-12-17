# windows-scripts

One-click, self-elevating batch scripts for Windows 10/11 setup, runtimes, and policy tweaks. No install dependencies — double-click and go.

## Scripts

| Script | What it does |
|---|---|
| `VCRedist-Install.bat` | Installs all Visual C++ Redistributables (2005–2022, x86+x64) — downloads the all-in-one bundle from this repo's **Releases** (`redist` tag), prefers `aria2c` multi-connection when installed, falls back to curl → BITS → IWR |
| `DX-Redist-Install.bat` | DirectX End-User Runtime Jun 2010 silent install — same GitHub Release source and download chain |
| `winget/` | winget bootstrap helpers (`winget.bat`, `winget.ps1`) — installs winget if missing, then a curated app set (Chrome, .NET runtimes, VLC, 7-Zip, Everything Lite, aria2, FFmpeg, FastCopy, LocalSend, UltraViewer…) |
| `PoliciesChange/01-EnableGPEDIT.bat` | Enables `gpedit.msc` on Windows Home editions via WinSxS DISM packages — **run first** |
| `PoliciesChange/02-EnableSMB1.bat` | Enables SMB 1.0/CIFS optional features (legacy device support) — **run second** |
| `PoliciesChange/03-ApplyPrintPolicy.bat` | Applies local print/RPC policy: SMB signing off, print RPC over named pipes, spooler client connections, insecure guest auth, Function Discovery services — **run last** |

## Usage

Every script self-elevates via UAC — just double-click. Append `-q` for unattended/silent runs.

```
script.bat      ← interactive (pauses at end)
script.bat -q   ← silent, scriptable
```

## Notes

- **`PoliciesChange/` scripts are fully offline** — zero network calls; everything runs against the local OS (WinSxS/DISM, registry, services). Safe to run on machines with no internet. Run them in filename order: `01` → `02` → `03`.
- All scripts verify their work (exit codes `0` ok / `1` fail / `2` reboot needed / `3` partial) and clean up temp files.
- `VCRedist-Install.bat` / `DX-Redist-Install.bat` pull ~180 MB of redistributable bundles from the [`redist` release](https://github.com/ureachcomputerldu/windows-scripts/releases/tag/redist) — permanent URLs, no expiring mirror links. The zips are Microsoft redistributables; keeping them in Releases (not git history) avoids repo bloat.
- `ApplyPrintPolicy.bat` writes the same registry values the corresponding Group Policies would — do **not** run signing changes on domain controllers.
- `EnableSMB1.bat` enables a legacy, insecure protocol — use only when required.
