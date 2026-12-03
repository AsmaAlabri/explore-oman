import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

import 'booking.dart';
import 'events.dart';
import 'place_icons.dart';

/// Admin screen: list every event, add a new one, or edit/delete an
/// existing one. Backed by the same 'events' Firebase node the
/// tourist-facing Events page reads from — changes here show up
/// there immediately.
class ManageEventsPage extends StatelessWidget {
  const ManageEventsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF3F1EE),
      appBar: AppBar(
        backgroundColor: Colors.brown[900],
        title: const Text('Manage Events'),
        centerTitle: true,
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: Colors.brown[800],
        icon: const Icon(Icons.add),
        label: const Text('Add Event'),
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const EventFormPage()),
          );
        },
      ),
      body: StreamBuilder(
        stream: eventsRef.onValue,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final value = snapshot.data?.snapshot.value;
          final events = <EventItem>[];

          if (value is Map) {
            for (final entry in value.entries) {
              if (entry.value is Map) {
                events.add(
                  EventItem.fromMap(entry.key.toString(), entry.value as Map),
                );
              }
            }
          }

          events.sort((a, b) => a.nameEn.compareTo(b.nameEn));

          if (events.isEmpty) {
            return const Center(child: Text('No events yet.'));
          }

          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
            itemCount: events.length,
            itemBuilder: (context, index) {
              final e = events[index];
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.06),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  leading: CircleAvatar(
                    backgroundColor: Colors.brown[100],
                    child: Icon(e.icon, color: Colors.brown[800]),
                  ),
                  title: Text(
                    e.nameEn,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    '${e.locationEn}${e.startDate != null ? '  ·  ${e.startDate}' : ''}'
                    '${e.fee > 0 ? '  ·  OMR ${e.fee.toStringAsFixed(3)}' : '  ·  Free'}',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Bookings',
                        icon: const Icon(Icons.confirmation_number_outlined,
                            color: Colors.brown),
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => EventBookingsPage(
                                  id: e.id, name: e.nameEn),
                            ),
                          );
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.edit, color: Colors.brown),
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => EventFormPage(existing: e),
                            ),
                          );
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, color: Colors.red),
                        onPressed: () async {
                          final confirmed = await showDialog<bool>(
                            context: context,
                            builder: (dialogContext) => AlertDialog(
                              title: const Text('Delete event?'),
                              content: Text(
                                'This will permanently remove "${e.nameEn}".',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(dialogContext, false),
                                  child: const Text('Cancel'),
                                ),
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(dialogContext, true),
                                  child: const Text(
                                    'Delete',
                                    style: TextStyle(color: Colors.red),
                                  ),
                                ),
                              ],
                            ),
                          );

                          if (confirmed == true) {
                            await eventsRef.child(e.id).remove();
                          }
                        },
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _InfoLinePair {
  _InfoLinePair({String en = '', String ar = ''})
      : en = TextEditingController(text: en),
        ar = TextEditingController(text: ar);

  final TextEditingController en;
  final TextEditingController ar;

  void dispose() {
    en.dispose();
    ar.dispose();
  }
}

/// Add/edit form for a single event. Pass [existing] to edit; leave
/// it null to create a new one.
class EventFormPage extends StatefulWidget {
  const EventFormPage({super.key, this.existing});

  final EventItem? existing;

  @override
  State<EventFormPage> createState() => _EventFormPageState();
}

class _EventFormPageState extends State<EventFormPage> {
  final _formKey = GlobalKey<FormState>();

  late final _nameEn = TextEditingController(text: widget.existing?.nameEn);
  late final _nameAr = TextEditingController(text: widget.existing?.nameAr);
  late final _locationEn =
      TextEditingController(text: widget.existing?.locationEn);
  late final _locationAr =
      TextEditingController(text: widget.existing?.locationAr);
  late final _descriptionEn =
      TextEditingController(text: widget.existing?.descriptionEn);
  late final _descriptionAr =
      TextEditingController(text: widget.existing?.descriptionAr);
  late final _imageUrl =
      TextEditingController(text: widget.existing?.imageUrl);

  late final _venueEn = TextEditingController(text: widget.existing?.venueEn);
  late final _venueAr = TextEditingController(text: widget.existing?.venueAr);
  late final _startDate =
      TextEditingController(text: widget.existing?.startDate);
  late final _endDate = TextEditingController(text: widget.existing?.endDate);
  late final _startTime =
      TextEditingController(text: widget.existing?.startTime);
  late final _endTime = TextEditingController(text: widget.existing?.endTime);
  late final _fee = TextEditingController(
      text: widget.existing == null ? '0' : '${widget.existing!.fee}');
  late final _max = TextEditingController(
      text: widget.existing == null ? '0' : '${widget.existing!.maxParticipants}');

  late String _iconKey = widget.existing?.iconKey ?? 'celebration';
  late final List<_InfoLinePair> _lines = _initialLines();
  bool _isSaving = false;

  List<_InfoLinePair> _initialLines() {
    final en = widget.existing?.infoLinesEn ?? const [];
    final ar = widget.existing?.infoLinesAr ?? const [];

    if (en.isEmpty) {
      return [_InfoLinePair(), _InfoLinePair(), _InfoLinePair()];
    }

    return List.generate(en.length, (i) {
      return _InfoLinePair(en: en[i], ar: i < ar.length ? ar[i] : '');
    });
  }

  @override
  void dispose() {
    _nameEn.dispose();
    _nameAr.dispose();
    _locationEn.dispose();
    _locationAr.dispose();
    _descriptionEn.dispose();
    _descriptionAr.dispose();
    _imageUrl.dispose();
    _venueEn.dispose();
    _venueAr.dispose();
    _startDate.dispose();
    _endDate.dispose();
    _startTime.dispose();
    _endTime.dispose();
    _fee.dispose();
    _max.dispose();
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  String? _required(String? value) {
    if (value == null || value.trim().isEmpty) return 'Required';
    return null;
  }

  String _two(int n) => n.toString().padLeft(2, '0');

  Future<void> _pickDate(TextEditingController c) async {
    final now = DateTime.now();
    final initial = DateTime.tryParse(c.text) ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );
    if (picked != null) {
      setState(() =>
          c.text = '${picked.year}-${_two(picked.month)}-${_two(picked.day)}');
    }
  }

  Future<void> _pickTime(TextEditingController c) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 16, minute: 0),
    );
    if (picked != null) {
      setState(() => c.text = '${_two(picked.hour)}:${_two(picked.minute)}');
    }
  }

  String? _validNumber(String? v) {
    final n = double.tryParse((v ?? '').trim());
    if (n == null || n < 0) return 'Enter 0 or more';
    return null;
  }

  String? _validInt(String? v) {
    final n = int.tryParse((v ?? '').trim());
    if (n == null || n < 0) return 'Whole number, 0 = unlimited';
    return null;
  }

  String? _validEndDate(String? v) {
    if (v == null || v.isEmpty) return null;
    if (_startDate.text.isNotEmpty && v.compareTo(_startDate.text) < 0) {
      return 'End date is before the start date';
    }
    return null;
  }

  String? _validEndTime(String? v) {
    if (v == null || v.isEmpty) return 'Required';
    final sameDay = _endDate.text.isEmpty || _endDate.text == _startDate.text;
    if (sameDay && _startTime.text.isNotEmpty && v.compareTo(_startTime.text) <= 0) {
      return 'Finish time must be after the start time';
    }
    return null;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);

    final linesEn = _lines
        .map((l) => l.en.text.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final linesAr = _lines
        .map((l) => l.ar.text.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    final data = EventItem(
      id: widget.existing?.id ?? '',
      nameEn: _nameEn.text.trim(),
      nameAr: _nameAr.text.trim(),
      locationEn: _locationEn.text.trim(),
      locationAr: _locationAr.text.trim(),
      descriptionEn: _descriptionEn.text.trim(),
      descriptionAr: _descriptionAr.text.trim(),
      infoLinesEn: linesEn,
      infoLinesAr: linesAr.isNotEmpty ? linesAr : linesEn,
      iconKey: _iconKey,
      imageUrl: _imageUrl.text.trim().isEmpty ? null : _imageUrl.text.trim(),
      startDate: _startDate.text.trim(),
      endDate: _endDate.text.trim().isEmpty ? null : _endDate.text.trim(),
      startTime: _startTime.text.trim(),
      endTime: _endTime.text.trim(),
      fee: double.parse(_fee.text.trim()),
      maxParticipants: int.parse(_max.text.trim()),
      venueEn: _venueEn.text.trim(),
      venueAr: _venueAr.text.trim().isEmpty
          ? _venueEn.text.trim()
          : _venueAr.text.trim(),
    ).toMap();
    // update() only removes a field when it is explicitly null.
    data['endDate'] ??= null;
    data['imageUrl'] ??= null;

    try {
      if (widget.existing != null) {
        // updatedAt lets tourists who turned on a reminder for this
        // event see the change straight away.
        data['updatedAt'] = ServerValue.timestamp;
        await eventsRef.child(widget.existing!.id).update(data);
      } else {
        await eventsRef.push().set(data);
      }
      if (!mounted) return;
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save: $e')),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  InputDecoration _decoration(String label) {
    return InputDecoration(
      labelText: label,
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existing != null;

    return Scaffold(
      backgroundColor: const Color(0xFFF3F1EE),
      appBar: AppBar(
        backgroundColor: Colors.brown[900],
        title: Text(isEditing ? 'Edit Event' : 'Add Event'),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _SectionLabel('Name'),
                TextFormField(
                  controller: _nameEn,
                  decoration: _decoration('Name (English)'),
                  validator: _required,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _nameAr,
                  decoration: _decoration('الاسم (Arabic)'),
                  textDirection: TextDirection.rtl,
                  validator: _required,
                ),

                const SizedBox(height: 18),
                const _SectionLabel('Location'),
                TextFormField(
                  controller: _locationEn,
                  decoration: _decoration('Location (English)'),
                  validator: _required,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _locationAr,
                  decoration: _decoration('الموقع (Arabic)'),
                  textDirection: TextDirection.rtl,
                  validator: _required,
                ),

                const SizedBox(height: 18),
                const _SectionLabel('Short description (shown on the card)'),
                TextFormField(
                  controller: _descriptionEn,
                  decoration: _decoration('Description (English)'),
                  maxLines: 2,
                  validator: _required,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _descriptionAr,
                  decoration: _decoration('الوصف (Arabic)'),
                  textDirection: TextDirection.rtl,
                  maxLines: 2,
                  validator: _required,
                ),

                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: _SectionLabel(
                        'Info lines (Date, Timing, Things To Do, ...)',
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () {
                        setState(() => _lines.add(_InfoLinePair()));
                      },
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Add line'),
                    ),
                  ],
                ),
                ..._lines.asMap().entries.map((entry) {
                  final i = entry.key;
                  final pair = entry.value;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.brown[50],
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Text(
                              'Line ${i + 1}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                              ),
                            ),
                            const Spacer(),
                            if (_lines.length > 1)
                              IconButton(
                                icon: const Icon(Icons.close, size: 18),
                                onPressed: () {
                                  setState(() {
                                    _lines.removeAt(i).dispose();
                                  });
                                },
                              ),
                          ],
                        ),
                        TextFormField(
                          controller: pair.en,
                          decoration: _decoration('English'),
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: pair.ar,
                          decoration: _decoration('Arabic'),
                          textDirection: TextDirection.rtl,
                        ),
                      ],
                    ),
                  );
                }),

                const SizedBox(height: 18),
                const _SectionLabel('Booking details'),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _startDate,
                        readOnly: true,
                        onTap: () => _pickDate(_startDate),
                        decoration: _decoration('Start date'),
                        validator: _required,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _endDate,
                        readOnly: true,
                        onTap: () => _pickDate(_endDate),
                        decoration: _decoration('End date (optional)'),
                        validator: _validEndDate,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _startTime,
                        readOnly: true,
                        onTap: () => _pickTime(_startTime),
                        decoration: _decoration('Start time'),
                        validator: _required,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _endTime,
                        readOnly: true,
                        onTap: () => _pickTime(_endTime),
                        decoration: _decoration('Finish time'),
                        validator: _validEndTime,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _venueEn,
                  decoration: _decoration('Venue (English)'),
                  validator: _required,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _venueAr,
                  decoration: _decoration('المكان (Arabic, optional)'),
                  textDirection: TextDirection.rtl,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _fee,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: _decoration('Fee (OMR, 0 = free)'),
                        validator: _validNumber,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _max,
                        keyboardType: TextInputType.number,
                        decoration: _decoration('Max participants (0 = no limit)'),
                        validator: _validInt,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 18),
                const _SectionLabel('Icon'),
                DropdownButtonFormField<String>(
                  value: _iconKey,
                  decoration: _decoration('Icon'),
                  items: placeIcons.entries
                      .map(
                        (entry) => DropdownMenuItem(
                          value: entry.key,
                          child: Row(
                            children: [
                              Icon(entry.value, size: 20, color: Colors.brown[800]),
                              const SizedBox(width: 10),
                              Text(entry.key),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value != null) setState(() => _iconKey = value);
                  },
                ),

                const SizedBox(height: 18),
                const _SectionLabel(
                  'Photo URL (optional — leave blank to show an icon tile)',
                ),
                TextFormField(
                  controller: _imageUrl,
                  decoration: _decoration('https://...'),
                  keyboardType: TextInputType.url,
                ),

                const SizedBox(height: 28),
                SizedBox(
                  height: 50,
                  child: ElevatedButton(
                    onPressed: _isSaving ? null : _save,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.brown[800],
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: _isSaving
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(isEditing ? 'Save Changes' : 'Add Event'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: const TextStyle(
          fontWeight: FontWeight.bold,
          fontSize: 13,
          color: Colors.brown,
        ),
      ),
    );
  }
}