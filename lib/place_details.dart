import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_settings.dart';
import 'event_reminders.dart';
import 'favorites.dart';
import 'feedback_page.dart';
import 'l10n/app_strings.dart';
import 'nearby_actions.dart';
import 'package:firebase_database/firebase_database.dart';
import 'reviews.dart';
import 'view_tracker.dart';
import 'widgets/app_scaffold.dart';

/// Detail page shown after tapping "Explore More" on a Destination
/// or Event card. Matches prototype screens 7 (destination) and 11
/// (event, with Date / Timing / Things To Do bullets instead of a
/// plain paragraph).
class PlaceDetailsPage extends StatelessWidget {
  const PlaceDetailsPage({
    super.key,
    required this.name,
    required this.icon,
    this.description,
    this.infoLines,
    this.imageAsset,
    this.imageUrl,
    this.location,
    this.trackType,
    this.trackId,
    this.trackName,
  }) : assert(description != null || infoLines != null,
            'Provide either description or infoLines');

  final String name;
  final IconData icon;

  /// Plain paragraph description (used for destinations).
  final String? description;

  /// Bulleted info lines, e.g. "Date: ...", "Timing: ..." (used for
  /// events).
  final List<String>? infoLines;

  /// Optional local asset photo. Ignored when [imageUrl] is set.
  final String? imageAsset;

  /// Optional photo URL (used for admin-added destinations/events).
  /// Takes priority over [imageAsset] when both are provided. Falls
  /// back to the brown gradient + icon tile when neither is set.
  final String? imageUrl;

  /// City/region (e.g. "Nizwa" or "Muscat"), used together with the
  /// name to build an accurate Google Maps search query.
  final String? location;

  /// Optional: when set, opening this page counts as one view in the
  /// Analytics (type is 'destination', 'event' or 'business').
  final String? trackType;
  final String? trackId;
  final String? trackName;

  Future<void> _openMap(BuildContext context) async {
    final query = Uri.encodeComponent(
      location != null ? '$name, $location, Oman' : '$name, Oman',
    );
    final url = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$query',
    );

    final opened = await launchUrl(url, mode: LaunchMode.externalApplication);

    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('could_not_open_map'))),
      );
    }
  }

  Future<void> _share() async {
    final details = description ?? infoLines?.join('\n') ?? '';
    final locationLine = location != null && location!.isNotEmpty
        ? ' in $location'
        : '';

    final message =
        'Check out $name$locationLine — found it on Explore Oman!'
        '\n\n$details';

    await Share.share(message);
  }

  Widget _buildImage() {
    if (imageUrl != null && imageUrl!.isNotEmpty) {
      return Image.network(
        imageUrl!,
        fit: BoxFit.cover,
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return _placeholderTile();
        },
        errorBuilder: (context, error, stackTrace) => _placeholderTile(),
      );
    }
    if (imageAsset != null) {
      return Image.asset(
        imageAsset!,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => _placeholderTile(),
      );
    }
    return _placeholderTile();
  }

  @override
  Widget build(BuildContext context) {
    return ListScaffold(
      title: tr('place_details_title'),
      showBackButton: true,
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (trackType != null && trackId != null)
              ViewTracker(
                type: trackType!,
                id: trackId!,
                name: trackName ?? name,
              ),
            // Hero photo with the name written on it.
            ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: AspectRatio(
                aspectRatio: 16 / 10,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _buildImage(),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: 130,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              Colors.black.withOpacity(0.75),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (trackType != null && trackId != null)
                      PositionedDirectional(
                        top: 12,
                        end: 12,
                        child: FavoriteStar(type: trackType!, id: trackId!, size: 24),
                      ),
                    Positioned(
                      left: 16,
                      right: 16,
                      bottom: 14,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 24,
                              height: 1.15,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          if (location != null && location!.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                const Icon(Icons.location_on,
                                    size: 16, color: Colors.white70),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    location!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 14, color: Colors.white70),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            // Description card.
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: context.surfaceColor,
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.07),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: description != null
                  ? Text(
                      description!,
                      style: TextStyle(
                        fontSize: 14.5,
                        height: 1.55,
                        color: context.primaryTextColor,
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: infoLines!
                          .map(
                            (line) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Icon(Icons.circle,
                                        size: 7, color: Colors.brown[400]),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      line,
                                      style: TextStyle(
                                        fontSize: 14.5,
                                        height: 1.5,
                                        color: context.primaryTextColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                          .toList(),
                    ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                onPressed: () => _openMap(context),
                icon: const Icon(Icons.map_outlined),
                label: Text(tr('view_on_map')),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.brown[700],
                  foregroundColor: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => FeedbackPage(placeName: name),
                        ),
                      );
                    },
                    icon: const Icon(Icons.feedback_outlined),
                    label: Text(tr('give_feedback')),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: context.primaryTextColor,
                      side: BorderSide(color: context.mutedTextColor),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _share,
                    icon: const Icon(Icons.share_outlined),
                    label: Text(tr('share')),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: context.primaryTextColor,
                      side: BorderSide(color: context.mutedTextColor),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            NearbyActionsRow(name: name, location: location),
            const SizedBox(height: 12),
            if (trackType == 'event' && trackId != null) ...[
              ReminderButton(eventId: trackId!),
              const SizedBox(height: 12),
            ],
            if (trackType == 'event' && trackId != null)
              _EventDetailsCard(id: trackId!),
            if (trackType != null && trackId != null) ...[
              const SizedBox(height: 20),
              ReviewsSection(type: trackType!, id: trackId!, name: name),
            ],
            const SizedBox(height: 20),
          ],
        ),
          ),
        ),
      ),
    );
  }

  Widget _placeholderTile() {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.brown[300]!, Colors.brown[700]!],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Icon(icon, color: Colors.white70, size: 64),
    );
  }
}

/// Date / time / venue / fee / capacity of an event, read live from
/// events/<id>. Shown only when the admin filled those fields in.
class _EventDetailsCard extends StatelessWidget {
  const _EventDetailsCard({required this.id});

  final String id;

  Widget _row(BuildContext context, IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: Colors.brown),
          const SizedBox(width: 8),
          Text('$label: ',
              style: TextStyle(
                  fontWeight: FontWeight.bold, color: context.primaryTextColor)),
          Expanded(
            child: Text(value, style: TextStyle(color: context.primaryTextColor)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ar = AppSettings.instance.isArabic;
    String t(String en, String arText) => ar ? arText : en;

    return StreamBuilder<DatabaseEvent>(
      stream: FirebaseDatabase.instance.ref('events/$id').onValue,
      builder: (context, snap) {
        final m = snap.data?.snapshot.value;
        if (m is! Map) return const SizedBox.shrink();

        String? s(Object? v) {
          final x = v?.toString().trim();
          return (x == null || x.isEmpty) ? null : x;
        }

        final start = s(m['startDate']);
        final end = s(m['endDate']);
        final st = s(m['startTime']);
        final et = s(m['endTime']);
        final venue = ar
            ? (s(m['venue_ar']) ?? s(m['venue_en']))
            : s(m['venue_en']);
        final fee = m['fee'] is num ? (m['fee'] as num).toDouble() : 0.0;
        final max =
            m['maxParticipants'] is num ? (m['maxParticipants'] as num).toInt() : 0;

        if (start == null && st == null && venue == null && fee == 0 && max == 0) {
          return const SizedBox.shrink();
        }

        final dates = start == null
            ? null
            : (end == null || end == start ? start : '$start → $end');
        final times = st == null ? null : (et == null ? st : '$st - $et');
        final isDark = context.isDark;

        return Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
                color: isDark ? Colors.white24 : Colors.brown.shade100),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t('Event details', 'تفاصيل الفعالية'),
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: context.primaryTextColor)),
              const SizedBox(height: 8),
              if (dates != null)
                _row(context, Icons.calendar_today, t('Date', 'التاريخ'), dates),
              if (times != null)
                _row(context, Icons.access_time, t('Time', 'الوقت'), times),
              if (venue != null)
                _row(context, Icons.place, t('Venue', 'المكان'), venue),
              _row(context, Icons.sell, t('Fee', 'الرسوم'),
                  fee <= 0 ? t('Free', 'مجاني') : 'OMR ${fee.toStringAsFixed(3)}'),
              if (max > 0)
                _row(context, Icons.groups, t('Max participants', 'الحد الأقصى للمشاركين'),
                    '$max'),
            ],
          ),
        );
      },
    );
  }
}