import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'mac_zincir.dart';

final class _Blob extends Struct {
  @Uint32()
  external int boy;
  external Pointer<Uint8> veri;
}

typedef _KoruC =
    Int32 Function(Pointer<_Blob>, Pointer<Void>, Pointer<Void>, Pointer<Void>, Pointer<Void>, Uint32, Pointer<_Blob>);
typedef _KoruD =
    int Function(Pointer<_Blob>, Pointer<Void>, Pointer<Void>, Pointer<Void>, Pointer<Void>, int, Pointer<_Blob>);

/// Google iznini Windows'un kendi korumasıyla (DPAPI) saklar: dosya başka bilgisayara ya da başka Windows
/// kullanıcısına kopyalansa da açılmaz. Mac'te aynı işi Anahtar Zinciri görür ([MacZincir]). İkisi dışında (yalnızca testler) düz saklanır.
class Kasa {
  static String kapat(String s) => base64Encode(_calistir('CryptProtectData', utf8.encode(s)));
  static String ac(String s) => utf8.decode(_calistir('CryptUnprotectData', base64Decode(s)));

  static Uint8List _calistir(String ad, List<int> girdi) {
    if (Platform.isMacOS) return ad == 'CryptProtectData' ? MacZincir.kapat(girdi) : MacZincir.ac(girdi);
    if (!Platform.isWindows) return Uint8List.fromList(girdi);
    final f = DynamicLibrary.open('crypt32.dll').lookupFunction<_KoruC, _KoruD>(ad);
    final birak = DynamicLibrary.open(
      'kernel32.dll',
    ).lookupFunction<Pointer<Void> Function(Pointer<Void>), Pointer<Void> Function(Pointer<Void>)>('LocalFree');
    final giren = calloc<_Blob>(), cikan = calloc<_Blob>();
    final veri = calloc<Uint8>(girdi.length);
    try {
      veri.asTypedList(girdi.length).setAll(0, girdi);
      giren.ref
        ..boy = girdi.length
        ..veri = veri;
      const penceresiz = 1; // CRYPTPROTECT_UI_FORBIDDEN
      if (f(giren, nullptr, nullptr, nullptr, nullptr, penceresiz, cikan) == 0) throw StateError(ad);
      final r = Uint8List.fromList(cikan.ref.veri.asTypedList(cikan.ref.boy));
      birak(cikan.ref.veri.cast());
      return r;
    } finally {
      calloc.free(veri);
      calloc.free(giren);
      calloc.free(cikan);
    }
  }
}
