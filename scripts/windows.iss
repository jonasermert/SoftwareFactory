[Setup]
#ifdef DartTrial
AppId=jonasermert.SoftwareFactory.DartTrial
AppName=Software Factory Dart Trial
#else
AppId=jonasermert.SoftwareFactory
AppName=Software Factory
#endif
AppVersion={#FactoryVersion}
AppPublisher=Jonas Ermert
AppPublisherURL=https://github.com/jonasermert/softwarefactory
#ifdef DartTrial
DefaultDirName={localappdata}\Programs\SoftwareFactory-Dart
#else
DefaultDirName={localappdata}\Programs\SoftwareFactory
#endif
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
SetupIconFile={#SourcePath}\..\apps\factory_windows\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\SoftwareFactory.exe
#ifdef DartTrial
OutputBaseFilename=SoftwareFactory-Dart-Setup-x64
#else
OutputBaseFilename=SoftwareFactory-Setup-x64
#endif
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Languages]
Name: "en"; MessagesFile: "compiler:Default.isl"

[Files]
Source: "{#Payload}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
#ifdef DartTrial
Name: "{autoprograms}\Software Factory Dart Trial"; Filename: "{app}\SoftwareFactory.exe"; WorkingDir: "{app}"
#else
Name: "{autoprograms}\Software Factory"; Filename: "{app}\SoftwareFactory.exe"; WorkingDir: "{app}"
#endif

[Run]
Filename: "{app}\SoftwareFactory.exe"; Description: "{cm:LaunchProgram,Software Factory}"; Flags: nowait postinstall skipifsilent
