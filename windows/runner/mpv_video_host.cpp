#include "mpv_video_host.h"

#include <dwmapi.h>

#include <algorithm>
#include <cstdio>
#include <iostream>

namespace {

constexpr wchar_t kVideoHostClassName[] = L"PiliBroMpvVideoHost";

// Minimal libmpv render API ABI (resolved dynamically from already-loaded
// libmpv-2.dll to avoid build-time header/link coupling).
constexpr int kMpvRenderParamInvalid = 0;
constexpr int kMpvRenderParamApiType = 1;
constexpr int kMpvRenderParamAdvancedControl = 10;
constexpr int kMpvRenderParamSkipRendering = 13;
constexpr int kMpvRenderParamDxgiInitParams = 21;
constexpr uint64_t kMpvRenderUpdateFrame = 1;
constexpr const char* kMpvRenderApiTypeDxgi = "dxgi";

struct MpvRenderParam {
  int type;
  void* data;
};

struct MpvDxgiInitParams {
  void* device;
  void* swapchain;
};

using MpvRenderUpdateFn = void (*)(void*);
using FnRenderContextCreate = int (*)(void**, void*, MpvRenderParam*);
using FnRenderContextSetUpdateCallback = void (*)(void*, MpvRenderUpdateFn,
                                                  void*);
using FnRenderContextUpdate = uint64_t (*)(void*);
using FnRenderContextRender = int (*)(void*, MpvRenderParam*);
using FnRenderContextReportSwap = void (*)(void*);
using FnRenderContextFree = void (*)(void*);

struct MpvRenderApi {
  FnRenderContextCreate create = nullptr;
  FnRenderContextSetUpdateCallback set_update_callback = nullptr;
  FnRenderContextUpdate update = nullptr;
  FnRenderContextRender render = nullptr;
  FnRenderContextReportSwap report_swap = nullptr;
  FnRenderContextFree free = nullptr;

  bool EnsureLoaded() {
    if (create) return true;
    HMODULE mod = ::GetModuleHandleW(L"libmpv-2.dll");
    if (!mod) mod = ::LoadLibraryW(L"libmpv-2.dll");
    if (!mod) return false;
    create = reinterpret_cast<FnRenderContextCreate>(
        ::GetProcAddress(mod, "mpv_render_context_create"));
    set_update_callback = reinterpret_cast<FnRenderContextSetUpdateCallback>(
        ::GetProcAddress(mod, "mpv_render_context_set_update_callback"));
    update = reinterpret_cast<FnRenderContextUpdate>(
        ::GetProcAddress(mod, "mpv_render_context_update"));
    render = reinterpret_cast<FnRenderContextRender>(
        ::GetProcAddress(mod, "mpv_render_context_render"));
    report_swap = reinterpret_cast<FnRenderContextReportSwap>(
        ::GetProcAddress(mod, "mpv_render_context_report_swap"));
    free = reinterpret_cast<FnRenderContextFree>(
        ::GetProcAddress(mod, "mpv_render_context_free"));
    return create && set_update_callback && update && render && report_swap &&
           free;
  }
};

MpvRenderApi g_mpv;

std::string FormatHr(const char* step, HRESULT hr) {
  char buf[96];
  std::snprintf(buf, sizeof(buf), "%s hr=0x%08lx", step,
                static_cast<unsigned long>(hr));
  return buf;
}

void EnableTransparentComposition(HWND hwnd) {
  if (!hwnd) return;
  // Empty blur region enables per-pixel alpha transparency through the client
  // area on Windows 10/11 without blur cost or frosted-grey DWM glass, while
  // keeping the standard titlebar and frame intact.
  HRGN region = ::CreateRectRgn(0, 0, -1, -1);
  DWM_BLURBEHIND bb{};
  bb.dwFlags = DWM_BB_ENABLE | DWM_BB_BLURREGION;
  bb.fEnable = TRUE;
  bb.hRgnBlur = region;
  ::DwmEnableBlurBehindWindow(hwnd, &bb);
  if (region) ::DeleteObject(region);
}

void RegisterVideoHostClass(HINSTANCE hinst) {
  static bool registered = false;
  if (registered) return;
  WNDCLASSEXW wc{};
  wc.cbSize = sizeof(wc);
  wc.lpfnWndProc = ::DefWindowProcW;
  wc.hInstance = hinst;
  wc.lpszClassName = kVideoHostClassName;
  ::RegisterClassExW(&wc);
  registered = true;
}

}  // namespace

MpvVideoHost::~MpvVideoHost() {
  Destroy();
}

void MpvVideoHost::SetHostWindow(HWND parent_hwnd,
                                 IDXGIAdapter* flutter_adapter) {
  parent_hwnd_ = parent_hwnd;
  flutter_adapter_ = flutter_adapter;
}

bool MpvVideoHost::EnsureInitialized() {
  if (initialized_) return true;
  last_error_.clear();
  if (!parent_hwnd_) {
    last_error_ = "parent_hwnd is null";
    return false;
  }

  EnableTransparentComposition(parent_hwnd_);

  HINSTANCE hinst = ::GetModuleHandleW(nullptr);
  RegisterVideoHostClass(hinst);

  // Unowned borderless popup window: allows SetWindowPos(video_hwnd_,
  // parent_hwnd_, ...) to lock it strictly BEHIND the Flutter window in Z-order
  // (owned windows are forced above their owner by Win32).
  if (!video_hwnd_) {
    video_hwnd_ = ::CreateWindowExW(
        WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW | WS_EX_TRANSPARENT |
            WS_EX_NOREDIRECTIONBITMAP,
        kVideoHostClassName, L"", WS_POPUP, 0, 0, 2, 2, nullptr, nullptr, hinst,
        nullptr);
  }
  if (!video_hwnd_) {
    last_error_ = FormatHr("CreateWindowExW",
                           HRESULT_FROM_WIN32(::GetLastError()));
    std::cerr << "MpvVideoHost: " << last_error_ << std::endl;
    return false;
  }

  const D3D_FEATURE_LEVEL levels[] = {
      D3D_FEATURE_LEVEL_11_1,
      D3D_FEATURE_LEVEL_11_0,
      D3D_FEATURE_LEVEL_10_1,
      D3D_FEATURE_LEVEL_10_0,
  };
  D3D_DRIVER_TYPE driver_type =
      flutter_adapter_ ? D3D_DRIVER_TYPE_UNKNOWN : D3D_DRIVER_TYPE_HARDWARE;

  // D3D11_CREATE_DEVICE_VIDEO_SUPPORT requires Feature Level 11_1 on older
  // Intel drivers; retry with BGRA_SUPPORT alone when rejected.
  HRESULT hr = ::D3D11CreateDevice(
      flutter_adapter_.Get(), driver_type, nullptr,
      D3D11_CREATE_DEVICE_BGRA_SUPPORT | D3D11_CREATE_DEVICE_VIDEO_SUPPORT,
      levels, static_cast<UINT>(std::size(levels)), D3D11_SDK_VERSION,
      d3d11_device_.GetAddressOf(), nullptr, d3d11_context_.GetAddressOf());
  if (FAILED(hr)) {
    hr = ::D3D11CreateDevice(
        flutter_adapter_.Get(), driver_type, nullptr,
        D3D11_CREATE_DEVICE_BGRA_SUPPORT, levels,
        static_cast<UINT>(std::size(levels)), D3D11_SDK_VERSION,
        d3d11_device_.GetAddressOf(), nullptr, d3d11_context_.GetAddressOf());
  }
  flutter_adapter_.Reset();
  if (FAILED(hr)) {
    last_error_ = FormatHr("D3D11CreateDevice", hr);
    std::cerr << "MpvVideoHost: " << last_error_ << std::endl;
    return false;
  }

  Microsoft::WRL::ComPtr<ID3D10Multithread> mt;
  if (SUCCEEDED(d3d11_device_.As(&mt))) {
    mt->SetMultithreadProtected(TRUE);
  }

  Microsoft::WRL::ComPtr<IDXGIDevice> dxgi_device;
  hr = d3d11_device_.As(&dxgi_device);
  if (FAILED(hr)) {
    last_error_ = FormatHr("QueryInterface(IDXGIDevice)", hr);
    return false;
  }
  dxgi_device->SetGPUThreadPriority(5);

  Microsoft::WRL::ComPtr<IDXGIAdapter> adapter;
  hr = dxgi_device->GetAdapter(&adapter);
  if (FAILED(hr)) {
    last_error_ = FormatHr("GetAdapter", hr);
    return false;
  }
  hr = adapter->GetParent(IID_PPV_ARGS(&dxgi_factory_));
  if (FAILED(hr)) {
    last_error_ = FormatHr("GetParent(IDXGIFactory2)", hr);
    return false;
  }

  hr = ::DCompositionCreateDevice(dxgi_device.Get(),
                                  IID_PPV_ARGS(&dcomp_device_));
  if (FAILED(hr)) {
    last_error_ = FormatHr("DCompositionCreateDevice", hr);
    std::cerr << "MpvVideoHost: " << last_error_ << std::endl;
    return false;
  }

  hr = dcomp_device_->CreateTargetForHwnd(video_hwnd_, TRUE, &dcomp_target_);
  if (FAILED(hr)) {
    last_error_ = FormatHr("CreateTargetForHwnd", hr);
    std::cerr << "MpvVideoHost: " << last_error_ << std::endl;
    return false;
  }

  hr = dcomp_device_->CreateVisual(&video_visual_);
  if (FAILED(hr)) {
    last_error_ = FormatHr("CreateVisual", hr);
    return false;
  }
  dcomp_target_->SetRoot(video_visual_.Get());

  DXGI_SWAP_CHAIN_DESC1 sc_desc{};
  sc_desc.Width = 64;  // some drivers reject tiny YUV swapchains
  sc_desc.Height = 64;
  sc_desc.Format = yuv_ ? DXGI_FORMAT_NV12 : DXGI_FORMAT_B8G8R8A8_UNORM;
  sc_desc.Flags = yuv_ ? DXGI_SWAP_CHAIN_FLAG_YUV_VIDEO : 0;
  sc_desc.SampleDesc.Count = 1;
  sc_desc.BufferUsage = DXGI_USAGE_RENDER_TARGET_OUTPUT;
  sc_desc.BufferCount = 3;
  sc_desc.Scaling = DXGI_SCALING_STRETCH;
  sc_desc.SwapEffect = yuv_ ? DXGI_SWAP_EFFECT_FLIP_SEQUENTIAL
                            : DXGI_SWAP_EFFECT_FLIP_DISCARD;
  sc_desc.AlphaMode = DXGI_ALPHA_MODE_IGNORE;

  if (yuv_) {
    // YUV swapchains only come from the media factory, on a composition surface.
    Microsoft::WRL::ComPtr<IDXGIFactoryMedia> media;
    hr = dxgi_factory_.As(&media);
    if (SUCCEEDED(hr)) {
      hr = DCompositionCreateSurfaceHandle(COMPOSITIONOBJECT_ALL_ACCESS,
                                           nullptr, &surface_handle_);
    }
    if (SUCCEEDED(hr)) {
      hr = media->CreateSwapChainForCompositionSurfaceHandle(
          d3d11_device_.Get(), surface_handle_, &sc_desc, nullptr, &swap_chain_);
    }
    if (SUCCEEDED(hr)) {
      hr = dcomp_device_->CreateSurfaceFromHandle(surface_handle_, &content_);
    }
  } else {
    hr = dxgi_factory_->CreateSwapChainForComposition(
        d3d11_device_.Get(), &sc_desc, nullptr, &swap_chain_);
    if (FAILED(hr)) {
      sc_desc.SwapEffect = DXGI_SWAP_EFFECT_FLIP_SEQUENTIAL;
      hr = dxgi_factory_->CreateSwapChainForComposition(
          d3d11_device_.Get(), &sc_desc, nullptr, &swap_chain_);
    }
    content_ = swap_chain_;
  }
  if (FAILED(hr)) {
    last_error_ = FormatHr(yuv_ ? "NV12 swapchain" : "CreateSwapChainForComposition", hr);
    std::cerr << "MpvVideoHost: " << last_error_ << std::endl;
    return false;
  }
  if (yuv_) {
    Microsoft::WRL::ComPtr<IDXGISwapChain3> swap3;
    if (SUCCEEDED(swap_chain_.As(&swap3))) {
      swap3->SetColorSpace1(DXGI_COLOR_SPACE_YCBCR_STUDIO_G22_LEFT_P709);
    }
  }
  swap_width_ = 64;
  swap_height_ = 64;

  dcomp_device_->Commit();

  thread_running_ = true;
  stop_thread_ = false;
  render_thread_ = std::thread(&MpvVideoHost::RenderThreadMain, this);
  initialized_ = true;
  return true;
}

void MpvVideoHost::Destroy() {
  if (thread_running_) {
    {
      std::lock_guard<std::mutex> lock(mutex_);
      stop_thread_ = true;
      detach_requested_ = true;
    }
    cv_.notify_all();
    if (render_thread_.joinable()) {
      render_thread_.join();
    }
    thread_running_ = false;
  }
  if (video_visual_) video_visual_->SetContent(nullptr);
  if (dcomp_device_) dcomp_device_->Commit();
  video_visual_.Reset();
  dcomp_target_.Reset();
  dcomp_device_.Reset();
  content_.Reset();
  swap_chain_.Reset();
  if (surface_handle_) {
    CloseHandle(surface_handle_);
    surface_handle_ = nullptr;
  }
  dxgi_factory_.Reset();
  d3d11_context_.Reset();
  d3d11_device_.Reset();
  flutter_adapter_.Reset();
  if (video_hwnd_) {
    ::DestroyWindow(video_hwnd_);
    video_hwnd_ = nullptr;
  }
  parent_hwnd_ = nullptr;
  initialized_ = false;
  attached_ = false;
  visible_ = false;
  can_present_.store(false, std::memory_order_relaxed);
}

void MpvVideoHost::ApplyVideoWindowBounds() {
  if (!video_hwnd_ || !parent_hwnd_) return;
  if (!attached_ || !visible_ || width_ <= 0 || height_ <= 0 ||
      !::IsWindowVisible(parent_hwnd_) || ::IsIconic(parent_hwnd_)) {
    can_present_.store(false, std::memory_order_relaxed);
    ::ShowWindow(video_hwnd_, SW_HIDE);
    return;
  }
  POINT pt = {x_, y_};
  ::ClientToScreen(parent_hwnd_, &pt);
  ::SetWindowPos(video_hwnd_, parent_hwnd_, pt.x, pt.y, width_, height_,
                 SWP_NOACTIVATE | SWP_SHOWWINDOW);
  if (!can_present_.exchange(true, std::memory_order_relaxed)) {
    {
      std::lock_guard<std::mutex> lock(mutex_);
      resize_requested_ = true;
    }
    cv_.notify_one();
  }
}

bool MpvVideoHost::Attach(int64_t mpv_handle, bool yuv) {
  if (mpv_handle == 0) {
    last_error_ = "mpv_handle is 0";
    return false;
  }
  yuv_ = yuv;  // fixed by the first attach, which creates the swapchain
  if (!EnsureInitialized() || !swap_chain_) return false;
  if (!g_mpv.EnsureLoaded()) {
    last_error_ = "libmpv-2.dll render API missing";
    return false;
  }

  bool ok = false;
  {
    std::unique_lock<std::mutex> lock(mutex_);
    pending_attach_handle_ = mpv_handle;
    attach_requested_ = true;
    attach_result_ = false;
    cv_.notify_all();
    op_done_cv_.wait(lock,
                     [this]() { return !attach_requested_ || stop_thread_; });
    ok = attach_result_;
    attached_ = ok;
  }
  ApplyVideoWindowBounds();
  return ok;
}

double MpvVideoHost::GetDisplayRefreshRate() const {
  if (!parent_hwnd_) return 0.0;
  HMONITOR monitor =
      ::MonitorFromWindow(parent_hwnd_, MONITOR_DEFAULTTONEAREST);
  if (!monitor) return 0.0;
  MONITORINFOEXW mi{};
  mi.cbSize = sizeof(mi);
  if (!::GetMonitorInfoW(monitor, &mi)) return 0.0;
  DEVMODEW dm{};
  dm.dmSize = sizeof(dm);
  if (!::EnumDisplaySettingsW(mi.szDevice, ENUM_CURRENT_SETTINGS, &dm)) {
    return 0.0;
  }
  return dm.dmDisplayFrequency > 1 ? static_cast<double>(dm.dmDisplayFrequency)
                                   : 0.0;
}

void MpvVideoHost::Detach() {
  if (!thread_running_) return;
  {
    std::unique_lock<std::mutex> lock(mutex_);
    attached_ = false;
    visible_ = false;
    detach_requested_ = true;
    cv_.notify_all();
    op_done_cv_.wait(lock,
                     [this]() { return !detach_requested_ || stop_thread_; });
  }
  ApplyVideoWindowBounds();
}

void MpvVideoHost::SetRect(int x, int y, int width, int height, int flip,
                           float scale, float tx, float ty) {
  if (width <= 0 || height <= 0) {
    Hide();
    return;
  }
  bool bounds_changed = false;
  bool size_changed = false;
  bool became_visible = false;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    bounds_changed = !visible_ || x != x_ || y != y_ || width != width_ ||
                     height != height_;
    const bool transform_changed =
        flip != flip_ || scale != scale_ || tx != tx_ || ty != ty_;
    if (!bounds_changed && !transform_changed) {
      return;
    }
    size_changed = (width != width_ || height != height_);
    became_visible = !visible_;
    x_ = x;
    y_ = y;
    width_ = width;
    height_ = height;
    flip_ = flip;
    scale_ = scale;
    tx_ = tx;
    ty_ = ty;
    visible_ = true;
    if (transform_changed && !size_changed && !became_visible &&
        video_visual_ && dcomp_device_) {
      ApplyTransformLocked();
      dcomp_device_->Commit();
    }
    if (thread_running_ && (size_changed || became_visible)) {
      resize_requested_ = true;
    }
  }
  if (!thread_running_) return;
  if (bounds_changed) ApplyVideoWindowBounds();
  if (size_changed || became_visible) {
    cv_.notify_all();
  }
}

void MpvVideoHost::Hide() {
  {
    std::lock_guard<std::mutex> lock(mutex_);
    if (!visible_) return;
    visible_ = false;
    if (thread_running_) {
      resize_requested_ = true;
    }
  }
  if (!thread_running_) return;
  ApplyVideoWindowBounds();
  cv_.notify_all();
}

void MpvVideoHost::SyncWindowPosition() {
  if (!thread_running_) return;
  ApplyVideoWindowBounds();
}

void MpvVideoHost::OnDwmCompositionChanged() {
  if (!initialized_) return;
  EnableTransparentComposition(parent_hwnd_);
  if (dcomp_device_) dcomp_device_->Commit();
}

void MpvVideoHost::OnMpvRenderUpdate(void* ctx) {
  auto* self = reinterpret_cast<MpvVideoHost*>(ctx);
  {
    std::lock_guard<std::mutex> lock(self->mutex_);
    self->frame_requested_ = true;
  }
  self->cv_.notify_one();
}

void MpvVideoHost::DetachInternal() {
  if (render_context_) {
    g_mpv.set_update_callback(render_context_, nullptr, nullptr);
    g_mpv.free(render_context_);
    render_context_ = nullptr;
  }
  if (video_visual_) {
    video_visual_->SetContent(nullptr);
    if (dcomp_device_) dcomp_device_->Commit();
  }
}

void MpvVideoHost::EnsureSwapChainSizeLocked(int width, int height) {
  // NV12 needs even dimensions.
  const int even = yuv_ ? 1 : 0;
  const int w = ((std::max)(width, 2) + even) & ~even;
  const int h = ((std::max)(height, 2) + even) & ~even;
  if (w == swap_width_ && h == swap_height_) return;

  d3d11_context_->OMSetRenderTargets(0, nullptr, nullptr);
  d3d11_context_->Flush();

  HRESULT hr = swap_chain_->ResizeBuffers(3, static_cast<UINT>(w),
                                          static_cast<UINT>(h),
                                          DXGI_FORMAT_UNKNOWN,
                                          yuv_ ? DXGI_SWAP_CHAIN_FLAG_YUV_VIDEO : 0);
  if (SUCCEEDED(hr)) {
    swap_width_ = w;
    swap_height_ = h;
  } else {
    std::cerr << "MpvVideoHost: ResizeBuffers failed hr=0x" << std::hex << hr
              << std::dec << std::endl;
  }
}

// 翻转、缩放、平移合成同一张 DComp 矩阵，画面仍是原来那块缓冲，窗口边界自带硬裁切
void MpvVideoHost::ApplyTransformLocked() {
  const bool fx = flip_ & 1, fy = flip_ & 2;
  const D2D_MATRIX_3X2_F matrix = {
      fx ? -scale_ : scale_, 0.f,
      0.f, fy ? -scale_ : scale_,
      tx_ + (fx ? scale_ * static_cast<float>(width_) : 0.f),
      ty_ + (fy ? scale_ * static_cast<float>(height_) : 0.f)};
  video_visual_->SetTransform(matrix);
}

void MpvVideoHost::UpdateVisualLocked() {
  if (!video_visual_ || !dcomp_device_) return;
  if (!visible_ || width_ <= 0 || height_ <= 0) {
    video_visual_->SetContent(nullptr);
    dcomp_device_->Commit();
    return;
  }
  EnsureSwapChainSizeLocked(width_, height_);
  video_visual_->SetContent(content_.Get());
  ApplyTransformLocked();
  dcomp_device_->Commit();
}

void MpvVideoHost::RenderThreadMain() {
  while (true) {
    bool do_attach = false;
    int64_t attach_handle = 0;
    bool do_detach = false;
    bool do_resize = false;
    bool do_frame = false;

    {
      std::unique_lock<std::mutex> lock(mutex_);
      cv_.wait(lock, [this]() {
        return stop_thread_ || attach_requested_ || detach_requested_ ||
               resize_requested_ || frame_requested_;
      });
      if (detach_requested_) {
        do_detach = true;
      }
      if (attach_requested_) {
        do_attach = true;
        attach_handle = pending_attach_handle_;
      }
      if (resize_requested_) {
        do_resize = true;
        resize_requested_ = false;
      }
      if (frame_requested_) {
        do_frame = true;
        frame_requested_ = false;
      }
      if (stop_thread_ && !do_detach) {
        break;
      }
    }

    if (do_detach) {
      DetachInternal();
      {
        std::lock_guard<std::mutex> lock(mutex_);
        detach_requested_ = false;
      }
      op_done_cv_.notify_all();
      if (stop_thread_) break;
    }

    if (do_attach) {
      DetachInternal();
      {
        std::lock_guard<std::mutex> lock(mutex_);
        if (visible_ && width_ > 0 && height_ > 0) {
          EnsureSwapChainSizeLocked(width_, height_);
        }
      }
      MpvDxgiInitParams init_params = {d3d11_device_.Get(), swap_chain_.Get()};
      int advanced_control = 1;
      MpvRenderParam params[] = {
          {kMpvRenderParamApiType, const_cast<char*>(kMpvRenderApiTypeDxgi)},
          {kMpvRenderParamDxgiInitParams, &init_params},
          {kMpvRenderParamAdvancedControl, &advanced_control},
          {kMpvRenderParamInvalid, nullptr},
      };
      bool ok = false;
      const int rc = g_mpv.create(
          &render_context_, reinterpret_cast<void*>(attach_handle), params);
      if (rc == 0 && render_context_) {
        g_mpv.set_update_callback(render_context_,
                                  &MpvVideoHost::OnMpvRenderUpdate, this);
        ok = true;
      } else {
        last_error_ = "mpv_render_context_create(DXGI) rc=" + std::to_string(rc);
        std::cerr << "MpvVideoHost: " << last_error_ << std::endl;
      }
      {
        std::lock_guard<std::mutex> lock(mutex_);
        attach_result_ = ok;
        attach_requested_ = false;
        if (ok && visible_) {
          UpdateVisualLocked();
        }
      }
      op_done_cv_.notify_all();
    }

    if (do_resize) {
      std::lock_guard<std::mutex> lock(mutex_);
      UpdateVisualLocked();
      if (render_context_ && visible_) {
        do_frame = true;
      }
    }

    if (do_frame && render_context_) {
      uint64_t flags = g_mpv.update(render_context_);
      const bool can_present = can_present_.load(std::memory_order_relaxed);
      if ((flags & kMpvRenderUpdateFrame) || (do_resize && can_present)) {
        if (can_present) {
          g_mpv.render(render_context_, nullptr);
          swap_chain_->Present(0, 0);
        } else {
          int skip = 1;
          MpvRenderParam skip_params[] = {
              {kMpvRenderParamSkipRendering, &skip},
              {kMpvRenderParamInvalid, nullptr},
          };
          g_mpv.render(render_context_, skip_params);
        }
        g_mpv.report_swap(render_context_);
      }
    }
  }
}