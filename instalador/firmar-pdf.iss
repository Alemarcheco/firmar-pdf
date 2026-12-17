; Instalador de Firmar PDF para Windows (Inno Setup 6).
; No pide permisos de administrador: se instala solo para el usuario.
#define Version GetEnv("APP_VERSION")
#if Version == ""
  #define Version "1.0.0"
#endif

[Setup]
AppId={{6E0B3D2A-6F7C-4E7B-9C61-5B9D8A0F1C42}
AppName=Firmar PDF
AppVersion={#Version}
AppPublisher=Alemarcheco
DefaultDirName={localappdata}\Programs\Firmar PDF
DefaultGroupName=Firmar PDF
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
OutputDir=..\salida
OutputBaseFilename=FirmarPDF-Instalador
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\FirmarPDF.exe
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
ChangesAssociations=yes

[Languages]
Name: "es"; MessagesFile: "compiler:Languages\Spanish.isl"

[Tasks]
Name: "escritorio"; Description: "Crear acceso directo en el escritorio"; GroupDescription: "Accesos directos:"

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\Firmar PDF"; Filename: "{app}\FirmarPDF.exe"
Name: "{userdesktop}\Firmar PDF"; Filename: "{app}\FirmarPDF.exe"; Tasks: escritorio

[Registry]
; Aparece en clic derecho -> Abrir con -> Firmar PDF (no cambia el programa predeterminado).
Root: HKCU; Subkey: "Software\Classes\FirmarPDF.pdf"; ValueType: string; ValueName: ""; ValueData: "Documento PDF"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\FirmarPDF.pdf\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: "{app}\FirmarPDF.exe,0"
Root: HKCU; Subkey: "Software\Classes\FirmarPDF.pdf\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\FirmarPDF.exe"" ""%1"""
Root: HKCU; Subkey: "Software\Classes\.pdf\OpenWithProgids"; ValueType: string; ValueName: "FirmarPDF.pdf"; ValueData: ""; Flags: uninsdeletevalue
Root: HKCU; Subkey: "Software\Classes\Applications\FirmarPDF.exe\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\FirmarPDF.exe"" ""%1"""; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\Applications\FirmarPDF.exe\SupportedTypes"; ValueType: string; ValueName: ".pdf"; ValueData: ""

[Run]
Filename: "{app}\FirmarPDF.exe"; Description: "Abrir Firmar PDF"; Flags: nowait postinstall skipifsilent
