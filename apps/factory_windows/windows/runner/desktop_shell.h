#ifndef RUNNER_DESKTOP_SHELL_H_
#define RUNNER_DESKTOP_SHELL_H_

#include <windows.h>
#include <shellapi.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <memory>
#include <optional>

// All operations are dispatched on the runner's UI thread.
class DesktopShell {
 public:
  void Attach(HWND hwnd, flutter::BinaryMessenger* messenger);
  void Detach();
  std::optional<LRESULT> Handle(UINT message, WPARAM wparam, LPARAM lparam);
 private:
  void AddIcon();
  void Restore();
  void ShowMenu();
  bool SetOption(const std::string& name, bool enabled);
  flutter::EncodableValue State() const;
  HWND hwnd_ = nullptr;
  NOTIFYICONDATAW icon_{};
  UINT taskbar_created_ = 0;
  bool registered_ = false;
  bool minimize_to_tray_ = false;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
};

#endif
