#ifndef RUNNER_MPV_VIDEO_HOST_H_
#define RUNNER_MPV_VIDEO_HOST_H_

#include <d3d11.h>
#include <dcomp.h>
#include <dxgi1_4.h>
#include <windows.h>
#include <wrl/client.h>

#include <atomic>
#include <condition_variable>
#include <cstdint>
#include <mutex>
#include <string>
#include <thread>

// Borderless DirectComposition SwapChain host window positioned strictly behind
// the Flutter top-level window in Win32 Z-order, fed directly by libmpv's
// MPV_RENDER_API_TYPE_DXGI. All Flutter UI (controls, danmaku, dialogs) stays
// in the top transparent window and composites cleanly over the video via DWM.
class MpvVideoHost {
 public:
  MpvVideoHost() = default;
  ~MpvVideoHost();

  MpvVideoHost(const MpvVideoHost&) = delete;
  MpvVideoHost& operator=(const MpvVideoHost&) = delete;

  void SetHostWindow(HWND parent_hwnd, IDXGIAdapter* flutter_adapter);
  void Destroy();

  bool Attach(int64_t mpv_handle, bool yuv);
  double GetDisplayRefreshRate() const;
  const std::string& last_error() const { return last_error_; }
  void Detach();
  void SetRect(int x, int y, int width, int height, int flip = 0,
               float scale = 1.f, float tx = 0.f, float ty = 0.f);
  void Hide();
  void SyncWindowPosition();
  void OnDwmCompositionChanged();

 private:
  bool EnsureInitialized();
  void RenderThreadMain();
  void EnsureSwapChainSizeLocked(int width, int height);
  void UpdateVisualLocked();
  void ApplyTransformLocked();
  void DetachInternal();
  void ApplyVideoWindowBounds();

  static void OnMpvRenderUpdate(void* ctx);

  HWND parent_hwnd_ = nullptr;
  HWND video_hwnd_ = nullptr;
  Microsoft::WRL::ComPtr<IDXGIAdapter> flutter_adapter_;
  bool initialized_ = false;

  Microsoft::WRL::ComPtr<ID3D11Device> d3d11_device_;
  Microsoft::WRL::ComPtr<ID3D11DeviceContext> d3d11_context_;
  Microsoft::WRL::ComPtr<IDXGIFactory2> dxgi_factory_;
  Microsoft::WRL::ComPtr<IDXGISwapChain1> swap_chain_;
  // What the visual shows: the swapchain, or for NV12 the surface wrapping it.
  Microsoft::WRL::ComPtr<IUnknown> content_;
  HANDLE surface_handle_ = nullptr;
  Microsoft::WRL::ComPtr<IDCompositionDevice> dcomp_device_;
  Microsoft::WRL::ComPtr<IDCompositionTarget> dcomp_target_;
  Microsoft::WRL::ComPtr<IDCompositionVisual> video_visual_;

  void* render_context_ = nullptr;

  std::mutex mutex_;
  std::condition_variable cv_;
  std::thread render_thread_;
  bool thread_running_ = false;
  bool stop_thread_ = false;
  bool frame_requested_ = false;
  bool resize_requested_ = false;
  bool detach_requested_ = false;
  int64_t pending_attach_handle_ = 0;
  bool attach_requested_ = false;
  bool attach_result_ = false;
  std::condition_variable op_done_cv_;

  // Client-area rect inside parent_hwnd_ (physical pixels).
  int x_ = 0;
  int y_ = 0;
  int width_ = 0;
  int height_ = 0;
  int swap_width_ = 0;
  int swap_height_ = 0;
  int flip_ = 0;  // 1 左右，2 上下
  float scale_ = 1.f;
  float tx_ = 0.f;
  float ty_ = 0.f;
  bool yuv_ = false;  // NV12 swapchain, eligible for a hardware overlay plane
  bool visible_ = false;
  bool attached_ = false;
  std::atomic<bool> can_present_{false};
  std::string last_error_;
};

#endif  // RUNNER_MPV_VIDEO_HOST_H_