#include "flutter_window.h"

#include <commctrl.h>
#include <dwmapi.h>
#include <windowsx.h>
#include <dbghelp.h>
#include <atomic>
#include <chrono>
#include <cstdio>
#include <string>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <map>
#include <memory>
#include <optional>
#include <vector>

#include "flutter/generated_plugin_registrant.h"
#include "desktop_multi_window/desktop_multi_window_plugin.h"
#include "windows_media_session.h"

namespace {

static std::map<HWND, std::shared_ptr<WindowsMediaSessionBridge>> g_subwindow_media_sessions;
static std::map<HWND, std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>> g_subwindow_channels;

static std::atomic<bool> g_native_input_trace_enabled{false};
static HWND g_main_root_hwnd = nullptr;
static HWND g_main_child_hwnd = nullptr;
static bool g_child_input_trace_subclassed = false;
static constexpr ULONGLONG kMaxNativeInputTraceBytes = 512ULL * 1024ULL;
static constexpr UINT_PTR kChildInputTraceSubclassId = 2;
static constexpr UINT_PTR kPlatformHeartbeatTimerId = 0x504B;
static std::atomic<ULONGLONG> g_last_platform_heartbeat_ms{0};
static std::atomic<bool> g_watchdog_stop{false};

const char* NativeInputMsgName(UINT uMsg, bool* has_coords) {
  *has_coords = false;
  switch (uMsg) {
    case WM_LBUTTONDOWN:
      *has_coords = true;
      return "WM_LBUTTONDOWN";
    case WM_LBUTTONUP:
      *has_coords = true;
      return "WM_LBUTTONUP";
    case WM_RBUTTONDOWN:
      *has_coords = true;
      return "WM_RBUTTONDOWN";
    case WM_MOUSEWHEEL:
      *has_coords = true;
      return "WM_MOUSEWHEEL";
    case WM_MOUSEHWHEEL:
      *has_coords = true;
      return "WM_MOUSEHWHEEL";
    case WM_POINTERDOWN:
      *has_coords = true;
      return "WM_POINTERDOWN";
    case WM_POINTERUP:
      *has_coords = true;
      return "WM_POINTERUP";
    case WM_CAPTURECHANGED:
      return "WM_CAPTURECHANGED";
    case WM_CANCELMODE:
      return "WM_CANCELMODE";
    case WM_KILLFOCUS:
      return "WM_KILLFOCUS";
    case WM_SETFOCUS:
      return "WM_SETFOCUS";
    case WM_ACTIVATE:
      return "WM_ACTIVATE";
    case WM_ENTERSIZEMOVE:
      return "WM_ENTERSIZEMOVE";
    case WM_EXITSIZEMOVE:
      return "WM_EXITSIZEMOVE";
    default:
      return nullptr;
  }
}

void WriteNativeInputTraceLine(const char* line, DWORD len) {
  if (line == nullptr || len == 0) {
    return;
  }

  wchar_t local_app_data[MAX_PATH] = {};
  const DWORD env_len = ::GetEnvironmentVariableW(
      L"LOCALAPPDATA", local_app_data, MAX_PATH);
  if (env_len == 0 || env_len >= MAX_PATH - 64) {
    return;
  }

  wchar_t app_dir[MAX_PATH] = {};
  ::swprintf_s(app_dir, MAX_PATH, L"%ls\\PEeK", local_app_data);
  ::CreateDirectoryW(app_dir, nullptr);

  wchar_t logs_dir[MAX_PATH] = {};
  ::swprintf_s(logs_dir, MAX_PATH, L"%ls\\logs", app_dir);
  ::CreateDirectoryW(logs_dir, nullptr);

  wchar_t log_path[MAX_PATH] = {};
  ::swprintf_s(log_path, MAX_PATH, L"%ls\\native_input_trace.log", logs_dir);

  WIN32_FILE_ATTRIBUTE_DATA file_attr = {};
  if (::GetFileAttributesExW(log_path, GetFileExInfoStandard, &file_attr)) {
    ULARGE_INTEGER size = {};
    size.LowPart = file_attr.nFileSizeLow;
    size.HighPart = file_attr.nFileSizeHigh;
    if (size.QuadPart >= kMaxNativeInputTraceBytes) {
      wchar_t prev_path[MAX_PATH] = {};
      ::swprintf_s(prev_path, MAX_PATH, L"%ls\\native_input_trace.previous.log",
                   logs_dir);
      ::MoveFileExW(log_path, prev_path, MOVEFILE_REPLACE_EXISTING);
    }
  }

  HANDLE file = ::CreateFileW(
      log_path, FILE_APPEND_DATA, FILE_SHARE_READ | FILE_SHARE_WRITE, nullptr,
      OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
  if (file == INVALID_HANDLE_VALUE) {
    return;
  }

  DWORD written = 0;
  ::WriteFile(file, line, len, &written, nullptr);
  ::CloseHandle(file);
}

void AppendNativeInputTrace(const char* target, UINT uMsg, WPARAM wParam,
                            LPARAM lParam) {
  if (!g_native_input_trace_enabled.load(std::memory_order_relaxed)) {
    return;
  }
  bool has_coords = false;
  const char* msg_name = NativeInputMsgName(uMsg, &has_coords);
  if (msg_name == nullptr) {
    return;
  }

  SYSTEMTIME st = {};
  ::GetSystemTime(&st);
  const bool fg_self =
      (g_main_root_hwnd != nullptr && ::GetForegroundWindow() == g_main_root_hwnd);
  const bool has_capture = (::GetCapture() != nullptr);

  char line[512] = {};
  int len = 0;
  if (has_coords) {
    const int x = GET_X_LPARAM(lParam);
    const int y = GET_Y_LPARAM(lParam);
    len = ::_snprintf_s(
        line, sizeof(line), _TRUNCATE,
        "{\"timestamp\":\"%04u-%02u-%02uT%02u:%02u:%02u.%03uZ\","
        "\"target\":\"%s\",\"msg\":\"%s\",\"x\":%d,\"y\":%d,"
        "\"wparam\":\"0x%llx\",\"foregroundIsSelf\":%s,\"hasCapture\":%s}\n",
        st.wYear, st.wMonth, st.wDay, st.wHour, st.wMinute, st.wSecond,
        st.wMilliseconds, target, msg_name, x, y,
        static_cast<unsigned long long>(wParam), fg_self ? "true" : "false",
        has_capture ? "true" : "false");
  } else {
    len = ::_snprintf_s(
        line, sizeof(line), _TRUNCATE,
        "{\"timestamp\":\"%04u-%02u-%02uT%02u:%02u:%02u.%03uZ\","
        "\"target\":\"%s\",\"msg\":\"%s\","
        "\"wparam\":\"0x%llx\",\"foregroundIsSelf\":%s,\"hasCapture\":%s}\n",
        st.wYear, st.wMonth, st.wDay, st.wHour, st.wMinute, st.wSecond,
        st.wMilliseconds, target, msg_name,
        static_cast<unsigned long long>(wParam), fg_self ? "true" : "false",
        has_capture ? "true" : "false");
  }
  if (len > 0) {
    WriteNativeInputTraceLine(line, static_cast<DWORD>(len));
  }
}

std::string FormatAddressFrame(HANDLE proc, DWORD64 addr) {
  char module_utf8[MAX_PATH] = "unknown";
  unsigned long long rva = addr;
  HMODULE mod = nullptr;
  const void* ptr = reinterpret_cast<const void*>(static_cast<uintptr_t>(addr));
  if (ptr != nullptr &&
      ::GetModuleHandleExW(
          GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS |
              GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
          static_cast<LPCWSTR>(ptr), &mod) &&
      mod != nullptr) {
    wchar_t mod_wide[MAX_PATH] = {};
    const DWORD mod_len = ::GetModuleFileNameW(mod, mod_wide, MAX_PATH);
    if (mod_len > 0 && mod_len < MAX_PATH) {
      const wchar_t* base_name = ::wcsrchr(mod_wide, L'\\');
      const wchar_t* name_ptr = base_name != nullptr ? base_name + 1 : mod_wide;
      ::WideCharToMultiByte(CP_UTF8, 0, name_ptr, -1, module_utf8, MAX_PATH,
                            nullptr, nullptr);
    }
    rva = static_cast<unsigned long long>(
        reinterpret_cast<const char*>(ptr) -
        reinterpret_cast<const char*>(mod));
  }

  alignas(SYMBOL_INFO) char sym_buf[sizeof(SYMBOL_INFO) + 256] = {};
  auto* sym = reinterpret_cast<SYMBOL_INFO*>(sym_buf);
  sym->SizeOfStruct = sizeof(SYMBOL_INFO);
  sym->MaxNameLen = 255;
  DWORD64 displacement = 0;
  char frame_buf[512] = {};
  if (::SymFromAddr(proc, addr, &displacement, sym) && sym->NameLen > 0) {
    for (ULONG i = 0; i < sym->NameLen && sym->Name[i] != '\0'; ++i) {
      if (sym->Name[i] == '"' || sym->Name[i] == '\\') {
        sym->Name[i] = '_';
      }
    }
    ::_snprintf_s(frame_buf, sizeof(frame_buf), _TRUNCATE, "%s!%s+0x%llx",
                  module_utf8, sym->Name,
                  static_cast<unsigned long long>(displacement));
  } else {
    ::_snprintf_s(frame_buf, sizeof(frame_buf), _TRUNCATE, "%s+0x%llx",
                  module_utf8, rva);
  }
  return std::string(frame_buf);
}

void PlatformThreadWatchdogLoop(HANDLE main_thread) {
  if (main_thread == nullptr) {
    return;
  }
  const HANDLE proc = ::GetCurrentProcess();
  ::SymSetOptions(SYMOPT_UNDNAME | SYMOPT_DEFERRED_LOADS);
  const BOOL sym_ready = ::SymInitialize(proc, nullptr, TRUE);

  bool in_stall = false;
  int samples_taken = 0;
  ULONGLONG max_lag = 0;

  while (!g_watchdog_stop.load(std::memory_order_relaxed)) {
    std::this_thread::sleep_for(std::chrono::milliseconds(35));
    if (g_watchdog_stop.load(std::memory_order_relaxed) ||
        !g_native_input_trace_enabled.load(std::memory_order_relaxed)) {
      continue;
    }

    const ULONGLONG now = ::GetTickCount64();
    const ULONGLONG last =
        g_last_platform_heartbeat_ms.load(std::memory_order_relaxed);
    const ULONGLONG lag = now > last ? now - last : 0;

    if (lag >= 140) {
      in_stall = true;
      if (lag > max_lag) {
        max_lag = lag;
      }

      const bool should_sample =
          (samples_taken == 0) ||
          (samples_taken == 1 && lag >= 420) ||
          (samples_taken == 2 && lag >= 720);
      if (should_sample) {
        DWORD64 addrs[14] = {};
        int frame_count = 0;
#if defined(_M_AMD64) || defined(__x86_64__)
        if (::SuspendThread(main_thread) != static_cast<DWORD>(-1)) {
          CONTEXT ctx = {};
          ctx.ContextFlags = CONTEXT_CONTROL | CONTEXT_INTEGER;
          if (::GetThreadContext(main_thread, &ctx)) {
            STACKFRAME64 frame = {};
            frame.AddrPC.Offset = ctx.Rip;
            frame.AddrPC.Mode = AddrModeFlat;
            frame.AddrFrame.Offset = ctx.Rbp;
            frame.AddrFrame.Mode = AddrModeFlat;
            frame.AddrStack.Offset = ctx.Rsp;
            frame.AddrStack.Mode = AddrModeFlat;
            for (int i = 0; i < 14; ++i) {
              if (!::StackWalk64(IMAGE_FILE_MACHINE_AMD64, proc, main_thread,
                                 &frame, &ctx, nullptr,
                                 ::SymFunctionTableAccess64,
                                 ::SymGetModuleBase64, nullptr)) {
                break;
              }
              if (frame.AddrPC.Offset == 0) {
                break;
              }
              addrs[frame_count++] = frame.AddrPC.Offset;
            }
          }
          ::ResumeThread(main_thread);
        }
#endif
        SYSTEMTIME st = {};
        ::GetSystemTime(&st);
        char header[256] = {};
        ::_snprintf_s(
            header, sizeof(header), _TRUNCATE,
            "{\"timestamp\":\"%04u-%02u-%02uT%02u:%02u:%02u.%03uZ\","
            "\"target\":\"watchdog\",\"msg\":\"PLATFORM_THREAD_STALL\","
            "\"lagMs\":%llu,\"sample\":%d,\"frames\":[",
            st.wYear, st.wMonth, st.wDay, st.wHour, st.wMinute, st.wSecond,
            st.wMilliseconds, static_cast<unsigned long long>(lag),
            samples_taken);
        std::string json(header);
        for (int i = 0; i < frame_count; ++i) {
          if (i > 0) {
            json.push_back(',');
          }
          json.push_back('"');
          json += FormatAddressFrame(proc, addrs[i]);
          json.push_back('"');
        }
        json += "]}\n";
        WriteNativeInputTraceLine(json.c_str(), static_cast<DWORD>(json.size()));
        ++samples_taken;
      }
    } else if (in_stall && lag < 60) {
      SYSTEMTIME st = {};
      ::GetSystemTime(&st);
      char line[256] = {};
      const int len = ::_snprintf_s(
          line, sizeof(line), _TRUNCATE,
          "{\"timestamp\":\"%04u-%02u-%02uT%02u:%02u:%02u.%03uZ\","
          "\"target\":\"watchdog\",\"msg\":\"PLATFORM_THREAD_RECOVERED\","
          "\"maxLagMs\":%llu}\n",
          st.wYear, st.wMonth, st.wDay, st.wHour, st.wMinute, st.wSecond,
          st.wMilliseconds, static_cast<unsigned long long>(max_lag));
      if (len > 0) {
        WriteNativeInputTraceLine(line, static_cast<DWORD>(len));
      }
      in_stall = false;
      samples_taken = 0;
      max_lag = 0;
    }
  }

  if (sym_ready) {
    ::SymCleanup(proc);
  }
}

static LRESULT CALLBACK ChildInputTraceSubclassProc(
    HWND hwnd, UINT uMsg, WPARAM wParam, LPARAM lParam,
    UINT_PTR uIdSubclass, DWORD_PTR /*dwRefData*/) {
  AppendNativeInputTrace("child", uMsg, wParam, lParam);
  if (uMsg == WM_NCDESTROY) {
    ::RemoveWindowSubclass(hwnd, ChildInputTraceSubclassProc, uIdSubclass);
    g_child_input_trace_subclassed = false;
    g_main_child_hwnd = nullptr;
  }
  return ::DefSubclassProc(hwnd, uMsg, wParam, lParam);
}

static void EnforceFramelessTransparentDwm(HWND hwnd) {
  if (!hwnd) {
    return;
  }
  constexpr DWORD kDwmCornerPreferenceDoNotRound = 1;
  constexpr DWORD kDwmwaWindowCornerPreference = 33;
  constexpr DWORD kDwmwaBorderColor = 34;
  constexpr DWORD kDwmwaCaptionColor = 35;
  constexpr DWORD kDwmwaSystemBackdropType = 38;
  constexpr DWORD kDwmsbtNone = 1;
  constexpr COLORREF kDwmwaColorNone = 0xFFFFFFFE;
  constexpr DWORD kDwmwaUseImmersiveDarkMode = 20;

  DwmSetWindowAttribute(hwnd, kDwmwaWindowCornerPreference,
                        &kDwmCornerPreferenceDoNotRound,
                        sizeof(kDwmCornerPreferenceDoNotRound));
  const COLORREF color_none = kDwmwaColorNone;
  DwmSetWindowAttribute(hwnd, kDwmwaBorderColor, &color_none,
                        sizeof(color_none));
  DwmSetWindowAttribute(hwnd, kDwmwaCaptionColor, &color_none,
                        sizeof(color_none));
  const DWORD backdrop_none = kDwmsbtNone;
  DwmSetWindowAttribute(hwnd, kDwmwaSystemBackdropType, &backdrop_none,
                        sizeof(backdrop_none));
  BOOL enable_dark_mode = TRUE;
  DwmSetWindowAttribute(hwnd, kDwmwaUseImmersiveDarkMode,
                        &enable_dark_mode, sizeof(enable_dark_mode));
  SetWindowRgn(hwnd, nullptr, FALSE);
  const MARGINS margins = {0, 0, 0, 0};
  DwmExtendFrameIntoClientArea(hwnd, &margins);
}

static LRESULT CALLBACK SubwindowMediaSessionSubclassProc(
    HWND hwnd, UINT uMsg, WPARAM wParam, LPARAM lParam,
    UINT_PTR uIdSubclass, DWORD_PTR /*dwRefData*/) {
  if (uMsg == WM_SHOWWINDOW) {
    EnforceFramelessTransparentDwm(hwnd);
  }
  std::shared_ptr<WindowsMediaSessionBridge> bridge;
  if (const auto it = g_subwindow_media_sessions.find(hwnd);
      it != g_subwindow_media_sessions.end()) {
    bridge = it->second;
  }
  if (bridge && bridge->HandleWindowMessage(uMsg, wParam, lParam)) {
    return 0;
  }
  if (uMsg == WM_NCDESTROY) {
    RemoveWindowSubclass(hwnd, SubwindowMediaSessionSubclassProc, uIdSubclass);
    g_subwindow_media_sessions.erase(hwnd);
    if (const auto ch_it = g_subwindow_channels.find(hwnd);
        ch_it != g_subwindow_channels.end()) {
      ch_it->second->SetMethodCallHandler(nullptr);
      g_subwindow_channels.erase(ch_it);
    }
  }
  return DefSubclassProc(hwnd, uMsg, wParam, lParam);
}

}  // namespace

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
  DesktopMultiWindowSetWindowCreatedCallback([](void* controller) {
    auto* flutter_view_controller =
        reinterpret_cast<flutter::FlutterViewController*>(controller);
    auto* registry = flutter_view_controller->engine();
    RegisterPlugins(registry);

    if (flutter_view_controller->view() != nullptr) {
      HWND child_native = flutter_view_controller->view()->GetNativeWindow();
      HWND root_hwnd = ::GetAncestor(child_native, GA_ROOT);
      if (root_hwnd != nullptr) {
        EnforceFramelessTransparentDwm(root_hwnd);

        auto subwindow_channel = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
            registry->messenger(), "peek/subwindow",
            &flutter::StandardMethodCodec::GetInstance());
        subwindow_channel->SetMethodCallHandler([root_hwnd](const auto& call, auto result) {
          if (call.method_name() == "destroyWindow") {
            ::PostMessage(root_hwnd, WM_CLOSE, 0, 0);
            result->Success();
          } else {
            result->NotImplemented();
          }
        });
        g_subwindow_channels[root_hwnd] = std::move(subwindow_channel);

        auto subwindow_session = WindowsMediaSessionBridge::Create(
            registry->messenger(), root_hwnd);
        g_subwindow_media_sessions[root_hwnd] = std::move(subwindow_session);
        SetWindowSubclass(root_hwnd, SubwindowMediaSessionSubclassProc, 1, 0);
      }
    }
  });
  windows_media_session_ = WindowsMediaSessionBridge::Create(
      flutter_controller_->engine()->messenger(), GetHandle());
  child_hwnd_ = flutter_controller_->view()->GetNativeWindow();
  g_main_root_hwnd = GetHandle();
  g_main_child_hwnd = child_hwnd_;
  ::DuplicateHandle(
      ::GetCurrentProcess(), ::GetCurrentThread(), ::GetCurrentProcess(),
      &main_thread_handle_,
      THREAD_SUSPEND_RESUME | THREAD_GET_CONTEXT | THREAD_QUERY_INFORMATION,
      FALSE, 0);

  input_trace_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "peek/input_trace",
          &flutter::StandardMethodCodec::GetInstance());
  input_trace_channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) {
        if (call.method_name() == "setEnabled") {
          const auto* enabled = std::get_if<bool>(call.arguments());
          const bool next_enabled = enabled != nullptr && *enabled;
          native_input_trace_enabled_ = next_enabled;
          g_native_input_trace_enabled.store(next_enabled,
                                             std::memory_order_relaxed);
          if (next_enabled) {
            if (!g_child_input_trace_subclassed && child_hwnd_ != nullptr) {
              if (::SetWindowSubclass(child_hwnd_, ChildInputTraceSubclassProc,
                                      kChildInputTraceSubclassId, 0)) {
                g_child_input_trace_subclassed = true;
              }
            }
            g_last_platform_heartbeat_ms.store(::GetTickCount64(),
                                               std::memory_order_relaxed);
            if (!heartbeat_timer_active_ && GetHandle() != nullptr) {
              if (::SetTimer(GetHandle(), kPlatformHeartbeatTimerId, 25,
                             nullptr) != 0) {
                heartbeat_timer_active_ = true;
              }
            }
            if (!watchdog_thread_.joinable() &&
                main_thread_handle_ != nullptr) {
              g_watchdog_stop.store(false, std::memory_order_relaxed);
              watchdog_thread_ = std::thread(PlatformThreadWatchdogLoop,
                                             main_thread_handle_);
            }
          }
          result->Success();
        } else {
          result->NotImplemented();
        }
      });

  SetChildContent(child_hwnd_);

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
  native_input_trace_enabled_ = false;
  g_native_input_trace_enabled.store(false, std::memory_order_relaxed);
  g_watchdog_stop.store(true, std::memory_order_relaxed);
  if (heartbeat_timer_active_ && GetHandle() != nullptr) {
    ::KillTimer(GetHandle(), kPlatformHeartbeatTimerId);
    heartbeat_timer_active_ = false;
  }
  if (watchdog_thread_.joinable()) {
    watchdog_thread_.join();
  }
  if (main_thread_handle_ != nullptr) {
    ::CloseHandle(main_thread_handle_);
    main_thread_handle_ = nullptr;
  }
  if (g_child_input_trace_subclassed && child_hwnd_ != nullptr) {
    ::RemoveWindowSubclass(child_hwnd_, ChildInputTraceSubclassProc,
                           kChildInputTraceSubclassId);
    g_child_input_trace_subclassed = false;
  }
  child_hwnd_ = nullptr;
  g_main_child_hwnd = nullptr;
  g_main_root_hwnd = nullptr;
  if (input_trace_channel_) {
    input_trace_channel_->SetMethodCallHandler(nullptr);
    input_trace_channel_.reset();
  }
  windows_media_session_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (message == WM_TIMER && wparam == kPlatformHeartbeatTimerId) {
    g_last_platform_heartbeat_ms.store(::GetTickCount64(),
                                       std::memory_order_relaxed);
    return 0;
  }

  AppendNativeInputTrace("root", message, wparam, lparam);

  if (windows_media_session_ &&
      windows_media_session_->HandleWindowMessage(message, wparam, lparam)) {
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
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
