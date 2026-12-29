#ifndef RUNNER_MPV_VIDEO_HOST_H_
#define RUNNER_MPV_VIDEO_HOST_H_

#include <d3d11.h>
#include <dcomp.h>
#include <dxgi1_2.h>
#include <windows.h>
#include <wrl/client.h>

#include <atomic>
#include <condition_variable>
#include <cstdint>
#include <mutex>
#include <thread>

// DirectComposition (topmost = FALSE) SwapChain host positioned strictly below
// FLUTTERVIEW, fed directly by libmpv's MPV_RENDER_API_TYPE_DXGI without
// Flutter texture registration or ANGLE 4K resampling.
class MpvVideoHost {
 public:
  MpvVideoHost() = default;
  ~MpvVideoHost();

  MpvVideoHost(const MpvVideoHost&) = delete;
  MpvVideoHost& operator=(const MpvVideoHost&) = delete;

  bool Init(HWND parent_hwnd, IDXGIAdapter* flutter_adapter);
  void Destroy();

  bool Attach(int64_t mpv_handle);
  void Detach();
  void SetRect(int x, int y, int width, int height);
  void Hide();
  void OnDwmCompositionChanged();

 private:
  void RenderThreadMain();
  void EnsureSwapChainSizeLocked(int width, int height);
  void UpdateVisualLocked();
  void DetachInternal();

  static void OnMpvRenderUpdate(void* ctx);

  HWND parent_hwnd_ = nullptr;

  Microsoft::WRL::ComPtr<ID3D11Device> d3d11_device_;
  Microsoft::WRL::ComPtr<ID3D11DeviceContext> d3d11_context_;
  Microsoft::WRL::ComPtr<IDXGIFactory2> dxgi_factory_;
  Microsoft::WRL::ComPtr<IDXGISwapChain1> swap_chain_;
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

  int x_ = 0;
  int y_ = 0;
  int width_ = 0;
  int height_ = 0;
  int swap_width_ = 0;
  int swap_height_ = 0;
  bool visible_ = false;
};

#endif  // RUNNER_MPV_VIDEO_HOST_H_