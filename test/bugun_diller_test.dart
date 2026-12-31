// Bugün sayfası dar pencerede hiçbir dilde taşmaz.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:emlak_asistan/app_state.dart';
import 'package:emlak_asistan/db.dart';
import 'package:emlak_asistan/foto.dart';
import 'package:emlak_asistan/l10n.dart';
import 'package:emlak_asistan/masaustu/ag/ag_motor.dart';
import 'package:emlak_asistan/masaustu/bugun.dart';
import 'package:emlak_asistan/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final _resim = Platform.environment['RESIM_KLASORU'] ?? '';

void main() {
  setUpAll(initializeDateFormatting);
  tearDown(L.sinamaDosyadan);

  testWidgets('Bugün sayfası hiçbir dilde taşmaz', (t) async {
    // Programın 1360 genişliğindeki penceresinde sayfaya kalan yer.
    t.view.physicalSize = const Size(1070, 660);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    Renk.koyu = true;
    late AppState s;
    late Directory kok;
    await t.runAsync(() async {
      for (final a in ['DejaVu', 'Roboto', 'Segoe UI']) {
        final l = FontLoader(a);
        for (final x in ['assets/fonts/DejaVuSans.ttf', 'assets/fonts/DejaVuSans-Bold.ttf']) {
          l.addFont(Future.value(ByteData.sublistView(File(x).readAsBytesSync())));
        }
        await l.load();
      }
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      kok = await Directory.systemTemp.createTemp('bugun_');
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => kok.path,
      );
      FotoDeposu.klasoruUnut();
      s = AppState(await Db.open(path: p.join(kok.path, 'h.db')));
      await s.load();
      await s.setPro(true);
      AgMotor.ornek.kokKlasor = kok;
      await AgMotor.ornek.baslat(s);
    });
    final tasan = <String>{};
    final eski = FlutterError.onError;
    var dil = '';
    FlutterError.onError = (d) {
      if ('${d.exception}'.contains('overflowed')) {
        tasan.add('$dil ${'${d.exception}'.split('\n').first}');
      } else if (!'${d.exception}'.contains('openstreetmap')) {
        eski?.call(d);
      }
    };
    final ekran = GlobalKey();
    for (final k in kDiller) {
      dil = k.kod;
      L.sinamaDosyadan(dil);
      await t.pumpWidget(
        RepaintBoundary(
          key: ekran,
          child: MultiProvider(
            key: ValueKey(dil),
            providers: [
              ChangeNotifierProvider.value(value: s),
              ChangeNotifierProvider<AgMotor>.value(value: AgMotor.ornek),
            ],
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: tasarimTemasi(koyu: true),
              builder: (_, c) => Directionality(textDirection: L.yon, child: c!),
              home: const Scaffold(body: Padding(padding: EdgeInsets.all(4), child: MBugun())),
            ),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 300));
      if (_resim.isNotEmpty) {
        await t.runAsync(() async {
          final r = await (ekran.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
          await File(
            '$_resim/$dil.png',
          ).writeAsBytes((await r.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
        });
      }
    }
    await t.pumpWidget(const SizedBox());
    FlutterError.onError = eski;
    await t.runAsync(() async {
      await AgMotor.ornek.sifirla();
      await s.db.db.close();
      await kok.delete(recursive: true);
    });
    expect(tasan, isEmpty);
  });
}
