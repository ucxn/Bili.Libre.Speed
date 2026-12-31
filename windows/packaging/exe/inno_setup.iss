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
#ifdef FAST_PACK
Compression=lzma2/fast
#else
Compression=lzma2/ultra64
InternalCompressLevel=ultra64
LZMADictionarySize=524288
LZMANumFastBytes=273
#ifndef INNO7_X64
LZMAUseSeparateProcess=yes
#endif
#endif
SolidCompression=yes
SetupIconFile={{SETUP_ICON_FILE}}
#ifdef INNO7_X64
SetupArchitecture=x64
WizardStyle=modern dynamic
WizardBackImageFile={{WIZARD_BG_LIGHT}}
WizardBackImageFileDynamicDark={{WIZARD_BG_DARK}}
WizardImageFile=
WizardSmallImageFile=
#else
WizardStyle=modern
#endif
CloseApplications=yes
RestartApplications=no
UninstallDisplayIcon={app}\{{EXECUTABLE_NAME}}
PrivilegesRequired={{PRIVILEGES_REQUIRED}}
#ifdef ALLOW_PRIVILEGE_DIALOG
PrivilegesRequiredOverridesAllowed=dialog
#endif
ArchitecturesInstallIn64BitMode=x64compatible

[Languages]
Name: "chinesesimplified"; MessagesFile: "compiler:Languages\ChineseSimplified.isl"
[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: checkedonce
[Files]
#ifdef CPU_CHECK_DLL
Source: "{#CPU_CHECK_DLL}"; Flags: dontcopy noencryption
#endif
Source: "{{SOURCE_DIR}}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
; NOTE: Don't use "Flags: ignoreversion" on any shared system files
[Icons]
Name: "{autoprograms}\{{DISPLAY_NAME}}"; Filename: "{app}\{{EXECUTABLE_NAME}}"
Name: "{autodesktop}\{{DISPLAY_NAME}}"; Filename: "{app}\{{EXECUTABLE_NAME}}"; Tasks: desktopicon
[Registry]
Root: HKCU; Subkey: "Software\Classes\bilibili"; ValueType: string; ValueData: "URL:Bilibili Protocol"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\bilibili"; ValueType: string; ValueName: "URL Protocol"; ValueData: ""
Root: HKCU; Subkey: "Software\Classes\bilibili\DefaultIcon"; ValueType: string; ValueData: "{app}\{{EXECUTABLE_NAME}},0"
Root: HKCU; Subkey: "Software\Classes\bilibili\shell\open\command"; ValueType: string; ValueData: """{app}\{{EXECUTABLE_NAME}}"" ""%1"""
[Run]
Filename: "{app}\{{EXECUTABLE_NAME}}"; Description: "{cm:LaunchProgram,{{DISPLAY_NAME}}}"; Flags: nowait postinstall skipifsilent runasoriginaluser
[Code]
function IsProcessorFeaturePresent(ProcessorFeature: DWORD): BOOL;
  external 'IsProcessorFeaturePresent@kernel32.dll stdcall';

#ifdef CPU_CHECK_DLL
function PcCheckV3: Integer;
  external 'PcCheckV3@files:cpu_check_v3.dll cdecl delayload';

function GetLogicalDrives: DWORD;
  external 'GetLogicalDrives@kernel32.dll stdcall';

function GetDriveType(lpRootPathName: String): UINT;
  external 'GetDriveTypeW@kernel32.dll stdcall';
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
#ifdef INNO7_X64
  if not HasAvx2Support then
    Msg := '当前电脑 CPU 不支持 AVX2（x86-64-v3）指令集，无法运行此安装版。请下载 RAR 绿色版。';
#else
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
#endif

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

#ifdef CPU_CHECK_DLL
procedure OnDriveButtonClick(Sender: TObject);
var
  DriveLetter: Char;
  SysDrive: String;
begin
  DriveLetter := Chr(TNewButton(Sender).Tag);
  SysDrive := UpperCase(Copy(ExpandConstant('{sd}'), 1, 1));
  if UpperCase(DriveLetter) = SysDrive then
    WizardForm.DirEdit.Text := ExpandConstant('{autopf}\PiliBro')
  else if IsAdminInstallMode then
    WizardForm.DirEdit.Text := DriveLetter + ':\Program Files\PiliBro'
  else
    WizardForm.DirEdit.Text := DriveLetter + ':\PiliBro';
end;

procedure InitializeWizard;
var
  Mask: DWORD;
  I, Col, Row, Count: Integer;
  DriveLetter: Char;
  Root, Cap: String;
  FreeBytes, TotalBytes: Int64;
  FreeGB: Int64;
  DriveLabel: TNewStaticText;
  Btn: TNewButton;
  BtnWidth, BtnHeight, GapX, GapY, StartTop: Integer;
begin
  DriveLabel := TNewStaticText.Create(WizardForm.SelectDirPage);
  DriveLabel.Parent := WizardForm.SelectDirPage;
  DriveLabel.Caption := '快捷选择安装盘符：';
  DriveLabel.Left := WizardForm.DirEdit.Left;
  DriveLabel.Top := WizardForm.DirEdit.Top + WizardForm.DirEdit.Height + ScaleY(14);

  StartTop := DriveLabel.Top + DriveLabel.Height + ScaleY(6);
  GapX := ScaleX(8);
  GapY := ScaleY(8);
  BtnHeight := ScaleY(26);
  BtnWidth := (WizardForm.SelectDirPage.Width - WizardForm.DirEdit.Left - GapX * 3) div 4;

  Mask := GetLogicalDrives;
  Count := 0;
  for I := 0 to 25 do
  begin
    if ((Mask and (1 shl I)) <> 0) and (Count < 8) then
    begin
      DriveLetter := Chr(Ord('A') + I);
      Root := DriveLetter + ':\';
      if GetDriveType(Root) = 3 then
      begin
        Col := Count mod 4;
        Row := Count div 4;
        if GetSpaceOnDisk64(Root, FreeBytes, TotalBytes) then
        begin
          FreeGB := FreeBytes div 1073741824;
          Cap := DriveLetter + '盘 (' + IntToStr(FreeGB) + 'G)';
        end
        else
          Cap := DriveLetter + '盘';

        Btn := TNewButton.Create(WizardForm.SelectDirPage);
        Btn.Parent := WizardForm.SelectDirPage;
        Btn.Caption := Cap;
        Btn.Tag := Ord(DriveLetter);
        Btn.Left := WizardForm.DirEdit.Left + Col * (BtnWidth + GapX);
        Btn.Top := StartTop + Row * (BtnHeight + GapY);
        Btn.Width := BtnWidth;
        Btn.Height := BtnHeight;
        Btn.OnClick := @OnDriveButtonClick;
        Count := Count + 1;
      end;
    end;
  end;
end;
#endif

// Restart Manager often fails to close the app (it keeps running in the
// tray), so end it before files are replaced. No /T: the in-app updater starts
// Setup as a child of the app, so a tree kill would take Setup down with it.
procedure KillApp;
var
  Code: Integer;
begin
  Exec(ExpandConstant('{sys}\taskkill.exe'), '/F /IM "{{EXECUTABLE_NAME}}"', '', SW_HIDE, ewWaitUntilTerminated, Code);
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