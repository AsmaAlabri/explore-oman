import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_settings.dart';
import 'business.dart';
import 'filter_bar.dart';
import 'favorites.dart';
import 'l10n/app_strings.dart';
import 'place_details.dart';
import 'place_icons.dart';
import 'widgets/app_scaffold.dart';

/// Events now live in Firebase ('events' node) instead of being
/// hardcoded, so admins can add/edit/remove them from the app. Each
/// event stores BOTH an English and Arabic version of its text, plus
/// a list of "info lines" (Date / Timing / Things To Do, etc.) in
/// both languages, the same shape the original hardcoded content used.
class EventItem {
  const EventItem({
    required this.id,
    required this.nameEn,
    required this.nameAr,
    required this.locationEn,
    required this.locationAr,
    required this.descriptionEn,
    required this.descriptionAr,
    required this.infoLinesEn,
    required this.infoLinesAr,
    required this.iconKey,
    this.imageAsset,
    this.imageUrl,
    this.startDate,
    this.endDate,
    this.startTime,
    this.endTime,
    this.fee = 0,
    this.maxParticipants = 0,
    this.venueEn = '',
    this.venueAr = '',
  });

  final String id;
  final String nameEn;
  final String nameAr;
  final String locationEn;
  final String locationAr;
  final String descriptionEn;
  final String descriptionAr;
  final List<String> infoLinesEn;
  final List<String> infoLinesAr;
  final String iconKey;
  final String? imageAsset;
  final String? imageUrl;

  /// Booking details. Dates are 'yyyy-MM-dd', times are 'HH:mm'.
  /// fee is in OMR (0 = free). maxParticipants 0 = unlimited.
  final String? startDate;
  final String? endDate;
  final String? startTime;
  final String? endTime;
  final double fee;
  final int maxParticipants;
  final String venueEn;
  final String venueAr;

  String name(bool arabic) => arabic ? nameAr : nameEn;
  String location(bool arabic) => arabic ? locationAr : locationEn;
  String description(bool arabic) => arabic ? descriptionAr : descriptionEn;
  List<String> infoLines(bool arabic) => arabic ? infoLinesAr : infoLinesEn;
  IconData get icon => placeIconFor(iconKey);

  Map<String, dynamic> toMap() => {
        'name_en': nameEn,
        'name_ar': nameAr,
        'location_en': locationEn,
        'location_ar': locationAr,
        'description_en': descriptionEn,
        'description_ar': descriptionAr,
        'infoLines_en': infoLinesEn,
        'infoLines_ar': infoLinesAr,
        'icon': iconKey,
        if (imageAsset != null) 'imageAsset': imageAsset,
        if (imageUrl != null) 'imageUrl': imageUrl,
        if (startDate != null) 'startDate': startDate,
        if (endDate != null) 'endDate': endDate,
        if (startTime != null) 'startTime': startTime,
        if (endTime != null) 'endTime': endTime,
        'fee': fee,
        'maxParticipants': maxParticipants,
        'venue_en': venueEn,
        'venue_ar': venueAr,
      };

  static List<String> _lines(dynamic raw) {
    if (raw is List) return raw.map((e) => e.toString()).toList();
    return const [];
  }

  static EventItem fromMap(String id, Map<dynamic, dynamic> map) {
    final linesEn = _lines(map['infoLines_en']);
    final linesAr = _lines(map['infoLines_ar']);

    return EventItem(
      id: id,
      nameEn: map['name_en']?.toString() ?? '',
      nameAr: map['name_ar']?.toString() ?? map['name_en']?.toString() ?? '',
      locationEn: map['location_en']?.toString() ?? '',
      locationAr: map['location_ar']?.toString() ??
          map['location_en']?.toString() ??
          '',
      descriptionEn: map['description_en']?.toString() ?? '',
      descriptionAr: map['description_ar']?.toString() ??
          map['description_en']?.toString() ??
          '',
      infoLinesEn: linesEn,
      infoLinesAr: linesAr.isNotEmpty ? linesAr : linesEn,
      iconKey: map['icon']?.toString() ?? kDefaultPlaceIconKey,
      imageAsset: map['imageAsset']?.toString(),
      imageUrl: map['imageUrl']?.toString(),
      startDate: map['startDate']?.toString(),
      endDate: map['endDate']?.toString(),
      startTime: map['startTime']?.toString(),
      endTime: map['endTime']?.toString(),
      fee: map['fee'] is num
          ? (map['fee'] as num).toDouble()
          : double.tryParse('${map['fee']}') ?? 0,
      maxParticipants: map['maxParticipants'] is num
          ? (map['maxParticipants'] as num).toInt()
          : int.tryParse('${map['maxParticipants']}') ?? 0,
      venueEn: map['venue_en']?.toString() ?? '',
      venueAr: map['venue_ar']?.toString() ?? map['venue_en']?.toString() ?? '',
    );
  }
}

final eventsRef = FirebaseDatabase.instance.ref('events');

/// Adds the 4 original events to Firebase, but only the ones that
/// aren't already there (checked one by one, by their fixed
/// seed_event_N key) — so it's safe to call every time the page loads.
/// It never touches or overwrites anything else in the node, including
/// events added later through the admin screen.
Future<void> seedEventsIfEmpty() async {
  final allSeeds = <String, Map<String, dynamic>>{
    'seed_event_1': const EventItem(
      id: 'seed_event_1',
      nameEn: 'Muscat Festival',
      nameAr: 'مهرجان مسقط',
      locationEn: 'Muscat',
      locationAr: 'مسقط',
      descriptionEn:
          'Oman welcomes you all to start the new year by exploring the '
          'Muscat night festivals.',
      descriptionAr:
          'ترحب عُمان بالجميع لبدء العام الجديد من خلال استكشاف مهرجانات '
          'مسقط الليلية.',
      infoLinesEn: [
        'Date: The Muscat festival 2026 dates are expected to run from '
            'January to February 2026.',
        'Timing: 4:00 PM - 11:00 PM',
        'Things To Do: Explore the open-air stage shows during the '
            'Muscat night festival, look at the local artefacts and '
            'taste the famous cuisine of Oman.',
      ],
      infoLinesAr: [
        'التاريخ: من المتوقع أن يقام مهرجان مسقط 2026 من يناير إلى '
            'فبراير 2026.',
        'التوقيت: 4:00 مساءً - 11:00 مساءً',
        'الأنشطة: استكشف العروض المسرحية في الهواء الطلق خلال مهرجان '
            'مسقط الليلي، وشاهد الحرف المحلية وتذوق المأكولات العُمانية '
            'الشهيرة.',
      ],
      iconKey: 'celebration',
      imageAsset: 'assets/events/muscat_festival.jpg',
    ).toMap(),
    'seed_event_2': const EventItem(
      id: 'seed_event_2',
      nameEn: 'Salalah Tourism Festival',
      nameAr: 'مهرجان صلالة السياحي',
      locationEn: 'Salalah',
      locationAr: 'صلالة',
      descriptionEn:
          'The Festival is a famous attraction to tourists. This '
          'festival in Salalah has expanded to an international '
          'festival because of the high efforts.',
      descriptionAr:
          'يُعد المهرجان جذبًا مشهورًا للسياح، وقد توسع هذا المهرجان في '
          'صلالة ليصبح مهرجانًا عالميًا بفضل الجهود الكبيرة.',
      infoLinesEn: [
        'Date: Held annually during the Khareef (monsoon) season, '
            'typically July to September.',
        'Timing: Evening hours, from around 4:00 PM until late.',
        'Things To Do: Enjoy cultural pavilions, live music, local '
            'produce markets, and the cool Salalah monsoon weather.',
      ],
      infoLinesAr: [
        'التاريخ: يُقام سنويًا خلال موسم الخريف، عادةً من يوليو إلى '
            'سبتمبر.',
        'التوقيت: ساعات المساء، من حوالي الرابعة عصرًا حتى وقت متأخر.',
        'الأنشطة: استمتع بالأجنحة الثقافية والموسيقى الحية وأسواق '
            'المنتجات المحلية وأجواء الخريف الباردة في صلالة.',
      ],
      iconKey: 'cloud',
      imageAsset: 'assets/events/salalah_tourism_festival.jpg',
    ).toMap(),
    'seed_event_3': const EventItem(
      id: 'seed_event_3',
      nameEn: 'Muscat International Book Fair',
      nameAr: 'معرض مسقط الدولي للكتاب',
      locationEn: 'Muscat',
      locationAr: 'مسقط',
      descriptionEn:
          'Get to see books related to Omani heritage and history, '
          'which further contribute to enhancing cultural understanding.',
      descriptionAr:
          'تعرف على الكتب المتعلقة بالتراث والتاريخ العُماني، مما يسهم '
          'في تعزيز الفهم الثقافي.',
      infoLinesEn: [
        'Date: Usually held in February each year.',
        'Timing: Daily, morning through evening.',
        'Things To Do: Browse regional and international publishers, '
            'attend author talks, and pick up books on Omani history '
            'and culture.',
      ],
      infoLinesAr: [
        'التاريخ: يُقام عادةً في فبراير من كل عام.',
        'التوقيت: يوميًا، من الصباح حتى المساء.',
        'الأنشطة: تصفح إصدارات دور النشر المحلية والعالمية، واحضر '
            'لقاءات مع المؤلفين، واقتنِ كتبًا عن تاريخ عُمان وثقافتها.',
      ],
      iconKey: 'menu_book',
      imageAsset: 'assets/events/muscat_book_fair.jpg',
    ).toMap(),
    'seed_event_4': const EventItem(
      id: 'seed_event_4',
      nameEn: 'Oman Marathon 2026',
      nameAr: 'ماراثون عُمان 2026',
      locationEn: 'Muscat',
      locationAr: 'مسقط',
      descriptionEn:
          'Escape to Oman Marathon blended with adventures, vibrant '
          'coastal views making it a perfect event for runners and '
          'creates a memorable journey.',
      descriptionAr:
          'اهرب إلى ماراثون عُمان الممزوج بالمغامرة والإطلالات الساحلية '
          'النابضة بالحياة، مما يجعله فعالية مثالية للعدائين ويخلق '
          'رحلة لا تُنسى.',
      infoLinesEn: [
        'Date: Typically held in January.',
        'Timing: Early morning start, around 6:00 AM.',
        'Things To Do: Run the coastal course, cheer at the finish '
            'line festival, or join the family fun-run.',
      ],
      infoLinesAr: [
        'التاريخ: يُقام عادةً في يناير.',
        'التوقيت: بداية مبكرة في الصباح، حوالي الساعة 6:00 صباحًا.',
        'الأنشطة: اركض على المسار الساحلي، احتفل عند خط النهاية، أو '
            'شارك في سباق الجري العائلي.',
      ],
      iconKey: 'directions_run',
      imageAsset: 'assets/events/oman_marathon.jpg',
    ).toMap(),
  };

  final snapshot = await eventsRef.get();
  final existingKeys = <String>{};
  final value = snapshot.value;
  if (value is Map) {
    existingKeys.addAll(value.keys.map((k) => k.toString()));
  }

  final missing = <String, Map<String, dynamic>>{};
  for (final entry in allSeeds.entries) {
    if (!existingKeys.contains(entry.key)) {
      missing[entry.key] = entry.value;
    }
  }

  if (missing.isEmpty) return;

  await eventsRef.update(missing);
}

class EventsPage extends StatefulWidget {
  const EventsPage({super.key});

  @override
  State<EventsPage> createState() => _EventsPageState();
}

class _EventsPageState extends State<EventsPage> {
  final _searchController = TextEditingController();
  String _query = '';
  String? _location;
  String? _type;
  bool _filtersOpen = false;
  bool _showPast = false;
  DateTime? _from;
  DateTime? _to;

  // Note: seeding the original events is done from the Admin Dashboard
  // (see admin_home.dart), not here. Tourist accounts only have read
  // access to the 'events' node, so a write attempted from this page
  // would silently fail under Firebase's security rules.

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  static String _two(int n) => n.toString().padLeft(2, '0');
  static String _dateStr(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';
  static String _todayStr() => _dateStr(DateTime.now());

  Future<void> _pickDate(bool isFrom) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: (isFrom ? _from : _to) ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );
    if (picked != null) {
      setState(() => isFrom ? _from = picked : _to = picked);
    }
  }

  Widget _buildDateFilters(BuildContext context) {
    final ar = AppSettings.instance.isArabic;
    String t(String en, String arText) => ar ? arText : en;
    final hasAny = _from != null || _to != null || _showPast;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ActionChip(
            avatar: const Icon(Icons.calendar_today, size: 16),
            label: Text(_from == null
                ? t('From date', 'من تاريخ')
                : _dateStr(_from!)),
            onPressed: () => _pickDate(true),
          ),
          ActionChip(
            avatar: const Icon(Icons.calendar_today, size: 16),
            label: Text(_to == null ? t('To date', 'إلى تاريخ') : _dateStr(_to!)),
            onPressed: () => _pickDate(false),
          ),
          FilterChip(
            label: Text(t('Show past events', 'عرض الفعاليات السابقة')),
            selected: _showPast,
            onSelected: (v) => setState(() => _showPast = v),
          ),
          if (hasAny)
            TextButton(
              onPressed: () => setState(() {
                _from = null;
                _to = null;
                _showPast = false;
              }),
              child: Text(t('Clear', 'مسح')),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppSettings.instance,
      builder: (context, _) {
        final arabic = AppSettings.instance.isArabic;

        return ListScaffold(
          title: tr('events'),
          body: Column(
            children: [
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                  controller: _searchController,
                  onChanged: (value) => setState(() => _query = value),
                  decoration: InputDecoration(
                    hintText: tr('search_events_hint'),
                    hintStyle: const TextStyle(color: Colors.black54),
                    prefixIcon: Icon(Icons.search, color: Colors.brown[800]),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(vertical: 0),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide:
                          BorderSide(color: Colors.brown[700]!, width: 1.4),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide:
                          BorderSide(color: Colors.brown[700]!, width: 1.4),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide:
                          BorderSide(color: Colors.brown[900]!, width: 2),
                    ),
                  ),
                ),
                    ),
                    const SizedBox(width: 8),
                    FilterToggleButton(
                      isOpen: _filtersOpen,
                      hasActiveFilter: _location != null ||
                          _type != null ||
                          _from != null ||
                          _to != null ||
                          _showPast,
                      onTap: () =>
                          setState(() => _filtersOpen = !_filtersOpen),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: StreamBuilder<DatabaseEvent>(
                  stream: eventsRef.onValue,
                  builder: (context, eventSnapshot) {
                    if (eventSnapshot.connectionState ==
                        ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    final eventValue = eventSnapshot.data?.snapshot.value;
                    final events = <EventItem>[];

                    if (eventValue is Map) {
                      for (final entry in eventValue.entries) {
                        if (entry.value is Map) {
                          events.add(
                            EventItem.fromMap(
                              entry.key.toString(),
                              entry.value as Map,
                            ),
                          );
                        }
                      }
                    }

                    // Approved local businesses are shown mixed in here,
                    // alongside real events — see business.dart. This
                    // never touches the 'events' node or the Destinations
                    // /Explore page at all.
                    return StreamBuilder<DatabaseEvent>(
                      stream: businessesRef.onValue,
                      builder: (context, bizSnapshot) {
                        final bizValue = bizSnapshot.data?.snapshot.value;
                        final businesses = <Business>[];

                        if (bizValue is Map) {
                          for (final entry in bizValue.entries) {
                            if (entry.value is Map) {
                              final b = Business.fromMap(
                                entry.key.toString(),
                                entry.value as Map,
                              );
                              if (b.status == 'approved' ||
                                  b.status == 'delete_requested') {
                                businesses.add(b);
                              }
                            }
                          }
                        }

                        final items = <_EventOrBusiness>[
                          ...events.map(_EventOrBusiness.event),
                          ...businesses.map(_EventOrBusiness.business),
                        ];

                        final locations = locationOptions(
                          items.map((i) => i.location(arabic)),
                        );
                        final types = typeOptions(items.map((i) => i.iconKey));

                        // A selected filter that no longer exists (e.g.
                        // after switching language) is treated as "All".
                        final activeLocation =
                            locations.any((o) => o.value == _location)
                                ? _location
                                : null;
                        final activeType =
                            types.any((o) => o.value == _type) ? _type : null;

                        final filtered = items.where((item) {
                          if (activeLocation != null &&
                              item.location(arabic).trim() !=
                                  activeLocation) {
                            return false;
                          }
                          if (activeType != null &&
                              item.iconKey != activeType) {
                            return false;
                          }
                          final ev = item.event;
                          if (ev != null) {
                            final last = ev.endDate ?? ev.startDate;
                            if (!_showPast &&
                                last != null &&
                                last.compareTo(_todayStr()) < 0) {
                              return false;
                            }
                            final start = ev.startDate;
                            if (start != null) {
                              if (_from != null &&
                                  (ev.endDate ?? start).compareTo(_dateStr(_from!)) < 0) {
                                return false;
                              }
                              if (_to != null && start.compareTo(_dateStr(_to!)) > 0) {
                                return false;
                              }
                            }
                          }
                          if (_query.isEmpty) return true;
                          final q = _query.toLowerCase();
                          return item.name(arabic).toLowerCase().contains(q) ||
                              item
                                  .location(arabic)
                                  .toLowerCase()
                                  .contains(q);
                        }).toList();

                        final empty = AppEmptyState(
                          icon: Icons.event_busy,
                          message: tr('no_events_match'),
                        );

                        final grid = ListView.builder(
                          padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
                          itemCount: filtered.length,
                          itemBuilder: (context, index) {
                            final item = filtered[index];
                            return _EventCard(
                              item: item,
                              arabic: arabic,
                              onOpen: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => PlaceDetailsPage(
                                      name: item.name(arabic),
                                      icon: item.icon,
                                      infoLines: item.infoLines(arabic),
                                      imageAsset: item.imageAsset,
                                      imageUrl: item.imageUrl,
                                      location: item.location(arabic),
                                      trackType: item.trackType,
                                      trackId: item.trackId,
                                      trackName: item.trackName,
                                    ),
                                  ),
                                );
                              },
                            );
                          },
                        );

                        return Column(
                          children: [
                            if (_filtersOpen && locations.length > 1)
                              FilterChipsRow(
                                options: locations,
                                selected: activeLocation,
                                onChanged: (v) =>
                                    setState(() => _location = v),
                              ),
                            if (_filtersOpen && types.length > 1)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: FilterChipsRow(
                                  options: types,
                                  selected: activeType,
                                  onChanged: (v) => setState(() => _type = v),
                                ),
                              ),
                            if (_filtersOpen) _buildDateFilters(context),
                            const SizedBox(height: 6),
                            Expanded(child: filtered.isEmpty ? empty : grid),
                          ],
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Lets the grid above render an [EventItem] and an approved [Business]
/// through the same card code, without changing either model. A
/// business has no separate EN/AR text (it's the owner's own words),
/// so its name/location/description are shown as-is in both languages.
class _EventOrBusiness {
  const _EventOrBusiness._({this.event, this.business});

  factory _EventOrBusiness.event(EventItem e) => _EventOrBusiness._(event: e);
  factory _EventOrBusiness.business(Business b) =>
      _EventOrBusiness._(business: b);

  final EventItem? event;
  final Business? business;

  String name(bool arabic) => event?.name(arabic) ?? business?.name ?? '';
  String location(bool arabic) =>
      event?.location(arabic) ?? business?.location ?? '';
  String description(bool arabic) =>
      event?.description(arabic) ?? business?.description ?? '';
  IconData get icon => event?.icon ?? business!.icon;
  String get iconKey => event?.iconKey ?? business!.iconKey;
  String get trackType => event != null ? 'event' : 'business';
  String get trackId => event?.id ?? business!.id;
  String get trackName => event?.nameEn ?? business!.name;
  String? get imageAsset => event?.imageAsset;
  String? get startDate => event?.startDate;
  String? get endDate => event?.endDate;
  double get fee => event?.fee ?? 0;
  String? get imageUrl => event?.imageUrl ?? business?.imageUrl;

  List<String> infoLines(bool arabic) {
    if (event != null) return event!.infoLines(arabic);
    final b = business!;
    return [
      'Local business',
      if (b.phone.isNotEmpty) 'Phone: ${b.phone}',
    ];
  }
}

const _monthsEn = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];
const _monthsAr = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];

/// One event / local-business card: photo, date badge, Free/Paid tag,
/// title, venue and an "add to calendar" shortcut.
class _EventCard extends StatelessWidget {
  const _EventCard({
    required this.item,
    required this.arabic,
    required this.onOpen,
  });

  final _EventOrBusiness item;
  final bool arabic;
  final VoidCallback onOpen;

  String _t(String en, String ar) => arabic ? ar : en;

  Future<void> _addToCalendar(BuildContext context) async {
    final ev = item.event;
    final start = ev?.startDate;
    if (ev == null || start == null) return;
    final s = DateTime.tryParse(start);
    if (s == null) return;
    final e = DateTime.tryParse(ev.endDate ?? start) ?? s;

    String d(DateTime x) =>
        '${x.year}${x.month.toString().padLeft(2, '0')}${x.day.toString().padLeft(2, '0')}';
    String t(DateTime day, String? hhmm) {
      final p = (hhmm ?? '').split(':');
      final h = p.length == 2 ? int.tryParse(p[0]) ?? 0 : 0;
      final m = p.length == 2 ? int.tryParse(p[1]) ?? 0 : 0;
      return '${d(day)}T${h.toString().padLeft(2, '0')}${m.toString().padLeft(2, '0')}00';
    }

    final String dates;
    if (ev.startTime != null && ev.endTime != null) {
      dates = '${t(s, ev.startTime)}/${t(e, ev.endTime)}';
    } else {
      dates = '${d(s)}/${d(e.add(const Duration(days: 1)))}'; // all-day
    }

    final venue = ev.venueEn.isNotEmpty ? ev.venueEn : ev.locationEn;
    final url = Uri.https('calendar.google.com', '/calendar/render', {
      'action': 'TEMPLATE',
      'text': ev.nameEn,
      'dates': dates,
      'location': '$venue, Oman',
      'details': ev.descriptionEn,
    });
    final ok = await launchUrl(url, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_t('Could not open the calendar.', 'تعذر فتح التقويم.'))),
      );
    }
  }

  Widget _image() {
    Widget placeholder() => Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Colors.brown[300]!, Colors.brown[700]!],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Icon(item.icon, color: Colors.white70, size: 48),
        );
    final url = item.imageUrl;
    if (url != null && url.isNotEmpty) {
      return Image.network(url,
          fit: BoxFit.cover, errorBuilder: (_, __, ___) => placeholder());
    }
    if (item.imageAsset != null) {
      return Image.asset(item.imageAsset!,
          fit: BoxFit.cover, errorBuilder: (_, __, ___) => placeholder());
    }
    return placeholder();
  }

  Widget _tag(String text, Color bg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(text,
            style: const TextStyle(
                color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold)),
      );

  @override
  Widget build(BuildContext context) {
    final ev = item.event;
    final start = ev?.startDate != null ? DateTime.tryParse(ev!.startDate!) : null;
    final isEvent = ev != null;
    final venue = ev != null && (arabic ? ev.venueAr : ev.venueEn).isNotEmpty
        ? (arabic ? ev.venueAr : ev.venueEn)
        : item.location(arabic);

    final timeLine = ev?.startTime != null
        ? (ev!.endTime != null ? '${ev.startTime} - ${ev.endTime}' : ev.startTime!)
        : null;

    return GestureDetector(
      onTap: onOpen,
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          color: context.surfaceColor,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.10),
              blurRadius: 12,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _image(),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: 56,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Colors.black.withOpacity(0.4)],
                        ),
                      ),
                    ),
                  ),
                  if (start != null)
                    PositionedDirectional(
                      top: 12,
                      start: 12,
                      child: Container(
                        width: 54,
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.2),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Column(
                          children: [
                            Text(
                              '${start.day}',
                              style: TextStyle(
                                fontSize: 20,
                                height: 1.1,
                                fontWeight: FontWeight.bold,
                                color: Colors.brown[800],
                              ),
                            ),
                            Text(
                              (arabic ? _monthsAr : _monthsEn)[start.month - 1],
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Colors.brown[600],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  PositionedDirectional(
                    bottom: 10,
                    end: 10,
                    child: FavoriteStar(type: item.trackType, id: item.trackId),
                  ),
                  PositionedDirectional(
                    top: 12,
                    end: 12,
                    child: isEvent
                        ? _tag(
                            item.fee > 0 ? _t('Paid', 'مدفوع') : _t('Free', 'مجاني'),
                            item.fee > 0 ? Colors.brown.shade700 : Colors.green.shade700,
                          )
                        : _tag(_t('Local business', 'عمل محلي'), Colors.brown.shade600),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
              child: Text(
                item.name(arabic),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: context.primaryTextColor,
                ),
              ),
            ),
            if (venue.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
                child: Row(
                  children: [
                    const Icon(Icons.location_on, size: 16, color: AppColors.pinMaroon),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        venue,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: AppColors.pinMaroon,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (timeLine != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Row(
                  children: [
                    Icon(Icons.access_time, size: 16, color: context.secondaryTextColor),
                    const SizedBox(width: 4),
                    Text(timeLine,
                        style: TextStyle(fontSize: 13, color: context.secondaryTextColor)),
                    if (ev?.endDate != null && ev!.endDate != ev.startDate) ...[
                      const SizedBox(width: 10),
                      Text('→ ${ev.endDate}',
                          style: TextStyle(fontSize: 13, color: context.secondaryTextColor)),
                    ],
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                item.description(arabic),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.35,
                  color: context.secondaryTextColor,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 42,
                      child: ElevatedButton(
                        onPressed: onOpen,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.explorRed,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(tr('e_explore_more'),
                            style: const TextStyle(
                                fontSize: 14, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ),
                  if (start != null) ...[
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 42,
                      height: 42,
                      child: OutlinedButton(
                        onPressed: () => _addToCalendar(context),
                        style: OutlinedButton.styleFrom(
                          padding: EdgeInsets.zero,
                          side: BorderSide(color: Colors.brown.shade300),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Icon(Icons.event_available, color: Colors.brown[700]),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}