import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_settings.dart';
import 'reviews.dart' show currentUserName;
import 'ui_helpers.dart';
import 'widgets/app_scaffold.dart';

String _t(String en, String ar) => AppSettings.instance.isArabic ? ar : en;

// ---------------------------------------------------------------------
// BOOKING + (SIMULATED) PAYMENT
//
// Data layout in Firebase:
//   bookings/<type>/<id>/<uid>      the booking itself (admin reads all)
//   userBookings/<uid>/<type>_<id>  copy so a tourist sees "My Bookings"
//   bookedSeats/<type>/<id>         running total of booked seats
//
// <type> is 'event' (or 'destination' for entry tickets).
// Seats are reserved with a database TRANSACTION on bookedSeats, so two
// people can never take the last seat at the same time. Payment is a
// simulation: the card form is validated (16 digits + Luhn check, expiry,
// CVV) but nothing is sent anywhere and only the last 4 digits are kept.
// ---------------------------------------------------------------------

const int kMaxSeatsPerBooking = 10;

double _num(Object? v) {
  if (v is num) return v.toDouble();
  return double.tryParse('$v') ?? 0;
}

String omr(double v) => 'OMR ${v.toStringAsFixed(3)}';

String _todayStr() {
  final d = DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}

String _formatMillis(Object? raw) {
  final ms = raw is int ? raw : int.tryParse('$raw');
  if (ms == null) return '';
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}

/// What the booking screens need to know about an event / destination.
class BookingInfo {
  BookingInfo({
    required this.type,
    required this.fee,
    required this.max,
    this.startDate,
    this.endDate,
    this.startTime,
    this.endTime,
    this.venue,
  });

  final String type;
  final double fee;
  final int max; // 0 = unlimited
  final String? startDate;
  final String? endDate;
  final String? startTime;
  final String? endTime;
  final String? venue;

  static String? _s(Object? v) {
    final s = v?.toString().trim();
    return (s == null || s.isEmpty) ? null : s;
  }

  factory BookingInfo.fromMap(String type, Map m) {
    final ar = AppSettings.instance.isArabic;
    if (type == 'event') {
      return BookingInfo(
        type: type,
        fee: _num(m['fee']),
        max: _num(m['maxParticipants']).toInt(),
        startDate: _s(m['startDate']),
        endDate: _s(m['endDate']),
        startTime: _s(m['startTime']),
        endTime: _s(m['endTime']),
        venue: ar ? (_s(m['venue_ar']) ?? _s(m['venue_en'])) : _s(m['venue_en']),
      );
    }
    return BookingInfo(type: type, fee: _num(m['entryFee']), max: 0);
  }

  bool get isFree => fee <= 0;

  /// The event is over (its last day is before today).
  bool get hasEnded {
    final last = endDate ?? startDate;
    return last != null && last.compareTo(_todayStr()) < 0;
  }

  /// Cancelling is allowed until the day the event starts.
  bool get canCancel {
    if (startDate == null) return true;
    return startDate!.compareTo(_todayStr()) > 0;
  }
}

String _basePath(String type) => type == 'event' ? 'events' : 'destinations';

// ---------------------------------------------------------------------
// Section shown on Place Details
// ---------------------------------------------------------------------
class BookingSection extends StatelessWidget {
  const BookingSection({
    super.key,
    required this.type,
    required this.id,
    required this.name,
  });

  final String type;
  final String id;
  final String name;

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final db = FirebaseDatabase.instance;

    return StreamBuilder<DatabaseEvent>(
      stream: db.ref('${_basePath(type)}/$id').onValue,
      builder: (context, infoSnap) {
        final raw = infoSnap.data?.snapshot.value;
        if (raw is! Map) return const SizedBox.shrink();
        final info = BookingInfo.fromMap(type, raw);
        if (type != 'event' && info.isFree) return const SizedBox.shrink();

        return StreamBuilder<DatabaseEvent>(
          stream: db.ref('bookedSeats/$type/$id').onValue,
          builder: (context, seatSnap) {
            final booked = _num(seatSnap.data?.snapshot.value).toInt();
            final left = info.max > 0 ? (info.max - booked) : 999999;

            return StreamBuilder<DatabaseEvent>(
              stream: uid == null
                  ? const Stream<DatabaseEvent>.empty()
                  : db.ref('bookings/$type/$id/$uid').onValue,
              builder: (context, mineSnap) {
                final mineRaw = mineSnap.data?.snapshot.value;
                final mine = mineRaw is Map ? mineRaw : null;
                final confirmed = mine != null && mine['status'] == 'confirmed';
                return _card(context, info, booked, left, mine, confirmed);
              },
            );
          },
        );
      },
    );
  }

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

  Widget _card(BuildContext context, BookingInfo info, int booked, int left,
      Map? mine, bool confirmed) {
    final isDark = context.isDark;
    final dates = info.startDate == null
        ? null
        : (info.endDate == null || info.endDate == info.startDate
            ? info.startDate!
            : '${info.startDate} → ${info.endDate}');
    final times = info.startTime == null
        ? null
        : (info.endTime == null
            ? info.startTime!
            : '${info.startTime} - ${info.endTime}');
    final soldOut = info.max > 0 && left <= 0;

    Widget action;
    if (FirebaseAuth.instance.currentUser == null) {
      action = Text(_t('Log in to book.', 'سجّل الدخول للحجز.'));
    } else if (confirmed) {
      action = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.green.withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              _t('You are booked: ${mine!['seats']} seat(s) · ref ${mine['reference']}',
                  'تم حجزك: ${mine['seats']} مقعد · رقم ${mine['reference']}'),
              style: TextStyle(
                  fontWeight: FontWeight.bold, color: context.primaryTextColor),
            ),
          ),
          const SizedBox(height: 8),
          if (info.canCancel)
            OutlinedButton.icon(
              onPressed: () => cancelBooking(
                  context, type, id, FirebaseAuth.instance.currentUser!.uid, mine!),
              icon: const Icon(Icons.cancel_outlined, color: Colors.red),
              label: Text(_t('Cancel booking', 'إلغاء الحجز'),
                  style: const TextStyle(color: Colors.red)),
            ),
        ],
      );
    } else if (info.hasEnded) {
      action = Text(_t('This event has ended.', 'انتهت هذه الفعالية.'),
          style: TextStyle(color: context.secondaryTextColor));
    } else if (soldOut) {
      action = Text(_t('Sold out — no seats left.', 'اكتملت المقاعد.'),
          style: const TextStyle(
              color: Colors.red, fontWeight: FontWeight.bold));
    } else {
      action = SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => BookingPage(
                type: type,
                id: id,
                name: name,
                info: info,
                seatsLeft: left,
              ),
            ),
          ),
          icon: Icon(info.isFree ? Icons.event_available : Icons.payment),
          label: Text(info.isFree
              ? _t('Book now (free)', 'احجز الآن (مجاني)')
              : _t('Book & pay', 'احجز وادفع')),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.brown,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
      );
    }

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
          Text(
            type == 'event'
                ? _t('Event booking', 'حجز الفعالية')
                : _t('Entry ticket', 'تذكرة الدخول'),
            style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: context.primaryTextColor),
          ),
          const SizedBox(height: 8),
          if (dates != null) _row(context, Icons.calendar_today, _t('Date', 'التاريخ'), dates),
          if (times != null) _row(context, Icons.access_time, _t('Time', 'الوقت'), times),
          if (info.venue != null) _row(context, Icons.place, _t('Venue', 'المكان'), info.venue!),
          _row(
              context,
              Icons.sell,
              _t('Fee', 'الرسوم'),
              info.isFree ? _t('Free', 'مجاني') : omr(info.fee)),
          if (info.max > 0)
            _row(
                context,
                Icons.groups,
                _t('Capacity', 'السعة'),
                _t('${info.max} participants · ${left < 0 ? 0 : left} seats left',
                    '${info.max} مشارك · المتبقي ${left < 0 ? 0 : left}')),
          const SizedBox(height: 10),
          action,
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------
// Cancel (shared by Place Details and My Bookings)
// ---------------------------------------------------------------------
Future<void> cancelBooking(BuildContext context, String type, String id,
    String uid, Map booking) async {
  final amount = _num(booking['amount']);
  final ok = await confirmAction(
    context,
    title: _t('Cancel this booking?', 'إلغاء هذا الحجز؟'),
    message: amount > 0
        ? _t('${omr(amount)} will be refunded (simulated).',
            'سيتم رد ${omr(amount)} (محاكاة).')
        : _t('Your seats will be released.', 'سيتم تحرير مقاعدك.'),
    confirmLabel: _t('Cancel booking', 'إلغاء الحجز'),
    danger: true,
  );
  if (!ok) return;
  final seats = _num(booking['seats']).toInt();
  try {
    await FirebaseDatabase.instance
        .ref('bookedSeats/$type/$id')
        .runTransaction((cur) {
      final n = cur is num ? cur.toInt() : 0;
      return Transaction.success(n - seats < 0 ? 0 : n - seats);
    });
    await FirebaseDatabase.instance.ref().update({
      'bookings/$type/$id/$uid/status': 'cancelled',
      'bookings/$type/$id/$uid/cancelledAt': ServerValue.timestamp,
      'bookings/$type/$id/$uid/refund': amount > 0 ? 'refunded' : 'none',
      'userBookings/$uid/${type}_$id/status': 'cancelled',
      'userBookings/$uid/${type}_$id/cancelledAt': ServerValue.timestamp,
      'userBookings/$uid/${type}_$id/refund': amount > 0 ? 'refunded' : 'none',
    });
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(_t('Booking cancelled.', 'تم إلغاء الحجز.'))));
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_t('Could not cancel: $e', 'تعذر الإلغاء: $e'))));
    }
  }
}

// ---------------------------------------------------------------------
// Booking + payment form
// ---------------------------------------------------------------------
class BookingPage extends StatefulWidget {
  const BookingPage({
    super.key,
    required this.type,
    required this.id,
    required this.name,
    required this.info,
    required this.seatsLeft,
  });

  final String type;
  final String id;
  final String name;
  final BookingInfo info;
  final int seatsLeft;

  @override
  State<BookingPage> createState() => _BookingPageState();
}

class _BookingPageState extends State<BookingPage> {
  final _form = GlobalKey<FormState>();
  final _holder = TextEditingController();
  final _number = TextEditingController();
  final _expiry = TextEditingController();
  final _cvv = TextEditingController();
  int _seats = 1;
  bool _busy = false;

  int get _maxSeats =>
      widget.seatsLeft < kMaxSeatsPerBooking ? widget.seatsLeft : kMaxSeatsPerBooking;
  double get _total => widget.info.fee * _seats;

  @override
  void dispose() {
    _holder.dispose();
    _number.dispose();
    _expiry.dispose();
    _cvv.dispose();
    super.dispose();
  }

  bool _luhn(String digits) {
    var sum = 0;
    var alt = false;
    for (var i = digits.length - 1; i >= 0; i--) {
      var n = int.parse(digits[i]);
      if (alt) {
        n *= 2;
        if (n > 9) n -= 9;
      }
      sum += n;
      alt = !alt;
    }
    return sum % 10 == 0;
  }

  String? _vHolder(String? v) =>
      (v == null || v.trim().length < 3) ? _t('Enter the name on the card', 'أدخل الاسم على البطاقة') : null;

  String? _vNumber(String? v) {
    final d = (v ?? '').replaceAll(' ', '');
    if (d.length != 16 || !_luhn(d)) {
      return _t('Enter a valid 16-digit card number', 'أدخل رقم بطاقة صحيح من 16 رقماً');
    }
    return null;
  }

  String? _vExpiry(String? v) {
    final m = RegExp(r'^(\d{2})/(\d{2})$').firstMatch((v ?? '').trim());
    if (m == null) return _t('Use MM/YY', 'استخدم الشهر/السنة MM/YY');
    final month = int.parse(m.group(1)!);
    final year = 2000 + int.parse(m.group(2)!);
    if (month < 1 || month > 12) return _t('Invalid month', 'شهر غير صحيح');
    final now = DateTime.now();
    if (year < now.year || (year == now.year && month < now.month)) {
      return _t('Card has expired', 'البطاقة منتهية');
    }
    return null;
  }

  String? _vCvv(String? v) =>
      RegExp(r'^\d{3}$').hasMatch((v ?? '').trim())
          ? null
          : _t('3 digits', '3 أرقام');

  Future<void> _confirm() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    if (!widget.info.isFree && !_form.currentState!.validate()) return;

    setState(() => _busy = true);
    final db = FirebaseDatabase.instance;
    final seatsRef = db.ref('bookedSeats/${widget.type}/${widget.id}');
    var reserved = false;
    try {
      // 1. Simulated payment gateway (no real money).
      if (!widget.info.isFree) {
        await Future.delayed(const Duration(milliseconds: 1600));
      }

      // 2. Reserve seats atomically.
      final tx = await seatsRef.runTransaction((cur) {
        final n = cur is num ? cur.toInt() : 0;
        final next = n + _seats;
        if (widget.info.max > 0 && next > widget.info.max) {
          return Transaction.abort();
        }
        return Transaction.success(next);
      });
      if (!tx.committed) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(_t('Sorry, not enough seats left.',
                'عذراً، لا توجد مقاعد كافية.'))));
        return;
      }
      reserved = true;

      // 3. Save the booking (two copies in one atomic update).
      final reference =
          'EO-${DateTime.now().millisecondsSinceEpoch.toRadixString(36).toUpperCase()}';
      final digits = _number.text.replaceAll(' ', '');
      final record = <String, dynamic>{
        'seats': _seats,
        'fee': widget.info.fee,
        'amount': _total,
        'method': widget.info.isFree ? 'free' : 'card',
        if (!widget.info.isFree) 'cardLast4': digits.substring(digits.length - 4),
        'status': 'confirmed',
        'reference': reference,
        'userName': currentUserName(),
        'email': user.email ?? '',
        'createdAt': ServerValue.timestamp,
      };
      await db.ref().update({
        'bookings/${widget.type}/${widget.id}/${user.uid}': record,
        'userBookings/${user.uid}/${widget.type}_${widget.id}': {
          ...record,
          'targetType': widget.type,
          'targetId': widget.id,
          'targetName': widget.name,
          if (widget.info.startDate != null) 'startDate': widget.info.startDate,
        },
      });
      reserved = false;

      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => ReceiptPage(
            name: widget.name,
            reference: reference,
            seats: _seats,
            amount: _total,
            free: widget.info.isFree,
            last4: widget.info.isFree ? null : digits.substring(digits.length - 4),
          ),
        ),
      );
    } catch (e) {
      if (reserved) {
        await seatsRef.runTransaction((cur) {
          final n = cur is num ? cur.toInt() : 0;
          return Transaction.success(n - _seats < 0 ? 0 : n - _seats);
        });
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_t('Booking failed: $e', 'فشل الحجز: $e'))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = widget.info;
    return ListScaffold(
      title: _t('Booking', 'الحجز'),
      showBackButton: true,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.name,
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: context.primaryTextColor)),
              const SizedBox(height: 4),
              if (info.startDate != null)
                Text(
                    '${info.startDate}${info.startTime != null ? '  ·  ${info.startTime}' : ''}',
                    style: TextStyle(color: context.secondaryTextColor)),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: context.surfaceColor,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(_t('Number of seats', 'عدد المقاعد'),
                              style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: context.primaryTextColor)),
                        ),
                        IconButton(
                          onPressed: _seats > 1 ? () => setState(() => _seats--) : null,
                          icon: const Icon(Icons.remove_circle_outline),
                        ),
                        Text('$_seats',
                            style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: context.primaryTextColor)),
                        IconButton(
                          onPressed: _seats < _maxSeats ? () => setState(() => _seats++) : null,
                          icon: const Icon(Icons.add_circle_outline),
                        ),
                      ],
                    ),
                    const Divider(),
                    Row(
                      children: [
                        Expanded(
                          child: Text(_t('Total', 'الإجمالي'),
                              style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: context.primaryTextColor)),
                        ),
                        Text(info.isFree ? _t('Free', 'مجاني') : omr(_total),
                            style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: context.primaryTextColor)),
                      ],
                    ),
                  ],
                ),
              ),
              if (!info.isFree) ...[
                const SizedBox(height: 18),
                Text(_t('Payment (demo — no real money is charged)',
                        'الدفع (تجريبي — لا يتم خصم أي مبلغ حقيقي)'),
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: context.primaryTextColor)),
                const SizedBox(height: 4),
                Text(_t('Test card: 4242 4242 4242 4242, any future date, any 3 digits.',
                        'بطاقة تجريبية: 4242 4242 4242 4242، أي تاريخ مستقبلي، أي 3 أرقام.'),
                    style: TextStyle(color: context.secondaryTextColor, fontSize: 12)),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _holder,
                  style: readableFieldStyle,
                  decoration: readableDecoration(_t('Name on card', 'الاسم على البطاقة')),
                  validator: _vHolder,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _number,
                  keyboardType: TextInputType.number,
                  style: readableFieldStyle,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(16),
                    _CardSpacer(),
                  ],
                  decoration: readableDecoration(_t('Card number', 'رقم البطاقة')),
                  validator: _vNumber,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _expiry,
                        keyboardType: TextInputType.number,
                        style: readableFieldStyle,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(4),
                          _ExpirySlash(),
                        ],
                        decoration: readableDecoration('MM/YY'),
                        validator: _vExpiry,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _cvv,
                        keyboardType: TextInputType.number,
                        obscureText: true,
                        style: readableFieldStyle,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(3),
                        ],
                        decoration: readableDecoration('CVV'),
                        validator: _vCvv,
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 22),
              SizedBox(
                height: 52,
                child: ElevatedButton(
                  onPressed: _busy ? null : _confirm,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.brown,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _busy
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white)),
                            const SizedBox(width: 10),
                            Text(_t('Processing...', 'جارٍ المعالجة...')),
                          ],
                        )
                      : Text(
                          info.isFree
                              ? _t('Confirm booking', 'تأكيد الحجز')
                              : _t('Pay ${omr(_total)}', 'ادفع ${omr(_total)}'),
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CardSpacer extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue now) {
    final d = now.text.replaceAll(' ', '');
    final b = StringBuffer();
    for (var i = 0; i < d.length; i++) {
      if (i > 0 && i % 4 == 0) b.write(' ');
      b.write(d[i]);
    }
    final s = b.toString();
    return TextEditingValue(
        text: s, selection: TextSelection.collapsed(offset: s.length));
  }
}

class _ExpirySlash extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue now) {
    final d = now.text.replaceAll('/', '');
    final s = d.length > 2 ? '${d.substring(0, 2)}/${d.substring(2)}' : d;
    return TextEditingValue(
        text: s, selection: TextSelection.collapsed(offset: s.length));
  }
}

// ---------------------------------------------------------------------
// Receipt
// ---------------------------------------------------------------------
class ReceiptPage extends StatelessWidget {
  const ReceiptPage({
    super.key,
    required this.name,
    required this.reference,
    required this.seats,
    required this.amount,
    required this.free,
    this.last4,
  });

  final String name;
  final String reference;
  final int seats;
  final double amount;
  final bool free;
  final String? last4;

  Widget _line(BuildContext context, String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Expanded(
                child: Text(k, style: TextStyle(color: context.secondaryTextColor))),
            Text(v,
                style: TextStyle(
                    fontWeight: FontWeight.bold, color: context.primaryTextColor)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return ListScaffold(
      title: _t('Receipt', 'الإيصال'),
      showBackButton: true,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const Icon(Icons.check_circle, color: Colors.green, size: 72),
            const SizedBox(height: 8),
            Text(_t('Booking confirmed!', 'تم تأكيد الحجز!'),
                style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: context.primaryTextColor)),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: context.surfaceColor,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                children: [
                  _line(context, _t('Event', 'الفعالية'), name),
                  _line(context, _t('Reference', 'رقم المرجع'), reference),
                  _line(context, _t('Seats', 'المقاعد'), '$seats'),
                  _line(context, _t('Paid', 'المدفوع'), free ? _t('Free', 'مجاني') : omr(amount)),
                  if (last4 != null)
                    _line(context, _t('Card', 'البطاقة'), '•••• $last4'),
                  _line(context, _t('Status', 'الحالة'), _t('Confirmed', 'مؤكد')),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
                _t('Demo payment — no real money was charged.',
                    'دفع تجريبي — لم يتم خصم أي مبلغ حقيقي.'),
                style: TextStyle(color: context.secondaryTextColor, fontSize: 12)),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.brown, foregroundColor: Colors.white),
                child: Text(_t('Done', 'تم')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------
// My Bookings (tourist)
// ---------------------------------------------------------------------
class MyBookingsPage extends StatelessWidget {
  const MyBookingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    return ListScaffold(
      title: _t('My Bookings', 'حجوزاتي'),
      body: uid == null
          ? const SizedBox.shrink()
          : StreamBuilder<DatabaseEvent>(
              stream: FirebaseDatabase.instance.ref('userBookings/$uid').onValue,
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final v = snap.data?.snapshot.value;
                final items = <Map>[];
                if (v is Map) {
                  for (final e in v.values) {
                    if (e is Map) items.add(e);
                  }
                }
                items.sort((a, b) =>
                    (_num(b['createdAt'])).compareTo(_num(a['createdAt'])));
                if (items.isEmpty) {
                  return Center(
                      child: Text(_t('No bookings yet.', 'لا توجد حجوزات بعد.'),
                          style: TextStyle(color: context.secondaryTextColor)));
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: items.length,
                  itemBuilder: (_, i) {
                    final b = items[i];
                    final confirmed = b['status'] == 'confirmed';
                    final start = b['startDate']?.toString();
                    final canCancel = confirmed &&
                        (start == null || start.compareTo(_todayStr()) > 0);
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: context.surfaceColor,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text('${b['targetName']}',
                                    style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                        color: context.primaryTextColor)),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 3),
                                decoration: BoxDecoration(
                                  color: (confirmed ? Colors.green : Colors.red)
                                      .withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  confirmed
                                      ? _t('Confirmed', 'مؤكد')
                                      : _t('Cancelled', 'ملغي'),
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: confirmed
                                          ? Colors.green[800]
                                          : Colors.red),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                              '${_t('Ref', 'المرجع')}: ${b['reference']}   ·   ${b['seats']} ${_t('seat(s)', 'مقعد')}',
                              style: TextStyle(color: context.secondaryTextColor)),
                          Text(
                              '${_t('Paid', 'المدفوع')}: ${_num(b['amount']) > 0 ? omr(_num(b['amount'])) : _t('Free', 'مجاني')}'
                              '${b['refund'] == 'refunded' ? '  (${_t('refunded', 'تم الرد')})' : ''}',
                              style: TextStyle(color: context.secondaryTextColor)),
                          Text(_formatMillis(b['createdAt']),
                              style: TextStyle(
                                  color: context.mutedTextColor, fontSize: 12)),
                          if (canCancel)
                            Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: TextButton(
                                onPressed: () => cancelBooking(
                                    context,
                                    '${b['targetType']}',
                                    '${b['targetId']}',
                                    uid,
                                    b),
                                child: Text(_t('Cancel', 'إلغاء'),
                                    style: const TextStyle(color: Colors.red)),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
    );
  }
}

// ---------------------------------------------------------------------
// Admin: who booked one event
// ---------------------------------------------------------------------
class EventBookingsPage extends StatelessWidget {
  const EventBookingsPage({super.key, required this.id, required this.name});

  final String id;
  final String name;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.listBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.brown[900],
        foregroundColor: Colors.white,
        centerTitle: true,
        title: Text(_t('Bookings', 'الحجوزات')),
      ),
      body: StreamBuilder<DatabaseEvent>(
        stream: FirebaseDatabase.instance.ref('bookings/event/$id').onValue,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final v = snap.data?.snapshot.value;
          final items = <Map>[];
          if (v is Map) {
            for (final e in v.values) {
              if (e is Map) items.add(e);
            }
          }
          items.sort((a, b) => _num(b['createdAt']).compareTo(_num(a['createdAt'])));
          final active = items.where((b) => b['status'] == 'confirmed').toList();
          final seats = active.fold<int>(0, (s, b) => s + _num(b['seats']).toInt());
          final revenue = active.fold<double>(0, (s, b) => s + _num(b['amount']));
          return Column(
            children: [
              Container(
                width: double.infinity,
                margin: const EdgeInsets.all(12),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.brown[800],
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name,
                        style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 16)),
                    const SizedBox(height: 6),
                    Text(
                        _t('${active.length} bookings · $seats seats · ${omr(revenue)}',
                            '${active.length} حجز · $seats مقعد · ${omr(revenue)}'),
                        style: const TextStyle(color: Colors.white70)),
                  ],
                ),
              ),
              Expanded(
                child: items.isEmpty
                    ? Center(
                        child: Text(_t('No bookings yet.', 'لا توجد حجوزات بعد.'),
                            style: TextStyle(color: context.secondaryTextColor)))
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        itemCount: items.length,
                        itemBuilder: (_, i) {
                          final b = items[i];
                          final ok = b['status'] == 'confirmed';
                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: context.surfaceColor,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('${b['userName']}  (${b['email']})',
                                    style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: context.primaryTextColor)),
                                Text(
                                    '${b['seats']} ${_t('seat(s)', 'مقعد')} · ${omr(_num(b['amount']))} · ${b['reference']}',
                                    style: TextStyle(color: context.secondaryTextColor)),
                                Text(
                                    '${ok ? _t('Confirmed', 'مؤكد') : _t('Cancelled', 'ملغي')} · ${_formatMillis(b['createdAt'])}',
                                    style: TextStyle(
                                        color: ok ? Colors.green[700] : Colors.red,
                                        fontSize: 12)),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}