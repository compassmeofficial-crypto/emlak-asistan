# Programın adı kilitlidir: "Compass Pro by Raina Kara" (Omega onayı 31.12.2026).
# Ad bir yerde değişirse derleme burada durur. Değiştirmek için Omega'nın sohbette onayı gerekir.
import pathlib
import sys

AD = 'Compass Pro by Raina Kara'
gerekli = {
    'lib/screens/acilis_ekrani.dart': ["kUygulamaAdi = 'Compass Pro';", "kImza = 'by Raina Kara';", "kTamAd = '$kUygulamaAdi $kImza';"],
    'tool/kurulum/compass.iss': [f'#define Ad "{AD}"', 'AppName={#Ad}', 'UninstallDisplayName={#Ad}', 'OutputBaseFilename={#Ad}',
                                 '{autodesktop}\\{#Ad}"', '{autoprograms}\\{#Ad}"', r'DefaultDirName={autopf}\Compass Pro'],
    'tool/windows_runner/flutter_window.h': [f'L"{AD}"'],
}
if len(sys.argv) > 1:  # derlemede üretilen Windows dosyaları
    k = sys.argv[1]
    gerekli[f'{k}/main.cpp'] = [f'L"{AD} Kurulumu" : L"{AD}"']
    # ProductName değişirse kayıtların AppData klasörü değişir, program verileri bulamaz.
    gerekli[f'{k}/Runner.rc'] = [f'VALUE "FileDescription", "{AD}"', 'VALUE "ProductName", "Compass Pro"', 'VALUE "CompanyName", "com.compasspro"']
eksik = [f'{d}: {m}' for d, l in gerekli.items() for m in l if m not in pathlib.Path(d).read_text(encoding='utf-8-sig')]
if eksik:
    sys.exit('AD KILIDI: program adi degismis\n' + '\n'.join(eksik))
print('ad kilidi tamam:', AD)
