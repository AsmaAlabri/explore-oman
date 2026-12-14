import 'dart:math' as math;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

import 'app_settings.dart';
import 'events.dart';
import 'favorites.dart';
import 'explore.dart';
import 'place_details.dart';
import 'reviews.dart';
import 'widgets/app_scaffold.dart';

String _t(String en, String ar) => AppSettings.instance.isArabic ? ar : en;

// ---------------------------------------------------------------------
// RECOMMENDATION SYSTEM
//
// Suggests cultural places and events using (1) what tourists rated and
// (2) what THIS tourist has already looked at or rated highly.
//
//   R  = rating quality: the weighted rating from reviews.dart
//        (Bayesian average, so one 5-star vote does not win), / 5
//   P  = popularity: log(1 + ratings) / log(1 + most ratings of any item)
//   A  = affinity with the tourist's history: the share of the places they
//        viewed (or rated 4+) that have the same category icon, averaged
//        with the share that are in the same city
//
//   with history:     score = 0.5*R + 0.2*P + 0.3*A
//   without history:  score = 0.7*R + 0.3*P          (new visitor)
//
// Items the tourist already viewed are pushed to the end, so the list
// is made of NEW suggestions. Past events are never recommended.
// Places the tourist starred as FAVOURITES are shown first (+0.6) and count
// double when learning what the tourist likes.
// ---------------------------------------------------------------------
class Recommendation {
  Recommendation({
    required this.type,
    required this.id,
    required this.nameEn,
    required this.nameAr,
    required this.locationEn,
    required this.locationAr,
    required this.iconKey,
    required this.icon,
    this.imageAsset,
    this.imageUrl,
    required this.score,
    required this.average,
    required this.count,
    required this.reasonEn,
    required this.reasonAr,
    required this.open,
    this.favorite = false,
  });

  final String type; // 'destination' or 'event'
  final String id;
  final String nameEn;
  final String nameAr;
  final String locationEn;
  final String locationAr;
  final String iconKey;
  final IconData icon;
  final String? imageAsset;
  final String? imageUrl;
  final double score;
  final double average;
  final int count;
  final String reasonEn;
  final String reasonAr;
  final void Function(BuildContext) open;
  final bool favorite;

  String name(bool ar) => ar ? nameAr : nameEn;
  String location(bool ar) => ar ? locationAr : locationEn;
  String reason(bool ar) => ar ? reasonAr : reasonEn;
}

String _today() {
  final d = DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}

Future<List<Recommendation>> computeRecommendations({
  int limit = 6,
  bool favoritesOnly = false,
}) async {
  final db = FirebaseDatabase.instance;
  final uid = FirebaseAuth.instance.currentUser?.uid;

  final results = await Future.wait([
    db.ref('destinations').get(),
    db.ref('events').get(),
    db.ref('reviews').get(),
    if (uid != null) db.ref('users/$uid/viewed').get(),
    if (uid != null) db.ref('users/$uid/favorites').get(),
  ]);

  final dests = <Destination>[];
  final dv = results[0].value;
  if (dv is Map) {
    for (final e in dv.entries) {
      if (e.value is Map) dests.add(Destination.fromMap(e.key.toString(), e.value as Map));
    }
  }
  final events = <EventItem>[];
  final ev = results[1].value;
  if (ev is Map) {
    for (final e in ev.entries) {
      if (e.value is Map) events.add(EventItem.fromMap(e.key.toString(), e.value as Map));
    }
  }
  final reviews = results[2].value is Map ? results[2].value as Map : <dynamic, dynamic>{};
  final viewed = <String>{};
  if (uid != null && results.length > 3 && results[3].value is Map) {
    viewed.addAll((results[3].value as Map).keys.map((k) => k.toString()));
  }

  final favs = <String>{};
  if (uid != null && results.length > 4 && results[4].value is Map) {
    favs.addAll((results[4].value as Map).keys.map((k) => k.toString()));
  }

  // Items the tourist viewed, starred (favourite) or rated 4+ are "liked".
  final liked = <String>{...viewed, ...favs};
  for (final e in reviews.entries) {
    final perUser = e.value;
    if (uid != null && perUser is Map && perUser[uid] is Map) {
      final r = (perUser[uid] as Map)['rating'];
      if (r is num && r >= 4) liked.add(e.key.toString());
    }
  }

  RatingStats statsFor(String key) => computeStats(reviews[key]);

  var maxCount = 0;
  for (final d in dests) {
    maxCount = math.max(maxCount, statsFor('destination_${d.id}').count);
  }
  for (final e in events) {
    maxCount = math.max(maxCount, statsFor('event_${e.id}').count);
  }

  // Tourist profile from history.
  final catCount = <String, int>{};
  final locCount = <String, int>{};
  var historyTotal = 0;
  for (final d in dests) {
    if (liked.contains('destination_${d.id}')) {
      final w = favs.contains('destination_${d.id}') ? 2 : 1; // favourites count double
      catCount[d.iconKey] = (catCount[d.iconKey] ?? 0) + w;
      final loc = d.locationEn.trim().toLowerCase();
      locCount[loc] = (locCount[loc] ?? 0) + w;
      historyTotal += w;
    }
  }
  for (final e in events) {
    if (liked.contains('event_${e.id}')) {
      final w = favs.contains('event_${e.id}') ? 2 : 1;
      catCount[e.iconKey] = (catCount[e.iconKey] ?? 0) + w;
      final loc = e.locationEn.trim().toLowerCase();
      locCount[loc] = (locCount[loc] ?? 0) + w;
      historyTotal += w;
    }
  }
  final hasHistory = historyTotal > 0;

  double score(String key, String iconKey, String locationEn, RatingStats s,
      {required void Function(double affinity) onAffinity}) {
    final r = (s.count == 0 ? 3.0 : s.weighted) / 5.0;
    final p = maxCount == 0 ? 0.0 : math.log(1 + s.count) / math.log(1 + maxCount);
    var a = 0.0;
    if (hasHistory) {
      final cat = (catCount[iconKey] ?? 0) / historyTotal;
      final loc = (locCount[locationEn.trim().toLowerCase()] ?? 0) / historyTotal;
      a = (cat + loc) / 2;
    }
    onAffinity(a);
    return hasHistory ? 0.5 * r + 0.2 * p + 0.3 * a : 0.7 * r + 0.3 * p;
  }

  final out = <Recommendation>[];

  String reasonEn(double a, RatingStats s) {
    if (hasHistory && a >= 0.25) return 'Similar to places you liked';
    if (s.count > 0 && s.average >= 4) {
      return 'Highly rated by tourists (${s.average.toStringAsFixed(1)})';
    }
    if (s.count > 0) return 'Popular with visitors';
    return 'New for you to discover';
  }

  String reasonAr(double a, RatingStats s) {
    if (hasHistory && a >= 0.25) return 'مشابه لأماكن أعجبتك';
    if (s.count > 0 && s.average >= 4) {
      return 'تقييم عالٍ من السياح (${s.average.toStringAsFixed(1)})';
    }
    if (s.count > 0) return 'مشهور بين الزوار';
    return 'جديد لتكتشفه';
  }

  for (final d in dests) {
    final key = 'destination_${d.id}';
    final s = statsFor(key);
    var aff = 0.0;
    var sc = score(key, d.iconKey, d.locationEn, s, onAffinity: (a) => aff = a);
    final isFav = favs.contains(key);
    if (isFav) {
      sc += 0.6; // the tourist starred it: show it first
    } else if (viewed.contains(key)) {
      sc -= 1; // push already-seen items down
    }
    out.add(Recommendation(
      favorite: isFav,
      type: 'destination',
      id: d.id,
      nameEn: d.nameEn,
      nameAr: d.nameAr,
      locationEn: d.locationEn,
      locationAr: d.locationAr,
      iconKey: d.iconKey,
      icon: d.icon,
      imageAsset: d.imageAsset,
      imageUrl: d.imageUrl,
      score: sc,
      average: s.average,
      count: s.count,
      reasonEn: isFav ? 'Your favourite ⭐' : reasonEn(aff, s),
      reasonAr: isFav ? 'من مفضلتك ⭐' : reasonAr(aff, s),
      open: (context) {
        final ar = AppSettings.instance.isArabic;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PlaceDetailsPage(
              name: d.name(ar),
              icon: d.icon,
              description: d.details(ar),
              imageAsset: d.imageAsset,
              imageUrl: d.imageUrl,
              location: d.location(ar),
              trackType: 'destination',
              trackId: d.id,
              trackName: d.nameEn,
            ),
          ),
        );
      },
    ));
  }

  for (final e in events) {
    final last = e.endDate ?? e.startDate;
    if (last != null && last.compareTo(_today()) < 0) continue; // already over
    final key = 'event_${e.id}';
    final s = statsFor(key);
    var aff = 0.0;
    var sc = score(key, e.iconKey, e.locationEn, s, onAffinity: (a) => aff = a);
    final isFav = favs.contains(key);
    if (isFav) {
      sc += 0.6;
    } else if (viewed.contains(key)) {
      sc -= 1;
    }
    out.add(Recommendation(
      favorite: isFav,
      type: 'event',
      id: e.id,
      nameEn: e.nameEn,
      nameAr: e.nameAr,
      locationEn: e.locationEn,
      locationAr: e.locationAr,
      iconKey: e.iconKey,
      icon: e.icon,
      imageAsset: e.imageAsset,
      imageUrl: e.imageUrl,
      score: sc,
      average: s.average,
      count: s.count,
      reasonEn: isFav ? 'Your favourite ⭐' : reasonEn(aff, s),
      reasonAr: isFav ? 'من مفضلتك ⭐' : reasonAr(aff, s),
      open: (context) {
        final ar = AppSettings.instance.isArabic;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PlaceDetailsPage(
              name: e.name(ar),
              icon: e.icon,
              infoLines: e.infoLines(ar),
              imageAsset: e.imageAsset,
              imageUrl: e.imageUrl,
              location: e.location(ar),
              trackType: 'event',
              trackId: e.id,
              trackName: e.nameEn,
            ),
          ),
        );
      },
    ));
  }

  out.sort((a, b) => b.score.compareTo(a.score));
  if (favoritesOnly) return out.where((x) => x.favorite).take(limit).toList();
  return out.take(limit).toList();
}

// ---------------------------------------------------------------------
// UI
// ---------------------------------------------------------------------
Widget _thumb(Recommendation r, {double? height}) {
  Widget placeholder() => Container(
        height: height,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [Colors.brown[300]!, Colors.brown[700]!],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Center(child: Icon(r.icon, color: Colors.white70, size: 40)),
      );
  if (r.imageUrl != null && r.imageUrl!.isNotEmpty) {
    return Image.network(r.imageUrl!,
        height: height,
        width: double.infinity,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => placeholder());
  }
  if (r.imageAsset != null) {
    return Image.asset(r.imageAsset!,
        height: height,
        width: double.infinity,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => placeholder());
  }
  return placeholder();
}

class RecommendationCard extends StatelessWidget {
  const RecommendationCard({super.key, required this.rec, this.width = 210});

  final Recommendation rec;
  final double width;

  @override
  Widget build(BuildContext context) {
    final ar = AppSettings.instance.isArabic;
    return GestureDetector(
      onTap: () => rec.open(context),
      child: Container(
        width: width,
        decoration: BoxDecoration(
          color: context.surfaceColor,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.18),
                blurRadius: 10,
                offset: const Offset(0, 4)),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                _thumb(rec, height: 110),
                PositionedDirectional(
                  top: 6,
                  end: 6,
                  child: FavoriteStar(type: rec.type, id: rec.id, size: 18),
                ),
                Positioned(
                  top: 8,
                  left: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      rec.type == 'event' ? _t('Event', 'فعالية') : _t('Place', 'مكان'),
                      style: const TextStyle(color: Colors.white, fontSize: 11),
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(rec.name(ar),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: context.primaryTextColor)),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Icon(Icons.place, size: 13, color: context.secondaryTextColor),
                      const SizedBox(width: 3),
                      Expanded(
                        child: Text(rec.location(ar),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 12, color: context.secondaryTextColor)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (rec.count > 0)
                    Row(
                      children: [
                        StarsRow(value: rec.average, size: 14),
                        const SizedBox(width: 4),
                        Text('${rec.average.toStringAsFixed(1)} (${rec.count})',
                            style: TextStyle(
                                fontSize: 12, color: context.secondaryTextColor)),
                      ],
                    ),
                  const SizedBox(height: 6),
                  Text(rec.reason(ar),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.brown[context.isDark ? 200 : 700])),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Horizontal strip used on the Home screen.
class RecommendedStrip extends StatelessWidget {
  const RecommendedStrip({super.key});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Recommendation>>(
      future: computeRecommendations(limit: 6),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const SizedBox(
              height: 120,
              child: Center(child: CircularProgressIndicator(color: Colors.white)));
        }
        final items = snap.data ?? const <Recommendation>[];
        if (items.isEmpty) return const SizedBox.shrink();
        return SizedBox(
          height: 262,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) => RecommendationCard(rec: items[i]),
          ),
        );
      },
    );
  }
}

class RecommendedPage extends StatelessWidget {
  const RecommendedPage({super.key});

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: _t('Recommended for you', 'مقترحات لك'),
      overlayOpacity: 0.7,
      body: FutureBuilder<List<Recommendation>>(
        future: computeRecommendations(limit: 12),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: Colors.white));
          }
          final items = snap.data ?? const <Recommendation>[];
          if (items.isEmpty) {
            return Center(
              child: Text(_t('Nothing to recommend yet.', 'لا توجد مقترحات بعد.'),
                  style: const TextStyle(color: Colors.white)),
            );
          }
          return GridView.builder(
            padding: const EdgeInsets.all(14),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 240,
              mainAxisSpacing: 14,
              crossAxisSpacing: 14,
              childAspectRatio: 0.78,
            ),
            itemCount: items.length,
            itemBuilder: (_, i) => RecommendationCard(rec: items[i], width: double.infinity),
          );
        },
      ),
    );
  }
}