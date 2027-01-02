#include "flutter_window.h"

#include <optional>
#include <variant>
#include <vector>

#include "flutter/generated_plugin_registrant.h"
#include "flutter/standard_method_codec.h"
#include "network_traffic_meter.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());

  network_traffic_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "org.brotech.pilibro/network_traffic",
          &flutter::StandardMethodCodec::GetInstance());
  network_traffic_channel_->SetMethodCallHandler(
      [](const flutter::MethodCall<flutter::EncodableValue>& call,
         std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        if (call.method_name() == "installMediaHook") {
          result->Success(flutter::EncodableValue(InstallMediaWinsockMeter()));
          return;
        }
        if (call.method_name() == "trafficCounters") {
          InstallMediaWinsockMeter();
          const bool refresh =
              call.arguments() != nullptr &&
              std::holds_alternative<bool>(*call.arguments()) &&
              std::get<bool>(*call.arguments());
          const NetworkByteCounters media = GetMediaWinsockCounters();
          const NetworkByteCounters network =
              GetActiveInterfaceCounters(refresh);
          result->Success(flutter::EncodableValue(std::vector<int64_t>{
              static_cast<int64_t>(media.received),
              static_cast<int64_t>(media.sent),
              static_cast<int64_t>(network.received),
              static_cast<int64_t>(network.sent),
              static_cast<int64_t>(network.source_id),
              static_cast<int64_t>((media.available ? 1 : 0) |
                                   (network.available ? 2 : 0)),
          }));
          return;
        }
        result->NotImplemented();
      });

  HWND flutter_hwnd = flutter_controller_->view()->GetNativeWindow();
  SetChildContent(flutter_hwnd);
  IDXGIAdapter* flutter_adapter =
      flutter_controller_->view()->GetGraphicsAdapter();
  mpv_video_host_.SetHostWindow(GetHandle(), flutter_adapter);

  win_video_host_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "org.brotech.pilibro/win_video_host",
          &flutter::StandardMethodCodec::GetInstance());
  win_video_host_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "attach") {
          const auto& args = std::get<flutter::EncodableList>(*call.arguments());
          const int64_t handle = args[0].LongValue();
          if (mpv_video_host_.Attach(handle, std::get<bool>(args[1]))) {
            const double hz = mpv_video_host_.GetDisplayRefreshRate();
            result->Success(flutter::EncodableValue(hz > 0.0 ? hz : -1.0));
          } else {
            result->Success(flutter::EncodableValue(mpv_video_host_.last_error()));
          }
          return;
        }
        if (call.method_name() == "detach") {
          mpv_video_host_.Detach();
          result->Success();
          return;
        }
        if (call.method_name() == "setRect") {
          if (const auto* list =
                  std::get_if<flutter::EncodableList>(call.arguments());
              list && list->size() == 8) {
            auto to_int = [](const flutter::EncodableValue& v) -> int {
              return static_cast<int>(v.LongValue());
            };
            auto to_float = [](const flutter::EncodableValue& v) -> float {
              if (const auto* d = std::get_if<double>(&v)) {
                return static_cast<float>(*d);
              }
              return static_cast<float>(v.LongValue());
            };
            mpv_video_host_.SetRect(
                to_int((*list)[0]), to_int((*list)[1]), to_int((*list)[2]),
                to_int((*list)[3]), to_int((*list)[4]), to_float((*list)[5]),
                to_float((*list)[6]), to_float((*list)[7]));
          }
          result->Success();
          return;
        }
        if (call.method_name() == "hide") {
          mpv_video_host_.Hide();
          result->Success();
          return;
        }
        result->NotImplemented();
      });

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  mpv_video_host_.Destroy();
  if (flutter_controller_) {
    win_video_host_channel_.reset();
    network_traffic_channel_.reset();
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (message == ActivateWindowMessage()) {
    if (::IsIconic(hwnd)) {
      ::ShowWindow(hwnd, SW_RESTORE);
    } else if (!::IsWindowVisible(hwnd)) {
      ::ShowWindow(hwnd, SW_SHOW);
    }
    const LONG_PTR ex = ::GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
    if ((ex & WS_EX_LAYERED) != 0) {
      ::SetLayeredWindowAttributes(hwnd, 0, 255, LWA_ALPHA);
    }
    const DWORD cur = ::GetCurrentThreadId();
    const HWND fg = ::GetForegroundWindow();
    const DWORD fg_thread =
        fg != nullptr ? ::GetWindowThreadProcessId(fg, nullptr) : 0;
    const BOOL attached = fg_thread != 0 && fg_thread != cur &&
                          ::AttachThreadInput(fg_thread, cur, TRUE);
    ::BringWindowToTop(hwnd);
    if (!::SetForegroundWindow(hwnd) && (ex & WS_EX_TOPMOST) == 0) {
      ::SetWindowPos(hwnd, HWND_TOPMOST, 0, 0, 0, 0,
                     SWP_NOMOVE | SWP_NOSIZE | SWP_SHOWWINDOW);
      ::SetWindowPos(hwnd, HWND_NOTOPMOST, 0, 0, 0, 0,
                     SWP_NOMOVE | SWP_NOSIZE | SWP_SHOWWINDOW);
    }
    if (attached) {
      ::AttachThreadInput(fg_thread, cur, FALSE);
    }
    if (network_traffic_channel_) {
      network_traffic_channel_->InvokeMethod("onWindowActivate", nullptr);
    }
    return 0;
  }

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_ERASEBKGND:
      return 1;
    case WM_WINDOWPOSCHANGED:
    case WM_SHOWWINDOW:
      mpv_video_host_.SyncWindowPosition();
      break;
    case WM_DWMCOMPOSITIONCHANGED:
      mpv_video_host_.OnDwmCompositionChanged();
      return 0;
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}