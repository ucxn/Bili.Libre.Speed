[Setup]
AppId={{APP_ID}}
AppVersion={{APP_VERSION}}
AppName={{DISPLAY_NAME}}
AppPublisher={{PUBLISHER_NAME}}
AppPublisherURL={{PUBLISHER_URL}}
AppSupportURL=https://space.bilibili.com/501430041
AppUpdatesURL=https://github.com/ucxn/Bili.Libre.Speed/releases
AppContact=QQ群 680464365
DefaultDirName={{INSTALL_DIR_NAME}}
DisableProgramGroupPage=yes
OutputDir=.
OutputBaseFilename={{OUTPUT_BASE_FILENAME}}
Compression=lzma
SolidCompression=yes
SetupIconFile={{SETUP_ICON_FILE}}
WizardStyle=modern
CloseApplications=yes
RestartApplications=no
UninstallDisplayIcon={app}\\{{EXECUTABLE_NAME}}
PrivilegesRequired={{PRIVILEGES_REQUIRED}}
ArchitecturesInstallIn64BitMode=x64compatible

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "chinesesimplified"; MessagesFile: "compiler:Languages\ChineseSimplified.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: checkedonce

[Files]
#ifdef CPU_CHECK_DLL
Source: "{#CPU_CHECK_DLL}"; Flags: dontcopy noencryption
#endif
Source: "{{SOURCE_DIR}}\\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
; NOTE: Don't use "Flags: ignoreversion" on any shared system files

[Icons]
Name: "{autoprograms}\\{{DISPLAY_NAME}}"; Filename: "{app}\\{{EXECUTABLE_NAME}}"
Name: "{autodesktop}\\{{DISPLAY_NAME}}"; Filename: "{app}\\{{EXECUTABLE_NAME}}"; Tasks: desktopicon

[Registry]
Root: HKCU; Subkey: "Software\\Classes\\bilibili"; ValueType: string; ValueData: "URL:Bilibili Protocol"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\\Classes\\bilibili"; ValueType: string; ValueName: "URL Protocol"; ValueData: ""
Root: HKCU; Subkey: "Software\\Classes\\bilibili\\DefaultIcon"; ValueType: string; ValueData: "{app}\\{{EXECUTABLE_NAME}},0"
Root: HKCU; Subkey: "Software\\Classes\\bilibili\\shell\\open\\command"; ValueType: string; ValueData: """{app}\\{{EXECUTABLE_NAME}}"" ""%1"""

[Run]
Filename: "{app}\\{{EXECUTABLE_NAME}}"; Description: "{cm:LaunchProgram,{{DISPLAY_NAME}}}"; Flags: nowait postinstall skipifsilent runasoriginaluser

[Code]
function IsProcessorFeaturePresent(ProcessorFeature: DWORD): BOOL;
  external 'IsProcessorFeaturePresent@kernel32.dll stdcall';

#ifdef CPU_CHECK_DLL
function PcCheckV3: Integer;
  external 'PcCheckV3@files:cpu_check_v3.dll cdecl delayload';
#endif

function HasAvx2Support: Boolean;
var
  Ver: TWindowsVersion;
begin
  Result := False;
  // Step 1: Fast-path via OS API on Win10 2004+ / Win11 (zero temp DLL extraction)
  try
    GetWindowsVersionEx(Ver);
    if (Ver.Major > 10) or ((Ver.Major = 10) and (Ver.Build >= 19041)) then
    begin
      if IsProcessorFeaturePresent(40) then
      begin
        Result := True;
        Exit;
      end;
    end;
  except
  end;

  // Step 2: Exact hardware CPUID check (only runs if Step 1 did not confirm AVX2)
#ifdef CPU_CHECK_DLL
  try
    Result := (PcCheckV3 = 1);
  except
    Result := False;
  end;
#endif
end;

function InitializeSetup: Boolean;
var
  Code: Integer;
  Msg: String;
begin
  if (Pos('aarch64', '{{OUTPUT_BASE_FILENAME}}') > 0) and (ProcessorArchitecture <> paARM64) then
  begin
    if ProcessorArchitecture = paX86 then
      Msg := '你下载的是 ARM64（WoA）专用安装包，当前系统为 32 位 Windows，无法安装。请下载 32 位（x86）版本。'
    else
      Msg := '你下载的是 ARM64（WoA）专用安装包，当前电脑为 x64 架构，无法安装。请下载 x64_AMD64 版本。';
  end
  else if ProcessorArchitecture = paX86 then
    Msg := '当前系统为 32 位 Windows，无法安装 64 位版本，请下载 32 位（x86）版本。'
  else if (Pos('aarch64', '{{OUTPUT_BASE_FILENAME}}') = 0) and (not HasAvx2Support) then
    Msg := '当前电脑 CPU 不支持 AVX2（x86-64-v3）指令集，无法运行此安装版。请下载 RAR 绿色版。';

  if Msg <> '' then
  begin
    if MsgBox(
      Msg + #13#10#13#10 +
      '下载地址：github.com/ucxn/Bili.Libre.Speed' + #13#10 +
      '或 Google 搜索【PiliBro 哥哥科技】' + #13#10#13#10 +
      '是否立即用浏览器打开下载页？',
      mbError, MB_YESNO) = IDYES then
      ShellExec('open', 'https://github.com/ucxn/Bili.Libre.Speed/releases/latest', '', '', SW_SHOWNORMAL, ewNoWait, Code);
    Result := False;
    Exit;
  end;
  Result := True;
end;

// Restart Manager often fails to close the app (it keeps running in the
// tray), so end it and its WebView children before files are replaced.
procedure KillApp;
var
  Code: Integer;
begin
  Exec(ExpandConstant('{sys}\taskkill.exe'), '/F /T /IM "{{EXECUTABLE_NAME}}"', '', SW_HIDE, ewWaitUntilTerminated, Code);
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  KillApp;
  Result := '';
end;

function InitializeUninstall: Boolean;
begin
  KillApp;
  Result := True;
end;