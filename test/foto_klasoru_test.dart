// Windows'ta fotoğraf ve videolar AppData'da durur; Belgeler'deki eskiler bir kez kopyalanır.
import 'dart:io';

import 'package:emlak_asistan/foto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory kok;
  late File eskiFoto;
  final tarih = DateTime(2026, 12, 20, 10);

  setUp(() async {
    kok = await Directory.systemTemp.createTemp('foto_klasoru_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (c) async => p.join(kok.path, c.method.contains('Support') ? 'appdata' : 'belgeler'));
    eskiFoto = File(p.join(kok.path, 'belgeler', 'mulk_foto', 'ev.jpg'));
    await eskiFoto.create(recursive: true);
    await eskiFoto.writeAsBytes([1, 2, 3]);
    await eskiFoto.setLastModified(tarih);
    await File('${eskiFoto.path}.geliyor').writeAsBytes([9]);
    FotoDeposu.appDataSinama = true;
    FotoDeposu.klasoruUnut();
  });
  tearDown(() async {
    FotoDeposu.appDataSinama = null;
    FotoDeposu.klasoruUnut();
    await kok.delete(recursive: true);
  });

  test('eski dosyalar tarihiyle AppData\'ya kopyalanır, asılları kalır, silinen geri gelmez', () async {
    final d = await FotoDeposu.klasor();
    expect(d.path, p.join(kok.path, 'appdata', 'mulk_foto'));
    final yeni = File(p.join(d.path, 'ev.jpg'));
    expect(await yeni.readAsBytes(), [1, 2, 3]);
    expect(await yeni.lastModified(), tarih);
    expect(await eskiFoto.exists(), isTrue);
    expect(await File('${yeni.path}.geliyor').exists(), isFalse);

    await FotoDeposu.sil('ev.jpg');
    FotoDeposu.klasoruUnut();
    await FotoDeposu.klasor();
    expect(await yeni.exists(), isFalse);
  });

  test('klasör açılamazsa hata saklanmaz, sonraki istekte yeniden denenir', () async {
    final engel = File(p.join(kok.path, 'appdata'));
    await engel.writeAsString('klasör değil');
    await expectLater(FotoDeposu.klasor(), throwsA(isA<FileSystemException>()));
    await engel.delete();
    expect(await (await FotoDeposu.klasor()).exists(), isTrue);
  });

  test('telefonda klasör Belgeler\'de kalır', () async {
    FotoDeposu.appDataSinama = false;
    expect((await FotoDeposu.klasor()).path, p.join(kok.path, 'belgeler', 'mulk_foto'));
  });
}
