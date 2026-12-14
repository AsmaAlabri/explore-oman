import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'app_settings.dart';
import 'ui_helpers.dart';
import 'widgets/app_scaffold.dart';

String _t(String en, String ar) => AppSettings.instance.isArabic ? ar : en;

/// Prefix written inside every QR code, so the scanner can tell an
/// Explore Oman landmark code from any other QR code.
const String kQrPrefix = 'EOMAN:';

final DatabaseReference landmarksRef =
    FirebaseDatabase.instance.ref('qrContent');

/// One landmark that a QR code (or the AR view) can open.
/// Stored at qrContent/<autoId>.
class Landmark {
  const Landmark({
    required this.id,
    required this.code,
    required this.nameEn,
    required this.nameAr,
    required this.historyEn,
    required this.historyAr,
    this.yearEn = '',
    this.yearAr = '',
    this.factsEn = const [],
    this.factsAr = const [],
    this.imageAsset,
    this.imageUrl,
  });

  final String id;
  final String code; // short code printed in the QR, e.g. NIZWA01
  final String nameEn;
  final String nameAr;
  final String historyEn;
  final String historyAr;
  final String yearEn;
  final String yearAr;
  final List<String> factsEn;
  final List<String> factsAr;
  final String? imageAsset; // e.g. assets/destinations/nizwa_fort.jpg
  final String? imageUrl;

  /// Photo of the landmark. Falls back to the photos already in the app
  /// for the three sample landmarks.
  String? get photoAsset {
    if (imageAsset != null && imageAsset!.isNotEmpty) return imageAsset;
    switch (code.trim().toUpperCase()) {
      case 'NIZWA01':
        return 'assets/destinations/nizwa_fort.jpg';
      case 'MOSQUE01':
        return 'assets/destinations/sultan_qaboos_grand_mosque.jpg';
      case 'HIKMAN01':
        return 'assets/destinations/bar_al_hikman.jpg';
    }
    return null;
  }

  String get payload => '$kQrPrefix$code';
  String name(bool ar) => ar && nameAr.isNotEmpty ? nameAr : nameEn;
  String history(bool ar) => ar && historyAr.isNotEmpty ? historyAr : historyEn;
  String year(bool ar) => ar && yearAr.isNotEmpty ? yearAr : yearEn;
  List<String> facts(bool ar) => ar && factsAr.isNotEmpty ? factsAr : factsEn;

  Map<String, dynamic> toMap() => {
        'code': code,
        'name_en': nameEn,
        'name_ar': nameAr,
        'history_en': historyEn,
        'history_ar': historyAr,
        'year_en': yearEn,
        'year_ar': yearAr,
        'facts_en': factsEn,
        'facts_ar': factsAr,
        if (imageAsset != null) 'imageAsset': imageAsset,
        if (imageUrl != null) 'imageUrl': imageUrl,
      };

  static List<String> _list(Object? v) =>
      v is List ? v.map((e) => e.toString()).toList() : const [];

  static Landmark fromMap(String id, Map m) => Landmark(
        id: id,
        code: m['code']?.toString() ?? '',
        nameEn: m['name_en']?.toString() ?? '',
        nameAr: m['name_ar']?.toString() ?? m['name_en']?.toString() ?? '',
        historyEn: m['history_en']?.toString() ?? '',
        historyAr: m['history_ar']?.toString() ?? m['history_en']?.toString() ?? '',
        yearEn: m['year_en']?.toString() ?? '',
        yearAr: m['year_ar']?.toString() ?? m['year_en']?.toString() ?? '',
        factsEn: _list(m['facts_en']),
        factsAr: _list(m['facts_ar']),
        imageAsset: m['imageAsset']?.toString(),
        imageUrl: m['imageUrl']?.toString(),
      );
}

Future<List<Landmark>> loadLandmarks() async {
  final v = (await landmarksRef.get()).value;
  final out = <Landmark>[];
  if (v is Map) {
    for (final e in v.entries) {
      if (e.value is Map) out.add(Landmark.fromMap(e.key.toString(), e.value as Map));
    }
  }
  out.sort((a, b) => a.nameEn.compareTo(b.nameEn));
  return out;
}

/// Accepts "EOMAN:NIZWA01" (from a scan) or just "NIZWA01" (typed).
Landmark? matchLandmark(List<Landmark> all, String raw) {
  var c = raw.trim();
  if (c.toUpperCase().startsWith(kQrPrefix)) c = c.substring(kQrPrefix.length);
  c = c.trim().toUpperCase();
  if (c.isEmpty) return null;
  for (final l in all) {
    if (l.code.trim().toUpperCase() == c) return l;
  }
  return null;
}

/// Sample landmarks so the QR scanner and AR view can be demonstrated
/// straight away. Only adds codes that do not exist yet.
Future<int> seedSampleLandmarks() async {
  const samples = <Map<String, Object>>[
    {
      'code': 'NIZWA01',
      'name_en': 'Nizwa Fort',
      'name_ar': 'قلعة نزوى',
      'year_en': '17th century',
      'year_ar': 'القرن السابع عشر',
      'history_en':
          'Nizwa Fort is one of the largest forts in Oman. It was built in the 17th century by Imam Sultan bin Saif Al Ya\'rubi and is known for its huge round tower that dominates the old town.',
      'history_ar':
          'تُعد قلعة نزوى من أكبر القلاع في عُمان. بناها الإمام سلطان بن سيف اليعربي في القرن السابع عشر، وتشتهر ببرجها الدائري الضخم المطل على المدينة القديمة.',
      'facts_en': [
        'Built by Imam Sultan bin Saif Al Ya\'rubi',
        'Its large round tower is the most recognisable part of the fort',
        'Next to the traditional Nizwa souq',
      ],
      'facts_ar': [
        'بناها الإمام سلطان بن سيف اليعربي',
        'برجها الدائري الكبير هو أبرز معالمها',
        'تقع بجوار سوق نزوى التقليدي',
      ],
    },
    {
      'code': 'MOSQUE01',
      'name_en': 'Sultan Qaboos Grand Mosque',
      'name_ar': 'جامع السلطان قابوس الأكبر',
      'year_en': 'Opened 2001',
      'year_ar': 'افتُتح عام 2001',
      'history_en':
          'The Sultan Qaboos Grand Mosque in Muscat is one of Oman\'s most recognisable landmarks. It opened in 2001 and mixes Islamic and Omani architecture.',
      'history_ar':
          'جامع السلطان قابوس الأكبر في مسقط من أبرز معالم عُمان. افتُتح عام 2001 ويجمع بين العمارة الإسلامية والعُمانية.',
      'facts_en': [
        'Opened in 2001',
        'Open to visitors outside prayer times, with modest dress',
        'Famous for its large prayer hall and gardens',
      ],
      'facts_ar': [
        'افتُتح عام 2001',
        'مفتوح للزوار خارج أوقات الصلاة مع الالتزام باللباس المحتشم',
        'مشهور بقاعة الصلاة الكبيرة وحدائقه',
      ],
    },
    {
      'code': 'HIKMAN01',
      'name_en': 'Bar Al Hikman',
      'name_ar': 'بر الحكمان',
      'year_en': 'Natural heritage',
      'year_ar': 'تراث طبيعي',
      'history_en':
          'Bar Al Hikman is a coastal peninsula on the Arabian Sea. Its mudflats and shallow waters are an important stop for migrating shorebirds.',
      'history_ar':
          'بر الحكمان شبه جزيرة ساحلية على بحر العرب. تُعد سواحله الطينية ومياهه الضحلة محطة مهمة للطيور المهاجرة.',
      'facts_en': [
        'Important area for migrating shorebirds',
        'Quiet, remote coastline',
      ],
      'facts_ar': [
        'منطقة مهمة للطيور الساحلية المهاجرة',
        'ساحل هادئ ونائي',
      ],
    },
  ];

  final existing = await loadLandmarks();
  final codes = existing.map((l) => l.code.toUpperCase()).toSet();
  var added = 0;
  for (final s in samples) {
    if (codes.contains(s['code'].toString().toUpperCase())) continue;
    await landmarksRef.push().set(s);
    added++;
  }
  return added;
}

// ---------------------------------------------------------------------
// Tourist: what a scanned code shows
// ---------------------------------------------------------------------
/// Photo of a landmark (asset, or network image, or nothing).
class LandmarkPhoto extends StatelessWidget {
  const LandmarkPhoto({
    super.key,
    required this.landmark,
    this.height = 180,
    this.radius = 16,
  });

  final Landmark landmark;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    Widget? img;
    final asset = landmark.photoAsset;
    if (asset != null) {
      img = Image.asset(asset,
          height: height,
          width: double.infinity,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => const SizedBox.shrink());
    } else if (landmark.imageUrl != null && landmark.imageUrl!.isNotEmpty) {
      img = Image.network(landmark.imageUrl!,
          height: height,
          width: double.infinity,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => const SizedBox.shrink());
    }
    if (img == null) return const SizedBox.shrink();
    return ClipRRect(borderRadius: BorderRadius.circular(radius), child: img);
  }
}

class LandmarkInfoPage extends StatelessWidget {
  const LandmarkInfoPage({super.key, required this.landmark});

  final Landmark landmark;

  @override
  Widget build(BuildContext context) {
    final ar = AppSettings.instance.isArabic;
    final facts = landmark.facts(ar);
    final hasPhoto =
        landmark.photoAsset != null || (landmark.imageUrl ?? '').isNotEmpty;
    return ListScaffold(
      title: _t('Landmark', 'المعلم'),
      showBackButton: true,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Hero: photo with the name written on top of it.
            ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: SizedBox(
                height: 240,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Colors.brown.shade400, Colors.brown.shade800],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                      child: const Icon(Icons.account_balance,
                          color: Colors.white24, size: 90),
                    ),
                    if (hasPhoto)
                      LandmarkPhoto(landmark: landmark, height: 240, radius: 0),
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Colors.black.withOpacity(0.78)],
                          stops: const [0.4, 1],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 18,
                      right: 18,
                      bottom: 16,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (landmark.year(ar).isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.amber,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(landmark.year(ar),
                                  style: const TextStyle(
                                      color: Colors.black87,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold)),
                            ),
                          const SizedBox(height: 8),
                          Text(landmark.name(ar),
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 26,
                                  fontWeight: FontWeight.bold,
                                  height: 1.1)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            // History card.
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: context.cardSurfaceColor,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Icon(Icons.history_edu, color: Colors.brown[600]),
                    const SizedBox(width: 8),
                    Text(_t('History', 'التاريخ'),
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: context.primaryTextColor)),
                  ]),
                  const SizedBox(height: 10),
                  Text(landmark.history(ar),
                      style: TextStyle(
                          fontSize: 15, height: 1.55, color: context.primaryTextColor)),
                ],
              ),
            ),
            if (facts.isNotEmpty) ...[
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: context.cardSurfaceColor,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Icon(Icons.lightbulb_outline, color: Colors.brown[600]),
                      const SizedBox(width: 8),
                      Text(_t('Quick facts', 'معلومات سريعة'),
                          style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: context.primaryTextColor)),
                    ]),
                    const SizedBox(height: 10),
                    for (var i = 0; i < facts.length; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            CircleAvatar(
                              radius: 11,
                              backgroundColor: Colors.brown[600],
                              child: Text('${i + 1}',
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold)),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(facts[i],
                                  style: TextStyle(
                                      fontSize: 14.5,
                                      height: 1.4,
                                      color: context.primaryTextColor)),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------
// Admin: manage QR content
// ---------------------------------------------------------------------
class ManageQrPage extends StatelessWidget {
  const ManageQrPage({super.key});

  void _showQr(BuildContext context, Landmark l) {
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(l.nameEn),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              color: Colors.white,
              padding: const EdgeInsets.all(12),
              child: QrImageView(data: l.payload, size: 220),
            ),
            const SizedBox(height: 10),
            SelectableText('${l.payload}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(
              _t('Print this or show it on a screen, then scan it from the QR Scanner.',
                  'اطبع الرمز أو اعرضه على الشاشة ثم امسحه من ماسح الرموز.'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(_t('Close', 'إغلاق')),
          ),
        ],
      ),
    );
  }

  Future<void> _delete(BuildContext context, Landmark l) async {
    final ok = await confirmAction(
      context,
      title: _t('Delete this landmark?', 'حذف هذا المعلم؟'),
      message: _t('The QR code for "${l.nameEn}" will stop working.',
          'سيتوقف رمز QR الخاص بـ "${l.nameEn}" عن العمل.'),
      confirmLabel: _t('Delete', 'حذف'),
      danger: true,
    );
    if (ok) await landmarksRef.child(l.id).remove();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.listBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.brown[900],
        foregroundColor: Colors.white,
        centerTitle: true,
        title: Text(_t('QR Codes', 'رموز QR')),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'seed') {
                final n = await seedSampleLandmarks();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text(_t('Added $n sample landmarks.',
                          'تمت إضافة $n معالم تجريبية.'))));
                }
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                  value: 'seed',
                  child: Text(_t('Add sample landmarks', 'إضافة معالم تجريبية'))),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: Colors.brown[800],
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: Text(_t('Add landmark', 'إضافة معلم')),
        onPressed: () => Navigator.push(
            context, MaterialPageRoute(builder: (_) => const LandmarkFormPage())),
      ),
      body: StreamBuilder<DatabaseEvent>(
        stream: landmarksRef.onValue,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final v = snap.data?.snapshot.value;
          final items = <Landmark>[];
          if (v is Map) {
            for (final e in v.entries) {
              if (e.value is Map) {
                items.add(Landmark.fromMap(e.key.toString(), e.value as Map));
              }
            }
          }
          items.sort((a, b) => a.nameEn.compareTo(b.nameEn));
          if (items.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _t('No landmarks yet. Tap "Add landmark", or use the menu to add samples.',
                      'لا توجد معالم بعد. اضغط "إضافة معلم" أو أضف معالم تجريبية من القائمة.'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: context.secondaryTextColor),
                ),
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
            itemCount: items.length,
            itemBuilder: (_, i) {
              final l = items[i];
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: context.surfaceColor,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                        color: Colors.black.withOpacity(0.06),
                        blurRadius: 6,
                        offset: const Offset(0, 2)),
                  ],
                ),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Colors.brown[100],
                    child: Icon(Icons.qr_code_2, color: Colors.brown[800]),
                  ),
                  title: Text(l.nameEn,
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: context.primaryTextColor)),
                  subtitle: Text(l.payload,
                      style: TextStyle(color: context.secondaryTextColor)),
                  onTap: () => _showQr(context, l),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit, color: Colors.brown),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => LandmarkFormPage(existing: l)),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, color: Colors.red),
                        onPressed: () => _delete(context, l),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class LandmarkFormPage extends StatefulWidget {
  const LandmarkFormPage({super.key, this.existing});

  final Landmark? existing;

  @override
  State<LandmarkFormPage> createState() => _LandmarkFormPageState();
}

class _LandmarkFormPageState extends State<LandmarkFormPage> {
  final _form = GlobalKey<FormState>();
  late final _code = TextEditingController(text: widget.existing?.code);
  late final _nameEn = TextEditingController(text: widget.existing?.nameEn);
  late final _nameAr = TextEditingController(text: widget.existing?.nameAr);
  late final _yearEn = TextEditingController(text: widget.existing?.yearEn);
  late final _yearAr = TextEditingController(text: widget.existing?.yearAr);
  late final _histEn = TextEditingController(text: widget.existing?.historyEn);
  late final _histAr = TextEditingController(text: widget.existing?.historyAr);
  late final _factsEn =
      TextEditingController(text: widget.existing?.factsEn.join('\n'));
  late final _factsAr =
      TextEditingController(text: widget.existing?.factsAr.join('\n'));
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_code, _nameEn, _nameAr, _yearEn, _yearAr, _histEn, _histAr, _factsEn, _factsAr]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _req(String? v) =>
      (v == null || v.trim().isEmpty) ? _t('Required', 'مطلوب') : null;

  List<String> _lines(TextEditingController c) => c.text
      .split('\n')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();

  InputDecoration _dec(String label) => InputDecoration(
        labelText: label,
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      );

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final code = _code.text.trim().toUpperCase().replaceAll(' ', '');
      final all = await loadLandmarks();
      final clash = all.any((l) =>
          l.code.toUpperCase() == code && l.id != widget.existing?.id);
      if (clash) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(_t('This code is already used.', 'هذا الرمز مستخدم بالفعل.'))));
        return;
      }
      final data = Landmark(
        id: widget.existing?.id ?? '',
        code: code,
        nameEn: _nameEn.text.trim(),
        nameAr: _nameAr.text.trim().isEmpty ? _nameEn.text.trim() : _nameAr.text.trim(),
        historyEn: _histEn.text.trim(),
        historyAr: _histAr.text.trim().isEmpty ? _histEn.text.trim() : _histAr.text.trim(),
        yearEn: _yearEn.text.trim(),
        yearAr: _yearAr.text.trim(),
        factsEn: _lines(_factsEn),
        factsAr: _lines(_factsAr),
      ).toMap();
      if (widget.existing == null) {
        await landmarksRef.push().set(data);
      } else {
        await landmarksRef.child(widget.existing!.id).set(data);
      }
      if (!mounted) return;
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Could not save: $e')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.listBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.brown[900],
        foregroundColor: Colors.white,
        centerTitle: true,
        title: Text(widget.existing == null
            ? _t('Add landmark', 'إضافة معلم')
            : _t('Edit landmark', 'تعديل المعلم')),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _code,
                  textCapitalization: TextCapitalization.characters,
                  decoration: _dec(_t('Short code (e.g. NIZWA01)', 'الرمز المختصر (مثل NIZWA01)')),
                  validator: _req,
                ),
                const SizedBox(height: 10),
                TextFormField(controller: _nameEn, decoration: _dec('Name (English)'), validator: _req),
                const SizedBox(height: 10),
                TextFormField(
                    controller: _nameAr,
                    textDirection: TextDirection.rtl,
                    decoration: _dec('الاسم (Arabic)')),
                const SizedBox(height: 10),
                TextFormField(controller: _yearEn, decoration: _dec('Year / period (English)')),
                const SizedBox(height: 10),
                TextFormField(
                    controller: _yearAr,
                    textDirection: TextDirection.rtl,
                    decoration: _dec('الفترة (Arabic)')),
                const SizedBox(height: 10),
                TextFormField(
                    controller: _histEn,
                    maxLines: 5,
                    decoration: _dec('History (English)'),
                    validator: _req),
                const SizedBox(height: 10),
                TextFormField(
                    controller: _histAr,
                    maxLines: 5,
                    textDirection: TextDirection.rtl,
                    decoration: _dec('التاريخ (Arabic)')),
                const SizedBox(height: 10),
                TextFormField(
                    controller: _factsEn,
                    maxLines: 4,
                    decoration: _dec('Quick facts (English, one per line)')),
                const SizedBox(height: 10),
                TextFormField(
                    controller: _factsAr,
                    maxLines: 4,
                    textDirection: TextDirection.rtl,
                    decoration: _dec('معلومات سريعة (Arabic، سطر لكل معلومة)')),
                const SizedBox(height: 22),
                SizedBox(
                  height: 50,
                  child: ElevatedButton(
                    onPressed: _saving ? null : _save,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.brown[800],
                      foregroundColor: Colors.white,
                    ),
                    child: _saving
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : Text(_t('Save', 'حفظ')),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// True when the signed-in user is an admin (one lookup).
Future<bool> isCurrentUserAdmin() async {
  final uid = FirebaseAuth.instance.currentUser?.uid;
  if (uid == null) return false;
  try {
    final v = (await FirebaseDatabase.instance.ref('users/$uid/role').get()).value;
    return v?.toString() == 'admin';
  } catch (_) {
    return false;
  }
}