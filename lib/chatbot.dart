import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

import 'app_settings.dart';
import 'business.dart';
import 'events.dart';
import 'explore.dart';
import 'place_details.dart';
import 'qr_scanner.dart';
import 'recommendations.dart';
import 'widgets/app_scaffold.dart';

String _t(String en, String ar) => AppSettings.instance.isArabic ? ar : en;

// ---------------------------------------------------------------------
// TOURIST ASSISTANT (chatbot, Screen 15)
//
// A customised assistant that answers from the app's OWN live data
// (destinations, events, local businesses, QR landmarks, recommendations)
// in English and Arabic. How it works:
//   1. Normalise the question (lower-case, strip Arabic diacritics and
//      letter variants, remove punctuation, drop stop-words).
//   2. Detect the intent from keyword lists (events, recommend, places,
//      businesses, QR/AR, app help, greeting...).
//   3. Look for a named place/event/business by token matching; if one is
//      found, answer with its details and a button to open it.
//   4. Otherwise answer from the intent, using the live Firebase data.
// No external AI service or API key is needed, so it works offline-first
// and the answers are always about Oman and this app.
// ---------------------------------------------------------------------

String _norm(String s) {
  var t = s.toLowerCase();
  t = t.replaceAll(RegExp(r'[ً-ٰٟ]'), '');
  t = t.replaceAll(RegExp(r'[أإآ]'), 'ا').replaceAll('ى', 'ي').replaceAll('ة', 'ه');
  t = t.replaceAll(RegExp(r'[^\p{L}\p{N}\s]', unicode: true), ' ');
  return t.replaceAll(RegExp(r'\s+'), ' ').trim();
}

const _stop = {
  'the', 'a', 'an', 'is', 'are', 'in', 'of', 'to', 'me', 'tell', 'about', 'what',
  'where', 'how', 'can', 'i', 'you', 'do', 'for', 'on', 'at', 'and', 'my', 'it',
  'there', 'any', 'some', 'show', 'give', 'please', 'want', 'know', 'with',
  'في', 'من', 'على', 'عن', 'ما', 'هو', 'هي', 'ماذا', 'اين', 'كيف', 'هل', 'لي', 'اريد',
};

// Words too common in names to identify one specific item.
const _generic = {
  'oman', 'omani', 'international', 'festival', 'fort', 'museum', 'mosque',
  'grand', 'event', 'place', 'tourism', 'tourist', 'عمان', 'مهرجان', 'قلعه',
  'متحف', 'مسجد', 'جامع', 'الدولي',
};

List<String> _tokens(String s) => _norm(s)
    .split(' ')
    .where((w) => w.length >= 3 && !_stop.contains(w))
    .toList();

bool _has(String q, List<String> words) => words.any((w) => q.contains(w));

class _Action {
  const _Action(this.label, this.run);
  final String label;
  final void Function(BuildContext) run;
}

class _Msg {
  _Msg(this.user, this.text, [this.actions = const []]);
  final bool user;
  final String text;
  final List<_Action> actions;
}

class _Item {
  _Item({
    required this.kind,
    required this.nameEn,
    required this.nameAr,
    required this.locEn,
    required this.locAr,
    required this.descEn,
    required this.descAr,
    required this.open,
    this.extraEn = '',
    this.extraAr = '',
    this.startDate,
  });

  final String kind; // destination | event | business
  final String nameEn, nameAr, locEn, locAr, descEn, descAr, extraEn, extraAr;
  final String? startDate;
  final void Function(BuildContext) open;

  String name(bool ar) => ar && nameAr.isNotEmpty ? nameAr : nameEn;
  String loc(bool ar) => ar && locAr.isNotEmpty ? locAr : locEn;
  String desc(bool ar) => ar && descAr.isNotEmpty ? descAr : descEn;
  String extra(bool ar) => ar && extraAr.isNotEmpty ? extraAr : extraEn;
}

class AssistantPage extends StatefulWidget {
  const AssistantPage({super.key});

  @override
  State<AssistantPage> createState() => _AssistantPageState();
}

class _AssistantPageState extends State<AssistantPage> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<_Msg> _msgs = [];
  List<_Item> _items = [];
  bool _loaded = false;
  bool _typing = false;

  @override
  void initState() {
    super.initState();
    _load();
    _msgs.add(_Msg(
      false,
      _t(
        'Hello! I am your Explore Oman assistant. Ask me about places, events, local businesses, QR codes or how to use the app.',
        'مرحباً! أنا مساعد استكشف عُمان. اسألني عن الأماكن والفعاليات والأعمال المحلية ورموز QR أو كيفية استخدام التطبيق.',
      ),
    ));
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final db = FirebaseDatabase.instance;
    final items = <_Item>[];
    try {
      final r = await Future.wait([
        db.ref('destinations').get(),
        db.ref('events').get(),
        db.ref('businesses').get(),
      ]);
      final dv = r[0].value;
      if (dv is Map) {
        for (final e in dv.entries) {
          if (e.value is! Map) continue;
          final d = Destination.fromMap(e.key.toString(), e.value as Map);
          items.add(_Item(
            kind: 'destination',
            nameEn: d.nameEn,
            nameAr: d.nameAr,
            locEn: d.locationEn,
            locAr: d.locationAr,
            descEn: d.descriptionEn,
            descAr: d.descriptionAr,
            open: (c) {
              final ar = AppSettings.instance.isArabic;
              Navigator.push(
                c,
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
      }
      final ev = r[1].value;
      if (ev is Map) {
        for (final e in ev.entries) {
          if (e.value is! Map) continue;
          final x = EventItem.fromMap(e.key.toString(), e.value as Map);
          final when = [
            if (x.startDate != null) x.startDate!,
            if (x.startTime != null) x.startTime!,
          ].join(' ');
          final extraEn = [
            if (when.isNotEmpty) 'When: $when',
            if (x.venueEn.isNotEmpty) 'Venue: ${x.venueEn}',
            x.fee > 0 ? 'Fee: OMR ${x.fee.toStringAsFixed(3)}' : 'Free entry',
          ].join(' · ');
          final extraAr = [
            if (when.isNotEmpty) 'الموعد: $when',
            if (x.venueAr.isNotEmpty) 'المكان: ${x.venueAr}',
            x.fee > 0 ? 'الرسوم: ${x.fee.toStringAsFixed(3)} ر.ع' : 'دخول مجاني',
          ].join(' · ');
          items.add(_Item(
            kind: 'event',
            nameEn: x.nameEn,
            nameAr: x.nameAr,
            locEn: x.locationEn,
            locAr: x.locationAr,
            descEn: x.descriptionEn,
            descAr: x.descriptionAr,
            extraEn: extraEn,
            extraAr: extraAr,
            startDate: x.startDate,
            open: (c) {
              final ar = AppSettings.instance.isArabic;
              Navigator.push(
                c,
                MaterialPageRoute(
                  builder: (_) => PlaceDetailsPage(
                    name: x.name(ar),
                    icon: x.icon,
                    infoLines: x.infoLines(ar),
                    imageAsset: x.imageAsset,
                    imageUrl: x.imageUrl,
                    location: x.location(ar),
                    trackType: 'event',
                    trackId: x.id,
                    trackName: x.nameEn,
                  ),
                ),
              );
            },
          ));
        }
      }
      final bv = r[2].value;
      if (bv is Map) {
        for (final e in bv.entries) {
          if (e.value is! Map) continue;
          final b = Business.fromMap(e.key.toString(), e.value as Map);
          if (!b.isApproved) continue;
          items.add(_Item(
            kind: 'business',
            nameEn: b.name,
            nameAr: b.name,
            locEn: b.location,
            locAr: b.location,
            descEn: b.description,
            descAr: b.description,
            extraEn: b.phone.isNotEmpty ? 'Phone: ${b.phone}' : '',
            extraAr: b.phone.isNotEmpty ? 'الهاتف: ${b.phone}' : '',
            open: (c) => Navigator.push(
              c,
              MaterialPageRoute(
                builder: (_) => PlaceDetailsPage(
                  name: b.name,
                  icon: b.icon,
                  description: b.description,
                  imageUrl: b.imageUrl,
                  location: b.location,
                  trackType: 'business',
                  trackId: b.id,
                  trackName: b.name,
                ),
              ),
            ),
          ));
        }
      }
    } catch (_) {}
    if (mounted) {
      setState(() {
        _items = items;
        _loaded = true;
      });
    }
  }

  // ---------------- understanding the question ----------------

  _Action _openAction(_Item i) => _Action(
        '${_t('Open', 'فتح')}: ${i.name(AppSettings.instance.isArabic)}',
        i.open,
      );

  String _short(String s, [int n = 230]) =>
      s.length <= n ? s : '${s.substring(0, n).trimRight()}…';

  Future<_Msg> _answer(String raw) async {
    final ar = AppSettings.instance.isArabic;
    final q = _norm(raw);
    final qt = _tokens(raw);

    if (q.isEmpty) {
      return _Msg(false, _t('Please type a question.', 'يرجى كتابة السؤال.'));
    }

    // greetings / thanks
    if (_has(q, ['thank', 'شكرا'])) {
      return _Msg(false, _t('You are welcome! Anything else?', 'عفواً! هل تريد شيئاً آخر؟'));
    }
    final words = q.split(' ').toSet();
    if (words.length <= 3 &&
        words.any(const {'hello', 'hi', 'hey', 'salam', 'مرحبا', 'اهلا', 'السلام'}.contains)) {
      return _Msg(false, _t('Hello! How can I help you explore Oman today?',
          'مرحباً! كيف أساعدك في استكشاف عُمان اليوم؟'));
    }

    // app help (checked first: these are about the app, not Oman places)
    if (_has(q, ['qr', 'scan', 'مسح', 'رمز'])) {
      return _Msg(
        false,
        _t('Open "QR Scanner" from the menu and point the camera at the QR code at a landmark to read its history. You can also type the short code written under the QR.',
            'افتح "ماسح الرموز" من القائمة ووجّه الكاميرا نحو رمز QR عند المعلم لقراءة تاريخه. يمكنك أيضاً كتابة الرمز المختصر المكتوب أسفل الرمز.'),
        [
          _Action(_t('Open QR Scanner', 'فتح ماسح الرموز'),
              (c) => Navigator.push(c, MaterialPageRoute(builder: (_) => const QrScannerPage()))),
        ],
      );
    }
    if (_has(q, ['augmented', 'واقع', ' ar ']) || q == 'ar') {
      return _Msg(
        false,
        _t('AR View shows the live camera and overlays information about a landmark when it recognises its marker.',
            'يعرض الواقع المعزز صورة الكاميرا ويضيف معلومات عن المعلم عند التعرف على رمزه.'),
        [
          _Action(_t('Open AR View', 'فتح الواقع المعزز'),
              (c) => Navigator.push(c, MaterialPageRoute(builder: (_) => const ArViewPage()))),
        ],
      );
    }
    if (_has(q, ['language', 'arabic', 'english', 'لغه', 'عربي', 'انجليزي'])) {
      return _Msg(false, _t('Go to Profile & Settings and use the language switch. You can also use the EN / العربية button on the login page. Your choice is remembered.',
          'اذهب إلى الملف الشخصي والإعدادات واستخدم مفتاح اللغة، أو زر EN / العربية في صفحة الدخول. يتم حفظ اختيارك.'));
    }
    if (_has(q, ['dark', 'theme', 'mode', 'الوضع', 'الداكن', 'مظلم'])) {
      return _Msg(false, _t('Open Profile & Settings and switch between light and dark mode.',
          'افتح الملف الشخصي والإعدادات وبدّل بين الوضع الفاتح والداكن.'));
    }
    if (_has(q, ['password', 'كلمه المرور', 'كلمة المرور', 'forgot'])) {
      return _Msg(false, _t('On the login page tap "Forgot password" to get an email link. To change it while logged in, use Profile & Settings → Change password; you will be logged out and can sign in again.',
          'في صفحة الدخول اضغط "نسيت كلمة المرور" لتصلك رسالة بريد. لتغييرها بعد الدخول استخدم الملف الشخصي ← تغيير كلمة المرور، وسيتم تسجيل خروجك لتدخل من جديد.'));
    }
    if (_has(q, ['feedback', 'rate', 'rating', 'review', 'تقييم', 'رايك'])) {
      return _Msg(false, _t('Open any place or event, scroll down and give 1–5 stars with a comment. Everyone can read reviews and reply. "Community Feedback" in the menu shows all feedback.',
          'افتح أي مكان أو فعالية ومرر للأسفل وأعطِ من 1 إلى 5 نجوم مع تعليق. يمكن للجميع قراءة الآراء والرد عليها. "آراء المجتمع" في القائمة تعرض كل الآراء.'));
    }
    if (_has(q, ['register', 'sign up', 'signup', 'account', 'تسجيل', 'حساب'])) {
      return _Msg(false, _t('Tap Register on the first screen, choose Tourist or Business Owner and verify your email with the link we send. Business owners are approved by the admin before they can post.',
          'اضغط تسجيل في الشاشة الأولى واختر سائح أو صاحب عمل وفعّل بريدك عبر الرابط المرسل. يوافق المشرف على أصحاب الأعمال قبل النشر.'));
    }
    if (_has(q, ['help', 'what can you do', 'مساعده', 'ماذا تستطيع'])) {
      return _Msg(false, _t('I can: suggest places and events, tell you about a specific place, list upcoming events and local businesses, and explain how to use QR, AR, language, dark mode and feedback.',
          'يمكنني اقتراح أماكن وفعاليات، والتعريف بمكان معين، وعرض الفعاليات القادمة والأعمال المحلية، وشرح استخدام QR والواقع المعزز واللغة والوضع الداكن والتقييم.'));
    }

    // recommendation
    if (_has(q, ['recommend', 'suggest', 'best', 'top', 'popular', 'must', 'اقترح', 'افضل', 'ترشيح', 'انصح', 'مقترح'])) {
      final recs = await computeRecommendations(limit: 4);
      if (recs.isEmpty) {
        return _Msg(false, _t('There is nothing to recommend yet.', 'لا توجد مقترحات حالياً.'));
      }
      final lines = recs.map((r) => '• ${r.name(ar)} — ${r.reason(ar)}').join('\n');
      return _Msg(
        false,
        '${_t('Here are my top picks for you:', 'هذه أفضل اقتراحاتي لك:')}\n$lines',
        recs.map((r) => _Action(r.name(ar), r.open)).toList(),
      );
    }

    // a specific place / event / business by name
    final matches = <MapEntry<_Item, int>>[];
    for (final i in _items) {
      final nameTokens = {..._tokens(i.nameEn), ..._tokens(i.nameAr)};
      var score = 0;
      for (final t in qt) {
        if (nameTokens.contains(t)) score += _generic.contains(t) ? 1 : 3;
      }
      if (_norm(i.nameEn).isNotEmpty && q.contains(_norm(i.nameEn))) score += 4;
      if (_norm(i.nameAr).isNotEmpty && q.contains(_norm(i.nameAr))) score += 4;
      if (score >= 3) matches.add(MapEntry(i, score));
    }
    if (matches.isNotEmpty) {
      matches.sort((a, b) => b.value.compareTo(a.value));
      final best = matches.first;
      final close = matches.where((m) => m.value == best.value).toList();
      if (close.length > 1) {
        return _Msg(
          false,
          _t('Which one do you mean?', 'أي واحد تقصد؟'),
          close.take(4).map((m) => _openAction(m.key)).toList(),
        );
      }
      final i = best.key;
      final kind = i.kind == 'event'
          ? _t('Event', 'فعالية')
          : i.kind == 'business'
              ? _t('Local business', 'عمل محلي')
              : _t('Place', 'مكان');
      final extra = i.extra(ar);
      return _Msg(
        false,
        '${i.name(ar)} ($kind${i.loc(ar).isNotEmpty ? ' · ${i.loc(ar)}' : ''})\n${_short(i.desc(ar))}${extra.isNotEmpty ? '\n$extra' : ''}',
        [_openAction(i)],
      );
    }

    // events
    if (_has(q, ['event', 'festival', 'upcoming', 'happening', 'فعاليه', 'فعاليات', 'مهرجان', 'قادم'])) {
      final today = DateTime.now();
      String two(int n) => n.toString().padLeft(2, '0');
      final todayStr = '${today.year}-${two(today.month)}-${two(today.day)}';
      var ev = _items.where((i) => i.kind == 'event').toList();
      final upcoming =
          ev.where((i) => i.startDate != null && i.startDate!.compareTo(todayStr) >= 0).toList()
            ..sort((a, b) => a.startDate!.compareTo(b.startDate!));
      if (upcoming.isNotEmpty) ev = upcoming;
      if (ev.isEmpty) {
        return _Msg(false, _t('There are no events right now.', 'لا توجد فعاليات حالياً.'));
      }
      final shown = ev.take(5).toList();
      final lines = shown.map((i) {
        final when = i.startDate != null ? ' (${i.startDate})' : '';
        return '• ${i.name(ar)}$when';
      }).join('\n');
      return _Msg(
        false,
        '${upcoming.isNotEmpty ? _t('Upcoming events:', 'الفعاليات القادمة:') : _t('Events in the app:', 'الفعاليات في التطبيق:')}\n$lines',
        shown.map(_openAction).toList(),
      );
    }

    // local businesses
    if (_has(q, ['business', 'shop', 'store', 'restaurant', 'food', 'eat', 'souvenir', 'local', 'متجر', 'محل', 'مطعم', 'اكل', 'طعام', 'اعمال'])) {
      final biz = _items.where((i) => i.kind == 'business').take(5).toList();
      if (biz.isEmpty) {
        return _Msg(false, _t('No local businesses have been approved yet.', 'لم تتم الموافقة على أعمال محلية بعد.'));
      }
      return _Msg(
        false,
        '${_t('Local businesses you can visit:', 'أعمال محلية يمكنك زيارتها:')}\n${biz.map((i) => '• ${i.name(ar)}${i.loc(ar).isNotEmpty ? ' — ${i.loc(ar)}' : ''}').join('\n')}',
        biz.map(_openAction).toList(),
      );
    }

    // by city, or general places
    final locHits = _items.where((i) {
      final l = {..._tokens(i.locEn), ..._tokens(i.locAr)};
      return qt.any(l.contains);
    }).toList();
    if (locHits.isNotEmpty) {
      final shown = locHits.take(5).toList();
      return _Msg(
        false,
        '${_t('Here is what I found there:', 'هذا ما وجدته هناك:')}\n${shown.map((i) => '• ${i.name(ar)}').join('\n')}',
        shown.map(_openAction).toList(),
      );
    }
    if (_has(q, ['place', 'destination', 'visit', 'see', 'attraction', 'landmark', 'museum', 'fort', 'mosque', 'beach', 'وجهه', 'مكان', 'اماكن', 'زياره', 'معلم', 'قلعه', 'متحف', 'مسجد'])) {
      final d = _items.where((i) => i.kind == 'destination').take(5).toList();
      return _Msg(
        false,
        d.isEmpty
            ? _t('No destinations yet.', 'لا توجد وجهات بعد.')
            : '${_t('Some places to visit:', 'بعض الأماكن للزيارة:')}\n${d.map((i) => '• ${i.name(ar)} — ${i.loc(ar)}').join('\n')}',
        [
          ...d.map(_openAction),
          _Action(_t('See all destinations', 'كل الوجهات'),
              (c) => Navigator.push(c, MaterialPageRoute(builder: (_) => const ExplorePage()))),
        ],
      );
    }

    return _Msg(
      false,
      _t('Sorry, I did not understand that. Try asking about a place, upcoming events, local businesses, or tap one of the suggestions below.',
          'عذراً، لم أفهم سؤالك. جرّب السؤال عن مكان أو الفعاليات القادمة أو الأعمال المحلية، أو اختر أحد الاقتراحات أدناه.'),
    );
  }

  Future<void> _send(String text) async {
    final t = text.trim();
    if (t.isEmpty || _typing) return;
    setState(() {
      _msgs.add(_Msg(true, t));
      _typing = true;
      _input.clear();
    });
    _toEnd();
    await Future.delayed(const Duration(milliseconds: 450));
    _Msg reply;
    try {
      reply = await _answer(t);
    } catch (e) {
      reply = _Msg(false, _t('Something went wrong. Please try again.', 'حدث خطأ. حاول مرة أخرى.'));
    }
    if (!mounted) return;
    setState(() {
      _msgs.add(reply);
      _typing = false;
    });
    _toEnd();
  }

  void _toEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent + 120,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  Widget _bubble(_Msg m) {
    final isUser = m.user;
    return Align(
      alignment: isUser ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.82),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              margin: const EdgeInsets.symmetric(vertical: 5),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: isUser ? Colors.brown[700] : Colors.white,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(16),
                  topRight: const Radius.circular(16),
                  bottomLeft: Radius.circular(isUser ? 16 : 4),
                  bottomRight: Radius.circular(isUser ? 4 : 16),
                ),
              ),
              child: Text(
                m.text,
                style: TextStyle(
                    fontSize: 15,
                    height: 1.4,
                    color: isUser ? Colors.white : const Color(0xFF212121)),
              ),
            ),
            if (m.actions.isNotEmpty)
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final a in m.actions)
                    ActionChip(
                      backgroundColor: Colors.brown[50],
                      side: BorderSide(color: Colors.brown.shade200),
                      avatar: const Icon(Icons.arrow_forward, size: 16, color: Colors.brown),
                      label: Text(a.label,
                          style: const TextStyle(color: Color(0xFF3E2723), fontSize: 13)),
                      onPressed: () => a.run(context),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final suggestions = [
      _t('Recommend a place', 'اقترح مكاناً'),
      _t('Upcoming events', 'الفعاليات القادمة'),
      _t('Local businesses', 'الأعمال المحلية'),
      _t('How do I scan a QR code?', 'كيف أمسح رمز QR؟'),
      _t('Change language', 'تغيير اللغة'),
    ];

    return AppScaffold(
      title: _t('Assistant', 'المساعد'),
      overlayOpacity: 0.78,
      body: Column(
        children: [
          Expanded(
            child: ListView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
              children: [
                if (!_loaded)
                  const Padding(
                    padding: EdgeInsets.all(8),
                    child: LinearProgressIndicator(color: Colors.brown),
                  ),
                for (final m in _msgs) _bubble(m),
                if (_typing)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 5),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Text('…', style: TextStyle(fontSize: 18)),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              children: [
                for (final s in suggestions)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(
                      backgroundColor: Colors.white,
                      label: Text(s,
                          style: const TextStyle(color: Color(0xFF3E2723), fontSize: 13)),
                      onPressed: () => _send(s),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _input,
                    onSubmitted: _send,
                    style: const TextStyle(
                        color: Color(0xFF212121), fontSize: 16, fontWeight: FontWeight.w500),
                    decoration: InputDecoration(
                      hintText: _t('Ask me anything about Oman...', 'اسألني أي شيء عن عُمان...'),
                      hintStyle: const TextStyle(color: Color(0xFF616161)),
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(28),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                CircleAvatar(
                  radius: 24,
                  backgroundColor: Colors.brown[700],
                  child: IconButton(
                    icon: const Icon(Icons.send, color: Colors.white),
                    onPressed: () => _send(_input.text),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
