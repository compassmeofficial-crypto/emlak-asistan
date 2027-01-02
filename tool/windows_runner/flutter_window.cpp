#include "flutter_window.h"

#include <flutter/standard_method_codec.h>

#include <optional>

#include "flutter/generated_plugin_registrant.h"
#include "resource.h"

#pragma comment(lib, "shell32.lib")

namespace {

constexpr UINT kTepsiMesaji = WM_APP + 7;
constexpr UINT kMenuAc = 1001;
constexpr UINT kMenuCikis = 1002;

std::wstring Genis(const std::string& s) {
  if (s.empty()) return std::wstring();
  int n = MultiByteToWideChar(CP_UTF8, 0, s.c_str(), static_cast<int>(s.size()), nullptr, 0);
  std::wstring w(n, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, s.c_str(), static_cast<int>(s.size()), &w[0], n);
  return w;
}

std::wstring Arguman(const flutter::EncodableMap* m, const char* anahtar, const std::wstring& varsayilan) {
  if (m == nullptr) return varsayilan;
  auto it = m->find(flutter::EncodableValue(std::string(anahtar)));
  if (it == m->end()) return varsayilan;
  const auto* s = std::get_if<std::string>(&it->second);
  return s == nullptr ? varsayilan : Genis(*s);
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
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  kanal_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "compass/pencere",
      &flutter::StandardMethodCodec::GetInstance());
  kanal_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        const std::string& ad = call.method_name();
        if (ad == "tepsiKur") {
          const auto* m = std::get_if<flutter::EncodableMap>(call.arguments());
          ac_ = Arguman(m, "ac", ac_);
          cikis_ = Arguman(m, "cikis", cikis_);
          ipucu_ = Arguman(m, "ipucu", ipucu_);
          TepsiKur();
          result->Success();
        } else if (ad == "tepsiKaldir") {
          TepsiKaldir();
          result->Success();
        } else if (ad == "klavyeyiVer") {
          // Kurulum penceresi, actigi programa one gecme izni verir.
          AllowSetForegroundWindow(ASFW_ANY);
          result->Success();
        } else if (ad == "programOnde") {
          const HWND acilan = FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"Compass Pro by Raina Kara");
          result->Success(flutter::EncodableValue(
              acilan != nullptr && IsWindowVisible(acilan) && GetForegroundWindow() == acilan));
        } else if (ad == "kapat") {
          TepsiKaldir();
          result->Success();
          PostMessage(GetHandle(), WM_CLOSE, 0, 0);
        } else {
          result->NotImplemented();
        }
      });

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
    KlavyeyiAl();
  });
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  TepsiKaldir();
  kanal_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

void FlutterWindow::Bildir(const char* olay) {
  if (kanal_) {
    kanal_->InvokeMethod(olay, nullptr);
  }
}

void FlutterWindow::TepsiKur() {
  HWND hwnd = GetHandle();
  if (hwnd == nullptr) return;
  nid_.cbSize = sizeof(NOTIFYICONDATAW);
  nid_.hWnd = hwnd;
  nid_.uID = 1;
  nid_.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
  nid_.uCallbackMessage = kTepsiMesaji;
  nid_.hIcon = LoadIcon(GetModuleHandle(nullptr), MAKEINTRESOURCE(IDI_APP_ICON));
  wcsncpy_s(nid_.szTip, ipucu_.c_str(), _TRUNCATE);
  if (tepsi_) {
    Shell_NotifyIconW(NIM_MODIFY, &nid_);
  } else {
    tepsi_ = Shell_NotifyIconW(NIM_ADD, &nid_) == TRUE;
  }
}

void FlutterWindow::TepsiKaldir() {
  if (tepsi_) {
    Shell_NotifyIconW(NIM_DELETE, &nid_);
    tepsi_ = false;
  }
}

void FlutterWindow::Goster(HWND hwnd) {
  ShowWindow(hwnd, IsIconic(hwnd) ? SW_RESTORE : SW_SHOW);
  SetForegroundWindow(hwnd);
  Bildir("acildi");
}

// Acilan pencere klavyeyi de alir. Yoksa pencere gorunur ama yazilanlar arkadaki masaustune gider;
// Enter orada secili dosyayi (kurulum dosyasini) yeniden acar.
void FlutterWindow::KlavyeyiAl() {
  HWND hwnd = GetHandle();
  if (hwnd == nullptr || !IsWindowVisible(hwnd)) return;
  if (GetForegroundWindow() != hwnd && !(SetForegroundWindow(hwnd) && GetForegroundWindow() == hwnd)) {
    // Windows one gecmeye izin vermediyse: bos fare olayi son girdiyi bu programa sayar.
    INPUT bos = {};
    bos.type = INPUT_MOUSE;
    SendInput(1, &bos, sizeof(INPUT));
    SetForegroundWindow(hwnd);
  }
  if (flutter_controller_ && flutter_controller_->view()) {
    SetFocus(flutter_controller_->view()->GetNativeWindow());
  }
}

void FlutterWindow::TepsiMenusu(HWND hwnd) {
  HMENU menu = CreatePopupMenu();
  if (menu == nullptr) return;
  AppendMenuW(menu, MF_STRING, kMenuAc, ac_.c_str());
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING, kMenuCikis, cikis_.c_str());
  POINT nokta;
  GetCursorPos(&nokta);
  SetForegroundWindow(hwnd);
  const UINT secim = static_cast<UINT>(TrackPopupMenu(
      menu, TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON, nokta.x, nokta.y, 0, hwnd, nullptr));
  DestroyMenu(menu);
  if (secim == kMenuAc) {
    Goster(hwnd);
  } else if (secim == kMenuCikis) {
    Bildir("cikis");
  }
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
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
    case WM_CLOSE:
      // Ofis ağındayken pencere kapanmaz, tepsiye iner (kişi "çevrimdışı" görünür).
      if (tepsi_) {
        ShowWindow(hwnd, SW_HIDE);
        Bildir("tepside");
        return 0;
      }
      break;
    case kTepsiMesaji:
      switch (LOWORD(lparam)) {
        case WM_LBUTTONUP:
        case WM_LBUTTONDBLCLK:
          Goster(hwnd);
          break;
        case WM_RBUTTONUP:
        case WM_CONTEXTMENU:
          TepsiMenusu(hwnd);
          break;
      }
      return 0;
    case WM_POWERBROADCAST:
      if (wparam == static_cast<WPARAM>(PBT_APMSUSPEND)) {
        Bildir("uyku");
        Sleep(600);
      } else if (wparam == static_cast<WPARAM>(PBT_APMRESUMEAUTOMATIC) ||
                 wparam == static_cast<WPARAM>(PBT_APMRESUMESUSPEND)) {
        Bildir("uyandi");
      }
      break;
    case WM_QUERYENDSESSION:
      Bildir("kapaniyor");
      Sleep(800);
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
