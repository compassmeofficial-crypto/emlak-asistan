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

/// Windows: veritabanı programın klasöründe değil AppData'da tutulur; program hangi klasörden
/// açılırsa açılsın aynı veriyi görür. Eski sürümlerin klasördeki veritabanı ilk açılışta
/// kopyalanır (eskisi yedek olarak yerinde kalır).
Future<void> masaustuDbYolu({@visibleForTesting String? hedefKlasor, @visibleForTesting List<String>? eskiKlasorler}) async {
  if (!Platform.isWindows && hedefKlasor == null) return;
  final hedef = hedefKlasor ?? p.join((await getApplicationSupportDirectory()).path, 'veritabani');
  await Directory(hedef).create(recursive: true);
  final yeni = File(p.join(hedef, 'emlak.db'));
  if (!await yeni.exists()) {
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
