// Bilgisayardan gelenler telefonda doğru görünür: sonradan inen fotoğraf ve haritadan eklenen "ilgi" kaydı.
import 'dart:convert';
import 'dart:io';

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/foto.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/models.dart';
import 'package:emlak_asistan/screens/customers_screen.dart';
import 'package:emlak_asistan/tel/tel_esitleyici.dart';
import 'package:emlak_asistan/tel/tel_istemci.dart';
import 'package:emlak_asistan/tel/tel_sertifika.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(initializeDateFormatting);
  testWidgets('kayıttan sonra inen fotoğraf boş kutuda kalmaz; ilgi kaydı adıyla görünür', (t) async {
    late Directory kok;
    late AppState s;
    late HttpServer pc;
    final resim = await t.runAsync(() => File('assets/logo/amblem_ikon.png').readAsBytes());
    var hazir = false;
    await t.runAsync(() async {
      HttpOverrides.global = null;
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      kok = await Directory.systemTemp.createTemp('gelen_');
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'), (_) async => kok.path);
      await FotoDeposu.klasor();
      const anahtar = '0123456789abcdef0123';
      final kimlik = TelSertifika.uret();
      pc = await HttpServer.bindSecure(InternetAddress.loopbackIPv4, 0, kimlik.sunucu());
      pc.listen((r) async {
        await r.drain<void>();
        if (r.uri.path == '/tel/medya/ev.png') {
          // Bilgisayara da henüz ulaşmamış olabilir.
          if (hazir) {
            r.response.add(resim!);
          } else {
            r.response.statusCode = 404;
          }
        } else {
          r.response.write(jsonEncode(r.uri.path == '/tel/durum'
              ? {'ozet': TelSabit.anahtarOzeti(anahtar)}
              : {'degisimler': [], 'eksik': []}));
        }
        await r.response.close();
      });
      s = AppState(await Db.open(path: p.join(kok.path, 'tel.db')));
      await s.load();
      await s.saveMusteri(Musteri(ad: 'Örnek Selim', tur: 'alici'));
      await s.saveMulk(Mulk(baslik: 'Örnek ev', fotolar: [const MedyaKaydi('ev.png', 'salon')]));
      await s.addAktivite(Aktivite(musteriId: s.musteriler.single.id, mulkId: s.mulkler.single.id, tur: 'ilgi', not: 'Örnek ev'));
      for (final e in {'yetki_no': '3400001', 'tel_pc_anahtar': anahtar, 'tel_pc_iz': kimlik.iz, 'tel_pc_adres': '127.0.0.1:${pc.port}'}.entries) {
        await s.setAyar(e.key, e.value);
      }
    });
    Future<void> don() async {
      for (var i = 0; i < 8; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    await t.pumpWidget(const MaterialApp(home: MulkFoto('ev.png')));
    await t.runAsync(() async {
      await TelIstemci.ornek.baslat(s);
      await TelIstemci.ornek.esitle();
    });
    await don();
    expect(find.byIcon(Icons.image_not_supported_outlined), findsOneWidget);
    hazir = true;
    await t.runAsync(TelIstemci.ornek.esitle);
    await don();
    expect(find.byIcon(Icons.image_not_supported_outlined), findsNothing);

    await t.pumpWidget(ChangeNotifierProvider.value(
        value: s, child: MaterialApp(home: MusteriDetailScreen(id: s.musteriler.single.id!))));
    await don();
    await t.scrollUntilVisible(find.text(L.t('customers.ilgi')), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('İlgileniyor'), findsOneWidget);
    expect(find.text('ilgi'), findsNothing);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(() => pc.close(force: true));
  });
}
