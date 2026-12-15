; 阿思ICAO助手 v3.0.1R2 - Inno Setup Installer Script
; 支持：全新安装 / 更新 / 修复(重装) / 卸载

#define MyAppName "阿思ICAO助手"
#define MyAppVersion "3.0.1R2"
#define MyAppPublisher "AsiFlying"
#define MyAppURL "https://github.com/asiflying/icao-assistant"
#define MyAppExeName "icao_assistant.exe"
#define MyAppAssocName "阿思ICAO助手"
#define MyAppAssocExt ".icao"

[Setup]
AppId={{A1B2C3D4-E5F6-7890-ABCD-EF1234567890}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}
AppUpdatesURL={#MyAppURL}
DefaultDirName={autopf}\{#MyAppName}
DefaultGroupName={#MyAppName}
AllowNoIcons=yes
; 使用纯文本 UTF-8 with BOM 文件，解决乱码问题
LicenseFile=license.txt
InfoBeforeFile=info_before.txt
OutputDir=..\
OutputBaseFilename=阿思ICAO助手_v{#MyAppVersion}_setup
SetupIconFile=..\assets\images\app_logo.ico
; 优化：使用 lzma2/normal 平衡速度和压缩率（ultra64 太慢）
Compression=lzma2/normal
SolidCompression=yes
WizardStyle=modern
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
UninstallDisplayIcon={app}\{#MyAppExeName}
UninstallDisplayName={#MyAppName}
VersionInfoCompany={#MyAppPublisher}
VersionInfoDescription={#MyAppName} 安装程序
VersionInfoVersion=3.0.1.0

[Languages]
Name: "chinesesimplified"; MessagesFile: "compiler:Languages\ChineseSimplified.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
; 只打包 Release 子目录，避免把 runner 根目录下的 vcxproj / Release 副本也打进安装包
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{group}\{cm:ProgramOnTheWeb,{#MyAppName}}"; Filename: "{#MyAppURL}"
Name: "{group}\{cm:UninstallProgram,{#MyAppName}}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,{#StringChange(MyAppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent

[Registry]
Root: HKCU; Subkey: "Software\{#MyAppName}"; ValueType: string; ValueName: "InstallPath"; ValueData: "{app}"; Flags: uninsdeletevalue
Root: HKCU; Subkey: "Software\{#MyAppName}"; ValueType: string; ValueName: "Version"; ValueData: "{#MyAppVersion}"; Flags: uninsdeletevalue

; ============================================================
;  检测已安装版本 + 更新/修复/卸载 功能
; ============================================================

[Code]
var
  InstallMode: Integer;
  OldVersion: String;
  OldInstallPath: String;
  OldUninstallKey: String;
  OldUninstallRoot: Integer;
  PageMode: TWizardPage;
  rbUpdate: TRadioButton;
  rbRepair: TRadioButton;
  rbUninstall: TRadioButton;

const
  MODE_NEW = 1;
  MODE_UPDATE = 2;
  MODE_REPAIR = 3;
  MODE_UNINSTALL = 4;
  ROOT_HKCU = 0;
  ROOT_HKLM = 1;

// 遍历所有可能的注册表位置查找已安装版本
function FindInstalledVersion(): Boolean;
var
  DispName: String;
begin
  Result := False;
  OldVersion := '';
  OldInstallPath := '';
  OldUninstallKey := '';
  OldUninstallRoot := ROOT_HKCU;

  // === 策略1：当前 AppId + HKLM（旧版可能是管理员安装的）===
  if RegQueryStringValue(HKLM, 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{#MyAppName}_is1', 'DisplayName', DispName) then
  begin
    if DispName = '{#MyAppName}' then
    begin
      OldUninstallRoot := ROOT_HKLM;
      OldUninstallKey := '{#MyAppName}_is1';
      RegQueryStringValue(HKLM, 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{#MyAppName}_is1', 'DisplayVersion', OldVersion);
      RegQueryStringValue(HKLM, 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{#MyAppName}_is1', 'InstallLocation', OldInstallPath);
      Result := (OldVersion <> '');
    end;
  end;

  // === 策略2：当前 AppId + HKCU ===
  if (not Result) and RegQueryStringValue(HKCU, 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{#MyAppName}_is1', 'DisplayName', DispName) then
  begin
    if DispName = '{#MyAppName}' then
    begin
      OldUninstallRoot := ROOT_HKCU;
      OldUninstallKey := '{#MyAppName}_is1';
      RegQueryStringValue(HKCU, 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{#MyAppName}_is1', 'DisplayVersion', OldVersion);
      RegQueryStringValue(HKCU, 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{#MyAppName}_is1', 'InstallLocation', OldInstallPath);
      Result := (OldVersion <> '');
    end;
  end;

  // === 策略3：旧版包名格式 AppId + HKLM（实际旧版用的就是这个！）===
  if (not Result) and RegQueryStringValue(HKLM, 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{com.asi.icao.icao_assistant}_is1', 'DisplayName', DispName) then
  begin
    if DispName = '{#MyAppName}' then
    begin
      OldUninstallRoot := ROOT_HKLM;
      OldUninstallKey := '{com.asi.icao.icao_assistant}_is1';
      RegQueryStringValue(HKLM, 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{com.asi.icao.icao_assistant}_is1', 'DisplayVersion', OldVersion);
      RegQueryStringValue(HKLM, 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{com.asi.icao.icao_assistant}_is1', 'InstallLocation', OldInstallPath);
      Result := (OldVersion <> '');
    end;
  end;

  // === 策略4：旧版包名格式 AppId + HKCU ===
  if (not Result) and RegQueryStringValue(HKCU, 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{com.asi.icao.icao_assistant}_is1', 'DisplayName', DispName) then
  begin
    if DispName = '{#MyAppName}' then
    begin
      OldUninstallRoot := ROOT_HKCU;
      OldUninstallKey := '{com.asi.icao.icao_assistant}_is1';
      RegQueryStringValue(HKCU, 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{com.asi.icao.icao_assistant}_is1', 'DisplayVersion', OldVersion);
      RegQueryStringValue(HKCU, 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{com.asi.icao.icao_assistant}_is1', 'InstallLocation', OldInstallPath);
      Result := (OldVersion <> '');
    end;
  end;

  // === 策略5：自定义 Software key（新版安装后会写入，作为兜底）===
  if (not Result) and RegQueryStringValue(HKCU, 'Software\{#MyAppName}', 'Version', DispName) then
  begin
    OldVersion := DispName;
    RegQueryStringValue(HKCU, 'Software\{#MyAppName}', 'InstallPath', OldInstallPath);
    Result := (OldVersion <> '') and (OldInstallPath <> '');
  end;
  if (not Result) and RegQueryStringValue(HKLM, 'Software\{#MyAppName}', 'Version', DispName) then
  begin
    OldVersion := DispName;
    RegQueryStringValue(HKLM, 'Software\{#MyAppName}', 'InstallPath', OldInstallPath);
    Result := (OldVersion <> '') and (OldInstallPath <> '');
  end;
end;

// 调用已找到的卸载程序
function UninstallOld(): Boolean;
var
  Uninstaller: String;
  RootKey: Integer;
  ResultCode: Integer;
begin
  Result := True;
  Uninstaller := '';

  // 优先用找到的 Uninstall key
  if OldUninstallKey <> '' then
  begin
    if OldUninstallRoot = ROOT_HKLM then
      RootKey := HKLM
    else
      RootKey := HKCU;
    RegQueryStringValue(RootKey, 'Software\Microsoft\Windows\CurrentVersion\Uninstall\' + OldUninstallKey, 'QuietUninstallString', Uninstaller);
  end;

  // 回退：尝试常见位置
  if Uninstaller = '' then
  begin
    if FileExists(OldInstallPath + '\unins000.exe') then
      Uninstaller := '"' + OldInstallPath + '\unins000.exe"';
  end;

  if Uninstaller <> '' then
  begin
    Exec(RemoveQuotes(Uninstaller), '/VERYSILENT /NORESTART', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
    Sleep(2000); // 等待卸载完成
  end;
end;

// 初始化 - 检测是否已安装
function InitializeSetup(): Boolean;
begin
  InstallMode := MODE_NEW;
  if FindInstalledVersion() then
  begin
    InstallMode := MODE_UPDATE;
  end;
  Result := True;
end;

// 创建自定义选择页面（RadioButton 内嵌说明文字，避免布局问题）
procedure InitializeWizard();
var
  TopPos: Integer;
begin
  if FindInstalledVersion() then
  begin
    PageMode := CreateCustomPage(wpWelcome,
      '选择安装方式',
      '检测到已安装版本 ' + OldVersion + #13#10 +
      '安装路径：' + OldInstallPath);

    TopPos := 8;

    // 更新安装（推荐）
    rbUpdate := TRadioButton.Create(PageMode);
    rbUpdate.Parent := PageMode.Surface;
    rbUpdate.Caption := '更新安装（推荐）' #13#10 '  保留用户设置和数据，仅更新程序文件。';
    rbUpdate.Left := 8;
    rbUpdate.Top := TopPos;
    rbUpdate.Width := PageMode.SurfaceWidth - 16;
    rbUpdate.Height := 44;
    rbUpdate.Checked := True;
    rbUpdate.Font.Style := [fsBold];
    TopPos := TopPos + 52;

    // 修复安装
    rbRepair := TRadioButton.Create(PageMode);
    rbRepair.Parent := PageMode.Surface;
    rbRepair.Caption := '修复安装' #13#10 '  先卸载旧版再全新安装，解决文件损坏问题。';
    rbRepair.Left := 8;
    rbRepair.Top := TopPos;
    rbRepair.Width := PageMode.SurfaceWidth - 16;
    rbRepair.Height := 44;
    TopPos := TopPos + 52;

    // 卸载程序
    rbUninstall := TRadioButton.Create(PageMode);
    rbUninstall.Parent := PageMode.Surface;
    rbUninstall.Caption := '卸载程序' #13#10 '  从系统中完全移除本软件及所有相关文件。';
    rbUninstall.Left := 8;
    rbUninstall.Top := TopPos;
    rbUninstall.Width := PageMode.SurfaceWidth - 16;
    rbUninstall.Height := 44;
  end;
end;

// 跳过页面逻辑
function ShouldSkipPage(PageID: Integer): Boolean;
begin
  Result := False;
  if (PageMode <> nil) and (PageID = wpSelectDir) and (InstallMode = MODE_UNINSTALL) then
    Result := True;
end;

// 下一步按钮处理
function NextButtonClick(CurPageID: Integer): Boolean;
begin
  Result := True;

  if (PageMode <> nil) and (CurPageID = PageMode.ID) then
  begin
    if rbUpdate.Checked then
      InstallMode := MODE_UPDATE
    else if rbRepair.Checked then
      InstallMode := MODE_REPAIR
    else if rbUninstall.Checked then
      InstallMode := MODE_UNINSTALL;

    // 修复模式
    if InstallMode = MODE_REPAIR then
    begin
      if MsgBox('修复安装将先卸载旧版本数据，然后重新安装。' #13#10 #13#10
        '是否继续？', mbConfirmation, MB_OKCANCEL) = IDOK then
      begin
        UninstallOld();
        WizardForm.StatusLabel.Caption := '正在完成卸载，准备重新安装...';
      end
      else
        Result := False;
    end;

    // 卸载模式
    if InstallMode = MODE_UNINSTALL then
    begin
      if MsgBox('确定要卸载 阿思ICAO助手 吗？', mbConfirmation, MB_OKCANCEL) = IDOK then
      begin
        WizardForm.StatusLabel.Caption := '正在卸载...';
        UninstallOld();
        MsgBox('卸载已完成。', mbInformation, MB_OK);
        Result := False;
        Abort();
      end
      else
        Result := False;
    end;
  end;

end;

// 进入目录选择页时，自动填入旧版路径
procedure CurPageChanged(CurPageID: Integer);
begin
  if (CurPageID = wpSelectDir) and (InstallMode = MODE_UPDATE) and (OldInstallPath <> '') then
    WizardForm.DirEdit.Text := OldInstallPath;
end;

// 安装前提示关闭程序
function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  Result := '';
  if (InstallMode = MODE_UPDATE) and (OldInstallPath <> '') and
     FileExists(OldInstallPath + '\' + '{#MyAppExeName}') then
  begin
    MsgBox('请先关闭正在运行的 阿思ICAO助手，然后点击"确定"继续更新。',
      mbInformation, MB_OK);
  end;
end;

// 安装完成后提示
procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep = ssPostInstall then
  begin
    if InstallMode = MODE_UPDATE then
      MsgBox('更新安装完成！' #13#10 #13#10 '软件已从 ' + OldVersion + ' 更新到 {#MyAppVersion}。',
        mbInformation, MB_OK)
    else if InstallMode = MODE_REPAIR then
      MsgBox('修复安装完成！' #13#10 #13#10 '软件已重新安装，所有文件已恢复为初始状态。',
        mbInformation, MB_OK);
  end;
end;
