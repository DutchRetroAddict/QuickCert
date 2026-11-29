<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/png/quickcert-logo-horizontal-dark.png">
    <img src="assets/png/quickcert-logo-horizontal-light.png" alt="QuickCert" width="440">
  </picture>
</p>

<p align="center"><b>Certified in a snap</b> · v1.0 · for Windows 10 and 11</p>

<p align="center">
  <a href="https://github.com/DutchRetroAddict/QuickCert/releases/latest"><b>Download QuickCert</b></a>
</p>

---

You know the drill. You open the web page of your NAS, your router or your printer, and your
browser throws a big red **"Your connection is not private"** at you. You click *Advanced*,
then *Continue anyway*, every single time. Or the address is something like
`https://192.168.1.100:8443` that nobody can remember.

**QuickCert fixes that.** Give the device a proper name, click **Secure**, and from then on
`https://mynas.home.arpa` opens it with a padlock and no warnings, in every browser on your PC.

<p align="center">
  <img src="assets/screenshots/quickcert-window.png" alt="The QuickCert window: three sites with on/off switches, the editor, the activity log and the status bar" width="760">
</p>

## Getting started

1. **Download** `QuickCert-1.0-setup.exe` from the
   [latest release](https://github.com/DutchRetroAddict/QuickCert/releases/latest) and install it.
   Windows asks for administrator rights; QuickCert needs them to set things up.
2. **Fill in the device's address**, the one you normally type, port included:
   `https://192.168.1.100:8443`. Or press **Find devices** and pick it from the list.
3. **Check the name** QuickCert suggests, or type your own, like `mynas.home.arpa`.
4. **Press Secure.** That's it. The line under the fields shows exactly what you'll get, and the
   list shows a green dot once it works.

The first time, QuickCert offers to restart your open browsers so they pick up the change. Your
tabs come back.

## Good to know

**It works on this PC only.** QuickCert makes *this* computer trust the device. Your phone, your
tablet or another PC will still show the warning, because nothing changes on the device or the
network itself. That's also why it's safe to try.

**Which name should I pick?** Anything ending in `.home.arpa` or `.internal`. Those are reserved
for home networks, so they'll never clash with a real website. QuickCert tells you as you type
whether a name is a good choice.

**Do I need to change anything on the device?** No. The device keeps working exactly as before,
at its old address too.

**What does "Name port" mean?** It's the port of the *new* name, not of the device. Leave it at
443 and the name needs no port at all. The device's own port goes in its address. QuickCert warns
you if the two get mixed up.

**Windows SmartScreen warns me.** QuickCert isn't code-signed (that costs money every year). Choose
*More info* and *Run anyway*. The source is all here if you'd rather build it yourself.

**Does it keep working after a restart?** Yes. QuickCert starts its proxy with Windows; you can
switch that off under Settings (the gear).

**How do I get rid of it?** Uninstall it like any other program. That first undoes everything
QuickCert changed, so nothing is left behind. To undo the changes but keep QuickCert and your
list of sites, use **Settings → Undo everything**.

**Something went wrong.** QuickCert keeps a crash log in `%LOCALAPPDATA%\QuickCert\crash-logs`
and offers to open it. It's handy to attach when you [open an issue](https://github.com/DutchRetroAddict/QuickCert/issues).

## What QuickCert changes on your PC

Nothing is hidden, and all of it is undone when you uninstall:

- **The hosts file:** each name you add points to this PC.
- **A small proxy:** [Caddy](https://caddyserver.com) runs in the background and passes each name
  on to its device.
- **A local certificate authority:** it makes the certificates, and Windows and your browsers
  trust it. Firefox and its relatives (LibreWolf, Waterfox, Floorp, Zen) are told to trust it too.
  Tor Browser and Mullvad Browser are left alone, as they should be.
- **A startup task**, if you keep *Start with Windows* on.

QuickCert never phones home and downloads nothing while it runs. Its data lives in
`C:\ProgramData\QuickCert`, which only administrators can open, because the certificate
authority's private key is in there.

## For tinkerers: building it yourself

Everything QuickCert is made of is in this repo, and one double-click builds it all:

```
build.bat
```

It fetches the latest stable Go (checked against its checksum, kept out of your PATH), compiles
the latest stable Caddy from source, and puts it all in one `out\QuickCert.exe`. If
[Inno Setup 7](https://jrsoftware.org/isdl.php) is installed, you also get the installer,
`out\QuickCert-1.0-setup.exe`. `build.bat -Offline` rebuilds without checking for newer versions.
`out\BUILD-INFO.txt` lists the exact versions and checksums.

Want to change something? Most of QuickCert is one PowerShell script, `QuickCert.ps1`. Edit it,
try it with `QuickCert-Preview.bat` (opens the window without changing anything), then run
`build.bat`.

<details>
<summary><b>What's in the repo</b></summary>

| File | What it is |
|---|---|
| `QuickCert.ps1` | The app itself: the window, the site list, the hosts file, the proxy, the certificates. |
| `main.go` | `QuickCert.exe`: opens the window, and with Caddy's arguments (`run`, `validate`, ...) it *is* Caddy. |
| `host\QuickCertApp.cs` | Runs the window as its own program, so Task Manager and the taskbar say QuickCert. |
| `installer\` | The installer (Inno Setup 7), its pictures, and the look of the TurboClad Installer Kit. |
| `assets\` | The logo, the icon, the screenshot, and the scripts that make them. See `assets\README.md`. |
| `build.bat`, `build.ps1` | The build. |
| `QuickCert.bat` | Runs `QuickCert.ps1` straight from the source, for real (needs a build first). |
| `QuickCert-Preview.bat` | Opens the window from the source without administrator rights. Changes nothing. |
| `winres\winres.json` | The exe's icon, version info and administrator manifest. |
| `go.mod`, `go.sum` | The Go module. The build keeps Caddy at its latest stable version. |

</details>

<details>
<summary><b>How it works under the hood</b></summary>

- `QuickCert.exe` copies itself to `C:\ProgramData\QuickCert\caddy.exe`, which runs as the proxy.
  The "QuickCert Proxy" task starts it at boot, as SYSTEM.
- Each name gets a line in the hosts file pointing to `127.0.0.1`, and a site in Caddy's
  configuration that forwards it to the device (`tls internal`, `reverse_proxy`).
- Caddy's own certificate authority signs a certificate for each name. Its root goes into Windows'
  trusted root store; Firefox-based browsers get the `ImportEnterpriseRoots` policy, in the
  registry and in `distribution\policies.json`.
- Open browsers are closed the way Windows Update closes apps (Restart Manager), so they save
  their tabs, and reopened as your normal user with those tabs restored.
- The site list is in `sites.json`, the settings in `settings.json`, both in
  `C:\ProgramData\QuickCert`. Every start writes its steps to `%LOCALAPPDATA%\QuickCert\startup.log`.

</details>

## License

QuickCert is free and open source under the [Apache License 2.0](LICENSE): use it, change it and
share it, also commercially, as long as the copyright and license notices stay with it. The
QuickCert name and logo aren't included in that, so a changed version needs a name and logo of
its own. The Chakra Petch font in `assets/fonts` keeps its own SIL Open Font License. Details in
[NOTICE](NOTICE) and [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).

Made by **DutchRetroAddict** · © 2026 · with [Caddy](https://caddyserver.com) doing the heavy lifting.
