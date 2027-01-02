import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../gunluk.dart';
import '../ag/ag_pencere.dart';

/// Kurulum dosyası (CompassPro-Kurulum.exe) programı geçici klasöre açar ve "--kurulum=<kendi yolu>" ile çalıştırır:
/// sihirbaz programın kendisidir. "Kur"a basılınca aynı dosya sessizce, seçilen yere kurar.
class KurulumIsi {
  static String? setup;
  static bool get acik => setup != null;

  static void oku(List<String> arg) {
    for (final a in arg) {
      if (a.startsWith('--kurulum=')) setup = a.substring(10).replaceAll('"', '');
    }
  }

  static const exeAdi = 'CompassPro.exe';
  static String varsayilanYer({bool herkes = true}) => herkes
      ? p.join(Platform.environment['ProgramFiles'] ?? r'C:\Program Files', 'Compass Pro')
      : p.join(Platform.environment['LOCALAPPDATA'] ?? Directory.systemTemp.path, 'Programs', 'Compass Pro');

  /// Sınama: kurulumun yerine geçer.
  static Future<int> Function(List<String> arg, void Function(double) ilerleme)? sinama;

  static List<String> argumanlar({
    required String yer,
    required bool herkes,
    required bool simge,
    required bool ag,
    required bool acilis,
    required String durum,
  }) => [
    '/VERYSILENT',
    '/SUPPRESSMSGBOXES',
    '/NORESTART',
    '/ASAMA=kur',
    '/ILERLEME=$durum',
    '/DIR=$yer',
    '/TASKS=${[if (simge) 'simge', if (ag) 'ag', if (acilis) 'acilis'].join(',')}',
    if (herkes) '/ALLUSERS' else '/CURRENTUSER',
  ];

  /// Dosyaları kurar. true: kuruldu. false: kurulamadı (yönetici izni verilmemiş olabilir).
  static Future<bool> kur({
    required String yer,
    required bool herkes,
    required bool simge,
    required bool ag,
    required bool acilis,
    required void Function(double) ilerleme,
  }) async {
    final durum = File(
      p.join((await getTemporaryDirectory()).path, 'compass_kurulum_${DateTime.now().millisecondsSinceEpoch}.txt'),
    );
    final arg = argumanlar(yer: yer, herkes: herkes, simge: simge, ag: ag, acilis: acilis, durum: durum.path);
    Timer? t;
    try {
      int kod;
      if (sinama != null) {
        kod = await sinama!(arg, ilerleme);
      } else {
        await durum.writeAsString('0');
        t = Timer.periodic(const Duration(milliseconds: 150), (_) async {
          try {
            final n = int.tryParse((await durum.readAsString()).trim());
            if (n != null) ilerleme((n / 100).clamp(0, 1).toDouble());
          } catch (_) {} // o an yazılıyor
        });
        final i = await Process.start(setup!, arg);
        unawaited(i.stdout.drain<void>());
        unawaited(i.stderr.drain<void>());
        kod = await i.exitCode;
      }
      Gunluk.yaz('KURULUM bitti kod $kod ${herkes ? 'herkes' : 'yalnız ben'}');
      if (kod != 0 || (sinama == null && !await File(p.join(yer, exeAdi)).exists())) return false;
      await _kaydet(yer, herkes, ag, acilis);
      ilerleme(1);
      return true;
    } catch (e) {
      Gunluk.yaz('KURULUM HATA $e');
      return false;
    } finally {
      t?.cancel();
      try {
        await durum.delete();
      } catch (_) {}
    }
  }

  static Future<File> _dosya() async => File(p.join((await getApplicationSupportDirectory()).path, 'kurulum.json'));

  static Future<void> _kaydet(String yer, bool herkes, bool ag, bool acilis) async {
    try {
      await (await _dosya()).writeAsString(jsonEncode({'yer': yer, 'herkes': herkes, 'ag': ag, 'acilis': acilis}));
    } catch (e) {
      Gunluk.yaz('KURULUM kaydı yazılamadı HATA $e');
    }
  }

  /// Kurulum dosyasıyla daha önce kurulduysa yeri ve seçimleri; zip'ten kullanılıyorsa null.
  static Future<({String yer, bool herkes, bool ag, bool acilis})?> onceki() async {
    try {
      final j = jsonDecode(await (await _dosya()).readAsString()) as Map;
      final yer = j['yer'] as String;
      if (sinama == null && !await File(p.join(yer, exeAdi)).exists()) return null;
      return (yer: yer, herkes: j['herkes'] == true, ag: j['ag'] != false, acilis: j['acilis'] == true);
    } catch (_) {
      return null;
    }
  }

  /// Kurulan programı açar, sihirbazı kapatır.
  static bool _aciliyor = false;

  /// Kurulan programı açar, öne geçip klavyeyi almasını bekler, sonra bu pencereyi kapatır. Hemen kapanırsa klavye
  /// masaüstüne düşer: yazılan şifre programa gitmez, Enter kurulum dosyasını yeniden açar.
  static Future<void> programiAc(String yer) async {
    if (sinama != null || _aciliyor) return;
    _aciliyor = true;
    try {
      await AgPencere.klavyeyiVer();
      await Process.start(p.join(yer, exeAdi), const [], workingDirectory: yer, mode: ProcessStartMode.detached);
      for (var i = 0; i < 100 && !await AgPencere.programOnde(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 150));
      }
    } catch (e) {
      Gunluk.yaz('KURULUM program açılamadı HATA $e');
    }
    exit(0);
  }

  /// "37.12.122026" → 37. Okunamazsa 0.
  static int surumNo(String s) => int.tryParse(s.split('.').first) ?? 0;

  /// Yeniden kurulumda yedek aranacak yerler: programın kendi klasörleri ve takılı disklerin kökü.
  static Future<List<Directory>> yedekYerleri(List<Directory> bilinen) async {
    final l = [...bilinen];
    if (Platform.isWindows) {
      for (var c = 67; c <= 90; c++) {
        final kok = '${String.fromCharCode(c)}:\\';
        try {
          if (c > 67 && await Directory(kok).exists().timeout(const Duration(seconds: 2))) l.add(Directory(kok));
          for (final alt in ['Yedekler', r'Compass Pro\Yedekler', 'Compass Pro']) {
            final d = Directory(p.join(kok, alt));
            if (await d.exists().timeout(const Duration(seconds: 2))) l.add(d);
          }
        } catch (_) {}
      }
    }
    if (Platform.isMacOS) {
      // Takılı USB ve harici diskler; açılış diski de burada bir bağlantı olarak durur, o atlanır.
      try {
        await for (final d in Directory('/Volumes').list(followLinks: false)) {
          if (d is! Directory) continue;
          l.add(d);
          for (final alt in ['Yedekler', 'Compass Pro/Yedekler', 'Compass Pro']) {
            final a = Directory(p.join(d.path, alt));
            if (await a.exists().timeout(const Duration(seconds: 2))) l.add(a);
          }
        }
      } catch (_) {}
    }
    return l;
  }
}
