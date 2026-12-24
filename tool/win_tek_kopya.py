# Program ikinci kez açılırsa yenisi açılmaz; açık olan (tepsideki dahil) öne gelir.
# flutter create'in ürettiği windows/runner/main.cpp'ye eklenir.
import sys

yol = 'windows/runner/main.cpp'
m = open(yol, encoding='utf-8').read()
isaret = '_In_ wchar_t *command_line, _In_ int show_command) {'
if isaret not in m:
    sys.exit('main.cpp beklenen satiri bulunamadi')
ek = '''
  HANDLE tek_kopya = ::CreateMutexW(nullptr, TRUE, L"Local\\\\CompassProTekKopya");
  if (tek_kopya != nullptr && ::GetLastError() == ERROR_ALREADY_EXISTS) {
    HWND acik = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"Compass Pro");
    if (acik != nullptr) {
      ::ShowWindow(acik, ::IsIconic(acik) ? SW_RESTORE : SW_SHOW);
      ::SetForegroundWindow(acik);
    }
    return EXIT_SUCCESS;
  }
'''
open(yol, 'w', encoding='utf-8').write(m.replace(isaret, isaret + ek, 1))
print('tek kopya eklendi')
