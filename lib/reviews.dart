import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

import 'app_settings.dart';
import 'ui_helpers.dart';
import 'widgets/app_scaffold.dart';

String _t(String en, String ar) => AppSettings.instance.isArabic ? ar : en;

// ---------------------------------------------------------------------
// HOW THE STAR RATING IS CALCULATED
//
// Every signed-in user can give ONE rating (1-5 stars) per cultural
// place, event or business. A user can change their own rating later,
// so a person can never vote twice.
//
//   1. Average rating  = (sum of all stars) / (number of ratings)
//      This is the number shown to tourists, e.g. 4.3 (12 reviews).
//
//   2. Weighted score  = (n / (n + m)) * average + (m / (n + m)) * C
//      Used only to order "top rated" lists and reports, so a place
//      with a single 5-star vote does not beat a place with 40 votes
//      averaging 4.8.
//        n = number of ratings, m = 3 (minimum votes), C = 3.0
//        (the neutral middle of the scale).
// ---------------------------------------------------------------------
const int kMinVotes = 3;
const double kGlobalMean = 3.0;

class RatingStats {
  const RatingStats(this.count, this.average, this.weighted, this.distribution);

  final int count;
  final double average;
  final double weighted;

  /// distribution[0] = number of 1-star ratings ... distribution[4] = 5-star.
  final List<int> distribution;

  static const RatingStats empty = RatingStats(0, 0, 0, [0, 0, 0, 0, 0]);
}

RatingStats computeStats(Object? reviewsValue) {
  if (reviewsValue is! Map) return RatingStats.empty;
  var sum = 0;
  var n = 0;
  final dist = <int>[0, 0, 0, 0, 0];
  for (final entry in reviewsValue.values) {
    if (entry is Map) {
      final raw = entry['rating'];
      final v = raw is int ? raw : int.tryParse('$raw') ?? 0;
      if (v >= 1 && v <= 5) {
        sum += v;
        n++;
        dist[v - 1]++;
      }
    }
  }
  if (n == 0) return RatingStats.empty;
  final avg = sum / n;
  final weighted =
      (n / (n + kMinVotes)) * avg + (kMinVotes / (n + kMinVotes)) * kGlobalMean;
  return RatingStats(n, avg, weighted, dist);
}

String reviewKey(String type, String id) => '${type}_$id';

DatabaseReference reviewsRef(String type, String id) =>
    FirebaseDatabase.instance.ref('reviews/${reviewKey(type, id)}');

String _formatDate(Object? raw) {
  final millis = raw is int ? raw : int.tryParse('$raw');
  if (millis == null) return '';
  final d = DateTime.fromMillisecondsSinceEpoch(millis);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}

String currentUserName() {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) return 'Visitor';
  final name = user.displayName;
  if (name != null && name.trim().isNotEmpty) return name.trim();
  final email = user.email;
  if (email != null && email.contains('@')) return email.split('@').first;
  return 'Visitor';
}

/// Row of five stars that can show half stars.
class StarsRow extends StatelessWidget {
  const StarsRow({super.key, required this.value, this.size = 18});

  final double value;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (i) {
        final pos = i + 1;
        IconData icon;
        if (value >= pos - 0.25) {
          icon = Icons.star;
        } else if (value >= pos - 0.75) {
          icon = Icons.star_half;
        } else {
          icon = Icons.star_border;
        }
        return Icon(icon, size: size, color: const Color(0xFFF5A623));
      }),
    );
  }
}

/// Small "★★★★☆ 4.3 (12)" line that follows the live data.
class RatingSummary extends StatelessWidget {
  const RatingSummary({super.key, required this.type, required this.id});

  final String type;
  final String id;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DatabaseEvent>(
      stream: reviewsRef(type, id).onValue,
      builder: (context, snapshot) {
        final stats = computeStats(snapshot.data?.snapshot.value);
        if (stats.count == 0) {
          return Text(
            _t('No ratings yet', 'لا توجد تقييمات بعد'),
            style: TextStyle(
              color: context.secondaryTextColor,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          );
        }
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            StarsRow(value: stats.average, size: 18),
            const SizedBox(width: 6),
            Text(
              '${stats.average.toStringAsFixed(1)} (${stats.count})',
              style: TextStyle(
                color: context.primaryTextColor,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Ratings + reviews + replies for one place / event / business.
class ReviewsSection extends StatefulWidget {
  const ReviewsSection({
    super.key,
    required this.type,
    required this.id,
    required this.name,
  });

  final String type;
  final String id;
  final String name;

  @override
  State<ReviewsSection> createState() => _ReviewsSectionState();
}

class _ReviewsSectionState extends State<ReviewsSection> {
  final TextEditingController _comment = TextEditingController();
  int _rating = 0;
  bool _prefilled = false;
  bool _saving = false;
  bool _isAdmin = false;

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  @override
  void initState() {
    super.initState();
    _loadRole();
  }

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _loadRole() async {
    final uid = _uid;
    if (uid == null) return;
    try {
      final snap =
          await FirebaseDatabase.instance.ref('users/$uid/role').get();
      if (!mounted) return;
      setState(() => _isAdmin = snap.value?.toString() == 'admin');
    } catch (_) {}
  }

  Future<void> _submit(bool hasExisting) async {
    final uid = _uid;
    if (uid == null) return;
    if (_rating == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_t('Please choose 1 to 5 stars first.',
              'يرجى اختيار من 1 إلى 5 نجوم أولاً.')),
        ),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await reviewsRef(widget.type, widget.id).child(uid).update({
        'rating': _rating,
        'comment': _comment.text.trim(),
        'userName': currentUserName(),
        'updatedAt': ServerValue.timestamp,
        if (!hasExisting) 'createdAt': ServerValue.timestamp,
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(hasExisting
              ? _t('Your review was updated.', 'تم تحديث تقييمك.')
              : _t('Thank you for your review!', 'شكراً لتقييمك!')),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_t('Could not save: $e', 'تعذر الحفظ: $e'))),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _deleteReview(String reviewUid, String who) async {
    final ok = await confirmAction(
      context,
      title: _t('Delete this review?', 'حذف هذا التقييم؟'),
      message: _t('The review by $who will be removed for everyone.',
          'سيتم حذف تقييم $who للجميع.'),
      confirmLabel: _t('Delete', 'حذف'),
      danger: true,
    );
    if (ok) {
      await reviewsRef(widget.type, widget.id).child(reviewUid).remove();
      if (reviewUid == _uid && mounted) {
        setState(() {
          _rating = 0;
          _comment.clear();
          _prefilled = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = _uid;
    return StreamBuilder<DatabaseEvent>(
      stream: reviewsRef(widget.type, widget.id).onValue,
      builder: (context, snapshot) {
        final value = snapshot.data?.snapshot.value;
        final stats = computeStats(value);

        final reviews = <MapEntry<String, Map>>[];
        Map? mine;
        if (value is Map) {
          for (final e in value.entries) {
            if (e.value is Map) {
              reviews.add(MapEntry(e.key.toString(), e.value as Map));
              if (e.key.toString() == uid) mine = e.value as Map;
            }
          }
        }
        reviews.sort((a, b) {
          final x = a.value['updatedAt'] ?? a.value['createdAt'] ?? 0;
          final y = b.value['updatedAt'] ?? b.value['createdAt'] ?? 0;
          return (y is int ? y : 0).compareTo(x is int ? x : 0);
        });

        if (!_prefilled && mine != null) {
          _prefilled = true;
          final r = mine['rating'];
          _rating = r is int ? r : int.tryParse('$r') ?? 0;
          _comment.text = (mine['comment'] ?? '').toString();
        }

        final isDark = context.isDark;
        final cardColor = isDark ? const Color(0xFF1E1E1E) : Colors.white;

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark ? Colors.white24 : Colors.brown.shade100,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _t('Ratings & reviews', 'التقييمات والآراء'),
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: context.primaryTextColor,
                ),
              ),
              const SizedBox(height: 12),
              _buildSummary(context, stats),
              const Divider(height: 28),
              if (uid == null)
                Text(
                  _t('Log in to write a review.', 'سجّل الدخول لكتابة تقييم.'),
                  style: TextStyle(color: context.secondaryTextColor),
                )
              else ...[
                Text(
                  mine == null
                      ? _t('Rate ${widget.name}', 'قيّم ${widget.name}')
                      : _t('Your review', 'تقييمك'),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: context.primaryTextColor,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: List.generate(5, (i) {
                    final star = i + 1;
                    return IconButton(
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      iconSize: 36,
                      onPressed: () => setState(() => _rating = star),
                      icon: Icon(
                        star <= _rating ? Icons.star : Icons.star_border,
                        color: const Color(0xFFF5A623),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _comment,
                  maxLines: 3,
                  maxLength: 300,
                  style: TextStyle(
                    color: context.primaryTextColor,
                    fontSize: 15,
                  ),
                  decoration: InputDecoration(
                    hintText: _t('Write your comment (optional)',
                        'اكتب تعليقك (اختياري)'),
                    hintStyle: TextStyle(color: context.secondaryTextColor),
                    filled: true,
                    fillColor: isDark
                        ? const Color(0xFF2A2A2A)
                        : const Color(0xFFF5F0EE),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                Row(
                  children: [
                    ElevatedButton(
                      onPressed: _saving ? null : () => _submit(mine != null),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.brown,
                        foregroundColor: Colors.white,
                      ),
                      child: _saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(mine == null
                              ? _t('Submit review', 'إرسال التقييم')
                              : _t('Update review', 'تحديث التقييم')),
                    ),
                    const SizedBox(width: 8),
                    if (mine != null)
                      TextButton(
                        onPressed: () => _deleteReview(uid, _t('you', 'أنت')),
                        child: Text(
                          _t('Delete mine', 'حذف تقييمي'),
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                  ],
                ),
              ],
              const Divider(height: 28),
              if (reviews.isEmpty)
                Text(
                  _t('No reviews yet. Be the first!',
                      'لا توجد آراء بعد. كن الأول!'),
                  style: TextStyle(color: context.secondaryTextColor),
                )
              else
                ...reviews.map(
                  (r) => _ReviewTile(
                    type: widget.type,
                    id: widget.id,
                    reviewUid: r.key,
                    data: r.value,
                    isAdmin: _isAdmin,
                    onDelete: () => _deleteReview(
                        r.key, (r.value['userName'] ?? 'user').toString()),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSummary(BuildContext context, RatingStats stats) {
    if (stats.count == 0) {
      return Text(
        _t('No ratings yet', 'لا توجد تقييمات بعد'),
        style: TextStyle(color: context.secondaryTextColor),
      );
    }
    final maxCount = stats.distribution.reduce((a, b) => a > b ? a : b);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Column(
          children: [
            Text(
              stats.average.toStringAsFixed(1),
              style: TextStyle(
                fontSize: 38,
                fontWeight: FontWeight.bold,
                color: context.primaryTextColor,
              ),
            ),
            StarsRow(value: stats.average, size: 18),
            const SizedBox(height: 2),
            Text(
              _t('${stats.count} reviews', '${stats.count} تقييم'),
              style: TextStyle(color: context.secondaryTextColor, fontSize: 12),
            ),
          ],
        ),
        const SizedBox(width: 20),
        Expanded(
          child: Column(
            children: [
              for (var star = 5; star >= 1; star--)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Text('$star',
                          style: TextStyle(
                              color: context.primaryTextColor, fontSize: 12)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            minHeight: 8,
                            value: maxCount == 0
                                ? 0
                                : stats.distribution[star - 1] / maxCount,
                            backgroundColor: Colors.brown.shade100,
                            valueColor: const AlwaysStoppedAnimation(
                                Color(0xFFF5A623)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      SizedBox(
                        width: 22,
                        child: Text(
                          '${stats.distribution[star - 1]}',
                          style: TextStyle(
                              color: context.secondaryTextColor, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ReviewTile extends StatefulWidget {
  const _ReviewTile({
    required this.type,
    required this.id,
    required this.reviewUid,
    required this.data,
    required this.isAdmin,
    required this.onDelete,
  });

  final String type;
  final String id;
  final String reviewUid;
  final Map data;
  final bool isAdmin;
  final VoidCallback onDelete;

  @override
  State<_ReviewTile> createState() => _ReviewTileState();
}

class _ReviewTileState extends State<_ReviewTile> {
  bool _replying = false;
  final TextEditingController _reply = TextEditingController();

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  Future<void> _sendReply() async {
    final text = _reply.text.trim();
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (text.isEmpty || uid == null) return;
    try {
      await reviewsRef(widget.type, widget.id)
          .child(widget.reviewUid)
          .child('replies')
          .push()
          .set({
        'uid': uid,
        'userName': currentUserName(),
        'text': text,
        'createdAt': ServerValue.timestamp,
      });
      if (!mounted) return;
      setState(() {
        _replying = false;
        _reply.clear();
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_t('Could not send: $e', 'تعذر الإرسال: $e'))),
      );
    }
  }

  Future<void> _deleteReply(String replyId) async {
    final ok = await confirmAction(
      context,
      title: _t('Delete this reply?', 'حذف هذا الرد؟'),
      message: _t('The reply will be removed.', 'سيتم حذف الرد.'),
      confirmLabel: _t('Delete', 'حذف'),
      danger: true,
    );
    if (ok) {
      await reviewsRef(widget.type, widget.id)
          .child(widget.reviewUid)
          .child('replies')
          .child(replyId)
          .remove();
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final raw = d['rating'];
    final rating = raw is int ? raw : int.tryParse('$raw') ?? 0;
    final comment = (d['comment'] ?? '').toString();
    final name = (d['userName'] ?? 'Visitor').toString();
    final myUid = FirebaseAuth.instance.currentUser?.uid;

    final replies = <MapEntry<String, Map>>[];
    if (d['replies'] is Map) {
      for (final e in (d['replies'] as Map).entries) {
        if (e.value is Map) {
          replies.add(MapEntry(e.key.toString(), e.value as Map));
        }
      }
      replies.sort((a, b) {
        final x = a.value['createdAt'];
        final y = b.value['createdAt'];
        return (x is int ? x : 0).compareTo(y is int ? y : 0);
      });
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: Colors.brown.shade200,
                child: Text(
                  name.isEmpty ? '?' : name[0].toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: context.primaryTextColor,
                      ),
                    ),
                    Row(
                      children: [
                        StarsRow(value: rating.toDouble(), size: 15),
                        const SizedBox(width: 6),
                        Text(
                          _formatDate(d['updatedAt'] ?? d['createdAt']),
                          style: TextStyle(
                            color: context.secondaryTextColor,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (widget.isAdmin && widget.reviewUid != myUid)
                IconButton(
                  tooltip: _t('Delete review', 'حذف التقييم'),
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                  onPressed: widget.onDelete,
                ),
            ],
          ),
          if (comment.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 42),
              child: Text(
                comment,
                style: TextStyle(
                  color: context.primaryTextColor,
                  fontSize: 14,
                  height: 1.4,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(left: 30),
            child: TextButton.icon(
              onPressed: () => setState(() => _replying = !_replying),
              icon: const Icon(Icons.reply, size: 16, color: Colors.brown),
              label: Text(
                _t('Reply', 'رد'),
                style: const TextStyle(
                  color: Colors.brown,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          for (final r in replies)
            Container(
              margin: const EdgeInsets.only(left: 42, bottom: 6),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: context.isDark
                    ? const Color(0xFF2A2A2A)
                    : const Color(0xFFF5F0EE),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${r.value['userName'] ?? 'Visitor'}  ·  ${_formatDate(r.value['createdAt'])}',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                            color: context.secondaryTextColor,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          (r.value['text'] ?? '').toString(),
                          style: TextStyle(
                            color: context.primaryTextColor,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (widget.isAdmin || r.value['uid'] == myUid)
                    InkWell(
                      onTap: () => _deleteReply(r.key),
                      child: const Padding(
                        padding: EdgeInsets.all(4),
                        child: Icon(Icons.close, size: 16, color: Colors.red),
                      ),
                    ),
                ],
              ),
            ),
          if (_replying)
            Padding(
              padding: const EdgeInsets.only(left: 42),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _reply,
                      style: TextStyle(
                          color: context.primaryTextColor, fontSize: 14),
                      decoration: InputDecoration(
                        hintText: _t('Write a reply...', 'اكتب ردك...'),
                        hintStyle: TextStyle(color: context.secondaryTextColor),
                        isDense: true,
                        filled: true,
                        fillColor: context.isDark
                            ? const Color(0xFF2A2A2A)
                            : const Color(0xFFF5F0EE),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _sendReply,
                    icon: const Icon(Icons.send, color: Colors.brown),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}