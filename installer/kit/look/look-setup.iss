; TurboClad Installer Kit · © 2026 DutchRetroAddict
; look\look-setup.iss: the TurboClad look, the [Setup] part. Include it after your own [Setup] section;
; the product script defines KitDir (the kit's folder) first. Optional before including:
;   #define KitSidebar  "path\to\your-sidebar.bmp"           (164 x 314, the welcome and finish pages)
;   #define KitShield   "path\to\small"  (the shield top right: small-100.bmp ... small-250.bmp next to it)
;   #define KitIcon     "path\to\your.ico"                  (the icon of Setup.exe, the uninstaller and Apps)

#ifndef KitDir
  #error Define KitDir (the kit's folder) before including look-setup.iss
#endif
#ifndef KitSidebar
  #define KitSidebar KitDir + "\art\sidebar.bmp"
#endif
#ifndef KitIcon
  #define KitIcon KitDir + "\art\icon.ico"
#endif
#ifndef KitShield
  #define KitShield KitDir + "\art\small"
#endif

[Setup]
; dark Inno Setup, recoloured: the control colours come from look\gen\turboclad-dark.vsf, which
; check-look.cmd (or make-style.ps1) makes from the dark style of the Inno Setup 7 on this PC
WizardStyle=modern dark includetitlebar hidebevels
WizardStyleFile={#KitDir}\look\gen\turboclad-dark.vsf
WizardBackColor=#0b1220
WizardBackImageFile={#KitDir}\art\back-100.png,{#KitDir}\art\back-150.png,{#KitDir}\art\back-200.png,{#KitDir}\art\back-250.png
; the icon of Setup.exe (and of the uninstaller)
SetupIconFile={#KitIcon}
WizardImageFile={#KitSidebar}
WizardSmallImageFile={#KitShield}-100.bmp,{#KitShield}-150.bmp,{#KitShield}-200.bmp,{#KitShield}-250.bmp
; the shield is 32-bit with a transparent background
WizardImageAlphaFormat=defined

[LangOptions]
; 13 px text, 10 pt: the whole wizard grows with it, to the size of the canvas
DialogFontSize=10

[Files]
; the tri-colour strip under every page title, in a small block of its own so it is unpacked at once.
; Give your own first file the flag solidbreak.
Source: "{#KitDir}\art\strip-100.bmp"; Flags: dontcopy solidbreak
Source: "{#KitDir}\art\strip-150.bmp"; Flags: dontcopy
Source: "{#KitDir}\art\strip-200.bmp"; Flags: dontcopy
