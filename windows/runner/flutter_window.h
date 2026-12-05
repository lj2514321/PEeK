#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>

#include <memory>
#include <thread>

#include "win32_window.h"

class WindowsMediaSessionBridge;

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  std::shared_ptr<WindowsMediaSessionBridge> windows_media_session_;

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      input_trace_channel_;
  HWND child_hwnd_ = nullptr;
  bool native_input_trace_enabled_ = false;
  HANDLE main_thread_handle_ = nullptr;
  std::thread watchdog_thread_;
  bool heartbeat_timer_active_ = false;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
