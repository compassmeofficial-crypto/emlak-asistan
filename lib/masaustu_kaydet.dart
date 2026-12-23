import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:url_launcher/url_launcher.dart';

import 'l10n.dart';

/// Windows'ta "Paylaş" penceresi (share_plus) güvenilir çalışmıyor: dosya "Farklı kaydet"
/// penceresiyle kaydedilir ve varsayılan programla açılır (yazdırma, e-postaya ekleme oradan).
class MasaustuKaydet {
  static bool get gerekli => !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

  /// Kaydedildiyse dosya yolunu döner; kullanıcı vazgeçtiyse null.
  static Future<String?> kaydet(Uint8List bytes, String dosyaAdi, {bool ac = true}) async {
    final uzanti = dosyaAdi.contains('.') ? dosyaAdi.split('.').last.toLowerCase() : '';
    final yol = await FilePicker.platform.saveFile(
      dialogTitle: L.t('masaustu.farkli_kaydet'),
      fileName: dosyaAdi,
      bytes: bytes,
      type: uzanti.isEmpty ? FileType.any : FileType.custom,
      allowedExtensions: uzanti.isEmpty ? null : [uzanti],
    );
    if (yol == null) return null;
    final f = File(yol);
    // Eklenti baytları yazmadıysa (sürüm farkı) kendimiz yazarız.
    if (!f.existsSync() || f.lengthSync() != bytes.length) await f.writeAsBytes(bytes, flush: true);
    if (ac) await launchUrl(Uri.file(yol));
    return yol;
  }
}
