#define Name "VDO.Ninja Webcam"
#define Runtime "{app}\runtime-" + PayloadId
[Setup]
AppId={{79B15037-FBC3-486E-A32C-084310895672}
AppName={#Name}
AppVersion=0.1.0
AppPublisher=VDO.Ninja
#ifdef SignRelease
SignTool=webcam
SignedUninstaller=yes
#endif
DefaultDirName={localappdata}\Programs\VDO.Ninja Webcam
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
DisableProgramGroupPage=yes
DisableDirPage=yes
CloseApplications=no
Compression=lzma2/fast
LZMANumBlockThreads=2
LZMANumFastBytes=32
SolidCompression=yes
OutputDir={#OutputPath}
OutputBaseFilename=VDO.Ninja Webcam Setup
UninstallDisplayIcon={#Runtime}\VDO.Ninja Webcam.exe

[Files]
Source: "{#Payload}\*"; DestDir: "{#Runtime}"; Flags: recursesubdirs createallsubdirs onlyifdoesntexist

[Icons]
Name: "{userprograms}\VDO.Ninja Webcam"; Filename: "{#Runtime}\VDO.Ninja Webcam.exe"

[Registry]
Root: HKCU64; Subkey: "Software\Classes\CLSID\{{79B15037-FBC3-486E-A32C-084310895672}"; ValueType: string; ValueName: ""; ValueData: "VDO.Ninja Camera"; Flags: uninsdeletekey
Root: HKCU64; Subkey: "Software\Classes\CLSID\{{79B15037-FBC3-486E-A32C-084310895672}\InprocServer32"; ValueType: string; ValueName: ""; ValueData: "{#Runtime}\vdo-ninja-camera.dll"
Root: HKCU64; Subkey: "Software\Classes\CLSID\{{79B15037-FBC3-486E-A32C-084310895672}\InprocServer32"; ValueType: string; ValueName: "ThreadingModel"; ValueData: "Both"
Root: HKCU64; Subkey: "Software\Classes\CLSID\{{860BB310-5D01-11D0-BD3B-00A0C911CE86}\Instance\{{79B15037-FBC3-486E-A32C-084310895672}"; ValueType: string; ValueName: "CLSID"; ValueData: "{{79B15037-FBC3-486E-A32C-084310895672}"; Flags: uninsdeletekey
Root: HKCU64; Subkey: "Software\Classes\CLSID\{{860BB310-5D01-11D0-BD3B-00A0C911CE86}\Instance\{{79B15037-FBC3-486E-A32C-084310895672}"; ValueType: string; ValueName: "FriendlyName"; ValueData: "VDO.Ninja Camera"

[Run]
Filename: "{#Runtime}\VDO.Ninja Webcam.exe"; Description: "Open VDO.Ninja Webcam"; Flags: postinstall nowait skipifsilent
