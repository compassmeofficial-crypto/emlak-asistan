import '../tur.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../app_state.dart';
import '../main.dart' show kSurum;
import 'veri_kaynaklari.dart';
import '../widgets.dart';
import 'paywall.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _ad = TextEditingController();
  final _ofis = TextEditingController();
  final _tel = TextEditingController();
  bool _loaded = false;

  @override
  void dispose() {
    _ad.dispose();
    _ofis.dispose();
    _tel.dispose();
    super.dispose();
  }

  Future<void> _save(AppState s) async {
    await s.setAyar('ad', _ad.text.trim());
    await s.setAyar('ofis', _ofis.text.trim());
    await s.setAyar('telefon', _tel.text.trim());
    if (mounted) snack(context, 'Kaydedildi.');
  }

  Future<void> _backup(AppState s) async {
    if (!s.isPro) {
      await showPaywall(context, reason: 'Yedekleme Pro pakete dahildir.');
      return;
    }
    final f = File(s.db.path);
    if (!await f.exists()) {
      if (mounted) snack(context, 'Veritabanı dosyası bulunamadı.');
      return;
    }
    await Share.shareXFiles([XFile(f.path)], text: 'Compass Pro yedeği');
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    if (!_loaded) {
      _ad.text = s.adSoyad;
      _ofis.text = s.ofis;
      _tel.text = s.telefon;
      _loaded = true;
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Profil')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: Icon(s.isPro ? Icons.verified : Icons.workspace_premium_outlined),
              title: Text(s.isPro ? 'Pro aktif' : 'Ücretsiz plan'),
              subtitle: Text(s.isPro
                  ? 'Tüm sınırlar kaldırıldı.'
                  : '${AppState.freeMulkLimit} mülk, ${AppState.freeMusteriLimit} müşteri, '
                      'ayda ${AppState.freeDegerlemeAylik} değerleme'),
              trailing: s.isPro
                  ? null
                  : FilledButton(
                      onPressed: () => showPaywall(context),
                      child: const Text('Pro\'ya geç')),
            ),
          ),
          const SectionTitle('Sunum bilgileri'),
          const Text('PDF sunumların başlığında görünür.'),
          const SizedBox(height: 12),
          textField(_ad, 'Ad soyad'),
          textField(_ofis, 'Ofis adı'),
          textField(_tel, 'Telefon', keyboard: TextInputType.phone),
          FilledButton(onPressed: () => _save(s), child: const Text('Kaydet')),
          const SectionTitle('Veri'),
          const Text('Müşteri ve mülk verileriniz yalnızca bu cihazda saklanır.'),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _backup(s),
            icon: const Icon(Icons.backup_outlined),
            label: const Text('Veritabanını yedekle'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () {
              Navigator.pop(context);
              turIstegi.value++; // Ana kabuk dinler ve turu baştan başlatır.
            },
            icon: const Icon(Icons.tour_outlined),
            label: const Text('Turu yeniden göster'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => veriKaynaklariGoster(context),
            icon: const Icon(Icons.info_outline),
            label: const Text('Veri kaynakları ve atıflar'),
          ),
          const SizedBox(height: 16),
          Center(
            child: Text('Derleme: $kSurum',
                style: const TextStyle(fontSize: 12, color: Colors.black45)),
          ),
        ],
      ),
    );
  }
}
