#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <memory>
#include <string>

#include "win32_window.h"

#include <shellapi.h>

// Compass Pro penceresi: Flutter görünümü + ofis ağı için sistem tepsisi ve güç bildirimleri.
class FlutterWindow : public Win32Window {
 public:
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  void Bildir(const char* olay);
  void TepsiKur();
  void TepsiKaldir();
  void Goster(HWND hwnd);
  void KlavyeyiAl();
  void TepsiMenusu(HWND hwnd);

  flutter::DartProject project_;
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> kanal_;
  NOTIFYICONDATAW nid_{};
  bool tepsi_ = false;
  std::wstring ac_ = L"Open";
  std::wstring cikis_ = L"Exit";
  std::wstring ipucu_ = L"Compass Pro by Raina Kara";
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
