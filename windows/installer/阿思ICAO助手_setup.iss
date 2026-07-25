; 阿思ICAO助手 - Inno Setup 安装脚本
; 适用平台: Windows x64
; 说明: 本脚本将 Flutter Windows Release 构建产物打包为 setup.exe 安装程序。
;       请先执行 `flutter build windows --release` 生成 Release 目录，
;       再使用 Inno Setup 编译器 (iscc.exe) 编译本脚本。
;       下载 Inno Setup: https://jrsoftware.org/isdl.php
;
; 编译方式:
;   1) 双击本 .iss 文件用 Inno Setup 打开，点击 [Build] -> [Compile]；或
;   2) 命令行: iscc "E:\ICAO Helper\pa\windows\installer\阿思ICAO助手_setup.iss"

#define MyAppName "阿思ICAO助手"
#define MyAppVersion "1.1.0"
#define MyAppVerName "阿思ICAO助手 1.1.0"
#define MyAppPublisher "阿思也会飞"
#define MyAppExeName "icao_assistant.exe"
; Release 构建输出目录（路径含空格，必须用引号包裹）
#define MySourceDir "E:\ICAO Helper\pa\build\windows\x64\runner\Release"
; 应用图标（用于安装界面与卸载项图标）
#define MyIconFile "E:\ICAO Helper\pa\windows\runner\resources\app_icon.ico"
#define MyOutputDir "E:\ICAO Helper\pa\windows\installer\output"

[Setup]
; 基本信息
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppVerName}
AppPublisher={#MyAppPublisher}
; 唯一应用标识符（用于卸载注册，保留英文包名避免冲突）
AppId={{com.asi.icao.icao_assistant}
; 安装路径：Program Files 下的中文目录
DefaultDirName={autopf}\{#MyAppName}
DefaultGroupName={#MyAppName}
; 安装包输出
OutputBaseFilename={#MyAppName}_v{#MyAppVersion}_setup
OutputDir={#MyOutputDir}
; 架构：仅 64 位
ArchitecturesInstallIn64BitMode=x64
ArchitecturesAllowed=x64
; 压缩
Compression=lzma2/ultra64
SolidCompression=yes
; 图标
SetupIconFile={#MyIconFile}
UninstallDisplayIcon={#MyIconFile}
; 卸载相关
UninstallDisplayName={#MyAppName}
Uninstallable=yes
; 其它
LanguageDetectionMethod=locale
ShowLanguageDialog=auto
PrivilegesRequired=admin
DirExistsWarning=no
DisableProgramGroupPage=no
; 版本资源
VersionInfoCompany={#MyAppPublisher}
VersionInfoDescription={#MyAppName}
VersionInfoProductName={#MyAppName}
VersionInfoProductVersion={#MyAppVersion}
VersionInfoVersion={#MyAppVersion}
VersionInfoCopyright=Copyright (C) 2026 {#MyAppPublisher}. All rights reserved.

[Languages]
; Inno Setup 6 自带的中文消息文件名即为 ChineseSimplified.isl
Name: "chinesesimplified"; MessagesFile: "compiler:Languages\ChineseSimplified.isl"

[Tasks]
Name: "desktopicon"; Description: "创建桌面快捷方式(&D)"; GroupDescription: "附加任务:"; Flags: unchecked
Name: "quicklaunchicon"; Description: "创建快速启动栏快捷方式(&Q)"; GroupDescription: "附加任务:"; Flags: unchecked

[Files]
; 将整个 Release 目录（含子目录）打包到安装目录 {app}
; 路径含空格，Source 必须用引号包裹；recursesubdirs + createallsubdirs 递归包含子目录
Source: "{#MySourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
; 开始菜单快捷方式 -> 主程序，名称为「阿思ICAO助手」
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; IconFilename: "{#MyIconFile}"; WorkingDir: "{app}"
; 开始菜单 -> 卸载
Name: "{group}\卸载 {#MyAppName}"; Filename: "{uninstallexe}"; IconFilename: "{#MyIconFile}"
; 桌面快捷方式（由 Tasks 控制）
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; IconFilename: "{#MyIconFile}"; Tasks: desktopicon; WorkingDir: "{app}"
; 快速启动栏（由 Tasks 控制）
Name: "{userappdata}\Microsoft\Internet Explorer\Quick Launch\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; IconFilename: "{#MyIconFile}"; Tasks: quicklaunchicon; WorkingDir: "{app}"

[Run]
; 安装完成后可选运行程序
Filename: "{app}\{#MyAppExeName}"; Description: "启动 {#MyAppName}"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
; 卸载时清理可能存在的空运行目录
Type: filesandordirs; Name: "{app}"
