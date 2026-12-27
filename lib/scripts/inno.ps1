# 生成 Inno Setup 安装包：inno.ps1 <x64|arm64> <输出文件名> <输出目录> [ISCC 参数…]
param($Arch, $Name, $Dir, [Parameter(ValueFromRemainingArguments)] $IsccArgs)

$out = (New-Item -ItemType Directory -Force $Dir).FullName
$iss = Get-Content windows/packaging/exe/inno_setup.iss -Raw -Encoding utf8

$fields = @{
  APP_ID               = 'b114514b-3721-9865-ak47-191981010492'
  APP_VERSION          = $env:version
  DISPLAY_NAME         = 'PiliBro B站 哥哥科技'
  PUBLISHER_NAME       = '哥哥科技'
  PUBLISHER_URL        = 'https://github.com/ucxn/Bili.Libre.Speed'
  INSTALL_DIR_NAME     = '{autopf}\PiliBro'
  OUTPUT_BASE_FILENAME = $Name
  SETUP_ICON_FILE      = (Resolve-Path windows/runner/resources/app_icon.ico).Path
  WIZARD_BG_LIGHT      = (Resolve-Path windows/packaging/exe/wizard_bg_light.png).Path
  WIZARD_BG_DARK       = (Resolve-Path windows/packaging/exe/wizard_bg_dark.png).Path
  EXECUTABLE_NAME      = 'pilibro.exe'
  PRIVILEGES_REQUIRED  = 'admin'
  SOURCE_DIR           = (Resolve-Path build/windows/$Arch/runner/Release).Path
}
foreach ($key in $fields.Keys) { $iss = $iss.Replace("{{$key}}", $fields[$key]) }
$iss = $iss.Replace('OutputDir=.', "OutputDir=$out")
if ($Arch -eq 'arm64') { $iss = $iss.Replace('=x64compatible', '=arm64') }

Set-Content "$env:RUNNER_TEMP\pilibro_$Arch.iss" $iss -Encoding utf8BOM
& $env:ISCC_EXE @IsccArgs "$env:RUNNER_TEMP\pilibro_$Arch.iss"