#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>
#include <delayimp.h>

#include <cstring>

#include "app_links/app_links_plugin_c_api.h"
#include "flutter_window.h"
#include "utils.h"

namespace {

constexpr const char* kWin10OnlyPluginDlls[] = {
    "audio_service_win_plugin.dll",
};

bool IsWin10OrGreater() {
  using RtlGetVersionFn = LONG(WINAPI*)(PRTL_OSVERSIONINFOW);
  const auto fn = reinterpret_cast<RtlGetVersionFn>(
      ::GetProcAddress(::GetModuleHandleW(L"ntdll.dll"), "RtlGetVersion"));
  if (!fn) return false;
  RTL_OSVERSIONINFOW info{};
  info.dwOSVersionInfoSize = sizeof(info);
  return fn(&info) == 0 && info.dwMajorVersion >= 10;
}

void __cdecl NoopPluginRegister(void*) {}

bool IsWin10OnlyPluginDll(const char* name) {
  for (const char* dll : kWin10OnlyPluginDlls) {
    if (::_stricmp(name, dll) == 0) return true;
  }
  return false;
}

FARPROC WINAPI Win10DelayLoadNotify(unsigned dliNotify, PDelayLoadInfo pdli) {
  if (dliNotify == dliNotePreLoadLibrary &&
      IsWin10OnlyPluginDll(pdli->szDll) && !IsWin10OrGreater()) {
    return reinterpret_cast<FARPROC>(::GetModuleHandleW(nullptr));
  }
  return nullptr;
}

FARPROC WINAPI Win10DelayLoadFailure(unsigned dliNotify, PDelayLoadInfo pdli) {
  if (!IsWin10OnlyPluginDll(pdli->szDll)) return nullptr;
  if (dliNotify == dliFailLoadLib) {
    return reinterpret_cast<FARPROC>(::GetModuleHandleW(nullptr));
  }
  if (dliNotify == dliFailGetProc) {
    return reinterpret_cast<FARPROC>(&NoopPluginRegister);
  }
  return nullptr;
}


HWND FindRunningInstance(DWORD* out_pid) {
  struct State {
    HWND hwnd;
    DWORD pid;
    wchar_t exe[MAX_PATH];
  } s{};
  if (::GetModuleFileNameW(nullptr, s.exe, MAX_PATH) == 0) return nullptr;
  ::EnumWindows(
      [](HWND hwnd, LPARAM lp) -> BOOL {
        auto* s = reinterpret_cast<State*>(lp);
        wchar_t cls[64];
        if (::GetClassNameW(hwnd, cls, 64) == 0 ||
            ::_wcsicmp(cls, L"FLUTTER_RUNNER_WIN32_WINDOW") != 0) {
          return TRUE;
        }
        DWORD pid = 0;
        ::GetWindowThreadProcessId(hwnd, &pid);
        HANDLE h = ::OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
        if (!h) return TRUE;
        wchar_t exe[MAX_PATH];
        DWORD len = MAX_PATH;
        const BOOL ok = ::QueryFullProcessImageNameW(h, 0, exe, &len);
        ::CloseHandle(h);
        if (ok && ::_wcsicmp(exe, s->exe) == 0) {
          s->hwnd = hwnd;
          s->pid = pid;
          return FALSE;
        }
        return TRUE;
      },
      reinterpret_cast<LPARAM>(&s));
  *out_pid = s.pid;
  return s.hwnd;
}

}  // namespace

extern "C" const PfnDliHook __pfnDliNotifyHook2 = Win10DelayLoadNotify;
extern "C" const PfnDliHook __pfnDliFailureHook2 = Win10DelayLoadFailure;

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  DWORD running_pid = 0;
  HWND running_hwnd = FindRunningInstance(&running_pid);
  if (running_pid != 0) {
    ::AllowSetForegroundWindow(running_pid);
  }
  if (SendAppLinkToInstance()) {
    if (running_hwnd != nullptr) {
      ::PostMessageW(running_hwnd, ActivateWindowMessage(), 0, 0);
    }
    return EXIT_SUCCESS;
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  // https://github.com/flutter/flutter/issues/188635
  // https://github.com/flutter/flutter/issues/191050
  // https://github.com/flutter/flutter/issues/191069
  project.set_impeller_switch(flutter::ImpellerSwitch::Disabled);

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"pilibro", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}