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
      PlanSatiri('Aktif mülk', '${AppState.freeMulkLimit}', 'Sınırsız'),
      PlanSatiri('Müşteri', '${AppState.freeMusteriLimit}', 'Sınırsız'),
      PlanSatiri('Değerleme', '${AppState.freeDegerlemeAylik} / ay', 'Sınırsız'),
      const PlanSatiri('Sunum PDF ve ilan metni', 'Compass Pro logolu', 'Şirket bilgilerinle'),
      const PlanSatiri('Veritabanı yedeği', 'Yok', 'Var'),
    ];
