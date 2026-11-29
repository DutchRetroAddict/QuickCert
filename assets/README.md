# QuickCert v1.0 - logo and icon

© 2026 DutchRetroAddict

The seal with a check mark and the three speed lines, and the "QuickCert" lettering in Chakra
Petch Bold Italic: "Quick" in silver (gunmetal on light backgrounds), "Cert" in red, with a thin
outline.

## Which file for what

| Folder | What's in it |
|---|---|
| `svg\` | Every asset as SVG, the masters. The lettering is outlines, so no font is needed. |
| `png\` | The same as PNG with a transparent background (logos 1200 wide, seals 512 high). |
| `icon\` | The app icon: `quickcert.ico` (16 to 256 px) and each size as PNG. |
| `header\` | `quickcert-header.png`, the logo in the app window's header. |
| `screenshots\` | `quickcert-window.png`, the window with example sites (for the README). |
| `social\` | `quickcert-social-preview.png` (1280 x 640), the picture GitHub shows when the repo is shared. |
| `fonts\` | Chakra Petch Bold Italic and its licence (SIL Open Font License 1.1). |
| `source\` | `make_assets.py` (writes the SVGs) and `render.mjs` (writes the PNGs and the .ico); `make_installer_art.py` (the installer's sidebar and seal in `installer\art`, on `installer-sidebar-base.png`); `make_social_preview.py` (the social preview). |

| Asset | Dark backgrounds | Light backgrounds |
|---|---|---|
| Logo, horizontal | `quickcert-logo-horizontal-dark` | `quickcert-logo-horizontal-light` |
| Logo, stacked | `quickcert-logo-stacked-dark` | `quickcert-logo-stacked-light` |
| Seal | `quickcert-seal-dark` (navy centre, white check) | `quickcert-seal-light` (open centre, navy check, outlined) |
| Seal, small (48 px and below) | `quickcert-seal-dark-flat` | `quickcert-seal-light-flat` |
| One colour | `...-white` | `...-navy` |

The app icon is the same on dark and light: a navy tile with a red border. From 48 px up it has
the gradients; at 32, 24 and 16 px it has its own flat design with a relatively thicker border,
so it stays sharp.

## Changing the logo

1. Edit `source\make_assets.py` (colours and measurements are at the top) and run it:
   `python make_assets.py` (needs `pip install fonttools`).
2. Render: in `source\`, `npm install @resvg/resvg-js` once, then `node render.mjs`.
3. Run `build.bat` in the project folder: the icon and the header logo go into QuickCert.exe
   (the icon into QuickCertApp.exe too).
