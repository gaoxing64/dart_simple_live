#include "flutter_window.h"

#include <optional>

#include "flutter/generated_plugin_registrant.h"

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
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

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
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    // 绕过 window_manager_plugin 对 WM_DPICHANGED 的 ForceChildRefresh()
    // 副作用（它会追加 SWP_FRAMECHANGED 触发额外重排），由 Win32Window 统一处理。
    if (message == WM_DPICHANGED) {
      return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
    }

    if (message == WM_ENTERSIZEMOVE) {
      forwarded_move_in_drag_ = false;
    }

    // 拖拽期间 WM_MOVING 高频触发，仅转发首次给插件用于派发 onWindowMove，
    // 且忽略 window_manager 插件在 WM_MOVING / WM_EXITSIZEMOVE 返回 false
    // （变成 std::optional<LRESULT>(0) 阻断 DefWindowProc）的问题。
    if (message == WM_MOVING) {
      if (!forwarded_move_in_drag_) {
        forwarded_move_in_drag_ = true;
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
      }
      return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
    }

    if (message == WM_EXITSIZEMOVE) {
      forwarded_move_in_drag_ = false;
      flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                    lparam);
      return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
    }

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
