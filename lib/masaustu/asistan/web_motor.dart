import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:webview_flutter/webview_flutter.dart' as mac;
import 'package:webview_flutter_windows/webview_flutter_windows.dart' as win;

/// Program içi tarayıcının motoru: Windows'ta WebView2, Mac'te WKWebView. Ekranlar hangisi olduğunu bilmez.
abstract class WebMotor {
  factory WebMotor() => Platform.isMacOS ? _MacMotor() : _WinMotor();

  Stream<String> get url;
  Stream<String> get baslik;
  Stream<bool> get yukleniyor;
  Stream<({bool geri, bool ileri})> get gecmis;

  /// İndirilen dosyanın bilgisayardaki yolu.
  Stream<String> get indirilen;

  bool get acik;
  Future<void> baslat();
  Future<void> git(String adres);
  Future<void> geri();
  Future<void> ileri();
  Future<void> yenile();

  /// Betiğin sonucu: yazı, sayı, liste ya da Map.
  Future<Object?> betik(String js);
  Widget gorunum();
  Future<void> kapat();
}

class _WinMotor implements WebMotor {
  final _c = win.WebviewController();

  @override
  Stream<String> get url => _c.url;
  @override
  Stream<String> get baslik => _c.title;
  @override
  Stream<bool> get yukleniyor => _c.loadingState.map((s) => s == win.LoadingState.loading);
  @override
  Stream<({bool geri, bool ileri})> get gecmis => _c.historyChanged.map((h) => (geri: h.canGoBack, ileri: h.canGoForward));
  @override
  Stream<String> get indirilen => _c.onDownloadEvent
      .where((e) => e.kind == win.WebviewDownloadEventKind.downloadCompleted && e.resultFilePath.isNotEmpty)
      .map((e) => e.resultFilePath);
  @override
  bool get acik => _c.value.isInitialized;
  @override
  Future<void> baslat() => _c.initialize();
  @override
  Future<void> git(String adres) => _c.loadUrl(adres);
  @override
  Future<void> geri() => _c.goBack();
  @override
  Future<void> ileri() => _c.goForward();
  @override
  Future<void> yenile() => _c.reload();
  @override
  Future<Object?> betik(String js) async => await _c.executeScript(js);
  @override
  Widget gorunum() => win.Webview(_c);
  @override
  Future<void> kapat() => _c.dispose();
}

/// Mac'te adresi belge olan bağlantı sayfada açılmaz, indirilir.
bool belgeAdresi(Uri u) =>
    (u.scheme == 'https' || u.scheme == 'http') &&
    const {'.pdf', '.doc', '.docx', '.xls', '.xlsx', '.ppt', '.pptx', '.zip', '.rar', '.csv', '.udf'}.contains(p.extension(u.path).toLowerCase());

/// Mac'te betik sonucu her zaman yazı olarak alınır: Map ve listeler böylece eksiksiz gelir.
Object? betikSonucu(Object? r) {
  if (r is! String) return r;
  try {
    return jsonDecode(r);
  } catch (_) {
    return r;
  }
}

class _MacMotor implements WebMotor {
  final _c = mac.WebViewController();
  final _url = StreamController<String>.broadcast();
  final _baslik = StreamController<String>.broadcast();
  final _yuk = StreamController<bool>.broadcast();
  final _gecmis = StreamController<({bool geri, bool ileri})>.broadcast();
  final _ind = StreamController<String>.broadcast();
  bool _acik = false;

  @override
  Stream<String> get url => _url.stream;
  @override
  Stream<String> get baslik => _baslik.stream;
  @override
  Stream<bool> get yukleniyor => _yuk.stream;
  @override
  Stream<({bool geri, bool ileri})> get gecmis => _gecmis.stream;
  @override
  Stream<String> get indirilen => _ind.stream;
  @override
  bool get acik => _acik;

  void _yaz<T>(StreamController<T> c, T v) {
    if (!c.isClosed) c.add(v);
  }

  @override
  Future<void> baslat() async {
    await _c.setJavaScriptMode(mac.JavaScriptMode.unrestricted);
    await _c.setNavigationDelegate(
      mac.NavigationDelegate(
        onPageStarted: (u) {
          _yaz(_url, u);
          _yaz(_yuk, true);
        },
        onUrlChange: (d) {
          if (d.url != null) _yaz(_url, d.url!);
          unawaited(_durum());
        },
        onPageFinished: (u) {
          _yaz(_url, u);
          _yaz(_yuk, false);
          unawaited(_durum());
        },
        onWebResourceError: (e) {
          if (e.isForMainFrame ?? false) _yaz(_yuk, false);
        },
        onNavigationRequest: (r) {
          final u = Uri.tryParse(r.url);
          if (u == null || !belgeAdresi(u)) return mac.NavigationDecision.navigate;
          unawaited(_indir(u));
          return mac.NavigationDecision.prevent;
        },
      ),
    );
    _acik = true;
  }

  Future<void> _durum() async {
    try {
      _yaz(_gecmis, (geri: await _c.canGoBack(), ileri: await _c.canGoForward()));
      _yaz(_baslik, await _c.getTitle() ?? '');
    } catch (_) {}
  }

  Future<void> _indir(Uri u) async {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final r = await (await c.getUrl(u)).close();
      if (r.statusCode != 200) return;
      final d = await (await getTemporaryDirectory()).createTemp('belge');
      final ad = p.basename(Uri.decodeComponent(u.path)).replaceAll(RegExp(r'[:/\\]'), ' ');
      final f = File(p.join(d.path, ad));
      await r.pipe(f.openWrite());
      _yaz(_ind, f.path);
    } catch (_) {
    } finally {
      c.close(force: true);
    }
  }

  @override
  Future<void> git(String adres) => _c.loadRequest(Uri.parse(adres));
  @override
  Future<void> geri() => _c.goBack();
  @override
  Future<void> ileri() => _c.goForward();
  @override
  Future<void> yenile() => _c.reload();
  @override
  Future<Object?> betik(String js) async {
    final ifade = js.trim().replaceFirst(RegExp(r';$'), '');
    return betikSonucu(await _c.runJavaScriptReturningResult('JSON.stringify($ifade)'));
  }

  @override
  Widget gorunum() => mac.WebViewWidget(controller: _c);

  @override
  Future<void> kapat() async {
    _acik = false;
    try {
      await _c.loadHtmlString(''); // ses ve video dursun
    } catch (_) {}
    for (final c in [_url, _baslik, _yuk, _gecmis, _ind]) {
      await c.close();
    }
  }
}
