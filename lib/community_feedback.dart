import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

import 'app_settings.dart';
import 'reviews.dart';
import 'ui_helpers.dart';
import 'widgets/app_scaffold.dart';

String _t(String en, String ar) => AppSettings.instance.isArabic ? ar : en;

/// Public feedback wall: every signed-in user (tourist, business
/// owner, admin) can read all feedback, search it, and reply.
/// Admins (adminMode) can additionally delete entries and replies.
class CommunityFeedbackPage extends StatefulWidget {
  const CommunityFeedbackPage({super.key, this.adminMode = false});

  final bool adminMode;

  @override
  State<CommunityFeedbackPage> createState() => _CommunityFeedbackPageState();
}

class _CommunityFeedbackPageState extends State<CommunityFeedbackPage> {
  final _ref = FirebaseDatabase.instance.ref('feedback');
  final _search = TextEditingController();
  String _query = '';
  Map<String, String> _names = {};

  @override
  void initState() {
    super.initState();
    _loadNames();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  // Older entries have no userName; admins can resolve them from users/.
  Future<void> _loadNames() async {
    if (!widget.adminMode) return;
    try {
      final v = (await FirebaseDatabase.instance.ref('users').get()).value;
      final out = <String, String>{};
      if (v is Map) {
        for (final e in v.entries) {
          if (e.value is Map) {
            final n = (e.value as Map)['name']?.toString();
            if (n != null && n.isNotEmpty) out[e.key.toString()] = n;
          }
        }
      }
      if (mounted) setState(() => _names = out);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.listBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.brown[900],
        foregroundColor: Colors.white,
        centerTitle: true,
        title: Text(widget.adminMode
            ? _t('All Feedbacks', 'جميع الآراء')
            : _t('Community Feedbacks', 'آراء المجتمع')),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: TextField(
              controller: _search,
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
              style: readableFieldStyle,
              decoration: readableDecoration(
                _t('Search place, comment or name', 'ابحث بالمكان أو التعليق أو الاسم'),
                suffixIcon: _query.isEmpty
                    ? const Icon(Icons.search, color: Colors.brown)
                    : IconButton(
                        icon: const Icon(Icons.clear, color: Colors.brown),
                        onPressed: () => setState(() {
                          _search.clear();
                          _query = '';
                        }),
                      ),
              ),
            ),
          ),
          Expanded(
            child: StreamBuilder<DatabaseEvent>(
              stream: _ref.onValue,
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snap.hasError) {
                  return Center(child: Text('Error: ${snap.error}'));
                }
                final v = snap.data?.snapshot.value;
                if (v is! Map || v.isEmpty) {
                  return Center(
                    child: Text(
                      _t('No feedback yet.', 'لا توجد آراء بعد.'),
                      style: TextStyle(color: context.secondaryTextColor),
                    ),
                  );
                }
                final items = <MapEntry<String, Map>>[];
                for (final e in v.entries) {
                  if (e.value is Map) {
                    items.add(MapEntry(e.key.toString(), e.value as Map));
                  }
                }
                items.sort((a, b) {
                  final x = a.value['timestamp'];
                  final y = b.value['timestamp'];
                  return (y is int ? y : 0).compareTo(x is int ? x : 0);
                });
                final shown = items.where((e) {
                  if (_query.isEmpty) return true;
                  final d = e.value;
                  final who = (d['userName'] ?? _names[d['userId']] ?? '');
                  final hay =
                      '${d['place']} ${d['comment']} $who'.toLowerCase();
                  return hay.contains(_query);
                }).toList();
                if (shown.isEmpty) {
                  return Center(
                    child: Text(
                      _t('No matching feedback.', 'لا توجد نتائج مطابقة.'),
                      style: TextStyle(color: context.secondaryTextColor),
                    ),
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: shown.length,
                  itemBuilder: (_, i) => _FeedbackCard(
                    id: shown[i].key,
                    data: shown[i].value,
                    adminMode: widget.adminMode,
                    fallbackName: _names[shown[i].value['userId']],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _FeedbackCard extends StatefulWidget {
  const _FeedbackCard({
    required this.id,
    required this.data,
    required this.adminMode,
    this.fallbackName,
  });

  final String id;
  final Map data;
  final bool adminMode;
  final String? fallbackName;

  @override
  State<_FeedbackCard> createState() => _FeedbackCardState();
}

class _FeedbackCardState extends State<_FeedbackCard> {
  final _reply = TextEditingController();
  bool _open = false;

  DatabaseReference get _repliesRef =>
      FirebaseDatabase.instance.ref('feedbackReplies/${widget.id}');

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  String _date(Object? raw) {
    final ms = raw is int ? raw : int.tryParse('$raw');
    if (ms == null) return '';
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)}';
  }

  Future<void> _send() async {
    final text = _reply.text.trim();
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (text.isEmpty || uid == null) return;
    try {
      await _repliesRef.push().set({
        'uid': uid,
        'userName': currentUserName(),
        'text': text,
        'createdAt': ServerValue.timestamp,
      });
      if (!mounted) return;
      setState(() => _reply.clear());
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_t('Could not send: $e', 'تعذر الإرسال: $e'))),
      );
    }
  }

  Future<void> _deleteReply(String rid) async {
    final ok = await confirmAction(
      context,
      title: _t('Delete this reply?', 'حذف هذا الرد؟'),
      message: _t('The reply will be removed.', 'سيتم حذف الرد.'),
      confirmLabel: _t('Delete', 'حذف'),
      danger: true,
    );
    if (ok) await _repliesRef.child(rid).remove();
  }

  Future<void> _deleteFeedback() async {
    final ok = await confirmAction(
      context,
      title: _t('Delete this feedback?', 'حذف هذا الرأي؟'),
      message: _t('It will disappear for everyone, with its replies.',
          'سيختفي للجميع مع ردوده.'),
      confirmLabel: _t('Delete', 'حذف'),
      danger: true,
    );
    if (ok) {
      await _repliesRef.remove();
      await FirebaseDatabase.instance.ref('feedback/${widget.id}').remove();
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final raw = d['rating'];
    final rating = raw is int ? raw : int.tryParse('$raw') ?? 0;
    final comment = (d['comment'] ?? '').toString();
    final who = (d['userName'] ?? widget.fallbackName ?? _t('Visitor', 'زائر'))
        .toString();
    final tags = d['tags'] is List
        ? (d['tags'] as List).map((e) => e.toString()).toList()
        : <String>[];
    final myUid = FirebaseAuth.instance.currentUser?.uid;

    final replies = <MapEntry<String, Map>>[];

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.surfaceColor,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  (d['place'] ?? 'General').toString(),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: context.primaryTextColor,
                  ),
                ),
              ),
              StarsRow(value: rating.toDouble(), size: 16),
              if (widget.adminMode)
                IconButton(
                  tooltip: _t('Delete', 'حذف'),
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                  onPressed: _deleteFeedback,
                ),
            ],
          ),
          Text(
            '$who · ${_date(d['timestamp'])}',
            style: TextStyle(fontSize: 12, color: context.secondaryTextColor),
          ),
          if (comment.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(comment,
                style: TextStyle(fontSize: 14, color: context.primaryTextColor)),
          ],
          if (tags.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: tags
                  .map((t) => Chip(
                        label: Text(t,
                            style: const TextStyle(
                                fontSize: 11, color: Colors.black87)),
                        backgroundColor: Colors.brown[50],
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ))
                  .toList(),
            ),
          ],
          const Divider(height: 20),
          StreamBuilder<DatabaseEvent>(
            stream: _repliesRef.onValue,
            builder: (context, snap) {
              final v = snap.data?.snapshot.value;
              replies.clear();
              if (v is Map) {
                for (final e in v.entries) {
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
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextButton.icon(
                    onPressed: () => setState(() => _open = !_open),
                    icon: const Icon(Icons.reply, size: 16, color: Colors.brown),
                    label: Text(
                      _t('Replies (${replies.length})',
                          'الردود (${replies.length})'),
                      style: const TextStyle(
                          color: Colors.brown, fontWeight: FontWeight.bold),
                    ),
                  ),
                  if (_open) ...[
                    for (final r in replies)
                      Container(
                        margin: const EdgeInsets.only(bottom: 6),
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
                                    '${r.value['userName'] ?? _t('Visitor', 'زائر')} · ${_date(r.value['createdAt'])}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: context.secondaryTextColor,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    (r.value['text'] ?? '').toString(),
                                    style: TextStyle(
                                        color: context.primaryTextColor),
                                  ),
                                ],
                              ),
                            ),
                            if (widget.adminMode || r.value['uid'] == myUid)
                              InkWell(
                                onTap: () => _deleteReply(r.key),
                                child: const Padding(
                                  padding: EdgeInsets.all(4),
                                  child: Icon(Icons.close,
                                      size: 16, color: Colors.red),
                                ),
                              ),
                          ],
                        ),
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _reply,
                            style: readableFieldStyle,
                            decoration: readableDecoration(
                                _t('Write a reply...', 'اكتب ردك...')),
                          ),
                        ),
                        IconButton(
                          onPressed: _send,
                          icon: const Icon(Icons.send, color: Colors.brown),
                        ),
                      ],
                    ),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
