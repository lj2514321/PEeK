#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <exception>

#include "utils.h"

namespace {

void WriteNativeCrashRecord(const char* reason,
                            const EXCEPTION_RECORD* record) {
  wchar_t local_app_data[MAX_PATH] = {};
  const DWORD env_len = ::GetEnvironmentVariableW(
      L"LOCALAPPDATA", local_app_data, MAX_PATH);
  if (env_len == 0 || env_len >= MAX_PATH - 48) {
    return;
  }

  wchar_t app_dir[MAX_PATH] = {};
  ::swprintf_s(app_dir, MAX_PATH, L"%ls\\PEeK", local_app_data);
  ::CreateDirectoryW(app_dir, nullptr);

  wchar_t logs_dir[MAX_PATH] = {};
  ::swprintf_s(logs_dir, MAX_PATH, L"%ls\\logs", app_dir);
  ::CreateDirectoryW(logs_dir, nullptr);

  wchar_t log_path[MAX_PATH] = {};
  ::swprintf_s(log_path, MAX_PATH, L"%ls\\crash_diagnostics.log", logs_dir);

  HANDLE file = ::CreateFileW(
      log_path, FILE_APPEND_DATA, FILE_SHARE_READ | FILE_SHARE_WRITE, nullptr,
      OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
  if (file == INVALID_HANDLE_VALUE) {
    return;
  }

  SYSTEMTIME st = {};
  ::GetLocalTime(&st);
  const DWORD pid = ::GetCurrentProcessId();
  const unsigned long code =
      record != nullptr ? static_cast<unsigned long>(record->ExceptionCode) : 0UL;
  const unsigned long flags =
      record != nullptr ? static_cast<unsigned long>(record->ExceptionFlags) : 0UL;
  const void* addr = record != nullptr ? record->ExceptionAddress : nullptr;

  char module_utf8[MAX_PATH] = "unknown";
  unsigned long long rva = 0;
  if (addr != nullptr) {
    HMODULE mod = nullptr;
    if (::GetModuleHandleExW(
            GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS |
                GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
            static_cast<LPCWSTR>(addr), &mod) &&
        mod != nullptr) {
      wchar_t mod_wide[MAX_PATH] = {};
      const DWORD mod_len = ::GetModuleFileNameW(mod, mod_wide, MAX_PATH);
      if (mod_len > 0 && mod_len < MAX_PATH) {
        const wchar_t* base_name = ::wcsrchr(mod_wide, L'\\');
        const wchar_t* name_ptr = base_name != nullptr ? base_name + 1 : mod_wide;
        ::WideCharToMultiByte(CP_UTF8, 0, name_ptr, -1, module_utf8,
                              MAX_PATH, nullptr, nullptr);
      }
      rva = static_cast<unsigned long long>(
          reinterpret_cast<const char*>(addr) -
          reinterpret_cast<const char*>(mod));
    }
  }

  char line[1024] = {};
  const int len = ::_snprintf_s(
      line, sizeof(line), _TRUNCATE,
      "%04u-%02u-%02uT%02u:%02u:%02u.%03u pid=%lu reason=%s "
      "code=0x%08lX flags=0x%08lX addr=%p module=%s rva=0x%llX\r\n",
      st.wYear, st.wMonth, st.wDay, st.wHour, st.wMinute, st.wSecond,
      st.wMilliseconds, static_cast<unsigned long>(pid),
      reason != nullptr ? reason : "unknown", code, flags, addr, module_utf8,
      rva);
  if (len > 0) {
    DWORD written = 0;
    ::WriteFile(file, line, static_cast<DWORD>(len), &written, nullptr);
  }
  ::CloseHandle(file);
}

LONG WINAPI NativeUnhandledExceptionFilter(EXCEPTION_POINTERS* info) {
  WriteNativeCrashRecord(
      "SEH", info != nullptr ? info->ExceptionRecord : nullptr);
  return EXCEPTION_CONTINUE_SEARCH;
}

[[noreturn]] void NativeTerminateHandler() {
  WriteNativeCrashRecord("std::terminate", nullptr);
  std::abort();
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  ::SetUnhandledExceptionFilter(NativeUnhandledExceptionFilter);
  std::set_terminate(NativeTerminateHandler);

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"\u653E\u6620\u53F0", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0) > 0) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);

    // Win32 GetMessage dispatches posted messages (such as Flutter
    // TaskRunnerWindow PostMessageW traffic) ahead of QS_INPUT hardware input.
    // Drain a bounded burst of queued mouse/key/pointer input after each
    // dispatch so posted task floods cannot starve clicks or wheel scrolling.
    constexpr int kInputBurstBudget = 16;
    bool quit_requested = false;
    for (int i = 0; i < kInputBurstBudget; ++i) {
      ::MSG input_msg;
      if (::PeekMessage(&input_msg, nullptr, WM_MOUSEFIRST, WM_MOUSELAST,
                        PM_REMOVE) ||
          ::PeekMessage(&input_msg, nullptr, WM_KEYFIRST, WM_KEYLAST,
                        PM_REMOVE) ||
          ::PeekMessage(&input_msg, nullptr, 0x0245, 0x024F, PM_REMOVE)) {
        if (input_msg.message == WM_QUIT) {
          ::PostQuitMessage(static_cast<int>(input_msg.wParam));
          quit_requested = true;
          break;
        }
        ::TranslateMessage(&input_msg);
        ::DispatchMessage(&input_msg);
      } else {
        break;
      }
    }
    if (quit_requested) {
      break;
    }
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
