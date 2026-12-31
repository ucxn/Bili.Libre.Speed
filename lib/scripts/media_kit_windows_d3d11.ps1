$ErrorActionPreference = 'Stop'
# Windows 改用 My-Responsitories/media-kit upstream 分支的原生 D3D11 渲染器（mpv 的 DXGI 渲染接口，不走 ANGLE）。
# 只把这两个 windows 目录盖到 pub 缓存的 media-kit 上，其他平台仍是 pubspec 里的 native 分支。
# 与 native 分支的 Dart 层通信一致（Create / SetSize / Dispose，VideoOutput.Resize 回传）；
# 渲染器自带 ADVANCED_CONTROL 与按新帧渲染，原来的解码实验补丁不再需要。
# libmpv 由新 CMake 下载 Lab 20260911 x86_64-v3（带 DXGI 渲染接口的补丁版），便携版和 32 位在各自脚本里换。
$Commit = '1ea01b6fc5f4a4762bd99a018e858a7d155d6fca'
$Dirs = 'media_kit_video/windows', 'libs/windows/media_kit_libs_windows_video/windows'

$GitCacheDir = Join-Path $env:LOCALAPPDATA 'Pub/Cache/git'
$Targets = Get-ChildItem $GitCacheDir -Directory |
    Where-Object { Test-Path (Join-Path $_.FullName 'media_kit_video/windows/video_output.cc') }
if (-not $Targets) { throw "media-kit checkout not found under $GitCacheDir" }

$Src = Join-Path $env:RUNNER_TEMP 'media-kit-d3d11'
git init -q $Src
git -C $Src fetch -q --depth 1 https://github.com/My-Responsitories/media-kit.git $Commit
if ($LASTEXITCODE -ne 0) { throw "fetch media-kit $Commit failed" }
git -C $Src checkout -q FETCH_HEAD

# TODO(临时之计): 等 Reality 账号恢复后将此修复合入 My-Responsitories/media-kit，再整体 revert 本段补丁。
# 修复 1ea01b6 软渲染路径固定 1920x1080x4 (7.9 MiB) pixel_buffer_ 导致的 4K/8K 首帧 memset 越界崩溃，
# 改为按实际宽高动态扩容（只扩不缩）并移除 1080P 强制缩放限制，使软渲染也支持原生 4K/8K。
function Patch-Exact([string]$FilePath, [string]$Old, [string]$New, [string]$Label) {
    $raw = [System.IO.File]::ReadAllText($FilePath, [System.Text.UTF8Encoding]::new($false))
    $normalized = $raw.Replace("`r`n", "`n")
    $oldNorm = $Old.Replace("`r`n", "`n")
    $newNorm = $New.Replace("`r`n", "`n")
    $idx = $normalized.IndexOf($oldNorm, [System.StringComparison]::Ordinal)
    if ($idx -lt 0) { throw "SW pixel_buffer patch failed ($Label) in $FilePath" }
    $patched = $normalized.Substring(0, $idx) + $newNorm + $normalized.Substring($idx + $oldNorm.Length)
    [System.IO.File]::WriteAllText($FilePath, $patched, [System.Text.UTF8Encoding]::new($false))
}

$voH = Join-Path $Src 'media_kit_video/windows/video_output.h'
$voCc = Join-Path $Src 'media_kit_video/windows/video_output.cc'

Patch-Exact $voH `
    '  std::unique_ptr<uint8_t[]> pixel_buffer_ = nullptr;' `
    "  std::unique_ptr<uint8_t[]> pixel_buffer_ = nullptr;`n  size_t pixel_buffer_size_ = 0;" `
    'video_output.h:pixel_buffer_size_'

Patch-Exact $voCc `
    "      // Allocate a `"large enough`" buffer ahead of time.`n      pixel_buffer_ =`n          std::make_unique<uint8_t[]>(SW_RENDERING_PIXEL_BUFFER_SIZE);" `
    "      const size_t init_w = static_cast<size_t>((std::max<int64_t>)(width_.value_or(1), 1));`n      const size_t init_h = static_cast<size_t>((std::max<int64_t>)(height_.value_or(1), 1));`n      pixel_buffer_size_ = (std::max<size_t>)(init_w * init_h * 4, SW_RENDERING_PIXEL_BUFFER_SIZE);`n      pixel_buffer_ = std::make_unique<uint8_t[]>(pixel_buffer_size_);" `
    'video_output.cc:ctor_alloc'

Patch-Exact $voCc `
    "      // S/W`n      if (pixel_buffer_ != nullptr) {`n        // Limit width if software rendering is being used.`n        width_ = std::clamp(width.value(), static_cast<int64_t>(0),`n                            static_cast<int64_t>(SW_RENDERING_MAX_WIDTH));`n      }" `
    "      // S/W`n      if (pixel_buffer_ != nullptr) {`n        width_ = width.value();`n      }" `
    'video_output.cc:SetSize_width'

Patch-Exact $voCc `
    "      // S/W`n      if (pixel_buffer_ != nullptr) {`n        // Limit width if software rendering is being used.`n        height_ = std::clamp(height.value(), static_cast<int64_t>(0),`n                             static_cast<int64_t>(SW_RENDERING_MAX_HEIGHT));`n      }" `
    "      // S/W`n      if (pixel_buffer_ != nullptr) {`n        height_ = height.value();`n      }" `
    'video_output.cc:SetSize_height'

Patch-Exact $voCc `
    "  // S/W`n  if (pixel_buffer_ != nullptr) {`n    auto pixel_buffer_texture = std::make_unique<FlutterDesktopPixelBuffer>();" `
    "  // S/W`n  if (pixel_buffer_ != nullptr) {`n    const size_t required_size =`n        static_cast<size_t>(required_width) * static_cast<size_t>(required_height) * 4;`n    if (required_size > pixel_buffer_size_) {`n      std::lock_guard<std::mutex> lock(textures_mutex_);`n      pixel_buffer_ = std::make_unique<uint8_t[]>(required_size);`n      pixel_buffer_size_ = required_size;`n    }`n    auto pixel_buffer_texture = std::make_unique<FlutterDesktopPixelBuffer>();" `
    'video_output.cc:Resize_grow'

Patch-Exact $voCc `
    "  if (pixel_buffer_ != nullptr && natural_width > 0 && natural_height > 0) {`n    // Make sure |width| & |height| fit between |SW_RENDERING_MAX_WIDTH| &`n    // |SW_RENDERING_MAX_HEIGHT| while maintaining aspect-ratio.`n    double scale = 1.0;`n    if (natural_width > SW_RENDERING_MAX_WIDTH) {`n      scale = (std::min)(scale, static_cast<double>(SW_RENDERING_MAX_WIDTH) / natural_width);`n    }`n    if (natural_height > SW_RENDERING_MAX_HEIGHT) {`n      scale = (std::min)(scale, static_cast<double>(SW_RENDERING_MAX_HEIGHT) / natural_height);`n    }`n    if (scale < 1.0) {`n      natural_width = std::max<int64_t>(1, static_cast<int64_t>(natural_width * scale));`n      natural_height = std::max<int64_t>(1, static_cast<int64_t>(natural_height * scale));`n    }`n  }" `
    "  // Native resolution preserved for S/W rendering (pixel_buffer_ grows dynamically in Resize)." `
    'video_output.cc:GetVideoDimensions_unclamp'

# Windows x64 安装版 libmpv 指向本仓库 tool-libmpv-win（带 0002 D3D11 VideoProcessor 补丁）；
# ARM64 仍保持 My-Responsitories 20260911 不动。
$cmk = Join-Path $Src 'libs/windows/media_kit_libs_windows_video/windows/CMakeLists.txt'
Patch-Exact $cmk `
    "if(LIBMPV_TARGET_PROCESSOR MATCHES `"^(arm64|aarch64)$`" OR LIBMPV_GENERATOR_PLATFORM MATCHES `"^(arm64|aarch64)$`")`n  set(LIBMPV `"mpv-dev-aarch64-20260911-git-41f6a64.zip`")`n  set(LIBMPV_SHA256 `"3f1dcaa0b8788f06bf14d1e0e9672c2e3b4e25a3d8c92eb1514349ba41ea040f`")`nelse()`n  set(LIBMPV `"mpv-dev-x86_64-v3-20260911-git-41f6a64.7z`")`n  set(LIBMPV_SHA256 `"367d978571cdfcdcf9f4beac658782f09e42f3eacd31bcd050be3e1bb472d90f`")`nendif()`n`n# Download URL of the libmpv archive.`nset(LIBMPV_URL `"https://github.com/My-Responsitories/libmpv-win32-video-cmake/releases/download/20260911/`${LIBMPV}`")" `
    "if(LIBMPV_TARGET_PROCESSOR MATCHES `"^(arm64|aarch64)$`" OR LIBMPV_GENERATOR_PLATFORM MATCHES `"^(arm64|aarch64)$`")`n  set(LIBMPV `"mpv-dev-aarch64-20260911-git-41f6a64.zip`")`n  set(LIBMPV_SHA256 `"3f1dcaa0b8788f06bf14d1e0e9672c2e3b4e25a3d8c92eb1514349ba41ea040f`")`n  set(LIBMPV_URL `"https://github.com/My-Responsitories/libmpv-win32-video-cmake/releases/download/20260911/`${LIBMPV}`")`nelse()`n  set(LIBMPV `"mpv-dev-x86_64-v3.7z`")`n  set(LIBMPV_SHA256 `"`")`n  set(LIBMPV_URL `"https://github.com/ucxn/Bili.Libre.Speed/releases/download/tool-libmpv-win/`${LIBMPV}`")`nendif()" `
    'CMakeLists.txt:libmpv_url'

Patch-Exact $cmk `
    "  if(EXISTS `"`${locationForArchive}`")`n    file(SHA256 `"`${locationForArchive}`" ARCHIVE_SHA256)`n`n    # If SHA256 doesn't match, delete the archive to download again.`n    if(NOT sha256 STREQUAL ARCHIVE_SHA256)`n      file(REMOVE `"`${locationForArchive}`")`n      message(STATUS `"SHA256 mismatch. File deleted.`")`n    endif()`n  endif()`n`n  # Download the archive if it doesn't exist.`n  if(NOT EXISTS `"`${locationForArchive}`")`n    message(STATUS `"Downloading archive from `${url}...`")`n    file(DOWNLOAD `"`${url}`" `"`${locationForArchive}`")`n    message(STATUS `"Downloaded archive to `${locationForArchive}.`")`n`n    # Verify SHA256 of the newly downloaded file.`n    file(SHA256 `"`${locationForArchive}`" ARCHIVE_SHA256)`n`n    if(sha256 STREQUAL ARCHIVE_SHA256)`n      message(STATUS `"`${locationForArchive} Verification successful.`")`n    else()`n      message(FATAL_ERROR `"`${locationForArchive} Integrity check failed, please try to re-build project again.`")`n    endif()`n  endif()" `
    "  if(EXISTS `"`${locationForArchive}`" AND NOT sha256 STREQUAL `"`")`n    file(SHA256 `"`${locationForArchive}`" ARCHIVE_SHA256)`n`n    # If SHA256 doesn't match, delete the archive to download again.`n    if(NOT sha256 STREQUAL ARCHIVE_SHA256)`n      file(REMOVE `"`${locationForArchive}`")`n      message(STATUS `"SHA256 mismatch. File deleted.`")`n    endif()`n  endif()`n`n  # Download the archive if it doesn't exist.`n  if(NOT EXISTS `"`${locationForArchive}`")`n    message(STATUS `"Downloading archive from `${url}...`")`n    file(DOWNLOAD `"`${url}`" `"`${locationForArchive}`" STATUS DL_STATUS)`n    list(GET DL_STATUS 0 DL_CODE)`n    if(NOT DL_CODE EQUAL 0)`n      file(REMOVE `"`${locationForArchive}`")`n      message(FATAL_ERROR `"Failed to download `${url}: `${DL_STATUS}`")`n    endif()`n    message(STATUS `"Downloaded archive to `${locationForArchive}.`")`n`n    # Verify SHA256 of the newly downloaded file.`n    if(NOT sha256 STREQUAL `"`")`n      file(SHA256 `"`${locationForArchive}`" ARCHIVE_SHA256)`n      if(sha256 STREQUAL ARCHIVE_SHA256)`n        message(STATUS `"`${locationForArchive} Verification successful.`")`n      else()`n        message(FATAL_ERROR `"`${locationForArchive} Integrity check failed, please try to re-build project again.`")`n      endif()`n    endif()`n  endif()" `
    'CMakeLists.txt:libmpv_sha256'

foreach ($t in $Targets) {
    foreach ($d in $Dirs) {
        $dst = Join-Path $t.FullName $d
        Remove-Item $dst -Recurse -Force
        Copy-Item (Join-Path $Src $d) $dst -Recurse
    }
    Write-Host "media-kit Windows D3D11 renderer ($Commit + dynamic SW pixel_buffer) -> $($t.FullName)"
}