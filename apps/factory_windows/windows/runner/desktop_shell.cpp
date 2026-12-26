#include "desktop_shell.h"

#include <string>
#include <variant>
#include "resource.h"

namespace {
using Value = flutter::EncodableValue;
constexpr UINT kTray = WM_APP + 410;
constexpr int kRestore = 1;
constexpr int kHide = 2;
constexpr int kQuit = 3;
constexpr wchar_t kPreferences[] = L"Software\\JonasErmert\\SoftwareFactory";
constexpr wchar_t kRun[] = L"Software\\Microsoft\\Windows\\CurrentVersion\\Run";
constexpr wchar_t kStartupName[] = L"JonasErmert.SoftwareFactory";

std::wstring StartupCommand() {
  wchar_t file[260]{};
  const DWORD length = GetModuleFileNameW(nullptr, file, 260);
  if (!length || length > 257) return {};
  return std::wstring(L"\"") + file + L"\"";
}

bool StartupEnabled() {
  wchar_t value[260]{};
  DWORD size = sizeof(value);
  return RegGetValueW(HKEY_CURRENT_USER, kRun, kStartupName, RRF_RT_REG_SZ,
                      nullptr, value, &size) == ERROR_SUCCESS &&
         value[0] != 0 && StartupCommand() == value;
}

bool SetStartup(bool enabled) {
  if (!enabled) {
    return StartupEnabled() &&
           RegDeleteKeyValueW(HKEY_CURRENT_USER, kRun, kStartupName) == ERROR_SUCCESS;
  }
  const auto command = StartupCommand();
  if (command.empty()) return false;
  const auto bytes = static_cast<DWORD>((command.size() + 1) * sizeof(wchar_t));
  return RegSetKeyValueW(HKEY_CURRENT_USER, kRun, kStartupName, REG_SZ,
                         command.c_str(), bytes) == ERROR_SUCCESS;
}
}  // namespace

void DesktopShell::Attach(HWND hwnd, flutter::BinaryMessenger* messenger) {
  hwnd_ = hwnd;
  taskbar_created_ = RegisterWindowMessageW(L"TaskbarCreated");
  DWORD preference = 0;
  DWORD size = sizeof(preference);
  minimize_to_tray_ =
      RegGetValueW(HKEY_CURRENT_USER, kPreferences, L"MinimizeToTray",
                   RRF_RT_REG_DWORD, nullptr, &preference, &size) == ERROR_SUCCESS &&
      preference == 1;
  AddIcon();
  channel_ = std::make_unique<flutter::MethodChannel<Value>>(
      messenger, "softwarefactory/window", &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<Value>& call,
             std::unique_ptr<flutter::MethodResult<Value>> result) {
        const auto& method = call.method_name();
        if (method == "state") {
          result->Success(State());
          return;
        }
        if (method == "hide") {
          if (!registered_) {
            result->Error("tray_unavailable", "Tray unavailable");
            return;
          }
          ShowWindow(hwnd_, SW_HIDE);
        } else {
          const auto* arg = call.arguments();
          const auto* enabled = arg ? std::get_if<bool>(arg) : nullptr;
          if (!enabled || !SetOption(method, *enabled)) {
            result->Error("option_failed", "Window option rejected");
            return;
          }
        }
        result->Success(State());
      });
}

void DesktopShell::Detach() {
  if (channel_) channel_->SetMethodCallHandler(nullptr);
  channel_.reset();
  if (registered_) Shell_NotifyIconW(NIM_DELETE, &icon_);
  registered_ = false;
  hwnd_ = nullptr;
}

void DesktopShell::AddIcon() {
  icon_.cbSize = sizeof(icon_);
  icon_.hWnd = hwnd_;
  icon_.uID = 1;
  icon_.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP | NIF_SHOWTIP;
  icon_.uCallbackMessage = kTray;
  icon_.hIcon = LoadIconW(GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON));
  wcscpy_s(icon_.szTip, L"Software Factory");
  registered_ = icon_.hIcon && Shell_NotifyIconW(NIM_ADD, &icon_);
  if (registered_) {
    icon_.uVersion = NOTIFYICON_VERSION_4;
    Shell_NotifyIconW(NIM_SETVERSION, &icon_);
  }
}

void DesktopShell::Restore() {
  ShowWindow(hwnd_, IsIconic(hwnd_) ? SW_RESTORE : SW_SHOW);
  SetForegroundWindow(hwnd_);
}

void DesktopShell::ShowMenu() {
  POINT cursor{};
  GetCursorPos(&cursor);
  HMENU menu = CreatePopupMenu();
  if (!menu) return;
  AppendMenuW(menu, MF_STRING, kRestore, L"Software Factory anzeigen");
  if (IsWindowVisible(hwnd_)) AppendMenuW(menu, MF_STRING, kHide, L"Ausblenden");
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING, kQuit, L"Beenden");
  SetForegroundWindow(hwnd_);
  const int selected = TrackPopupMenu(menu, TPM_RETURNCMD | TPM_RIGHTBUTTON,
                                      cursor.x, cursor.y, 0, hwnd_, nullptr);
  DestroyMenu(menu);
  PostMessageW(hwnd_, WM_NULL, 0, 0);
  if (selected == kRestore) Restore();
  if (selected == kHide) ShowWindow(hwnd_, SW_HIDE);
  if (selected == kQuit) PostMessageW(hwnd_, WM_CLOSE, 0, 0);
}

Value DesktopShell::State() const {
  const bool pinned = (GetWindowLongPtrW(hwnd_, GWL_EXSTYLE) & WS_EX_TOPMOST) != 0;
  return Value(flutter::EncodableMap{
      {Value("tray"), Value(registered_)},
      {Value("minimize"), Value(minimize_to_tray_)},
      {Value("pinned"), Value(pinned)},
      {Value("startup"), Value(StartupEnabled())}});
}

bool DesktopShell::SetOption(const std::string& name, bool enabled) {
  if (name == "startup") return SetStartup(enabled);
  if (name == "pinned") {
    return SetWindowPos(hwnd_, enabled ? HWND_TOPMOST : HWND_NOTOPMOST,
                        0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE) != FALSE;
  }
  if (name == "minimize" && (!enabled || registered_)) {
    const DWORD value = enabled ? 1 : 0;
    if (RegSetKeyValueW(HKEY_CURRENT_USER, kPreferences, L"MinimizeToTray",
                        REG_DWORD, &value, sizeof(value)) != ERROR_SUCCESS) return false;
    minimize_to_tray_ = enabled;
    return true;
  }
  return false;
}

std::optional<LRESULT> DesktopShell::Handle(UINT message, WPARAM wparam, LPARAM lparam) {
  if (!hwnd_) return std::nullopt;
  if (taskbar_created_ && message == taskbar_created_) {
    AddIcon();
    if (!registered_ && !IsWindowVisible(hwnd_)) Restore();
    return 0;
  }
  if (message == WM_SYSCOMMAND && (wparam & 0xFFF0) == SC_MINIMIZE &&
      registered_ && minimize_to_tray_) {
    ShowWindow(hwnd_, SW_HIDE);
    return 0;
  }
  if (message == kTray) {
    switch (LOWORD(lparam)) {
      case NIN_SELECT:
      case NIN_KEYSELECT:
      case WM_LBUTTONUP:
        Restore();
        break;
      case WM_CONTEXTMENU:
      case WM_RBUTTONUP:
        ShowMenu();
        break;
    }
    return 0;
  }
  return std::nullopt;
}
