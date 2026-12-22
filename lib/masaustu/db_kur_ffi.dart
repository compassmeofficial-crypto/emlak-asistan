import 'dart:io';

import 'package:sqflite/sqflite.dart' show databaseFactory;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Yalnızca Windows/Linux/macOS: veritabanı FFI ile açılır. Android'de dokunulmaz.
void masaustuDbKur() {
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
}
