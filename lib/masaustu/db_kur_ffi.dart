import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart' show databaseFactory;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../gunluk.dart';

/// Yalnızca Windows/Linux/macOS: veritabanı FFI ile açılır. Android'de dokunulmaz.
void masaustuDbKur() {
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
}

/// Windows ve Mac: veritabanı programın klasöründe değil AppData'da (Mac'te Application Support) tutulur; program hangi klasörden
/// açılırsa açılsın aynı veriyi görür. Eski sürümlerin klasördeki veritabanı ilk açılışta
/// kopyalanır (eskisi yedek olarak yerinde kalır).
Future<void> masaustuDbYolu({@visibleForTesting String? hedefKlasor, @visibleForTesting List<String>? eskiKlasorler}) async {
  if (!Platform.isWindows && !Platform.isMacOS && hedefKlasor == null) return;
  final hedef = hedefKlasor ?? p.join((await getApplicationSupportDirectory()).path, 'veritabani');
  await Directory(hedef).create(recursive: true);
  final yeni = File(p.join(hedef, 'emlak.db'));
  final yeniVar = await yeni.exists();
  if (!yeniVar || await _kayitSayisi(yeni.path) == 0) {
    final eski = p.join('.dart_tool', 'sqflite_common_ffi', 'databases');
    final adaylar = eskiKlasorler ??
        {p.absolute(eski), p.join(File(Platform.resolvedExecutable).parent.path, eski)}.toList();
    File? secilen;
    var boy = -1;
    for (final k in adaylar) {
      final f = File(p.join(k, 'emlak.db'));
      if (await f.exists() && await f.length() > boy) {
        secilen = f;
        boy = await f.length();
      }
    }
    // Program önce boş bir klasörden açıldıysa AppData'daki veritabanı boştur: dolu eski veritabanı
    // bulununca yerine geçer. Daha önce buradan taşınmışsa (aynı anahtar) kullanıcı kayıtlarını
    // kendisi silmiştir, geri getirilmez.
    if (secilen != null && yeniVar) {
      final dolu = (await _kayitSayisi(secilen.path) ?? 0) > 0;
      final a = await _anahtar(secilen.path);
      if (!dolu || (a != null && a == await _anahtar(yeni.path))) {
        secilen = null;
      } else {
        await yeni.rename('${yeni.path}.bos-${DateTime.now().millisecondsSinceEpoch}');
      }
    }
    if (secilen != null) {
      for (final ek in ['', '-wal', '-shm', '-journal']) {
        final f = File('${secilen.path}$ek');
        if (await f.exists()) await f.copy('${yeni.path}$ek');
      }
      Gunluk.yaz('VT taşındı: ${secilen.path} → ${yeni.path}');
    }
  }
  await databaseFactory.setDatabasesPath(hedef);
}

Future<T?> _oku<T>(String yol, Future<T?> Function(Database d) f) async {
  Database? d;
  try {
    d = await databaseFactoryFfi.openDatabase(yol, options: OpenDatabaseOptions(readOnly: true, singleInstance: false));
    return await f(d);
  } catch (_) {
    return null;
  } finally {
    await d?.close();
  }
}

/// Kullanıcının girdiği kayıtların sayısı; okunamazsa null (dokunulmaz).
Future<int?> _kayitSayisi(String yol) => _oku(yol, (d) async {
  var n = 0;
  for (final t in ['mulk', 'musteri', 'randevu', 'hatirlatici', 'kira', 'degerleme']) {
    n += (await d.rawQuery('SELECT COUNT(*) AS n FROM $t')).first['n'] as int;
  }
  return n;
});

Future<String?> _anahtar(String yol) => _oku(yol, (d) async {
  final r = await d.query('ayar', where: 'anahtar = ?', whereArgs: ['tel_anahtar']);
  return r.isEmpty ? null : r.first['deger'] as String?;
});
