#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <flutter/encodable_value.h>

#include <memory>

#include "win32_window.h"

// Cross-process notification sent by a second launcher. WM_APP is safe to
// post between processes and carries no payload: the primary instance owns
// both the window state and the remembered preference.
constexpr UINT kSalpDuplicateLaunchMessage = WM_APP + 0x51;

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  // When |start_hidden| is true the window is not shown after the first frame;
  // Dart creates the tray and owns the explicit show action.
  explicit FlutterWindow(const flutter::DartProject& project,
                         bool start_hidden = false);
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
  const bool start_hidden_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> lock_channel_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      duplicate_launch_channel_;
  bool duplicate_launch_pending_ = false;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
