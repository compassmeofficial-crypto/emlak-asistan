# Aynı anda tek Compass Pro çalışır. Program ikinci kez açılınca:
#  - açık olan aynı ya da daha yeni sürümse o öne gelir, ikincisi kapanır;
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
  ::CreateMutexW(nullptr, TRUE, L"Local\\CompassProTekKopya");
  const bool kilit = ::GetLastError() == ERROR_ALREADY_EXISTS;
  wchar_t ben[MAX_PATH] = {0};
  ::GetModuleFileNameW(nullptr, ben, MAX_PATH);
  const ULONGLONG benim = DosyaSurumu(ben);
  bool kapatildi = false;
  for (int i = 0; i < 8; i++) {
    HWND acik = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"Compass Pro");
    if (acik == nullptr) return kapatildi || !kilit;
    DWORD pid = 0;
    ::GetWindowThreadProcessId(acik, &pid);
    HANDLE islem = ::OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION | PROCESS_TERMINATE | SYNCHRONIZE, FALSE, pid);
    wchar_t onun[MAX_PATH] = {0};
    DWORD uzunluk = MAX_PATH;
    const bool okundu = islem != nullptr && ::QueryFullProcessImageNameW(islem, 0, onun, &uzunluk);
    bool degistir = okundu && DosyaSurumu(onun) < benim;
    if (degistir && ::IsWindowVisible(acik)) {
      const bool tr = PRIMARYLANGID(::GetUserDefaultUILanguage()) == LANG_TURKISH;
      degistir = ::MessageBoxW(nullptr,
          tr ? L"Compass Pro'nun eski s\u00FCr\u00FCm\u00FC a\u00E7\u0131k. Kapat\u0131l\u0131p yeni s\u00FCr\u00FCm a\u00E7\u0131ls\u0131n m\u0131?\n\nKaydetmedi\u011Finiz bilgi varsa \u00F6nce kaydedin."
             : L"An older version of Compass Pro is open. Close it and open the new version?\n\nSave any unsaved work first.",
          L"Compass Pro", MB_YESNO | MB_ICONQUESTION | MB_SETFOREGROUND | MB_TOPMOST) == IDYES;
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
open(yol, 'w', encoding='utf-8').write(m)
print('tek kopya eklendi')
