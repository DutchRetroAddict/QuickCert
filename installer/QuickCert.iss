; QuickCert v1.0 - the installer. Copyright (c) 2026 DutchRetroAddict
;
; Made with Inno Setup 7 and the look of the TurboClad Installer Kit (a copy is in installer\kit).
; build.ps1 compiles it after QuickCert.exe; by hand:  ISCC.exe /DArch=x64compatible installer\QuickCert.iss
;
; Installs QuickCert.exe in Program Files with a Start menu entry. Uninstalling first runs
; "QuickCert.exe --uninstall": the same as Undo everything (hosts entries, the proxy and its
; startup task, the trusted certificate and the browser policies), then the data folder goes.

#define KitDir   AddBackslash(SourcePath) + "kit"
#define Root     AddBackslash(SourcePath) + ".."

#define AppName  "QuickCert"
#define AppVer   "1.0"
#define Maker    "DutchRetroAddict"
#define Site     "https://github.com/DutchRetroAddict/QuickCert"
#define ExeName  "QuickCert.exe"
#ifndef Arch
  #define Arch "x64compatible"
#endif

; QuickCert's own pictures instead of the kit's
#define KitSidebar AddBackslash(SourcePath) + "art\sidebar.bmp"
#define KitShield  AddBackslash(SourcePath) + "art\small"
#define KitIcon    Root + "\assets\icon\quickcert.ico"

[Setup]
; the same id for every version, so an update finds the earlier install
AppId={{E1B52EB1-C488-4A50-9D47-F0E68CBAC863}
AppName={#AppName}
AppVersion={#AppVer}
AppVerName={#AppName} v{#AppVer}
AppPublisher={#Maker}
AppPublisherURL={#Site}
AppSupportURL={#Site}/issues
AppCopyright=© 2026 {#Maker}
VersionInfoVersion=1.0.0.0
VersionInfoDescription={#AppName} Setup
UninstallDisplayName={#AppName}
UninstallDisplayIcon={app}\{#ExeName}
DefaultDirName={autopf}\{#Maker}\{#AppName}
DisableProgramGroupPage=yes
DisableReadyPage=yes
; QuickCert edits the hosts file, the certificate store and a startup task: it needs administrator rights
PrivilegesRequired=admin
ArchitecturesAllowed={#Arch}
ArchitecturesInstallIn64BitMode={#Arch}
MinVersion=10.0
; a QuickCert window that is open is closed before its files are replaced
CloseApplications=yes
RestartApplications=no
OutputDir={#Root}\out
OutputBaseFilename=QuickCert-{#AppVer}-setup
Compression=lzma2/max
SolidCompression=yes
ShowLanguageDialog=no

#include KitDir + "\look\look-setup.iss"

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Messages]
WelcomeLabel1=Welcome to {#AppName}
WelcomeLabel2=This installs {#AppName} v{#AppVer}: friendly names with a trusted padlock for the devices on your network, so your browser stops warning you.%n%nEverything happens on this PC. Uninstalling {#AppName} undoes all of it.
ClickNext=Click Next to continue.
FinishedHeadingLabel={#AppName} is ready
FinishedLabelNoIcons={#AppName} v{#AppVer} is installed. You find it in the Start menu.
FinishedLabel={#AppName} v{#AppVer} is installed. You find it in the Start menu.
ConfirmUninstall=Remove %1?%n%nThis also removes everything {#AppName} set up on this PC: its names in the hosts file, the proxy and its startup task, the trusted certificate and the browser policies.

[Tasks]
Name: "desktopicon"; Description: "Put {#AppName} on the desktop"; Flags: unchecked

[Files]
; the first file starts a new block after the kit's strip pictures
Source: "{#Root}\out\{#ExeName}"; DestDir: "{app}"; Flags: ignoreversion solidbreak
Source: "{#Root}\README.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Root}\THIRD-PARTY-NOTICES.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Root}\LICENSE"; DestDir: "{app}"; DestName: "LICENSE.txt"; Flags: ignoreversion
Source: "{#Root}\NOTICE"; DestDir: "{app}"; DestName: "NOTICE.txt"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#ExeName}"; Comment: "Trusted HTTPS names for the devices on your network"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#ExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#ExeName}"; Description: "Start {#AppName}"; Flags: postinstall nowait skipifsilent

[UninstallRun]
; Undo everything, then the data folder (QuickCert.exe --uninstall waits until it is done)
Filename: "{app}\{#ExeName}"; Parameters: "--uninstall"; Flags: runhidden waituntilterminated; RunOnceId: "QuickCertUndo"

#include KitDir + "\look\look-code.iss"
#include KitDir + "\parts\helpers.iss"

[Code]
var
  InfoPage: TWizardPage;

{ what QuickCert changes, said before anything is installed }
procedure MakePages;
begin
  InfoPage := CreateCustomPage(wpWelcome, 'What QuickCert does on this PC', 'Nothing changes on your devices themselves.');
  KitLabel(InfoPage, 0, 0, 0, 20, 'When you secure a site, QuickCert:');
  KitLabel(InfoPage, 12, 28, 0, 36, '•  points its name at this PC in the hosts file');
  KitLabel(InfoPage, 12, 62, 0, 36, '•  runs a small proxy (Caddy) that passes the name on to the device');
  KitLabel(InfoPage, 12, 96, 0, 36, '•  signs a certificate with its own local authority, which Windows and your browsers trust');
  KitLabel(InfoPage, 12, 130, 0, 36, '•  can start the proxy with Windows, so the names keep working after a restart');
  KitTip(InfoPage, 0, ScaleY(178), InfoPage.SurfaceWidth, ScaleY(48),
    'Settings > Undo everything removes all of this at any time, and uninstalling does the same.');
end;

procedure InitializeWizard;
begin
  MakePages;
  KitLookInit;
end;

procedure CurPageChanged(CurPageID: Integer);
begin
  { last: the buttons and the header follow the page }
  KitLookPageChanged;
end;
