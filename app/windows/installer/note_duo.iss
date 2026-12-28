; The setup of the Windows app (Inno Setup 6.3 or newer), for one user: no administrator is asked for, and the
; app can replace its folder when it updates itself. scripts/package-windows.sh runs it:
;   ISCC /DVersion=0.2.0 /DSource=<the packed folder> /DOut=<folder> /DName=<file name> [/DSigned /Ssign=…]
#define Helper "note_duo_update.exe"

[Setup]
AppId={{6E0B7C52-3B0E-4B7F-9A55-0D6C1F1E8A24}
AppName=Note Duo
; No version in the list of installed apps: the app's updates don't go through this setup.
AppVerName=Note Duo (experimental)
AppPublisher=Angelo Germinario
AppPublisherURL=https://github.com/angelogerminario/note_duo
VersionInfoVersion={#Version}
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.17763
; Always the same folder, with nothing in it but the app: the app only replaces a folder like that.
DefaultDirName={localappdata}\Programs\Note Duo
DisableDirPage=yes
UsePreviousAppDir=no
UninstallFilesDir={localappdata}\Programs\Note Duo Setup
UninstallDisplayIcon={app}\note_duo.exe
DisableProgramGroupPage=yes
DisableReadyPage=yes
; The app's own (runner/main.cpp): it has to be closed first.
AppMutex=AngeloGerminario.NoteDuo
SetupIconFile=..\runner\resources\app_icon.ico
WizardStyle=modern
Compression=lzma2
SolidCompression=yes
OutputDir={#Out}
OutputBaseFilename={#Name}
#ifdef Signed
SignTool=sign
#endif

[Tasks]
Name: desktop; Description: "Add an icon to the desktop"; Flags: unchecked

[Files]
Source: "{#Source}\{#Helper}"; Flags: dontcopy
Source: "{#Source}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs

[Icons]
Name: "{autoprograms}\Note Duo"; Filename: "{app}\note_duo.exe"; AppUserModelID: "AngeloGerminario.NoteDuo"
Name: "{autodesktop}\Note Duo"; Filename: "{app}\note_duo.exe"; AppUserModelID: "AngeloGerminario.NoteDuo"; Tasks: desktop

[Run]
Filename: "{app}\note_duo.exe"; Description: "Open Note Duo"; Flags: nowait postinstall skipifsilent

[Code]
// The version that is there goes first, its own files only (it may have updated itself since this setup put
// it there). A file somebody keeps in the folder stays.
function RemoveVersion(Helper: String): Boolean;
var
  Code: Integer;
begin
  Result := Exec(Helper, '--remove "' + ExpandConstant('{app}') + '"', ExpandConstant('{tmp}'), SW_HIDE,
    ewWaitUntilTerminated, Code) and (Code = 0);
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  Result := '';
  ExtractTemporaryFile('{#Helper}');
  if not RemoveVersion(ExpandConstant('{tmp}\{#Helper}')) then
    Result := 'The version that is installed can''t be replaced. Close Note Duo and try again.';
end;

procedure CurUninstallStepChanged(Step: TUninstallStep);
var
  Helper: String;
begin
  if Step <> usUninstall then exit;
  // From elsewhere: Windows can't delete a program that runs.
  Helper := ExpandConstant('{tmp}\{#Helper}');
  if FileCopy(ExpandConstant('{app}\{#Helper}'), Helper, False) then RemoveVersion(Helper);
end;
