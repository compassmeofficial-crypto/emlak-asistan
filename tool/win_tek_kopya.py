# Aynı anda tek Compass Pro çalışır. Program ikinci kez açılınca:
#  - açık olan aynı ya da daha yeni sürümse o öne gelir, ikincisi kapanır;
#  - kurulum penceresi (--kurulum=...) açılınca çalışan program, sürümü ne olursa olsun kapatılır;
#  - açık olan ESKİ sürümse (tepside gizli olabilir) kapatılır, yenisi yerine geçer. Penceresi
#    görünüyorsa kaydedilmemiş bilgi olabileceği için önce sorulur.
# Sürüm, exe'nin dosya sürümünden okunur (tool/win_surum.txt → --build-name).
# flutter create'in ürettiği windows/runner/main.cpp'ye eklenir.
import sys

yol = 'windows/runner/main.cpp'
m = open(yol, encoding='utf-8').read()
giris = 'int APIENTRY wWinMain('
isaret = '_In_ wchar_t *command_line, _In_ int show_command) {'
if giris not in m or isaret not in m:
    sys.exit('main.cpp beklenen satiri bulunamadi')
yardimci = r'''
#include <string>
#include <vector>
#pragma comment(lib, "version.lib")

// Program kurulum dosyasindan, sihirbaz olarak mi acildi?
static bool Kurulum() { return ::wcsstr(::GetCommandLineW(), L"--kurulum=") != nullptr; }

static ULONGLONG DosyaSurumu(const std::wstring& yol) {
  DWORD bos = 0;
  const DWORD boy = ::GetFileVersionInfoSizeW(yol.c_str(), &bos);
  if (boy == 0) return 0;
  std::vector<BYTE> veri(boy);
  VS_FIXEDFILEINFO* bilgi = nullptr;
  UINT n = 0;
  if (!::GetFileVersionInfoW(yol.c_str(), 0, boy, veri.data()) ||
      !::VerQueryValueW(veri.data(), L"\\", reinterpret_cast<void**>(&bilgi), &n) || bilgi == nullptr) {
    return 0;
  }
  return (static_cast<ULONGLONG>(bilgi->dwFileVersionMS) << 32) | bilgi->dwFileVersionLS;
}

// true: bu program açılmaya devam etsin.
static bool TekKopya() {
  const bool kurulum = Kurulum();
  bool kilit = false;
  if (!kurulum) {
    ::CreateMutexW(nullptr, TRUE, L"Local\\CompassProTekKopya");
    kilit = ::GetLastError() == ERROR_ALREADY_EXISTS;
  }
  wchar_t ben[MAX_PATH] = {0};
  ::GetModuleFileNameW(nullptr, ben, MAX_PATH);
  const ULONGLONG benim = DosyaSurumu(ben);
  bool kapatildi = false;
  for (int i = 0; i < 8; i++) {
    HWND acik = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"Compass Pro by Raina Kara");
    // 37 oncesi surumlerin pencere adi.
    if (acik == nullptr) acik = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"Compass Pro");
    if (acik == nullptr) return kurulum || kapatildi || !kilit;
    DWORD pid = 0;
    ::GetWindowThreadProcessId(acik, &pid);
    HANDLE islem = ::OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION | PROCESS_TERMINATE | SYNCHRONIZE, FALSE, pid);
    wchar_t onun[MAX_PATH] = {0};
    DWORD uzunluk = MAX_PATH;
    const bool okundu = islem != nullptr && ::QueryFullProcessImageNameW(islem, 0, onun, &uzunluk);
    bool degistir = okundu && (kurulum || DosyaSurumu(onun) < benim);
    if (degistir && ::IsWindowVisible(acik)) {
      const bool tr = PRIMARYLANGID(::GetUserDefaultUILanguage()) == LANG_TURKISH;
      degistir = kurulum ? ::MessageBoxW(nullptr,
          tr ? L"Compass Pro a\u00E7\u0131k. Kurulum i\u00E7in kapat\u0131ls\u0131n m\u0131?\n\nKaydetmedi\u011Finiz bilgi varsa \u00F6nce kaydedin."
             : L"Compass Pro is open. Close it to continue the setup?\n\nSave any unsaved work first.",
          L"Compass Pro by Raina Kara", MB_YESNO | MB_ICONQUESTION | MB_SETFOREGROUND | MB_TOPMOST) == IDYES : ::MessageBoxW(nullptr,
          tr ? L"Compass Pro'nun eski s\u00FCr\u00FCm\u00FC a\u00E7\u0131k. Kapat\u0131l\u0131p yeni s\u00FCr\u00FCm a\u00E7\u0131ls\u0131n m\u0131?\n\nKaydetmedi\u011Finiz bilgi varsa \u00F6nce kaydedin."
             : L"An older version of Compass Pro is open. Close it and open the new version?\n\nSave any unsaved work first.",
          L"Compass Pro by Raina Kara", MB_YESNO | MB_ICONQUESTION | MB_SETFOREGROUND | MB_TOPMOST) == IDYES;
    }
    if (degistir && ::TerminateProcess(islem, 0)) {
      ::WaitForSingleObject(islem, 5000);
      ::CloseHandle(islem);
      kapatildi = true;
      continue;
    }
    if (islem != nullptr) ::CloseHandle(islem);
    ::ShowWindow(acik, ::IsIconic(acik) ? SW_RESTORE : SW_SHOW);
    ::SetForegroundWindow(acik);
    return false;
  }
  return true;
}

'''
m = m.replace(giris, yardimci + giris, 1)
m = m.replace(isaret, isaret + '\n  if (!TekKopya()) {\n    return EXIT_SUCCESS;\n  }\n', 1)
# Kurulum penceresi: 1008x594 icerik, ekranin ortasinda, "Compass Pro by Raina Kara Kurulumu" basligiyla; tam ekran degil.
for a, b in [
    ('Win32Window::Size size(1600, 900);', '''Win32Window::Size size(1600, 900);
  if (Kurulum()) {
    RECT r = {0, 0, 1008, 594}, is;
    ::AdjustWindowRect(&r, WS_OVERLAPPEDWINDOW, FALSE);
    size = Win32Window::Size(r.right - r.left, r.bottom - r.top);
    ::SystemParametersInfoW(SPI_GETWORKAREA, 0, &is, 0);
    const double k = ::GetDpiForSystem() / 96.0;
    const double x = ((is.right - is.left) / k - (r.right - r.left)) / 2, y = ((is.bottom - is.top) / k - (r.bottom - r.top)) / 2;
    origin = Win32Window::Point(x > 0 ? static_cast<unsigned int>(x) : 0, y > 0 ? static_cast<unsigned int>(y) : 0);
  }'''),
    ('L"Compass Pro by Raina Kara", origin, size', '(Kurulum() ? L"Compass Pro by Raina Kara Kurulumu" : L"Compass Pro by Raina Kara"), origin, size'),
]:
    if m.count(a) != 1:
        sys.exit('main.cpp beklenen satiri bulunamadi: ' + a)
    m = m.replace(a, b)
pen = 'windows/runner/win32_window.cpp'
w = open(pen, encoding='utf-8').read()
a = 'SW_SHOWMAXIMIZED'
if w.count(a) != 1:
    sys.exit('win32_window.cpp beklenen satiri bulunamadi')
w = w.replace(a, '::wcsstr(::GetCommandLineW(), L"--kurulum=") ? SW_SHOWNORMAL : SW_SHOWMAXIMIZED')
open(pen, 'w', encoding='utf-8').write(w)
open(yol, 'w', encoding='utf-8').write(m)
print('tek kopya eklendi')
