import 'l10n.dart';
import 'app_state.dart';

/// Ücretsiz ve Pro planın karşılaştırma satırı.
class PlanSatiri {
  const PlanSatiri(this.ozellik, this.ucretsiz, this.pro);
  final String ozellik;
  final String ucretsiz;
  final String pro;
}

/// Karşılaştırma tablosu. Sayılar uygulamadaki gerçek sınırlardan okunur,
/// böylece ekran ile davranış birbirinden ayrılmaz.
List<PlanSatiri> planSatirlari() => [
      PlanSatiri(L.t('plan.aktif_mulk'), '${AppState.freeMulkLimit}', L.t('plan.sinirsiz')),
      PlanSatiri(L.t('plan.musteri'), '${AppState.freeMusteriLimit}', L.t('plan.sinirsiz')),
      PlanSatiri(L.t('plan.degerleme'), L.t('plan.n_ay', {'n': AppState.freeDegerlemeAylik}), L.t('plan.sinirsiz')),
      PlanSatiri(L.t('plan.sunum_pdf_ve_ilan_metni'), L.t('plan.compass_pro_logolu'), L.t('plan.sirket_bilgilerinle')),
    ];
