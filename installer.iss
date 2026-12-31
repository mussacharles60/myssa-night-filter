[Setup]
AppId={{7E3B2C41-9A5D-4F8E-B1C6-2D4A8F9E5B17}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisherURL={#Website}
AppPublisher={#Company}
; Per-user install: no admin needed, and the app can save its settings
PrivilegesRequired=lowest
LicenseFile=LICENSE.txt
DefaultDirName={localappdata}\Programs\{#AppName}
DisableProgramGroupPage=yes
OutputDir=dist
OutputBaseFilename={#SetupName}-v{#AppVersion}
SetupIconFile=myssa.ico
UninstallDisplayIcon={app}\myssa.ico
AppMutex=MyssaNightFilter

[Files]
Source: "dist\app\{#AppName}.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "dist\app\night-filter-pro.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "dist\app\app.json"; DestDir: "{app}"; Flags: ignoreversion
Source: "dist\app\LICENSE.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "dist\app\myssa.ico"; DestDir: "{app}"; Flags: ignoreversion

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppName}.exe"; AppUserModelID: "MyssaTech.NightFilter"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppName}.exe"; Tasks: desktopicon; AppUserModelID: "MyssaTech.NightFilter"

[Run]
Filename: "{app}\{#AppName}.exe"; Description: "Open {#AppName}"; Flags: nowait postinstall skipifsilent

[Registry]
; Remove the "Start with Windows" entry on uninstall
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: none; ValueName: "MyssaNightFilter"; Flags: dontcreatekey uninsdeletevalue

[UninstallDelete]
Type: files; Name: "{app}\night-filter.json"
