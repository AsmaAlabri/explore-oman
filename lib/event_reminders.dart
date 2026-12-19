import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

import 'announcements.dart';
import 'app_settings.dart';
import 'events.dart';
import 'place_details.dart';
import 'widgets/app_scaffold.dart';

String _t(String en, String ar) => AppSettings.instance.isArabic ? ar : en;

/// Where this tourist's reminders are stored:
///   users/<uid>/reminders/<eventId>/seenAt
DatabaseReference? remindersRef() {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) return null;
  return FirebaseDatabase.instance.ref('users/${user.uid}/reminders');
}

int _asInt(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;

/// Bell button shown on an event's details page. Turns the reminder
/// for that one event on or off.
class ReminderButton extends StatelessWidget {
  const ReminderButton({super.key, required this.eventId});

  final String eventId;

  Future<void> _toggle(BuildContext context, DatabaseReference ref,
      bool isOn) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (isOn) {
        await ref.child(eventId).remove();
      } else {
        await ref.child(eventId).set({'seenAt': ServerValue.timestamp});
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            isOn
                ? _t('Reminder turned off', 'تم إيقاف التذكير')
                : _t('Reminder turned on. You will see any changes to this event.',
                    'تم تفعيل التذكير. ستظهر لك أي تغييرات على هذه الفعالية.'),
          ),
        ),
      );
    } catch (_) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(_t('Could not change the reminder',
              'تعذّر تغيير التذكير')),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ref = remindersRef();
    if (ref == null) return const SizedBox.shrink();

    return StreamBuilder<DatabaseEvent>(
      stream: ref.child(eventId).onValue,
      builder: (context, snapshot) {
        final isOn = snapshot.data?.snapshot.value != null;
        return SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () => _toggle(context, ref, isOn),
            icon: Icon(
              isOn
                  ? Icons.notifications_active
                  : Icons.notifications_none_outlined,
            ),
            label: Text(
              isOn
                  ? _t('Reminder on', 'التذكير مفعّل')
                  : _t('Remind me about this event', 'ذكّرني بهذه الفعالية'),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: context.primaryTextColor,
              side: BorderSide(color: context.secondaryTextColor),
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
        );
      },
    );
  }
}

/// "My event reminders" list for the Notifications page. Shows the
/// events this tourist turned a reminder on for, always with the
/// latest details from the database. When an admin edits an event, its
/// card updates straight away and shows an UPDATED badge.
class MyRemindersSection extends StatelessWidget {
  const MyRemindersSection({super.key});

  @override
  Widget build(BuildContext context) {
    final ref = remindersRef();
    if (ref == null) return const SizedBox.shrink();

    return StreamBuilder<DatabaseEvent>(
      stream: ref.onValue,
      builder: (context, remSnap) {
        final remValue = remSnap.data?.snapshot.value;
        final seenAt = <String, int>{};
        if (remValue is Map) {
          for (final e in remValue.entries) {
            final v = e.value;
            seenAt[e.key.toString()] = v is Map ? _asInt(v['seenAt']) : 0;
          }
        }
        if (seenAt.isEmpty) return const SizedBox.shrink();

        return StreamBuilder<DatabaseEvent>(
          stream: eventsRef.onValue,
          builder: (context, evSnap) {
            final evValue = evSnap.data?.snapshot.value;
            final cards = <Widget>[];
            final arabic = AppSettings.instance.isArabic;

            if (evValue is Map) {
              for (final id in seenAt.keys) {
                final raw = evValue[id];
                if (raw is! Map) continue;
                final event = EventItem.fromMap(id, raw);
                final updatedAt = _asInt(raw['updatedAt']);
                final isUpdated = updatedAt > seenAt[id]!;
                cards.add(
                  _ReminderCard(
                    event: event,
                    arabic: arabic,
                    isUpdated: isUpdated,
                    updatedAt: updatedAt,
                    onOpen: () {
                      ref.child(id).update({'seenAt': ServerValue.timestamp});
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => PlaceDetailsPage(
                            name: event.name(arabic),
                            icon: event.icon,
                            infoLines: event.infoLines(arabic),
                            imageAsset: event.imageAsset,
                            imageUrl: event.imageUrl,
                            location: event.location(arabic),
                            trackType: 'event',
                            trackId: event.id,
                            trackName: event.nameEn,
                          ),
                        ),
                      );
                    },
                    onRemove: () => ref.child(id).remove(),
                  ),
                );
              }
            }

            if (cards.isEmpty) return const SizedBox.shrink();

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: Text(
                    _t('My event reminders', 'تذكيرات فعالياتي'),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: context.primaryTextColor,
                    ),
                  ),
                ),
                ...cards,
              ],
            );
          },
        );
      },
    );
  }
}

class _ReminderCard extends StatelessWidget {
  const _ReminderCard({
    required this.event,
    required this.arabic,
    required this.isUpdated,
    required this.updatedAt,
    required this.onOpen,
    required this.onRemove,
  });

  final EventItem event;
  final bool arabic;
  final bool isUpdated;
  final int updatedAt;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final lines = event.infoLines(arabic);
    return GestureDetector(
      onTap: onOpen,
      child: AppCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              backgroundColor: Colors.brown[100],
              child: Icon(event.icon, color: Colors.brown[800]),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          event.name(arabic),
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                            color: context.primaryTextColor,
                          ),
                        ),
                      ),
                      if (isUpdated)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.explorRed,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            _t('UPDATED', 'تم التحديث'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    event.location(arabic),
                    style: TextStyle(color: context.secondaryTextColor),
                  ),
                  if (lines.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      lines.first,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        height: 1.4,
                        color: context.primaryTextColor,
                      ),
                    ),
                  ],
                  if (updatedAt > 0) ...[
                    const SizedBox(height: 6),
                    Text(
                      '${_t('Updated', 'آخر تحديث')} ${timeAgo(updatedAt, arabic: arabic)}',
                      style: TextStyle(
                        fontSize: 11,
                        color: context.mutedTextColor,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            IconButton(
              tooltip: _t('Turn off reminder', 'إيقاف التذكير'),
              icon: Icon(Icons.notifications_off_outlined,
                  color: context.mutedTextColor),
              onPressed: onRemove,
            ),
          ],
        ),
      ),
    );
  }
}
