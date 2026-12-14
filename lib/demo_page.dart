import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

import 'app_settings.dart';
import 'explore.dart';
import 'qr_content.dart';
import 'qr_scanner.dart';
import 'recommendations.dart';
import 'widgets/app_scaffold.dart';

String _t(String en, String ar) => AppSettings.instance.isArabic ? ar : en;

// ---------------------------------------------------------------------
// REVIEW DEMO PAGE
// One screen to show the three smart features during the final review:
//   1. QR code scanner      2. Augmented reality view
//   3. Smart recommendation system (with the score of every suggestion)
// ---------------------------------------------------------------------
class ReviewDemoPage extends StatefulWidget {
  const ReviewDemoPage({super.key});

  @override
  State<ReviewDemoPage> createState() => _ReviewDemoPageState();
}

class _ReviewDemoPageState extends State<ReviewDemoPage> {
  Future<List<Recommendation>> _recs = computeRecommendations(limit: 8);
  Future<List<Destination>> _dests = _loadDestinations();
  String? _busy;

  static Future<List<Destination>> _loadDestinations() async {
    final snap = await FirebaseDatabase.instance.ref('destinations').get();
    final out = <Destination>[];
    final v = snap.value;
    if (v is Map) {
      for (final e in v.entries) {
        if (e.value is Map) {
          out.add(Destination.fromMap(e.key.toString(), e.value as Map));
        }
      }
    }
    return out;
  }

  void _refresh() => setState(() => _recs = computeRecommendations(limit: 8));

  void _msg(String m) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(m)));

  void _open(Widget page) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  Future<void> _seedLandmarks() async {
    setState(() => _busy = 'seed');
    try {
      final n = await seedSampleLandmarks();
      _msg(n == 0
          ? _t('Sample landmarks already exist.', 'المعالم التجريبية موجودة بالفعل.')
          : _t('Added $n sample landmarks.', 'تمت إضافة $n معالم تجريبية.'));
    } catch (e) {
      _msg(_t('Only an admin can add landmarks. ($e)', 'يمكن للمسؤول فقط إضافة المعالم. ($e)'));
    }
    if (mounted) setState(() => _busy = null);
  }

  /// Pretend the tourist has visited every place of [iconKey] except one,
  /// so the recommender suggests the remaining similar place.
  Future<void> _pretendLikes(String iconKey, List<Destination> all) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    setState(() => _busy = iconKey);
    try {
      final same = all.where((d) => d.iconKey == iconKey).toList();
      final visit = same.length > 1 ? same.sublist(0, same.length - 1) : same;
      final updates = <String, Object?>{
        for (final d in visit) 'destination_${d.id}': ServerValue.timestamp,
      };
      await FirebaseDatabase.instance.ref('users/$uid/viewed').set(updates);
      _msg(_t('History set: this tourist likes "$iconKey" places.',
          'تم ضبط السجل: هذا السائح يحب أماكن "$iconKey".'));
    } catch (e) {
      _msg(_t('Could not save: $e', 'تعذر الحفظ: $e'));
    }
    if (mounted) {
      setState(() => _busy = null);
      _refresh();
    }
  }

  Future<void> _resetHistory() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    setState(() => _busy = 'reset');
    try {
      await FirebaseDatabase.instance.ref('users/$uid/viewed').remove();
      await FirebaseDatabase.instance.ref('users/$uid/favorites').remove();
      _msg(_t('History cleared: this is now a new tourist.', 'تم مسح السجل: أصبح هذا سائحًا جديدًا.'));
    } catch (e) {
      _msg(_t('Could not clear: $e', 'تعذر المسح: $e'));
    }
    if (mounted) {
      setState(() => _busy = null);
      _refresh();
    }
  }

  Widget _section(String title, IconData icon, List<Widget> children) {
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(icon, color: Colors.brown[700]),
              const SizedBox(width: 8),
              Expanded(
                child: Text(title,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              ),
            ]),
            const SizedBox(height: 10),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _btn(String label, IconData icon, VoidCallback? onTap) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(onPressed: onTap, icon: Icon(icon), label: Text(label)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppSettings.instance,
      builder: (context, _) => ListScaffold(
        title: _t('Review Demo', 'عرض المراجعة'),
        showBackButton: true,
        body: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            _section(_t('1. QR code scanner', '1. ماسح رمز QR'), Icons.qr_code_scanner, [
              Text(_t(
                  'Admin adds landmarks and prints their QR codes. A tourist scans a code and sees the landmark history.',
                  'يضيف المسؤول المعالم ويطبع رموز QR. يمسح السائح الرمز فيرى تاريخ المعلم.')),
              const SizedBox(height: 10),
              _btn(_t('Add sample landmarks (admin)', 'إضافة معالم تجريبية (مسؤول)'),
                  Icons.add_location_alt, _busy == null ? _seedLandmarks : null),
              _btn(_t('Show QR codes to scan', 'عرض رموز QR للمسح'), Icons.qr_code_2,
                  () => _open(const ManageQrPage())),
              _btn(_t('Open QR scanner', 'فتح الماسح'), Icons.qr_code_scanner,
                  () => _open(const QrScannerPage())),
              Text(
                  _t('No camera? In the scanner type the code NIZWA01, MOSQUE01 or HIKMAN01.',
                      'لا توجد كاميرا؟ اكتب في الماسح الرمز NIZWA01 أو MOSQUE01 أو HIKMAN01.'),
                  style: TextStyle(color: Colors.grey[700], fontSize: 12.5)),
            ]),
            _section(_t('2. Augmented reality', '2. الواقع المعزز'), Icons.view_in_ar, [
              Text(_t(
                  'The camera shows the real world. When it sees a landmark QR marker, the name and history are drawn on top of it.',
                  'تعرض الكاميرا العالم الحقيقي، وعند رؤية علامة QR لمعلم ما تُرسم المعلومات فوقه.')),
              const SizedBox(height: 10),
              _btn(_t('Open AR view', 'فتح الواقع المعزز'), Icons.view_in_ar,
                  () => _open(const ArViewPage())),
              Text(
                  _t('No camera? Tap a landmark chip at the top of the AR screen.',
                      'لا توجد كاميرا؟ اضغط على أحد المعالم في أعلى الشاشة.'),
                  style: TextStyle(color: Colors.grey[700], fontSize: 12.5)),
            ]),
            _section(_t('3. Smart recommendations', '3. التوصيات الذكية'), Icons.auto_awesome, [
              Text(_t(
                  'score = 0.5 × rating + 0.2 × popularity + 0.3 × match with what the tourist liked. New tourists get 0.7 × rating + 0.3 × popularity. Places already visited go to the end; favourites ⭐ go first.',
                  'النتيجة = 0.5 × التقييم + 0.2 × الشعبية + 0.3 × التطابق مع ما أعجب السائح. السائح الجديد: 0.7 × التقييم + 0.3 × الشعبية. الأماكن التي زارها تتأخر، والمفضلة ⭐ تتقدم.'),
                  style: const TextStyle(fontSize: 13)),
              const SizedBox(height: 10),
              Text(_t('Pretend this tourist likes:', 'افترض أن هذا السائح يحب:'),
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              FutureBuilder<List<Destination>>(
                future: _dests,
                builder: (context, snap) {
                  final all = snap.data ?? const <Destination>[];
                  final keys = all.map((d) => d.iconKey).toSet().toList()..sort();
                  return Wrap(
                    spacing: 8,
                    children: [
                      for (final k in keys)
                        ActionChip(
                          label: Text(k),
                          onPressed: _busy == null ? () => _pretendLikes(k, all) : null,
                        ),
                      ActionChip(
                        avatar: const Icon(Icons.restart_alt, size: 18),
                        label: Text(_t('New tourist (reset)', 'سائح جديد (إعادة ضبط)')),
                        onPressed: _busy == null ? _resetHistory : null,
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
              FutureBuilder<List<Recommendation>>(
                future: _recs,
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Padding(
                      padding: EdgeInsets.all(12),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  final items = snap.data ?? const <Recommendation>[];
                  if (items.isEmpty) {
                    return Text(_t('No places yet.', 'لا توجد أماكن بعد.'));
                  }
                  final ar = AppSettings.instance.isArabic;
                  return Column(
                    children: [
                      for (var i = 0; i < items.length; i++)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            radius: 14,
                            backgroundColor: Colors.brown[100],
                            child: Text('${i + 1}', style: const TextStyle(fontSize: 12)),
                          ),
                          title: Text(items[i].name(ar),
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(
                              '${items[i].reason(ar)}  •  ⭐ ${items[i].average.toStringAsFixed(1)} (${items[i].count})'),
                          trailing: Text(items[i].score.toStringAsFixed(2),
                              style: const TextStyle(fontWeight: FontWeight.bold)),
                          onTap: () => items[i].open(context),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 4),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton.icon(
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh),
                  label: Text(_t('Refresh', 'تحديث')),
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}
