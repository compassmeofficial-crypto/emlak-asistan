import 'l10n.dart';
import 'package:flutter/material.dart';

import 'adres.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import 'models.dart' show Mulk;
import 'theme.dart';
import 'tutar.dart';
import 'ui.dart' show AltinCizgi;

NumberFormat? _tlBicim;
String? _tlYerel;

/// Para biçimi: ₺ simgesi sabit, ayraçlar seçili dile göre.
String tl(num v) {
  if (_tlBicim == null || _tlYerel != L.intlYerel) {
    _tlYerel = L.intlYerel;
    _tlBicim = NumberFormat.currency(locale: L.intlYerel, symbol: '₺', decimalDigits: 0);
  }
  return _tlBicim!.format(v);
}

/// Değerleme çıktılarını yuvarlayarak gösterir (varsayılan 10.000 ₺).
String tlRound(num v, {int step = 10000}) => tl((v / step).round() * step);

String fmtDate(DateTime d) => DateFormat('d MMM y', L.intlYerel).format(d);
String fmtDateTime(DateTime d) => DateFormat('d MMM y HH:mm', L.intlYerel).format(d);

/// Arapça (٠-٩) ve Farsça (۰-۹) rakamları ile ayraçlarını Latin karşılığına çevirir
/// (Farsça/Arapça dilinde biçimlenmiş ya da yazılmış sayılar da okunabilsin).
String latinRakam(String s) {
  final b = StringBuffer();
  for (final c in s.runes) {
    if (c >= 0x0660 && c <= 0x0669) {
      b.writeCharCode(c - 0x0660 + 48);
    } else if (c >= 0x06F0 && c <= 0x06F9) {
      b.writeCharCode(c - 0x06F0 + 48);
    } else if (c == 0x066B) {
      b.write(','); // ondalık ayracı
    } else if (c != 0x066C && c != 0x200E && c != 0x200F && c != 0x061C) {
      b.writeCharCode(c); // binlik ayracı ve yön işaretleri atlanır
    }
  }
  return b.toString();
}

/// Yüzde, oran, süre gibi küçük sayıları okur ("85,5", "85.5"). Para ve m² için [tutarOku].
double? parseNum(String input) {
  var s = latinRakam(input).trim().replaceAll(' ', '');
  if (s.isEmpty) return null;
  if (s.contains(',')) {
    s = s.replaceAll('.', '').replaceAll(',', '.');
  } else if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(s)) {
    s = s.replaceAll('.', '');
  }
  return double.tryParse(s);
}

/// WhatsApp için ülke kodlu numara (Türkiye varsayılır).
String waNumber(String phone) {
  var d = latinRakam(phone).replaceAll(RegExp(r'\D'), '');
  if (d.startsWith('00')) d = d.substring(2);
  if (d.startsWith('0')) {
    d = '90${d.substring(1)}';
  } else if (d.length == 10) {
    d = '90$d';
  }
  return d;
}

void snack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Gizlilik politikası (Play: mağaza sayfasında ve uygulama içinde bağlantı zorunlu).
const kGizlilikAdresi =
    'https://compasspro.com.tr/gizlilik/';

Future<void> openUri(BuildContext context, Uri uri) async {
  try {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) snack(context, L.t('widgets.acilamadi'));
  } catch (_) {
    if (context.mounted) snack(context, L.t('widgets.acilamadi'));
  }
}

Future<bool> confirm(BuildContext context, String message,
    {String? okLabel}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      content: Text(message),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(L.t('widgets.vazgec'))),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, true), child: Text(okLabel ?? L.t('widgets.sil'))),
      ],
    ),
  );
  return r ?? false;
}

/// Metin alanı; liste içinde alt boşluk bırakır. [para]: yazarken binlikleri ayrılan tutar ya da m².
Widget textField(
  TextEditingController c,
  String label, {
  String? suffix,
  bool number = false,
  bool para = false,
  bool required = false,
  int lines = 1,
  TextInputType? keyboard,
  ValueChanged<String>? onChanged,
  FormFieldValidator<String>? validator,
}) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: c,
      onChanged: onChanged,
      maxLines: lines,
      inputFormatters: para ? const [TutarBicimi()] : null,
      keyboardType: keyboard ??
          (number || para
              ? const TextInputType.numberWithOptions(decimal: true)
              : TextInputType.text),
      decoration: InputDecoration(
        // Uzun etiket (ör. dar alanda Fransızca) "…" ile kesilmez, sığacak kadar küçülür.
        label: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(label),
        ),
        suffixText: suffix,
        border: const OutlineInputBorder(),
      ),
      validator: validator ?? (required
          ? (v) {
              if (v == null || v.trim().isEmpty) return L.t('widgets.zorunlu_alan');
              if ((number && parseNum(v) == null) || (para && tutarOku(v) == null)) return L.t('widgets.sayi_girin');
              return null;
            }
          : null),
    ),
  );
}

/// Küçük seçenek kümeleri için seçim çipleri.
class ChipSelect extends StatelessWidget {
  const ChipSelect({
    super.key,
    required this.label,
    required this.options,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final Map<String, String> options;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: options.entries
                .map((e) => ChoiceChip(
                      label: Text(e.value),
                      selected: value == e.key,
                      onSelected: (_) => onChanged(e.key),
                    ))
                .toList(),
          ),
        ],
      ),
    );
  }
}

/// Mülkün manzarası; boş = bilinmiyor.
Map<String, String> get manzaraSecenekleri =>
    {'': L.t('widgets.bilinmiyor'), for (final k in Mulk.manzaraIsareti.keys) k: L.t('manzara.$k')};

/// "Bilinmiyor / Var / Yok" üçlü seçimi (null = bilinmiyor).
Map<String, String> get triOptions => {'?': L.t('widgets.bilinmiyor'), '1': L.t('widgets.var'), '0': L.t('widgets.yok')};

String triOf(bool? v) => v == null ? '?' : (v ? '1' : '0');
bool? triToBool(String v) => v == '?' ? null : v == '1';

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 22, 2, 10),
      // Başlık ve düğme yan yana sığmazsa düğme alta iner (uzun dillerde başlık harf harf bölünüyordu).
      child: OverflowBar(
        alignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(width: 4, height: 18, child: AltinCizgi()),
            const SizedBox(width: 10),
            Flexible(
            child: Text(text,
                style: TextStyle(
                    fontFamily: Yazi.serif,
                    fontWeight: FontWeight.w700,
                    fontSize: 17,
                    color: Renk.lacivert)),
            ),
          ]),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

class KeyValue extends StatelessWidget {
  const KeyValue(this.k, this.v, {super.key});
  final String k;
  final String v;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
              width: 120,
              child: Text(k, style: Theme.of(context).textTheme.bodyMedium)),
          Expanded(
              child: Text(v,
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }
}

/// Yazdıkça öneri veren alan. Listede olmayan bir değer de yazılabilir.
/// [secenekler] her seferinde güncel listeyi verir (ilçe, seçilen ile göre değişir).
class OneriAlani extends StatefulWidget {
  const OneriAlani({
    super.key,
    required this.controller,
    required this.label,
    required this.secenekler,
    this.onSecildi,
  });

  final TextEditingController controller;
  final String label;
  final List<String> Function() secenekler;
  final ValueChanged<String>? onSecildi;

  @override
  State<OneriAlani> createState() => _OneriAlaniState();
}

class _OneriAlaniState extends State<OneriAlani> {
  final _odak = FocusNode();

  @override
  void dispose() {
    _odak.dispose();
    super.dispose();
  }

  /// Alanın altında (klavye hariç) ve üstünde kalan boşluğa göre listenin yönü ve yüksekliği.
  (OptionsViewOpenDirection, double) _yon(BuildContext context) {
    final mq = MediaQuery.of(context); // klavye açılıp kapanınca yeniden hesaplanır
    final kutu = context.findRenderObject();
    if (kutu is! RenderBox || !kutu.hasSize) return (OptionsViewOpenDirection.down, 280);
    // Yan ekranda arayüz küçültülür: konum ekranın değil sayfanın ölçüsündedir.
    final ust = kutu.localToGlobal(Offset.zero, ancestor: Overlay.maybeOf(context)?.context.findRenderObject()).dy;
    final alt = mq.size.height - mq.viewInsets.bottom - (ust + kutu.size.height);
    final yukari = ust - mq.padding.top - 56; // 56: uygulama çubuğu
    if (alt < 180 && yukari > alt) {
      return (OptionsViewOpenDirection.up, (yukari - 8).clamp(120, 280).toDouble());
    }
    return (OptionsViewOpenDirection.down, (alt - 8).clamp(120, 280).toDouble());
  }

  @override
  Widget build(BuildContext context) {
    final (yon, enYuksek) = _yon(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: RawAutocomplete<String>(
        optionsViewOpenDirection: yon,
        textEditingController: widget.controller,
        focusNode: _odak,
        optionsBuilder: (v) => Adres.filtrele(widget.secenekler(), v.text, sinir: 100000),
        onSelected: widget.onSecildi,
        fieldViewBuilder: (context, c, focus, _) => TextFormField(
          controller: c,
          focusNode: focus,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: widget.label,
            // Ok işareti: dokununca tüm liste açılır; isteyen yazarak da süzer.
            suffixIcon: const Icon(Icons.arrow_drop_down),
          ),
        ),
        optionsViewBuilder: (context, onSelected, options) => Align(
          alignment: yon == OptionsViewOpenDirection.up ? Alignment.bottomLeft : Alignment.topLeft,
          child: Material(
            elevation: 6,
            borderRadius: BorderRadius.circular(12),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: enYuksek, maxWidth: 420),
              child: ListView.builder(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                itemCount: options.length,
                itemBuilder: (context, i) {
                  final o = options.elementAt(i);
                  return ListTile(dense: true, title: Text(o), onTap: () => onSelected(o));
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
