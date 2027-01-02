import 'dart:convert';
import 'dart:ffi';
import 'dart:math';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:pointycastle/export.dart';

/// Mac'te Google izni AES-256-GCM ile şifrelenir; anahtarı yalnızca bu kullanıcının Anahtar Zinciri'ndedir
/// (Windows'taki DPAPI'nin karşılığı). Dosya başka Mac'e kopyalansa da açılmaz.
class MacZincir {
  static const _servis = 'Compass Pro by Raina Kara', _hesap = 'google-drive';
  static Uint8List? _anahtar;

  static Uint8List kapat(List<int> veri) {
    final n = _rastgele(12);
    return Uint8List.fromList([...n, ...sifre(true, _al(), n, veri)]);
  }

  static Uint8List ac(List<int> veri) =>
      sifre(false, _al(), Uint8List.fromList(veri.sublist(0, 12)), veri.sublist(12));

  static Uint8List sifre(bool kapat, Uint8List anahtar, Uint8List n, List<int> veri) => (GCMBlockCipher(AESEngine())
        ..init(kapat, AEADParameters(KeyParameter(anahtar), 128, n, Uint8List(0))))
      .process(Uint8List.fromList(veri));

  static Uint8List _rastgele(int n) {
    final r = Random.secure();
    return Uint8List.fromList([for (var i = 0; i < n; i++) r.nextInt(256)]);
  }

  static Uint8List _al() {
    if (_anahtar != null) return _anahtar!;
    final l = DynamicLibrary.open('/System/Library/Frameworks/Security.framework/Security');
    final bul = l
        .lookupFunction<
          Int32 Function(Pointer<Void>, Uint32, Pointer<Utf8>, Uint32, Pointer<Utf8>, Pointer<Uint32>, Pointer<Pointer<Uint8>>, Pointer<Void>),
          int Function(Pointer<Void>, int, Pointer<Utf8>, int, Pointer<Utf8>, Pointer<Uint32>, Pointer<Pointer<Uint8>>, Pointer<Void>)
        >('SecKeychainFindGenericPassword');
    final ekle = l
        .lookupFunction<
          Int32 Function(Pointer<Void>, Uint32, Pointer<Utf8>, Uint32, Pointer<Utf8>, Uint32, Pointer<Uint8>, Pointer<Void>),
          int Function(Pointer<Void>, int, Pointer<Utf8>, int, Pointer<Utf8>, int, Pointer<Uint8>, Pointer<Void>)
        >('SecKeychainAddGenericPassword');
    final birak = l.lookupFunction<Int32 Function(Pointer<Void>, Pointer<Void>), int Function(Pointer<Void>, Pointer<Void>)>(
      'SecKeychainItemFreeContent',
    );
    final s = _servis.toNativeUtf8(), h = _hesap.toNativeUtf8();
    final boy = calloc<Uint32>(), veri = calloc<Pointer<Uint8>>();
    final sb = utf8.encode(_servis).length, hb = utf8.encode(_hesap).length;
    try {
      final k = bul(nullptr, sb, s, hb, h, boy, veri, nullptr);
      if (k == 0) {
        final a = Uint8List.fromList(veri.value.asTypedList(boy.value));
        birak(nullptr, veri.value.cast());
        if (a.length != 32) throw StateError('Anahtar Zinciri');
        return _anahtar = a;
      }
      if (k != -25300) throw StateError('Anahtar Zinciri $k'); // -25300: henüz kayıt yok
      final yeni = _rastgele(32), b = calloc<Uint8>(32);
      try {
        b.asTypedList(32).setAll(0, yeni);
        final e = ekle(nullptr, sb, s, hb, h, 32, b, nullptr);
        if (e != 0) throw StateError('Anahtar Zinciri $e');
      } finally {
        calloc.free(b);
      }
      return _anahtar = yeni;
    } finally {
      calloc.free(s);
      calloc.free(h);
      calloc.free(boy);
      calloc.free(veri);
    }
  }
}
