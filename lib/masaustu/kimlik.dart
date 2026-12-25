import '../app_state.dart';
import '../tel/tel_sertifika.dart';

/// Bu bilgisayarın [onek] adıyla kayıtlı TLS kimliği; yoksa ya da okunamıyorsa yenisi üretilip kaydedilir.
/// İkinci değer kimliğin yeni üretildiğini söyler.
Future<(TelSertifika, bool)> kimlikGetir(AppState s, String onek) async {
  final eski = TelSertifika(s.ayar['${onek}_sertifika'] ?? '', s.ayar['${onek}_ozel_anahtar'] ?? '');
  if (eski.sertifika.isNotEmpty) {
    try {
      eski.sunucu();
      return (eski, false);
    } catch (_) {}
  }
  final yeni = TelSertifika.uret();
  await s.setAyar('${onek}_ozel_anahtar', yeni.ozelAnahtar);
  await s.setAyar('${onek}_sertifika', yeni.sertifika);
  return (yeni, true);
}
