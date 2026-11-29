<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/png/quickcert-logo-horizontal-dark.png">
    <img src="assets/png/quickcert-logo-horizontal-light.png" alt="QuickCert" width="440">
  </picture>
</p>

<p align="center"><b>Certified in a snap</b> · v1.0</p>

Trusted, local HTTPS names for the devices on your network, so the browser stops showing
certificate warnings. Example: `https://192.168.1.100:8443/admin/` becomes
`https://mydevice.home.arpa/admin/` with a padlock.

<p align="center">
  <img src="assets/screenshots/quickcert-window.png" alt="The QuickCert window: three sites with on/off switches, the editor, the activity log and the status bar" width="760">
</p>

© 2026 DutchRetroAddict

## Build

Double-click `build.bat`. It makes `out\QuickCert.exe` from source, each time with the latest
stable versions:

1. **Go**: the newest stable release from go.dev, checked against its SHA-256 checksum. It's kept
   in `%LOCALAPPDATA%\QuickCert-build`, not installed or added to PATH. Older versions there are removed.
2. **csc**: compiles `QuickCertApp.exe`, the window host, with the C# compiler that is part of
   Windows (.NET Framework 4). It runs the window under its own name and icon, so Task Manager and
   the taskbar show **QuickCert**, not Windows PowerShell.
3. **Caddy**: the newest stable release (no betas), compiled from its Go source into QuickCert.exe.
4. **go-winres**: puts the icon, version info and the "run as administrator" manifest in the exe.
5. **go build**: `main.go` + `QuickCert.ps1` + `QuickCertApp.exe` (embedded) + Caddy = one `QuickCert.exe`.
6. **Inno Setup 7**: makes the installer, `out\QuickCert-1.0-setup.exe`. This step needs
   [Inno Setup 7](https://jrsoftware.org/isdl.php) on the PC; without it the build still makes
   `QuickCert.exe` and says the installer was skipped.

The build needs internet for steps 1, 3 and 4. `build.bat -Offline` rebuilds with what's already here.
`out\BUILD-INFO.txt` lists the exact Go and Caddy versions and the exe's SHA-256.

## Install

Run `QuickCert-1.0-setup.exe`. It puts QuickCert in `C:\Program Files\DutchRetroAddict\QuickCert`
with a Start menu entry (and, if you tick it, one on the desktop). Uninstall it from Windows'
**Installed apps**: that first does the same as **Undo everything** (hosts entries, the proxy and
its startup task, the trusted certificate, the browser policies), then removes
`C:\ProgramData\QuickCert` and the logs.

Without installing: `out\QuickCert.exe` is the whole program, so it can also run from any folder.
Then use **Undo everything** before you delete it. Windows asks for administrator rights either
way. Nothing is downloaded while it runs.

## Source files

| File | What it is |
|---|---|
| `QuickCert.ps1` | The app: the window, the site list, hosts file, proxy, certificates. Embedded in the exe. |
| `main.go` | The exe: with no arguments it opens the window; with Caddy arguments (`run`, `validate`, ...) it *is* Caddy. |
| `host\QuickCertApp.cs` | The window host: runs `QuickCert.ps1` in a process named QuickCert, with the QuickCert icon. |
| `installer\QuickCert.iss` | The installer (Inno Setup 7). Uninstalling runs `QuickCert.exe --uninstall`, which undoes everything. |
| `installer\art\` | The installer's sidebar and seal, made by `assets\source\make_installer_art.py`. |
| `installer\kit\` | The look of the TurboClad Installer Kit, copied in unchanged (see its README). |
| `go.mod`, `go.sum` | The Go module. The build moves Caddy to its latest stable version and fills these in. |
| `winres\winres.json` | The exe's icon (`assets\icon\quickcert.ico`), version info and administrator manifest. |
| `assets\` | The logo and icon: SVG masters, PNGs, the .ico and the header logo. See `assets\README.md`. |
| `build.ps1`, `build.bat` | The build. |
| `QuickCert.bat` | Runs `QuickCert.ps1` straight from the source (asks for administrator rights; uses `out\QuickCert.exe` as the engine). |
| `QuickCert-Preview.bat` | Opens the window from the source without administrator rights. Nothing is changed. |
| `THIRD-PARTY-NOTICES.md` | Caddy, Go and go-winres, with their licenses. |

To change the look or behaviour, edit `QuickCert.ps1` (try it with `QuickCert-Preview.bat`), then
run `build.bat`.

## Using it

- **Add a site:** type or paste the device's address, with its port if it has one
  (`https://192.168.1.100:8443`; a path such as `/admin/` moves to *Open at* by itself), check the
  suggested name, press **Secure**. That saves the site, applies everything and tests it in one go.
  The line under the fields shows what you will get, like
  `Opens https://mydevice.home.arpa/admin/ → 192.168.1.100:8443`.
- **Name port** is the port of the new name, not of the device: keep it at 443 and the name needs
  no port. QuickCert warns when the device's port ends up there by mistake.
- **Find devices** scans the local network for devices that serve a web page and lists them above
  the address; pick one to fill in the form.
- **The list** shows each site's status (working, device not answering, off) and an on/off
  switch. Off keeps the site in the list but takes its name out of use.
- **Edit a site:** click it in the list, change it, press **Save and secure**. *Open in browser*
  and *Remove site* are under that button.
- **The status bar** shows the proxy, the certificate, the active names and autostart; click a
  light for details. On the right it says what QuickCert is doing right now.
- **Settings** (the gear): *Start with Windows*, and *Undo everything*. **About** (the i):
  version, copyright and credits.

## How it works

Everything happens on this PC; nothing changes on the devices themselves.

- A hosts-file entry points each name at this PC (127.0.0.1).
- QuickCert.exe copies itself to `C:\ProgramData\QuickCert\caddy.exe` and runs as the proxy
  (Caddy), forwarding each name to its device.
- Caddy's local certificate authority signs a certificate for each name.
- That authority is added to Windows' trusted root store, so every browser trusts it: Chrome, Edge,
  Brave, Opera and Vivaldi through Windows; Firefox, LibreWolf, Waterfox, Floorp and Zen through
  their certificate policy (`ImportEnterpriseRoots`), which QuickCert sets.
- Browsers that are open only see this after a restart, so QuickCert offers to close and reopen
  them. They are closed the way Windows Update closes apps, so each saves its tabs, and they come
  back as your normal user (not as administrator) with those tabs restored. This is only asked
  the first time the authority is trusted. Tor Browser and Mullvad Browser are left alone.

`C:\ProgramData\QuickCert` can only be opened by SYSTEM and Administrators, because it holds the
authority's private key and the engine that runs as SYSTEM. **Undo everything** removes the hosts
entries, the proxy, the autostart task and the trusted certificate; the site list is kept.
Settings are in `sites.json` and `settings.json` in that folder.

If something goes wrong, QuickCert writes a crash log to `%LOCALAPPDATA%\QuickCert\crash-logs`
(the newest 20 are kept) and offers to open it. It holds the error, where it happened, the
Windows and PowerShell versions, and the last lines of the activity log. Every start also writes
its steps to `%LOCALAPPDATA%\QuickCert\startup.log`, so a start that hangs shows where.

## Look

Navy and red house style: a navy header with a red line under it, holding the logo, the tagline,
the overall status and the Settings / About buttons. Below it two equal panels (sites and
editor) whose main buttons sit on one line, the activity log, and the status bar. Icons come from
the Windows icon font (Segoe MDL2 Assets).

## License

QuickCert is open source under the [Apache License 2.0](LICENSE): use it, change it and share it,
also commercially, as long as the copyright and license notices stay with it. The QuickCert name
and logo are not part of that: a changed version needs a name and logo of its own. The Chakra Petch
font in `assets/fonts` keeps its own SIL Open Font License. Details in [NOTICE](NOTICE) and
[THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
