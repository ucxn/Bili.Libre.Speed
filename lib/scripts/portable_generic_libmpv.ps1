param([Parameter(Mandatory)][string]$Dir)
$ErrorActionPreference = "Stop"

# 便携包的 libmpv 换成通用 x86_64 版：安装包用 x86-64-v3（需要 AVX2），便携包给不支持 AVX2 的电脑兜底。
# 带 DXGI 渲染接口 + 0002 D3D11 VideoProcessor 补丁，托管在本仓库 tool-libmpv-win tag。
$Name = "mpv-dev-x86_64.7z"
$Sha256 = "0369f3dff1ec139fe278395f15b0ea6853af03ca073ccc16013c408d8e68d06a"
$Tmp = Join-Path $env:RUNNER_TEMP "mpv-generic"
$Archive = Join-Path $Tmp $Name

New-Item -ItemType Directory -Force -Path $Tmp | Out-Null
# 临时之计（便携包内核）：原地址 https://github.com/1-Reality/BiliVideo-Lab/releases/download/deps-mirror/$Name
Invoke-WebRequest "https://github.com/ucxn/Bili.Libre.Speed/releases/download/tool-libmpv-win/$Name" -OutFile $Archive
if ((Get-FileHash $Archive -Algorithm SHA256).Hash -ne $Sha256) { throw "SHA256 mismatch: $Name" }
& "$env:SystemRoot\System32\tar.exe" -xf $Archive -C $Tmp libmpv-2.dll
if ($LASTEXITCODE -ne 0) { throw "tar failed: $Name" }
Copy-Item (Join-Path $Tmp "libmpv-2.dll") $Dir -Force
Copy-Item "windows/packaging/portable/*.txt" $Dir