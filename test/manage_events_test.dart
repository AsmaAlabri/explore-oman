import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/events.dart';

void main() {
  group('Manage Events - EventItem model', () {
    test('stores English and Arabic event information', () {
      final event = EventItem(
        id: 'event_1',
        nameEn: 'Muscat Festival',
        nameAr: 'مهرجان مسقط',
        locationEn: 'Muscat',
        locationAr: 'مسقط',
        descriptionEn: 'A cultural festival',
        descriptionAr: 'مهرجان ثقافي',
        infoLinesEn: ['Date: January', 'Timing: 5 PM'],
        infoLinesAr: ['التاريخ: يناير', 'التوقيت: 5 مساءً'],
        iconKey: 'celebration',
      );

      expect(event.name(false), 'Muscat Festival');
      expect(event.name(true), 'مهرجان مسقط');
      expect(event.location(false), 'Muscat');
      expect(event.location(true), 'مسقط');
      expect(event.description(false), 'A cultural festival');
      expect(event.description(true), 'مهرجان ثقافي');
      expect(event.infoLines(false), ['Date: January', 'Timing: 5 PM']);
      expect(event.infoLines(true), ['التاريخ: يناير', 'التوقيت: 5 مساءً']);
    });

    test('converts event information to the Firebase map format', () {
      final event = EventItem(
        id: 'event_1',
        nameEn: 'Muscat Festival',
        nameAr: 'مهرجان مسقط',
        locationEn: 'Muscat',
        locationAr: 'مسقط',
        descriptionEn: 'A cultural festival',
        descriptionAr: 'مهرجان ثقافي',
        infoLinesEn: ['Date: January'],
        infoLinesAr: ['التاريخ: يناير'],
        iconKey: 'celebration',
        imageUrl: 'https://example.com/event.jpg',
      );

      final map = event.toMap();

      expect(map['name_en'], 'Muscat Festival');
      expect(map['name_ar'], 'مهرجان مسقط');
      expect(map['location_en'], 'Muscat');
      expect(map['location_ar'], 'مسقط');
      expect(map['description_en'], 'A cultural festival');
      expect(map['description_ar'], 'مهرجان ثقافي');
      expect(map['infoLines_en'], ['Date: January']);
      expect(map['infoLines_ar'], ['التاريخ: يناير']);
      expect(map['icon'], 'celebration');
      expect(map['imageUrl'], 'https://example.com/event.jpg');
    });

    test('loads an event from Firebase map data', () {
      final event = EventItem.fromMap('event_1', {
        'name_en': 'Muscat Festival',
        'name_ar': 'مهرجان مسقط',
        'location_en': 'Muscat',
        'location_ar': 'مسقط',
        'description_en': 'A cultural festival',
        'description_ar': 'مهرجان ثقافي',
        'infoLines_en': ['Date: January'],
        'infoLines_ar': ['التاريخ: يناير'],
        'icon': 'celebration',
      });

      expect(event.id, 'event_1');
      expect(event.nameEn, 'Muscat Festival');
      expect(event.nameAr, 'مهرجان مسقط');
      expect(event.iconKey, 'celebration');
    });

    test('falls back to English when Arabic fields are missing', () {
      final event = EventItem.fromMap('event_2', {
        'name_en': 'Oman Marathon',
        'location_en': 'Muscat',
        'description_en': 'A running event',
        'infoLines_en': ['Date: January'],
      });

      expect(event.nameAr, 'Oman Marathon');
      expect(event.locationAr, 'Muscat');
      expect(event.descriptionAr, 'A running event');
      expect(event.infoLinesAr, ['Date: January']);
    });

    test('falls back to English info lines when Arabic lines are empty', () {
      final event = EventItem.fromMap('event_3', {
        'name_en': 'Book Fair',
        'infoLines_en': ['Date: February'],
        'infoLines_ar': [],
      });

      expect(event.infoLinesAr, ['Date: February']);
    });

    test('does not include optional image fields when they are null', () {
      final event = EventItem(
        id: 'event_4',
        nameEn: 'Local Event',
        nameAr: 'فعالية محلية',
        locationEn: 'Ibri',
        locationAr: 'عبري',
        descriptionEn: 'Description',
        descriptionAr: 'الوصف',
        infoLinesEn: const [],
        infoLinesAr: const [],
        iconKey: 'celebration',
      );

      final map = event.toMap();

      expect(map.containsKey('imageAsset'), isFalse);
      expect(map.containsKey('imageUrl'), isFalse);
    });
  });
}