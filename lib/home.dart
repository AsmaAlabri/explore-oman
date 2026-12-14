import 'package:flutter/material.dart';

import 'about_oman.dart';
import 'app_settings.dart';
import 'chatbot.dart';
import 'community_feedback.dart';
import 'events.dart';
import 'favorites.dart';
import 'explore.dart';
import 'l10n/app_strings.dart';
import 'notifications.dart';
import 'qr_scanner.dart';
import 'recommendations.dart';
import 'widgets/app_drawer.dart';

String _t(String en, String ar) => AppSettings.instance.isArabic ? ar : en;

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  void _go(BuildContext context, Widget page) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    // Rebuild whenever language or theme changes.
    return ListenableBuilder(
      listenable: AppSettings.instance,
      builder: (context, _) {
        final dark = Theme.of(context).brightness == Brightness.dark;
        final tiles = <_Tile>[
          _Tile(Icons.explore, _t('Explore', 'استكشف'), const ExplorePage()),
          _Tile(Icons.event, _t('Events', 'الفعاليات'), const EventsPage()),
          _Tile(Icons.qr_code_scanner, _t('QR Scanner', 'ماسح الرموز'), const QrScannerPage()),
          _Tile(Icons.view_in_ar, _t('AR View', 'الواقع المعزز'), const ArViewPage()),
          _Tile(Icons.smart_toy, _t('Assistant', 'المساعد'), const AssistantPage()),
          _Tile(Icons.forum, _t('Community', 'المجتمع'), const CommunityFeedbackPage()),
          _Tile(Icons.notifications, _t('Notifications', 'الإشعارات'), const NotificationsPage()),
          _Tile(Icons.star, _t('Favourites', 'المفضلة'), const FavoritesPage()),
        ];

        return Scaffold(
          drawer: AppNavigationDrawer(),
          body: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset('assets/bg.jpg', fit: BoxFit.cover),
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withOpacity(0.35),
                      Colors.black.withOpacity(dark ? 0.85 : 0.72),
                    ],
                  ),
                ),
              ),
              SafeArea(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 6, 18, 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Builder(
                            builder: (context) => IconButton(
                              icon: const Icon(Icons.menu, color: Colors.white, size: 30),
                              onPressed: () => Scaffold.of(context).openDrawer(),
                            ),
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Text('EXPLORE OMAN',
                                style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    letterSpacing: 1.6,
                                    fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        tr('welcome_title'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 26,
                          height: 1.25,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 10),
                      GestureDetector(
                        onTap: () => _go(context, const AboutOmanPage()),
                        child: Text(
                          tr('home_intro'),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.85),
                            fontSize: 14,
                            height: 1.5,
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),
                      GridView.count(
                        crossAxisCount: 4,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: 14,
                        crossAxisSpacing: 10,
                        childAspectRatio: 0.82,
                        children: [
                          for (final t in tiles)
                            InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () => _go(context, t.page),
                              child: Column(
                                children: [
                                  Container(
                                    width: 58,
                                    height: 58,
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: [Colors.brown.shade400, Colors.brown.shade800],
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                      ),
                                      borderRadius: BorderRadius.circular(18),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withOpacity(0.35),
                                          blurRadius: 8,
                                          offset: const Offset(0, 4),
                                        ),
                                      ],
                                    ),
                                    child: Icon(t.icon, color: Colors.white, size: 28),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    t.label,
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _t('Recommended for you', 'مقترحات لك'),
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 19,
                                  fontWeight: FontWeight.bold),
                            ),
                          ),
                          TextButton(
                            onPressed: () => _go(context, const RecommendedPage()),
                            child: Text(_t('See all', 'عرض الكل'),
                                style: const TextStyle(color: Colors.amber)),
                          ),
                        ],
                      ),
                      const RecommendedStrip(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Tile {
  const _Tile(this.icon, this.label, this.page);
  final IconData icon;
  final String label;
  final Widget page;
}