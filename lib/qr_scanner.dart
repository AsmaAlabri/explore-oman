import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'app_settings.dart';
import 'qr_content.dart';
import 'widgets/app_scaffold.dart';

String _t(String en, String ar) => AppSettings.instance.isArabic ? ar : en;

// ---------------------------------------------------------------------
// QR SCANNER (Screen 12)
// Camera scans a landmark QR code -> opens its historical information.
// If the camera is not available (emulator, browser permission denied)
// the visitor can type the short code instead, so it always works.
// ---------------------------------------------------------------------
class QrScannerPage extends StatefulWidget {
  const QrScannerPage({super.key});

  @override
  State<QrScannerPage> createState() => _QrScannerPageState();
}

class _QrScannerPageState extends State<QrScannerPage> {
  final MobileScannerController _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  final TextEditingController _manual = TextEditingController();
  bool _busy = false;
  bool _admin = false;

  @override
  void initState() {
    super.initState();
    isCurrentUserAdmin().then((v) {
      if (mounted) setState(() => _admin = v);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _manual.dispose();
    super.dispose();
  }

  Future<void> _open(String raw) async {
    if (_busy) return;
    _busy = true;
    try {
      final all = await loadLandmarks();
      final hit = matchLandmark(all, raw);
      if (!mounted) return;
      if (hit == null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(_t('Unknown code. Please try again.',
                'رمز غير معروف. حاول مرة أخرى.'))));
        return;
      }
      await _controller.stop();
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => LandmarkInfoPage(landmark: hit)),
      );
      if (mounted) await _controller.start();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(_t('Could not read: $e', 'تعذرت القراءة: $e'))));
      }
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: _t('QR Scanner', 'ماسح الرموز'),
      overlayOpacity: 0.78,
      actions: [
        if (_admin)
          IconButton(
            tooltip: _t('Manage QR codes', 'إدارة الرموز'),
            icon: const Icon(Icons.qr_code_2),
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const ManageQrPage())),
          ),
      ],
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            Text(
              _t('Point the camera at the QR code placed at a landmark.',
                  'وجّه الكاميرا نحو رمز QR الموجود عند المعلم.'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 15),
            ),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: SizedBox(
                height: 320,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    MobileScanner(
                      controller: _controller,
                      onDetect: (capture) {
                        for (final b in capture.barcodes) {
                          final v = b.rawValue;
                          if (v != null && v.isNotEmpty) {
                            _open(v);
                            break;
                          }
                        }
                      },
                    ),
                    Center(
                      child: Container(
                        width: 200,
                        height: 200,
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.white, width: 3),
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: context.cardSurfaceColor,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_t('No camera? Enter the code', 'لا توجد كاميرا؟ أدخل الرمز'),
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: context.primaryTextColor)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _manual,
                          textCapitalization: TextCapitalization.characters,
                          style: const TextStyle(
                              color: Color(0xFF212121),
                              fontSize: 16,
                              fontWeight: FontWeight.w500),
                          decoration: InputDecoration(
                            hintText: 'NIZWA01',
                            hintStyle: const TextStyle(color: Color(0xFF616161)),
                            filled: true,
                            fillColor: Colors.white,
                            isDense: true,
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          onSubmitted: _open,
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: () => _open(_manual.text),
                        style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.brown,
                            foregroundColor: Colors.white),
                        child: Text(_t('Open', 'فتح')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------
// AR VIEW (Screen 13)
// Marker-based augmented reality: the live camera feed is shown and, when
// a landmark QR marker is recognised, digital information is overlaid
// on top of the real scene and follows the marker. Landmarks can also be
// picked from the chips at the top (demo mode when there is no camera).
// ---------------------------------------------------------------------
class ArViewPage extends StatefulWidget {
  const ArViewPage({super.key});

  @override
  State<ArViewPage> createState() => _ArViewPageState();
}

class _ArViewPageState extends State<ArViewPage> {
  final MobileScannerController _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.normal,
  );
  List<Landmark> _all = [];
  Landmark? _active;
  List<Offset> _corners = const [];
  Size _imageSize = Size.zero;
  DateTime _lastSeen = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    loadLandmarks().then((v) {
      if (mounted) setState(() => _all = v);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    for (final b in capture.barcodes) {
      final raw = b.rawValue;
      if (raw == null) continue;
      final hit = matchLandmark(_all, raw);
      if (hit != null) {
        _lastSeen = DateTime.now();
        setState(() {
          _active = hit;
          _corners = b.corners;
          _imageSize = capture.size;
        });
        return;
      }
    }
  }

  List<Offset> _scaled(Size box) {
    if (_corners.isEmpty || _imageSize.width == 0 || _imageSize.height == 0) {
      return const [];
    }
    final sx = box.width / _imageSize.width;
    final sy = box.height / _imageSize.height;
    return _corners.map((c) => Offset(c.dx * sx, c.dy * sy)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final ar = AppSettings.instance.isArabic;
    final markerVisible =
        DateTime.now().difference(_lastSeen).inMilliseconds < 1500 &&
            _corners.isNotEmpty;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        centerTitle: true,
        title: Text(_t('AR View', 'الواقع المعزز')),
      ),
      body: LayoutBuilder(
        builder: (context, box) {
          final size = Size(box.maxWidth, box.maxHeight);
          final pts = _scaled(size);
          return Stack(
            fit: StackFit.expand,
            children: [
              MobileScanner(controller: _controller, onDetect: _onDetect),

              // Outline that follows the detected marker.
              if (markerVisible && pts.length >= 4)
                CustomPaint(painter: _MarkerPainter(pts)),

              // Landmark chips (demo mode / no camera).
              Positioned(
                top: 8,
                left: 0,
                right: 0,
                child: SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    children: [
                      for (final l in _all)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(l.name(ar)),
                            selected: _active?.id == l.id,
                            selectedColor: Colors.brown[300],
                            backgroundColor: Colors.black54,
                            labelStyle: const TextStyle(color: Colors.white),
                            onSelected: (_) => setState(() {
                              _active = l;
                              _corners = const [];
                            }),
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              if (_active == null)
                Positioned(
                  left: 20,
                  right: 20,
                  bottom: 30,
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      _all.isEmpty
                          ? _t('No landmarks yet. Ask the admin to add QR content.',
                              'لا توجد معالم بعد. اطلب من المشرف إضافة المحتوى.')
                          : _t('Aim at a landmark QR marker, or pick a landmark above.',
                              'وجّه الكاميرا نحو رمز المعلم أو اختر معلماً من الأعلى.'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 15),
                    ),
                  ),
                )
              else
                Positioned(
                  left: 14,
                  right: 14,
                  bottom: 24,
                  child: _ArCard(
                    landmark: _active!,
                    onMore: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => LandmarkInfoPage(landmark: _active!)),
                    ),
                    onClose: () => setState(() {
                      _active = null;
                      _corners = const [];
                    }),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _ArCard extends StatelessWidget {
  const _ArCard({
    required this.landmark,
    required this.onMore,
    required this.onClose,
  });

  final Landmark landmark;
  final VoidCallback onMore;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final ar = AppSettings.instance.isArabic;
    final facts = landmark.facts(ar);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.68),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white24),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.view_in_ar, color: Colors.amber),
              const SizedBox(width: 8),
              Expanded(
                child: Text(landmark.name(ar),
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold)),
              ),
              IconButton(
                  onPressed: onClose,
                  icon: const Icon(Icons.close, color: Colors.white70)),
            ],
          ),
          if (landmark.year(ar).isNotEmpty)
            Text(landmark.year(ar),
                style: const TextStyle(color: Colors.amber, fontSize: 13)),
          const SizedBox(height: 6),
          Text(
            landmark.history(ar),
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.4),
          ),
          if (facts.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final f in facts.take(3))
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(f,
                        style: const TextStyle(color: Colors.white, fontSize: 12)),
                  ),
              ],
            ),
          ],
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              onPressed: onMore,
              child: Text(_t('Full details', 'التفاصيل كاملة'),
                  style: const TextStyle(color: Colors.amber)),
            ),
          ),
        ],
      ),
    );
  }
}

class _MarkerPainter extends CustomPainter {
  _MarkerPainter(this.pts);
  final List<Offset> pts;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.amber
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (final p in pts.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _MarkerPainter old) => old.pts != pts;
}