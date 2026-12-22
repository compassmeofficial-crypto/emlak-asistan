// Masaüstünde (Windows) SQLite, FFI ile açılır. Android ve web'de hiçbir şey yapmaz.
export 'db_kur_yok.dart' if (dart.library.ffi) 'db_kur_ffi.dart';
