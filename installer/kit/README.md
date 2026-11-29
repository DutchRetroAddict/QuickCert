# The installer's look

A copy of the parts of the **TurboClad Installer Kit** (© 2026 DutchRetroAddict) that QuickCert's
installer uses, unchanged, so this project builds on its own:

| File | What it is |
|---|---|
| `look\look-setup.iss` | The look's [Setup] part: dark Inno Setup in navy and red, the sidebar, the seal top right. |
| `look\look-code.iss` | The look's [Code] part: the taller header with the tri-colour strip, the navy button bar, the picture buttons, the tip box. |
| `look\make-style.cs`, `make-style.ps1` | Make `look\gen\turboclad-dark.vsf`, the colours of the controls, from Inno Setup 7's own dark style (`build.ps1` runs it). |
| `parts\helpers.iss` | Small helpers: labels and radio buttons for custom pages, command-line switches, versions. |
| `art\back-*.png`, `art\strip-*.bmp` | The page background and the tri-colour strip. |

QuickCert's own pictures (the sidebar and the seal top right) are in `installer\art`, made by
`assets\source\make_installer_art.py`. To take up a newer kit, copy these files over again.
