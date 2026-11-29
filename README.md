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

**Moi!**

You open your NAS. Your browser yells **"Your connection is not private"**. You click *Advanced*.
You click *Continue anyway*. Every. Single. Time. And the address? `https://192.168.1.100:8443`.
Good luck remembering that one.

Enough of that. Give the device a name, click **Secure**, done. `https://mynas.home.arpa`, padlock,
no warnings, in every browser on your PC.

<p align="center">
  <img src="assets/screenshots/quickcert-window.png" alt="The QuickCert window: three sites with on/off switches, the editor, the activity log and the status bar" width="760">
</p>

## Getting started

*Nait soezen, moar doun.* Less talk, more doing.

1. **Download** `QuickCert-1.0-setup.exe` from the
   [latest release](https://github.com/DutchRetroAddict/QuickCert/releases/latest). Install it.
   Windows asks for administrator rights. Say yes, QuickCert can't do its job without them.
2. **Type the device's address**, the one you always type, port and all: `https://192.168.1.100:8443`.
   Too lazy? Press **Find devices** and pick it.
3. **Check the name.** Don't like it? Type your own, like `mynas.home.arpa`.
4. **Press Secure.** Green dot? Done.

The first time, QuickCert offers to restart your open browsers. Your tabs come back. No drama.

## Straight answers

**Does my phone stop complaining too?** No. QuickCert fixes *this* PC, nothing else. Your phone,
tablet and other PCs keep whining. 
Nothing changes on the device or the network, and that's exactly why it's safe to try.

**Which name?** Something ending in `.home.arpa`. That's for home networks only,
so no real website will ever get in the way. QuickCert tells you while you type.

**Do I have to touch the device?** No. It keeps working, old address and all.

**What's "Name port"?** The port of the *new* name. Not the device's. Leave it at 443 and you never
see it. The device's port goes in its address. Mix them up and QuickCert tells you.

**Windows SmartScreen is nagging.** QuickCert isn't code-signed. That costs money every year, so no.
Click *More info*, then *Run anyway*. Don't trust it? Fair enough. The source is right here; build
it yourself.

**After a restart?** Still works. QuickCert starts with Windows. Don't want that? Settings (the
gear), switch it off.

**Getting rid of it?** Uninstall it. Everything QuickCert changed goes with it. Nothing left behind.
Want to keep QuickCert and your list but undo the changes? **Settings → Undo everything**.

**It broke.** It happens. QuickCert keeps a crash log in `%LOCALAPPDATA%\QuickCert\crash-logs` and
offers to open it. Put it in an [issue](https://github.com/DutchRetroAddict/QuickCert/issues).

## What it does to your PC

No secrets. All of it goes when you uninstall.

- **The hosts file:** each name you add points to this PC.
- **A small proxy:** [Caddy](https://caddyserver.com) runs in the background and passes each name
  on to its device.
- **A local certificate authority:** it makes the certificates; Windows and your browsers trust it.
  Firefox and its relatives (LibreWolf, Waterfox, Floorp, Zen) get told to trust it too. Tor Browser
  and Mullvad Browser are left alone. As they should be.
- **A startup task**, if you leave *Start with Windows* on.

QuickCert doesn't phone home. It downloads nothing while it runs. Its data sits in
`C:\ProgramData\QuickCert`, and only administrators get in there, because the certificate
authority's private key lives there.

## Building it yourself

Everything is in this repo. One double-click:

```
build.bat
```

It gets the latest stable Go (checksum checked, kept out of your PATH), builds the latest stable
Caddy from source and puts it all in one `out\QuickCert.exe`. Got
[Inno Setup 7](https://jrsoftware.org/isdl.php)? Then you get the installer too,
`out\QuickCert-1.0-setup.exe`. `build.bat -Offline` builds without looking for newer versions.
`out\BUILD-INFO.txt` lists the exact versions and checksums.

Want to change something? Most of QuickCert is one PowerShell script, `QuickCert.ps1`. Change it,
try it with `QuickCert-Preview.bat` (shows the window, touches nothing), then run `build.bat`.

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

[Apache License 2.0](LICENSE). Use it, change it, share it, sell it if you like. Keep the copyright
and license notices with it. The QuickCert name and logo aren't part of the deal: make a changed
version, give it your own name and logo. The Chakra Petch font in `assets/fonts` has its own SIL
Open Font License. The fine print: [NOTICE](NOTICE) and [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).

Made by **DutchRetroAddict** · © 2026 · [Caddy](https://caddyserver.com) does the heavy lifting.
