import 'dart:async';
import 'bildirim.dart';
import 'l10n.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart' show NumberFormat;

import 'db.dart';
import 'gunluk.dart';
import 'foto.dart';
import 'kira.dart';
import 'emsal_bank.dart';
import 'matching.dart';
import 'models.dart';
import 'valuation.dart';

/// Uygulamanın tek durum nesnesi: yerel veritabanı + bellek önbelleği.
class AppState extends ChangeNotifier {
  @override
  void notifyListeners() {
    Gunluk.cagiran('AppState');
    super.notifyListeners();
  }

  AppState(this.db);

  final Db db;

  // Ücretsiz plan sınırları.
  static const int freeMulkLimit = 10;
  static const int freeMusteriLimit = 10;
  static const int freeDegerleme = 3; // her ay yenilenir

  /// Ücretsiz sınırda yalnızca kapanmamış (aktif/pasif) mülkler sayılır;
  /// kapanmış işler emsal bankasını besler ve kotayı tüketmemelidir.
  static bool mulkLimitiDoldu(Iterable<Mulk> liste) =>
      liste.where((m) => !m.kapandi).length >= freeMulkLimit;

  /// Ücretsiz sınırda yalnızca işi süren alıcı ve kiracılar sayılır. Satıcılar
  /// portföy sınırına bağlıdır, işi biten kayıtlar da kotayı tüketmemelidir.
  static bool sinirdaSayilir(Musteri m) =>
      m.tur != 'satici' && m.asama != 'kapanis' && m.asama != 'kayip';

  static bool musteriLimitiDoldu(Iterable<Musteri> liste) =>
      liste.where(sinirdaSayilir).length >= freeMusteriLimit;

  List<Mulk> mulkler = [];
  List<Musteri> musteriler = [];
  List<Talep> talepler = [];
  List<Hatirlatici> hatirlaticilar = [];
  List<Randevu> randevular = [];
  List<Kira> kiralar = [];

  /// Müşteri kimliği -> son temas (aktivite, geçmiş randevu ya da kayıt tarihi).
  Map<int, DateTime> sonTemas = {};

  /// Bu kadar gündür temas olmayan açık müşteriler "Arama zamanı" listesine düşer.
  static const takipGun = 14;

  /// Mülk kimliği -> onunla ilgilenen müşteriler. Değer: bağ yalnızca haritadan eklenen "ilgi" kaydı mı
  /// (öyleyse kaldırılabilir; arama, gösterim, teklif notları silinmez).
  Map<int, Map<int, bool>> mulkIlgi = {};

  static Map<int, Map<int, bool>> _ilgiHesapla(List<Map<String, Object?>> aktiviteler) {
    final l = <int, Map<int, bool>>{};
    for (final a in aktiviteler) {
      final m = a['mulk_id'], k = a['musteri_id'];
      if (m is! int || k is! int) continue;
      final s = l[m] ??= {};
      s[k] = (s[k] ?? true) && a['tur'] == 'ilgi';
    }
    return l;
  }

  Map<int, DateTime> _sonTemasHesapla(List<Map<String, Object?>> aktiviteler) {
    final now = DateTime.now();
    final m = <int, DateTime>{for (final k in musteriler) if (k.id != null) k.id!: k.olusturma};
    void guncelle(int? id, DateTime? t) {
      if (id == null || t == null || !m.containsKey(id)) return;
      if (t.isAfter(m[id]!) && !t.isAfter(now)) m[id] = t;
    }
    for (final a in aktiviteler) {
      guncelle(a['musteri_id'] as int?, DateTime.tryParse('${a['tarih']}'));
    }
    for (final r in randevular) {
      guncelle(r.musteriId, r.baslangic);
    }
    return m;
  }

  /// Uzun süredir aranmayan, işi kapanmamış müşteriler (en eskisi önce).
  /// Satılmayan mülk uyarısı için eşik (gün).
  static const durgunGun = 60;

  /// [durgunGun] gündür portföyde duran aktif mülkler, en eskisi önce.
  List<Mulk> durgunMulkler(DateTime simdi) => [
        for (final m in mulkler)
          if (m.durum == 'aktif' && simdi.difference(m.olusturma).inDays >= durgunGun) m
      ]..sort((a, b) => a.olusturma.compareTo(b.olusturma));

  /// Son 14 günde biten, müşterili ve ilgisi henüz kaydedilmemiş gösterimler.
  List<Randevu> geriBildirimBekleyen(DateTime simdi) => [
        for (final r in randevular)
          if (r.tur == 'gosterim' &&
              r.musteriId != null &&
              r.ilgi.isEmpty &&
              r.bitis.isBefore(simdi) &&
              simdi.difference(r.bitis).inDays < 14)
            r
      ]..sort((a, b) => b.baslangic.compareTo(a.baslangic));

  List<Musteri> takipEdilecekler(DateTime simdi) {
    final l = [
      for (final k in musteriler)
        if (k.id != null &&
            k.asama != 'kapanis' &&
            k.asama != 'kayip' &&
            simdi.difference(sonTemas[k.id] ?? k.olusturma).inDays >= takipGun)
          k
    ];
    l.sort((a, b) => (sonTemas[a.id] ?? a.olusturma).compareTo(sonTemas[b.id] ?? b.olusturma));
    return l;
  }
  Map<String, String> ayar = {};

  bool get isPro => ayar['pro'] == '1';
  DateTime? get sonYedek => DateTime.tryParse(ayar['son_yedek'] ?? '');
  String get adSoyad => ayar['ad'] ?? '';
  String get ofis => ayar['ofis'] ?? '';
  String get telefon => ayar['telefon'] ?? '';
  String get yetkiNo => ayar['yetki_no'] ?? '';

  Future<void> load() async {
    mulkler = (await db.all('mulk', orderBy: 'id DESC')).map(Mulk.fromMap).toList();
    musteriler =
        (await db.all('musteri', orderBy: 'ad COLLATE NOCASE')).map(Musteri.fromMap).toList();
    talepler = (await db.all('talep')).map(Talep.fromMap).toList();
    hatirlaticilar =
        (await db.all('hatirlatici', orderBy: 'zaman')).map(Hatirlatici.fromMap).toList();
    randevular =
        (await db.all('randevu', orderBy: 'baslangic')).map(Randevu.fromMap).toList();
    kiralar = (await db.all('kira', orderBy: 'id DESC')).map(Kira.fromMap).toList();
    ayar = await db.readSettings();
    final aktiviteler = await db.all('aktivite');
    sonTemas = _sonTemasHesapla(aktiviteler);
    mulkIlgi = _ilgiHesapla(aktiviteler);
    notifyListeners();
    unawaited(Bildirimler.yenidenKur(randevular, hatirlaticilar, hatirlatmaDk, mulkler: mulkler, kiralar: kiralar));
  }

  /// Randevudan kaç dakika önce bildirim gelsin (0 = kapalı).
  int get hatirlatmaDk => int.tryParse(ayar['hatirlatma_dk'] ?? '') ?? Bildirimler.varsayilanDk;

  Future<void> setHatirlatmaDk(int dk) async {
    await setAyar('hatirlatma_dk', '$dk');
    await Bildirimler.yenidenKur(randevular, hatirlaticilar, dk, mulkler: mulkler, kiralar: kiralar);
  }

  Mulk? mulkById(int? id) {
    if (id == null) return null;
    for (final m in mulkler) {
      if (m.id == id) return m;
    }
    return null;
  }

  Musteri? musteriById(int? id) {
    if (id == null) return null;
    for (final m in musteriler) {
      if (m.id == id) return m;
    }
    return null;
  }

  List<Talep> taleplerOf(int musteriId) =>
      talepler.where((t) => t.musteriId == musteriId).toList();

  // ---- Mülk ----

  /// Hata varsa kullanıcıya gösterilecek mesajı döner, başarıda null.
  Future<String?> saveMulk(Mulk m) async {
    if (m.id == null) {
      if (!isPro && mulkLimitiDoldu(mulkler)) {
        return L.t('app_state.mulk_limit', {'n': freeMulkLimit});
      }
      m.id = await db.insert('mulk', m.toMap());
      await load();
      // Yeni mülke uyan müşteri talebi varsa telefona haber ver.
      final n = eslesmelerMulk(m).where((r) => r.exact).length;
      unawaited(Bildirimler.hemenEslesme(m.id!, n, m.baslik));
      return null;
    } else {
      final eskiFiyat = mulkById(m.id)?.fiyat;
      await db.update('mulk', m.id!, m.toMap());
      await load();
      // Fiyat düştüyse bu mülke uyan müşterisi olan danışmana haber ver.
      if (eskiFiyat != null && m.fiyat > 0 && m.fiyat < eskiFiyat && m.durum == 'aktif') {
        final n = eslesmelerMulk(m).where((r) => r.exact).length;
        final f = NumberFormat.currency(locale: L.intlYerel, symbol: '₺', decimalDigits: 0);
        unawaited(Bildirimler.fiyatDustu(m.id!, n, m.baslik, f.format(eskiFiyat), f.format(m.fiyat)));
      }
      return null;
    }
  }

  Future<void> deleteMulk(int id) async {
    final silinecek = <String>[
      for (final f in mulkById(id)?.fotolar ?? const <MedyaKaydi>[]) f.ad,
      for (final v in mulkById(id)?.videolar ?? const <MedyaKaydi>[]) v.ad,
    ];
    await db.mulkuSil(id);
    await FotoDeposu.silHepsini(silinecek);
    await load();
  }

  // ---- Müşteri ----

  Future<String?> saveMusteri(Musteri m) async {
    // Sayılmayan bir kayıt (satıcı, kapanmış) sonradan alıcıya çevrilirse de sınır geçerlidir.
    final eski = musteriById(m.id);
    final yeniSayilan = sinirdaSayilir(m) && (eski == null || !sinirdaSayilir(eski));
    if (!isPro && yeniSayilan && musteriLimitiDoldu(musteriler)) {
      return L.t('app_state.musteri_limit', {'n': freeMusteriLimit});
    }
    if (m.id == null) {
      m.id = await db.insert('musteri', m.toMap());
    } else {
      await db.update('musteri', m.id!, m.toMap());
    }
    await load();
    return null;
  }

  Future<void> deleteMusteri(int id) async {
    await db.musteriyiSil(id);
    await load();
  }

  Future<void> setAsama(Musteri m, String asama) async {
    m.asama = asama;
    await db.update('musteri', m.id!, m.toMap());
    await load();
  }

  // ---- Talep ----

  Future<void> saveTalep(Talep t) async {
    if (t.id == null) {
      t.id = await db.insert('talep', t.toMap());
    } else {
      await db.update('talep', t.id!, t.toMap());
    }
    await load();
  }

  Future<void> deleteTalep(int id) async {
    await db.delete('talep', id);
    await load();
  }

  // ---- Aktivite ----

  Future<List<Aktivite>> aktiviteOf(int musteriId) async {
    final rows = await db.all('aktivite',
        where: 'musteri_id = ?', args: [musteriId], orderBy: 'tarih DESC');
    return rows.map(Aktivite.fromMap).toList();
  }

  Future<void> addAktivite(Aktivite a) async {
    await db.insert('aktivite', a.toMap());
    final id = a.musteriId;
    if (id != null && (sonTemas[id] == null || a.tarih.isAfter(sonTemas[id]!))) sonTemas[id] = a.tarih;
    if (id != null && a.mulkId != null) {
      final s = mulkIlgi[a.mulkId!] ??= {};
      s[id] = (s[id] ?? true) && a.tur == 'ilgi';
    }
    notifyListeners();
  }

  /// Müşteriyi portföye ilgilenen olarak bağlar (müşteri geçmişinde de görünür, telefona da geçer).
  Future<void> ilgiEkle(int musteriId, Mulk m) =>
      addAktivite(Aktivite(musteriId: musteriId, mulkId: m.id, tur: 'ilgi', not: m.baslik));

  Future<void> ilgiKaldir(int musteriId, int mulkId) async {
    final l = await db.all('aktivite',
        where: 'musteri_id = ? AND mulk_id = ? AND tur = ?', args: [musteriId, mulkId, 'ilgi']);
    for (final a in l) {
      await db.delete('aktivite', a['id'] as int);
    }
    await load();
  }

  // ---- Hatırlatıcı ----

  Future<void> saveHatirlatici(Hatirlatici h) async {
    if (h.id == null) {
      h.id = await db.insert('hatirlatici', h.toMap());
    } else {
      await db.update('hatirlatici', h.id!, h.toMap());
    }
    await load();
  }

  Future<void> toggleHatirlatici(Hatirlatici h) async {
    h.yapildi = !h.yapildi;
    await db.update('hatirlatici', h.id!, h.toMap());
    await load();
  }

  Future<void> deleteHatirlatici(int id) async {
    await db.delete('hatirlatici', id);
    await load();
  }

  // ---- Ajanda (randevu) ----

  Future<void> saveRandevu(Randevu r) async {
    if (r.id == null) {
      r.id = await db.insert('randevu', r.toMap());
    } else {
      await db.update('randevu', r.id!, r.toMap());
    }
    await load();
    // İlk randevuda bildirim izni sorulur; sonra bir daha rahatsız edilmez.
    if (ayar['bildirim_izin_soruldu'] != '1' && (r.hatirlatDk ?? hatirlatmaDk) > 0) {
      await setAyar('bildirim_izin_soruldu', '1');
      if (await Bildirimler.izinIste()) {
        await Bildirimler.yenidenKur(randevular, hatirlaticilar, hatirlatmaDk, mulkler: mulkler, kiralar: kiralar);
      }
    }
    // Tam dakika izni ayrıca bir kez sorulur (eski kurulumlarda da).
    if (ayar['tam_alarm_soruldu'] != '1' && (r.hatirlatDk ?? hatirlatmaDk) > 0) {
      await setAyar('tam_alarm_soruldu', '1');
      await Bildirimler.tamZamanIzniIste();
      await Bildirimler.yenidenKur(randevular, hatirlaticilar, hatirlatmaDk, mulkler: mulkler, kiralar: kiralar);
    }
  }

  Future<void> toggleRandevu(Randevu r) async {
    r.yapildi = !r.yapildi;
    await db.update('randevu', r.id!, r.toMap());
    await load();
  }

  Future<void> deleteRandevu(int id) async {
    await db.delete('randevu', id);
    await load();
  }

  // ---- Kira takibi ----

  Kira? kiraOfMulk(int? mulkId) {
    for (final k in kiralar) {
      if (k.mulkId == mulkId && k.aktif(DateTime.now())) return k;
    }
    return null;
  }

  Future<void> saveKira(Kira k) async {
    if (k.id == null) {
      k.id = await db.insert('kira', k.toMap());
    } else {
      await db.update('kira', k.id!, k.toMap());
    }
    await load();
  }

  /// Ayı ödendi/ödenmedi yapar.
  Future<void> kiraOdemesi(Kira k, int yil, int ay, bool odendi) async {
    final a = Kira.ay(yil, ay);
    odendi ? k.odenenler.add(a) : k.odenenler.remove(a);
    await db.update('kira', k.id!, k.toMap());
    await load();
  }

  Future<void> deleteKira(int id) async {
    await db.delete('kira', id);
    await load();
  }

  // ---- Eşleştirme ----

  List<MatchResult> eslesmelerMulk(Mulk m) {
    final out = <MatchResult>[];
    for (final t in talepler) {
      final r = Eslestirme.match(m, t);
      if (r != null) out.add(r);
    }
    out.sort((a, b) => b.score.compareTo(a.score));
    return out;
  }

  List<MatchResult> eslesmelerMusteri(int musteriId) {
    final out = <MatchResult>[];
    final ts = taleplerOf(musteriId);
    for (final m in mulkler) {
      for (final t in ts) {
        final r = Eslestirme.match(m, t);
        if (r != null) out.add(r);
      }
    }
    out.sort((a, b) => b.score.compareTo(a.score));
    return out;
  }

  // ---- Emsal bankası ----

  /// Kapanmış işlerden bu mülke uygun emsalleri seçer.
  List<BankComp> bankaEmsalleri(Mulk m) => EmsalBank.select(m, mulkler);

  // ---- Değerleme ----

  /// Ücretsiz planda bu ayın hakkı dolduysa mesaj döner.
  Future<String?> degerlemeHakkiMesaji() async {
    if (isPro) return null;
    final simdi = DateTime.now();
    final sayilan = await db.countSince('degerleme', 'tarih', DateTime(simdi.year, simdi.month));
    // Mülk silinince değerlemeleri de silinir; sayaç ayrıca tutulur ki hak geri gelmesin.
    final sayac = int.tryParse(ayar[_degerlemeSayaci(simdi)] ?? '') ?? 0;
    final used = sayilan > sayac ? sayilan : sayac;
    if (used >= freeDegerleme) {
      return L.t('app_state.degerleme_limit', {'n': freeDegerleme});
    }
    return null;
  }

  static String _degerlemeSayaci(DateTime t) => 'degerleme_sayac_ay_${t.year}_${t.month}';

  Future<void> kaydetDegerleme(DegerlemeKaydi k, {List<EmsalVeri>? emsaller}) async {
    await db.insert('degerleme', k.toMap());
    if (ayar['kesif_degerleme'] != '1') await setAyar('kesif_degerleme', '1'); // başlangıç görevi
    final anahtar = _degerlemeSayaci(DateTime.now());
    await setAyar(anahtar, '${(int.tryParse(ayar[anahtar] ?? '') ?? 0) + 1}');
    if (k.mulkId != null && emsaller != null) {
      await db.db.delete('emsal', where: 'mulk_id = ?', whereArgs: [k.mulkId]);
      final now = DateTime.now();
      for (final e in emsaller) {
        await db.insert('emsal', {
          'mulk_id': k.mulkId,
          'mesafe_km': e.distanceKm,
          'm2': e.areaM2,
          'fiyat': e.price,
          'bina_yasi': e.buildingAge,
          'kat': e.floor,
          'toplam_kat': e.totalFloors,
          'asansor': e.hasElevator == null ? null : (e.hasElevator! ? 1 : 0),
          'otopark': e.hasParking == null ? null : (e.hasParking! ? 1 : 0),
          'gun_once': e.ageDays,
          'tarih': now.toIso8601String(),
          'kaynak': 'danisman',
        });
      }
    }
    notifyListeners();
  }

  Future<List<DegerlemeKaydi>> degerlemelerOf(int mulkId) async {
    final rows = await db.all('degerleme',
        where: 'mulk_id = ?', args: [mulkId], orderBy: 'tarih DESC');
    return rows.map(DegerlemeKaydi.fromMap).toList();
  }

  // ---- Ayarlar ----

  Future<void> setAyar(String key, String value) async {
    await db.writeSetting(key, value);
    ayar = {...ayar, key: value};
    notifyListeners();
  }

  Future<void> setPro(bool value) => setAyar('pro', value ? '1' : '0');

  /// Profil > Ayarlar > Modüller: kapatılan bölümler ekrandan kalkar (varsayılan hepsi açık).
  static const moduller = ['kur_paneli', 'oneriler', 'analiz', 'belgeler', 'yabanci', 'tahsilat'];
  bool modul(String id) => ayar['modul_$id'] != '0';
  Future<void> setModul(String id, bool acik) => setAyar('modul_$id', acik ? '1' : '0');
}
