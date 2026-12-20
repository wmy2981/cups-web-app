; CUPS Web Windows Installer Script (Inno Setup 6)
; Supports x64 and arm64 architectures, standard install/upgrade/uninstall,
; AppUserModelID for Windows Toast Notifications, and optional user data retention on uninstall.

#define MyAppName "CUPS Web"
#define MyAppExeName "cups_web_app.exe"
#define MyAppPublisher "cups-web-app"
#define MyAppURL "https://github.com/wmy2981/cups-web-app"
#define MyAppAumid "com.cupsweb.cups_web_app"

#ifndef MyAppVersion
  #define MyAppVersion "0.3.0"
#endif

#ifndef MyAppArch
  #define MyAppArch "x64"
#endif

#ifndef MySourceDir
  #define MySourceDir "..\..\build\windows\x64\runner\Release"
#endif

#ifndef MyOutputDir
  #define MyOutputDir "..\..\staged-windows"
#endif

#ifndef MyOutputBaseFilename
  #define MyOutputBaseFilename "cups-web-app-windows-setup"
#endif

[Setup]
AppId={{7D8E5A1F-4B2C-4E91-9A63-8C5F1E2D3A4B}}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}/issues
AppUpdatesURL={#MyAppURL}/releases
DefaultDirName={autopf}\{#MyAppName}
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
OutputDir={#MyOutputDir}
OutputBaseFilename={#MyOutputBaseFilename}
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
UninstallDisplayName={#MyAppName}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes
RestartApplications=no
#if MyAppArch == "arm64"
ArchitecturesAllowed=arm64
ArchitecturesInstallIn64BitMode=arm64
#else
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
#endif

[Languages]
#ifdef HasZhCN
Name: "chinesesimplified"; MessagesFile: "compiler:Languages\ChineseSimplified.isl"
#endif
Name: "english"; MessagesFile: "compiler:Default.isl"

[CustomMessages]
english.LaunchProgram=Launch {#MyAppName}
english.CreateDesktopShortcut=Create a desktop shortcut
english.KeepUserDataPrompt=Do you want to keep your user data (server profiles, theme settings, and print queue)?%n%n• Click "Yes" to keep user data in %APPDATA%\CUPS Web for future reinstalls.%n• Click "No" to permanently delete all user data.
#ifdef HasZhCN
chinesesimplified.LaunchProgram=启动 {#MyAppName}
chinesesimplified.CreateDesktopShortcut=创建桌面快捷方式
chinesesimplified.KeepUserDataPrompt=是否保留您的用户数据（服务器配置、主题设置与打印队列）？%n%n• 点击「是」：保留 %APPDATA%\CUPS Web 中的数据，下次安装可直接使用%n• 点击「否」：彻底清除所有用户数据
#endif

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopShortcut}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#MySourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; AppUserModelID: "{#MyAppAumid}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon; AppUserModelID: "{#MyAppAumid}"

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram}"; Flags: nowait postinstall skipifsilent

[Code]
procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  AppDataDir: string;
  LegacyDataDir: string;
  DeleteData: Boolean;
begin
  if CurUninstallStep = usPostUninstall then
  begin
    AppDataDir := ExpandConstant('{userappdata}\CUPS Web');
    LegacyDataDir := ExpandConstant('{localappdata}\cups_web_app');
    if DirExists(AppDataDir) or DirExists(LegacyDataDir) then
    begin
      DeleteData := False;
      if UninstallSilent then
      begin
        DeleteData := ExpandConstant('{param:DELETEUSERDATA|0}') = '1';
      end
      else
      begin
        DeleteData := MsgBox(
          CustomMessage('KeepUserDataPrompt'),
          mbConfirmation,
          MB_YESNO or MB_DEFBUTTON1
        ) = IDNO;
      end;
      if DeleteData then
      begin
        if DirExists(AppDataDir) then
          DelTree(AppDataDir, True, True, True);
        if DirExists(LegacyDataDir) then
          DelTree(LegacyDataDir, True, True, True);
      end;
    end;
  end;
end;
