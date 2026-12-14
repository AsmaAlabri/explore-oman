import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

import 'app_settings.dart';
import 'recommendations.dart';
import 'widgets/app_scaffold.dart';

String _t(String en, String ar) => AppSettings.instance.isArabic ? ar : en;

// ---------------------------------------------------------------------
// FAVOURITES
// A tourist taps the star on a place / event to mark it as a favourite.
// Stored per user at users/<uid>/favorites/<type>_<id> = timestamp.
// Favourites are shown first in "Recommended for you" and also teach the
// recommender what the tourist likes (see recommendations.dart).
// ---------------------------------------------------------------------

DatabaseReference? favoriteRef(String type, String id) {
  final uid = FirebaseAuth.instance.currentUser?.uid;
  if (uid == null) return null;
  return FirebaseDatabase.instance.ref('users/$uid/favorites/${type}_$id');
}

/// Tappable star: outline = not a favourite, gold = favourite.
class FavoriteStar extends StatelessWidget {
  const FavoriteStar({super.key, required this.type, required this.id, this.size = 20});

  final String type;
  final String id;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ref = favoriteRef(type, id);
    if (ref == null) return const SizedBox.shrink();
    return StreamBuilder<DatabaseEvent>(
      stream: ref.onValue,
      builder: (context, snap) {
        final fav = snap.data?.snapshot.value != null;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () async {
            try {
              if (fav) {
                await ref.remove();
              } else {
                await ref.set(ServerValue.timestamp);
              }
              if (!context.mounted) return;
              ScaffoldMessenger.of(context)
                ..clearSnackBars()
                ..showSnackBar(SnackBar(
                  duration: const Duration(seconds: 2),
                  content: Text(fav
                      ? _t('Removed from favourites', 'تمت الإزالة من المفضلة')
                      : _t('Added to favourites ⭐ — you will see it in Recommended',
                          'تمت الإضافة إلى المفضلة ⭐ — ستراه في المقترحات')),
                ));
            } catch (e) {
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(_t('Could not save: $e', 'تعذر الحفظ: $e'))));
            }
          },
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: const BoxDecoration(
              color: Colors.black54,
              shape: BoxShape.circle,
            ),
            child: Icon(
              fav ? Icons.star : Icons.star_border,
              size: size,
              color: fav ? AppColors.starGold : Colors.white,
            ),
          ),
        );
      },
    );
  }
}

/// The tourist's favourites, newest first.
class FavoritesPage extends StatelessWidget {
  const FavoritesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    return ListScaffold(
      title: _t('My Favourites', 'المفضلة'),
      body: uid == null
          ? const SizedBox.shrink()
          : StreamBuilder<DatabaseEvent>(
              stream: FirebaseDatabase.instance.ref('users/$uid/favorites').onValue,
              builder: (context, snap) {
                final changed = snap.data?.snapshot.value?.toString() ?? '';
                return FutureBuilder<List<Recommendation>>(
                  key: ValueKey(changed),
                  future: computeRecommendations(limit: 200, favoritesOnly: true),
                  builder: (context, fsnap) {
                    if (fsnap.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final items = fsnap.data ?? const <Recommendation>[];
                    if (items.isEmpty) {
                      return AppEmptyState(
                        icon: Icons.star_border,
                        message: _t(
                            'No favourites yet. Tap the star on any place or event to add it here.',
                            'لا توجد مفضلة بعد. اضغط على النجمة في أي مكان أو فعالية لإضافتها هنا.'),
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
                      itemBuilder: (_, i) =>
                          RecommendationCard(rec: items[i], width: double.infinity),
                    );
                  },
                );
              },
            ),
    );
  }
}