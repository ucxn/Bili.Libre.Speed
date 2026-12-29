#include "mpv_video_host.h"

#include <dwmapi.h>

#include <algorithm>
#include <iostream>

namespace {

// Minimal libmpv render API ABI (resolved dynamically from already-loaded
// libmpv-2.dll to avoid build-time header/link coupling).
constexpr int kMpvRenderParamInvalid = 0;
constexpr int kMpvRenderParamApiType = 1;
constexpr int kMpvRenderParamAdvancedControl = 10;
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

struct AccentPolicy {
  int accent_state;
  int accent_flags;
  int gradient_color;
  int animation_id;
};

struct WindowCompositionAttribData {
  int attrib;
  void* pv_data;
  size_t cb_data;
};

using FnSetWindowCompositionAttribute =
    BOOL(WINAPI*)(HWND, WindowCompositionAttribData*);

void EnableTransparentComposition(HWND hwnd) {
  if (!hwnd) return;
  const MARGINS margins = {-1, -1, -1, -1};
  ::DwmExtendFrameIntoClientArea(hwnd, &margins);

  if (HMODULE user32 = ::GetModuleHandleW(L"user32.dll")) {
    auto set_wca = reinterpret_cast<FnSetWindowCompositionAttribute>(
        ::GetProcAddress(user32, "SetWindowCompositionAttribute"));
    if (set_wca) {
      // WCA_ACCENT_POLICY (19), ACCENT_ENABLE_TRANSPARENTGRADIENT (2),
      // GradientColor = 0x00000000 (fully transparent, clears grey glass).
      AccentPolicy policy = {2, 2, 0x00000000, 0};
      WindowCompositionAttribData data = {19, &policy, sizeof(policy)};
      set_wca(hwnd, &data);
    }
  }
}

}  // namespace

MpvVideoHost::~MpvVideoHost() {
  Destroy();
}

bool MpvVideoHost::Init(HWND parent_hwnd, IDXGIAdapter* flutter_adapter) {
  parent_hwnd_ = parent_hwnd;
  if (!parent_hwnd_) return false;

  EnableTransparentComposition(parent_hwnd_);

  const D3D_FEATURE_LEVEL levels[] = {
      D3D_FEATURE_LEVEL_11_1,
      D3D_FEATURE_LEVEL_11_0,
      D3D_FEATURE_LEVEL_10_1,
      D3D_FEATURE_LEVEL_10_0,
  };
  D3D_DRIVER_TYPE driver_type =
      flutter_adapter ? D3D_DRIVER_TYPE_UNKNOWN : D3D_DRIVER_TYPE_HARDWARE;

  HRESULT hr = ::D3D11CreateDevice(
      flutter_adapter, driver_type, nullptr, D3D11_CREATE_DEVICE_BGRA_SUPPORT,
      levels, static_cast<UINT>(std::size(levels)), D3D11_SDK_VERSION,
      d3d11_device_.GetAddressOf(), nullptr, d3d11_context_.GetAddressOf());
  if (FAILED(hr)) {
    std::cerr << "MpvVideoHost: D3D11CreateDevice failed hr=0x" << std::hex
              << hr << std::dec << std::endl;
    return false;
  }

  Microsoft::WRL::ComPtr<IDXGIDevice> dxgi_device;
  hr = d3d11_device_.As(&dxgi_device);
  if (FAILED(hr)) return false;
  dxgi_device->SetGPUThreadPriority(5);

  Microsoft::WRL::ComPtr<IDXGIAdapter> adapter;
  hr = dxgi_device->GetAdapter(&adapter);
  if (FAILED(hr)) return false;
  hr = adapter->GetParent(IID_PPV_ARGS(&dxgi_factory_));
  if (FAILED(hr)) return false;

  hr = ::DCompositionCreateDevice(dxgi_device.Get(),
                                  IID_PPV_ARGS(&dcomp_device_));
  if (FAILED(hr)) {
    std::cerr << "MpvVideoHost: DCompositionCreateDevice failed hr=0x"
              << std::hex << hr << std::dec << std::endl;
    return false;
  }

  // topmost = FALSE places this visual strictly BELOW child HWNDs (FLUTTERVIEW).
  hr = dcomp_device_->CreateTargetForHwnd(parent_hwnd_, FALSE, &dcomp_target_);
  if (FAILED(hr)) {
    std::cerr << "MpvVideoHost: CreateTargetForHwnd failed hr=0x" << std::hex
              << hr << std::dec << std::endl;
    return false;
  }

  hr = dcomp_device_->CreateVisual(&video_visual_);
  if (FAILED(hr)) return false;
  dcomp_target_->SetRoot(video_visual_.Get());

  // Initial minimal composition swap chain (resized on first SetRect).
  DXGI_SWAP_CHAIN_DESC1 sc_desc{};
  sc_desc.Width = 2;
  sc_desc.Height = 2;
  sc_desc.Format = DXGI_FORMAT_B8G8R8A8_UNORM;
  sc_desc.SampleDesc.Count = 1;
  sc_desc.BufferUsage =
      DXGI_USAGE_RENDER_TARGET_OUTPUT | DXGI_USAGE_SHADER_INPUT;
  sc_desc.BufferCount = 2;
  sc_desc.Scaling = DXGI_SCALING_STRETCH;
  sc_desc.SwapEffect = DXGI_SWAP_EFFECT_FLIP_SEQUENTIAL;
  sc_desc.AlphaMode = DXGI_ALPHA_MODE_IGNORE;

  hr = dxgi_factory_->CreateSwapChainForComposition(
      d3d11_device_.Get(), &sc_desc, nullptr, &swap_chain_);
  if (FAILED(hr)) {
    std::cerr << "MpvVideoHost: CreateSwapChainForComposition failed hr=0x"
              << std::hex << hr << std::dec << std::endl;
    return false;
  }
  swap_width_ = 2;
  swap_height_ = 2;

  dcomp_device_->Commit();

  thread_running_ = true;
  stop_thread_ = false;
  render_thread_ = std::thread(&MpvVideoHost::RenderThreadMain, this);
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
  swap_chain_.Reset();
  dxgi_factory_.Reset();
  d3d11_context_.Reset();
  d3d11_device_.Reset();
  parent_hwnd_ = nullptr;
}

bool MpvVideoHost::Attach(int64_t mpv_handle) {
  if (!thread_running_ || mpv_handle == 0 || !swap_chain_) return false;
  if (!g_mpv.EnsureLoaded()) return false;

  std::unique_lock<std::mutex> lock(mutex_);
  pending_attach_handle_ = mpv_handle;
  attach_requested_ = true;
  attach_result_ = false;
  cv_.notify_all();
  op_done_cv_.wait(lock, [this]() { return !attach_requested_ || stop_thread_; });
  return attach_result_;
}

void MpvVideoHost::Detach() {
  if (!thread_running_) return;
  std::unique_lock<std::mutex> lock(mutex_);
  visible_ = false;
  detach_requested_ = true;
  cv_.notify_all();
  op_done_cv_.wait(lock, [this]() { return !detach_requested_ || stop_thread_; });
}

void MpvVideoHost::SetRect(int x, int y, int width, int height) {
  if (!thread_running_) return;
  if (width <= 0 || height <= 0) {
    Hide();
    return;
  }
  {
    std::lock_guard<std::mutex> lock(mutex_);
    if (visible_ && x == x_ && y == y_ && width == width_ &&
        height == height_) {
      return;
    }
    x_ = x;
    y_ = y;
    width_ = width;
    height_ = height;
    visible_ = true;
    resize_requested_ = true;
  }
  cv_.notify_all();
}

void MpvVideoHost::Hide() {
  if (!thread_running_) return;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    if (!visible_) return;
    visible_ = false;
    resize_requested_ = true;
  }
  cv_.notify_all();
}

void MpvVideoHost::OnDwmCompositionChanged() {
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
  const int w = (std::max)(width, 2);
  const int h = (std::max)(height, 2);
  if (w == swap_width_ && h == swap_height_) return;

  d3d11_context_->OMSetRenderTargets(0, nullptr, nullptr);
  d3d11_context_->Flush();

  HRESULT hr = swap_chain_->ResizeBuffers(2, static_cast<UINT>(w),
                                          static_cast<UINT>(h),
                                          DXGI_FORMAT_B8G8R8A8_UNORM, 0);
  if (SUCCEEDED(hr)) {
    swap_width_ = w;
    swap_height_ = h;
  } else {
    std::cerr << "MpvVideoHost: ResizeBuffers failed hr=0x" << std::hex << hr
              << std::dec << std::endl;
  }
}

void MpvVideoHost::UpdateVisualLocked() {
  if (!video_visual_ || !dcomp_device_) return;
  if (!visible_ || width_ <= 0 || height_ <= 0) {
    video_visual_->SetContent(nullptr);
    dcomp_device_->Commit();
    return;
  }
  EnsureSwapChainSizeLocked(width_, height_);
  video_visual_->SetOffsetX(static_cast<float>(x_));
  video_visual_->SetOffsetY(static_cast<float>(y_));
  video_visual_->SetContent(swap_chain_.Get());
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
        std::cerr << "MpvVideoHost: mpv_render_context_create(DXGI) failed rc="
                  << rc << std::endl;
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
      if ((flags & kMpvRenderUpdateFrame) || do_resize) {
        g_mpv.render(render_context_, nullptr);
        swap_chain_->Present(0, 0);
        g_mpv.report_swap(render_context_);
      }
    }
  }
}