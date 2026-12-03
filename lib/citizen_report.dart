// Citizen fire-report wizard (Figma citizen frames r3c4 to r4c6): location,
// details, media, review, then real send / sent / failed results.
import 'dart:convert';
import 'dart:math' as math;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'admin_flow.dart' show ResultScreen;
import 'agency.dart';
import 'api.dart';
import 'design.dart';
import 'roles.dart' show primary, openPage, statusNames, shown, emptyState, IncidentDetail, UpdateForm, ProfileForm, PasswordForm, SavedAreas, SafetyPage;
import 'platform/perm_stub.dart' if (dart.library.js_interop) 'platform/perm_web.dart' as perm;
import 'platform/open_stub.dart' if (dart.library.js_interop) 'platform/open_web.dart' as opener;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

const _types = [('حريق مبنى', 'مبنى'), ('حريق نباتات', 'زراعة'), ('حريق مركبة', 'مركبة'), ('دخان أو غير معروف', 'مخلفات / دخان')];
const _sizes = ['صغير', 'متوسط', 'كبير'];

class CitizenReportWizard extends StatefulWidget {
  /// Optional pre-picked coordinates (e.g. a point tapped on the map). They win
  /// over any restored draft: the tap is the user's latest explicit choice.
  final double? prefillLat, prefillLon;
  const CitizenReportWizard({super.key, this.prefillLat, this.prefillLon});
  @override
  State<CitizenReportWizard> createState() => _CitizenReportWizardState();
}

class _CitizenReportWizardState extends State<CitizenReportWizard> {
  int step = 0, type = 0, size = 1;
  bool danger = false, locating = false;
  String? err;
  final area = TextEditingController(), lat = TextEditingController(), lon = TextEditingController(), notes = TextEditingController();
  final media = <Map<String, dynamic>>[];
  static const titles = ['تحديد الموقع', 'تفاصيل الحريق', 'صور وفيديو', 'مراجعة وإرسال'];
  String get _draftKey => 'report.draft.v2.${Api.user?['id']}';

  @override
  void initState() {
    super.initState();
    _restore().then((_) {
      if (widget.prefillLat != null) lat.text = widget.prefillLat!.toStringAsFixed(5);
      if (widget.prefillLon != null) lon.text = widget.prefillLon!.toStringAsFixed(5);
      if (mounted) setState(() {});
    });
  }

  Future<void> _restore() async {
    final raw = (await SharedPreferences.getInstance()).getString(_draftKey);
    if (raw == null) return;
    try {
      final d = jsonDecode(raw) as Map;
      area.text = '${d['area'] ?? ''}';
      lat.text = '${d['lat'] ?? ''}';
      lon.text = '${d['lon'] ?? ''}';
      notes.text = '${d['notes'] ?? ''}';
      type = (d['type'] as int?) ?? 0;
      size = (d['size'] as int?) ?? 1;
      danger = d['danger'] == true;
      if (mounted) setState(() {});
    } catch (_) {}
  }

  Future<void> _saveDraft() async {
    await (await SharedPreferences.getInstance()).setString(_draftKey, jsonEncode({'area': area.text, 'lat': lat.text, 'lon': lon.text, 'notes': notes.text, 'type': type, 'size': size, 'danger': danger}));
  }

  bool get _locOk {
    final a = lat.text.trim(), o = lon.text.trim();
    if (area.text.trim().isEmpty) return false;
    if (a.isEmpty && o.isEmpty) return true;
    final la = double.tryParse(a), lo = double.tryParse(o);
    return la != null && lo != null && la >= -90 && la <= 90 && lo >= -180 && lo <= 180;
  }

  Future<void> _gps() async {
    setState(() { locating = true; err = null; });
    final p = await perm.currentPosition();
    if (!mounted) return;
    setState(() => locating = false);
    if (p == null) {
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (ctx) => ResultScreen(
        ok: false, warn: true, light: true, title: 'تعذّر تحديد موقعك', subtitle: 'فعّل الـ GPS أو اختار من الخريطة',
        actionLabel: 'فتح الإعدادات', onAction: () { Navigator.of(ctx).pop(); setState(() => err = 'فعّل إذن الموقع من إعدادات المتصفح ثم أعد المحاولة.'); },
        secondaryLabel: 'اختار يدوي', onSecondary: () => Navigator.of(ctx).pop(),
      )));
      return;
    }
    (await SharedPreferences.getInstance()).setBool('tf.loc.granted', true);
    lat.text = p[0].toStringAsFixed(5);
    lon.text = p[1].toStringAsFixed(5);
    if (area.text.trim().isEmpty) area.text = 'موقعي الحالي';
    setState(() {});
  }

  Future<void> _pick() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.image, allowMultiple: true, withData: true);
    if (r == null) return;
    for (final f in r.files) {
      if (f.size > 2 * 1024 * 1024 || media.length >= 3) {
        setState(() => err = 'الحد الأقصى 3 صور، كل صورة 2 ميجابايت.');
        continue;
      }
      if (f.bytes != null) media.add({'name': f.name, 'data': base64Encode(f.bytes!)});
    }
    if (mounted) setState(() {});
  }

  Future<void> _send() async {
    final nav = Navigator.of(context);
    final body = [
      if (danger) 'فيه خطر على الأرواح',
      'الحجم: ${_sizes[size]}',
      if (notes.text.trim().isNotEmpty) notes.text.trim(),
    ].join(' · ');
    final sending = ValueNotifier<bool>(true);
    nav.push(MaterialPageRoute<void>(builder: (_) => const _Sending()));
    try {
      final la = double.tryParse(lat.text), lo = double.tryParse(lon.text);
      final payload = <String, dynamic>{
        'area': area.text.trim(),
        'type': _types[type].$1, 'notes': body, 'attachments': media,
        if (la != null && lo != null) 'lat': la,
        if (la != null && lo != null) 'lon': lo,
      };
      final res = await Api.call('POST', '/incidents', payload);
      sending.dispose();
      await (await SharedPreferences.getInstance()).remove(_draftKey);
      final inc = (res['incident'] as Map?) ?? {};
      if (!mounted) return;
      nav.pushReplacement(MaterialPageRoute<void>(builder: (ctx) => ResultScreen(
        ok: true, glow: true, title: 'تم إرسال البلاغ', subtitle: 'هنبعتلك تحديثات',
        rows: [('الحالة', 'قيد المراجعة'), ('الرقم', '${inc['id'] ?? '—'}')],
        actionLabel: 'تابع البلاغ', onAction: () => Navigator.of(ctx).popUntil((r) => r.isFirst),
        secondaryLabel: 'الرئيسية', onSecondary: () => Navigator.of(ctx).popUntil((r) => r.isFirst),
      )));
    } catch (e) {
      sending.dispose();
      if (!mounted) return;
      await _saveDraft();
      nav.pushReplacement(MaterialPageRoute<void>(builder: (ctx) => ResultScreen(
        ok: false, light: true, title: 'فشل الإرسال',
        subtitle: e is ApiError ? e.message : 'احفظ كمسودة وهتبعت أوتوماتيك',
        actionLabel: 'إعادة الإرسال', onAction: () { Navigator.of(ctx).pop(); _send(); },
        secondaryLabel: 'المسودات', onSecondary: () => Navigator.of(ctx).pop(),
      )));
    }
  }

  Widget _label(String t) => Padding(padding: const EdgeInsets.only(top: 14, bottom: 8), child: Text(t, style: const TextStyle(fontSize: 12.5, color: Tf.muted, fontWeight: FontWeight.w800)));
  InputDecoration _deco(String h) => InputDecoration(filled: true, fillColor: Colors.white, hintText: h, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none), contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14));

  Widget _bars() => Row(textDirection: TextDirection.rtl, children: [
    for (var i = 0; i < 4; i++) Expanded(child: Container(margin: const EdgeInsets.symmetric(horizontal: 3), height: 4, decoration: BoxDecoration(borderRadius: BorderRadius.circular(2), color: i <= step ? Tf.orangeB : const Color(0xFFE6DDD0)))),
  ]);

  Widget _row(String k, String v) => Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), child: Row(children: [
    Text(k, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: Tf.ink)), const Spacer(), Text(v, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: Tf.ink)),
  ]));

  @override
  Widget build(BuildContext context) {
    final body = <Widget>[
      if (step == 0) ...[
        _label('بحث'),
        TextField(controller: area, onChanged: (_) => setState(() {}), decoration: _deco('المنطقة والعنوان')),
        if (lat.text.trim().isNotEmpty || lon.text.trim().isNotEmpty) ...[
          const SizedBox(height: 10),
          Row(textDirection: TextDirection.rtl, children: [
            Expanded(child: TextField(controller: lat, enabled: false, textDirection: TextDirection.ltr, decoration: _deco('خط العرض'))),
            const SizedBox(width: 10),
            Expanded(child: TextField(controller: lon, enabled: false, textDirection: TextDirection.ltr, decoration: _deco('خط الطول'))),
          ]),
        ],
        const SizedBox(height: 10),
        const Text('اكتب المنطقة والعنوان وكفاية. الإحداثيات بتتسجل لوحدها من "استخدم موقعي" أو من الضغط على الخريطة.', style: TextStyle(fontSize: 12, color: Tf.muted)),
        if (locating) const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator())),
      ],
      if (step == 1) ...[
        _label('نوع الحريق'),
        agencyChips([for (final t in _types) t.$2], type, (v) => setState(() => type = v)),
        _label('الحجم'),
        agencyChips(_sizes, size, (v) => setState(() => size = v)),
        const SizedBox(height: 14),
        Container(
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(children: [
            Switch(value: danger, onChanged: (v) => setState(() => danger = v)),
            const Spacer(),
            const Text('فيه ناس في خطر', style: TextStyle(fontWeight: FontWeight.w800)),
          ]),
        ),
        _label('وصف'),
        TextField(controller: notes, maxLines: 3, decoration: _deco('دخان كثيف من الدور التاني')),
      ],
      if (step == 2) ...[
        GridView.count(
          crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 1.45,
          children: [
            for (var i = 0; i < media.length; i++)
              Stack(fit: StackFit.expand, children: [
                ClipRRect(borderRadius: BorderRadius.circular(18), child: Image.memory(base64Decode(media[i]['data'] as String), fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: const Color(0xFF2F6B57)))),
                PositionedDirectional(top: 6, start: 6, child: InkWell(onTap: () => setState(() => media.removeAt(i)), child: const CircleAvatar(radius: 12, backgroundColor: Colors.black54, child: Icon(Icons.close, size: 14, color: Colors.white)))),
              ]),
            if (media.length < 3)
              InkWell(onTap: _pick, borderRadius: BorderRadius.circular(18), child: Container(decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: Tf.orangeB.withValues(alpha: .6))), child: const Center(child: Icon(Icons.add, color: Tf.orangeB, size: 30)))),
          ],
        ),
        const SizedBox(height: 12),
        const Text('صور واضحة بتساعد الفريق يقدّر الحجم. حتى 3 صور، كل صورة 2 ميجابايت، والفيديو غير متاح.', style: TextStyle(fontSize: 12.5, color: Tf.muted)),
      ],
      if (step == 3) ...[
        if (double.tryParse(lat.text) != null && double.tryParse(lon.text) != null) ...[
          ClipRRect(borderRadius: BorderRadius.circular(18), child: SizedBox(height: 130, child: RealMapTiles(lat: double.tryParse(lat.text), lon: double.tryParse(lon.text), zoom: 15))),
          const SizedBox(height: 10),
        ],
        Container(
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
          child: Column(children: [
            _row('النوع', _types[type].$2), const Divider(height: 1),
            _row('الحجم', _sizes[size]), const Divider(height: 1),
            _row('وسائط', media.isEmpty ? 'بدون' : '${media.length} ملفات'), const Divider(height: 1),
            _row('الموقع', area.text.trim()),
            if (danger) ...[const Divider(height: 1), _row('خطر على الأرواح', 'نعم')],
          ]),
        ),
      ],
      if (err != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(err!, style: const TextStyle(color: Color(0xFFC2304A)))),
    ];
    final bottom = <Widget>[
      if (step == 0) ...[
        primary('التالي', _locOk ? () => setState(() { step = 1; err = null; }) : null),
        AgencyGhost('استخدم موقعي', locating ? null : _gps),
      ],
      if (step == 1) ...[
      primary('التالي', () async {
        if (danger) {
          await Navigator.of(context).push(MaterialPageRoute<void>(builder: (ctx) => const _DangerScreen()));
        }
        if (mounted) setState(() => step = 2);
      }),
      Material(
        color: const Color(0xFFFBE9E7), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: Color(0xFFF1B9B5))),
        child: InkWell(borderRadius: BorderRadius.circular(18), onTap: () => setState(() => danger = !danger),
          child: SizedBox(height: 52, child: Center(child: Text(danger ? 'تم تحديد خطر على الأرواح' : 'فيه خطر على الأرواح', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFFE5334A)))))),
      ),
      ],
      if (step == 2) ...[
        primary('التالي', () => setState(() => step = 3)),
        AgencyGhost('كمّل بدون وسائط', () => setState(() { media.clear(); step = 3; })),
        if (media.length < 3) AgencyGhost('إضافة وسائط', _pick),
      ],
      if (step == 3) ...[
        primary('إرسال البلاغ', _send),
        AgencyGhost('حفظ كمسودة', () async { final n = Navigator.of(context); await _saveDraft(); n.pop(); }),
        AgencyGhost('إلغاء', () => Navigator.of(context).pop()),
      ],
    ];
    return PopScope(
      canPop: step == 0,
      onPopInvokedWithResult: (didPop, _) { if (!didPop) setState(() => step--); },
      child: AgencyScreen(
        title: titles[step],
        lead: Column(children: [
          Row(children: [
            Material(color: Colors.white, shape: const CircleBorder(), elevation: 2, child: InkWell(customBorder: const CircleBorder(), onTap: () => Navigator.of(context).maybePop(), child: const SizedBox(width: 44, height: 44, child: Icon(Icons.chevron_right, size: 22, semanticLabel: 'رجوع')))),
            const SizedBox(width: 12),
            Expanded(child: Text(titles[step], style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: Tf.ink))),
          ]),
          const SizedBox(height: 12),
          _bars(),
        ]),
        content: (c, _, r) => body,
        bottom: (c, _, r) => bottom,
      ),
    );
  }
}

class _Sending extends StatelessWidget {
  const _Sending();
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    child: Scaffold(
      backgroundColor: const Color(0xFF12100E),
      body: Stack(children: [
        Align(alignment: Alignment.topCenter, child: FractionallySizedBox(heightFactor: .55, child: DecoratedBox(decoration: BoxDecoration(gradient: RadialGradient(center: Alignment.topCenter, radius: 1.3, colors: [const Color(0xFF55230E), const Color(0xFF55230E).withValues(alpha: 0)]))))),
        Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(width: 190, height: 190, child: Stack(alignment: Alignment.center, children: [
            for (final r in const [(190.0, .13), (152.0, .20)])
              Container(width: r.$1, height: r.$1, decoration: BoxDecoration(shape: BoxShape.circle, color: Tf.orangeA.withValues(alpha: r.$2))),
            Container(width: 104, height: 104, decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF2B2320), Color(0xFF231D1A)])), child: const Center(child: SizedBox(width: 46, height: 46, child: CircularProgressIndicator(color: Tf.orangeA, strokeWidth: 5)))),
          ])),
          const SizedBox(height: 26),
          const Text('جاري إرسال البلاغ...', style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          const Text('متقفلش الشاشة', style: TextStyle(color: Tf.muted)),
        ])),
      ]),
    ),
  );
}

class _DangerScreen extends StatelessWidget {
  const _DangerScreen();
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Tf.cream,
    body: SafeArea(child: Padding(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 24),
      child: Column(children: [
        const Spacer(),
        Container(width: 126, height: 126, decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [Color(0xFFF4B01F), Color(0xFFE18910)])), child: const Icon(Icons.warning_amber_rounded, color: Colors.white, size: 64)),
        const SizedBox(height: 26),
        const Text('خطر على الأرواح؟', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Tf.ink)),
        const SizedBox(height: 8),
        const Text('اتصل بالمطافي والإسعاف فورًا', style: TextStyle(color: Tf.muted)),
        const SizedBox(height: 22),
        Container(
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
          child: Column(children: const [
            Padding(padding: EdgeInsets.all(16), child: Row(children: [Text('180', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)), Spacer(), Text('المطافي', style: TextStyle(color: Tf.muted))])),
            Divider(height: 1),
            Padding(padding: EdgeInsets.all(16), child: Row(children: [Text('123', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)), Spacer(), Text('الإسعاف', style: TextStyle(color: Tf.muted))])),
          ]),
        ),
        const Spacer(),
        primary('اتصلت — كمّل البلاغ', () => Navigator.of(context).pop()),
      ]),
    )),
  );
}

/// Citizen home (frames r3c1 to r3c3): greeting, live map, own active reports
/// from the real API, and the report button. Nothing here is invented.
String _initials(String name) {
  final w = name.trim().split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();
  if (w.isEmpty) return 'م';
  return w.length == 1 ? w.first.characters.first : '${w.first.characters.first}.${w[1].characters.first}';
}

class CitizenHome extends StatefulWidget {
  final VoidCallback? onAccount;
  const CitizenHome({super.key, this.onAccount});
  @override
  State<CitizenHome> createState() => _CitizenHomeState();
}

class _CitizenHomeState extends State<CitizenHome> {
  /// Header place: with location permission, the nearest covered place within 20 km,
  /// else the backend reverse-geocodes the real coordinates to an area/city name.
  /// Without permission it falls back to the account's first saved area.
  /// Only when none of those yields a real name: غير متاح. Never a hardcoded city.
  String place = '';
  /// True when the header place came from the device's own position this run.
  bool locLive = false;
  bool locBusy = false;
  String? locHint;
  @override
  void initState() {
    super.initState();
    _resolvePlace();
  }

  Future<void> _resolvePlace({bool ask = false, Future<String>? permFuture, Future<List<double>?>? posFuture}) async {
    if (ask && mounted) setState(() { locBusy = true; locHint = null; });
    String? name;
    var live = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      // The first attempt is the future started inside the tap handler, so the
      // browser still sees a user gesture; a prompt fired after an await is
      // silently dropped on mobile Chrome and Brave.
      var p = posFuture == null ? null : await posFuture;
      if (p == null && (ask || (prefs.getBool('tf.loc.granted') ?? false))) {
        p = await perm.currentPosition();
      }
      if (p == null && ask) {
        final r = await (permFuture ?? perm.requestLocationPermission());
        if (r == 'granted') {
          await prefs.setBool('tf.loc.granted', true);
          p = await perm.currentPosition();
        }
      }
      if (p != null) {
        final d = await Api.call('GET', '/places/nearest?lat=${p[0]}&lon=${p[1]}');
        final pl = d['place'];
        if (pl is Map) { name = '${pl['name']}'; live = true; }
      }
      if (name == null) {
        final d = await Api.call('GET', '/areas');
        final a = ((d['areas'] as List?) ?? const []);
        if (a.isNotEmpty) name = '${(a.first as Map)['name']}';
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      place = name ?? 'الموقع غير متاح';
      locLive = live;
      locBusy = false;
      if (ask && !live) locHint = 'لو مفيش نافذة إذن ظهرت، افتح إعدادات الموقع من أيقونة القفل جنب اللينك واسمح بيها، وبعدين دوس تاني.';
    });
  }

  /// Starts the browser calls synchronously, inside the tap, then resolves.
  void _enableLocation() {
    if (locBusy) return;
    final posFuture = perm.currentPosition();
    final permFuture = perm.requestLocationPermission();
    setState(() { locBusy = true; locHint = null; });
    _resolvePlace(ask: true, posFuture: posFuture, permFuture: permFuture);
  }

  @override
  Widget build(BuildContext context) => AgencyScreen(
    root: true,
    title: '',
    load: () => Api.call('GET', '/incidents'),
    lead: Row(children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(DateTime.now().hour < 12 ? 'صباح الخير' : 'مساء الخير', style: const TextStyle(fontSize: 12, color: Tf.muted)),
        Text(place.isEmpty ? ' ' : place, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Tf.ink)),
        if (!locLive)
          Semantics(
            button: true,
            label: 'تفعيل الموقع',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: locBusy ? null : _enableLocation,
              child: Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.my_location, size: 12, color: Color(0xFF2F6B57)),
                  const SizedBox(width: 4),
                  Text(locBusy ? 'بيحدد موقعك…' : 'تفعيل الموقع', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF2F6B57), decoration: TextDecoration.underline)),
                ]),
              ),
            ),
          ),
        if (locHint != null)
          Padding(padding: const EdgeInsets.only(top: 2), child: Text(locHint!, style: const TextStyle(fontSize: 10.5, color: Tf.muted, height: 1.35))),
      ])),
      const SizedBox(width: 12),
      Semantics(button: true, label: 'حسابي', child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: widget.onAccount, child: CircleAvatar(radius: 22, backgroundColor: const Color(0xFF2F6B57), child: Text(_initials('${Api.user?['name'] ?? 'م'}'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14))))),
    ]),
    content: (c, d, r) {
      final items = ((d['incidents'] as List?) ?? []).cast<Map<String, dynamic>>();
      final active = items.where((i) => !['closed', 'rejected', 'merged'].contains(i['status'])).toList();
      final first = active.isNotEmpty ? active.first : null;
      final mLat = (first?['lat'] as num?)?.toDouble(), mLon = (first?['lon'] as num?)?.toDouble();
      return [
        ClipRRect(borderRadius: BorderRadius.circular(24), child: SizedBox(height: 220, child: Material(child: InkWell(
          onTap: () => openPage(c, CitizenFullMap(lat: mLat, lon: mLon, footprint: first != null, pins: [
            for (final i in active)
              if (i['lat'] is num && i['lon'] is num)
                MapBlob((i['lat'] as num).toDouble(), (i['lon'] as num).toDouble(), const Color(0xFFF0763F), '${i['type'] ?? 'بلاغ'}'),
          ])),
          child: AbsorbPointer(child: RealMapTiles(lat: mLat, lon: mLon, zoom: 14, footprint: first != null)),
        )))),
        const SizedBox(height: 12),
        if (active.isEmpty)
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
            child: const Column(children: [
              Text('مفيش بلاغات نشطة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              SizedBox(height: 6),
              Text('رصد الحرائق القريبة بالأقمار الصناعية غير متاح', style: TextStyle(color: Tf.muted, fontSize: 12.5)),
            ]),
          )
        else
          for (final i in active)
            Builder(builder: (_) {
              final hot = ['high', 'critical'].contains('${i['severity']}');
              final edge = hot ? const Color(0xFFE5484D) : const Color(0xFFF59E0B);
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, 3))]),
                clipBehavior: Clip.antiAlias,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () async { await Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => IncidentDetail(id: '${i['id']}', role: 'citizen'))); await r(); },
                    child: Container(
                      decoration: BoxDecoration(border: BorderDirectional(start: BorderSide(color: edge, width: 4))),
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                      child: Row(children: [
                        Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5), decoration: BoxDecoration(color: hot ? const Color(0xFFFCE0E4) : const Color(0xFFFFF1D6), borderRadius: BorderRadius.circular(14)), child: Text('${statusNames[i['status']] ?? i['status']}', style: TextStyle(color: hot ? const Color(0xFFC2304A) : const Color(0xFFD98A0B), fontWeight: FontWeight.w800, fontSize: 12))),
                        const SizedBox(width: 10),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                          Text('بلاغي #${i['seq']}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, fontVariations: [FontVariation('wght', 900)], color: Tf.ink)),
                          const SizedBox(height: 2),
                          Text('${i['area'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Tf.muted, fontSize: 12.5, fontWeight: FontWeight.w700)),
                        ])),
                      ]),
                    ),
                  ),
                ),
              );
            }),
      ];
    },
    bottom: (c, d, r) => [
      primary('بلّغ عن حريق', () async {
        await Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => const CitizenReportWizard()));
        await r();
      }),
    ],
  );
}

/// Full-screen interactive map opened by tapping the home map card: pan by
/// dragging, zoom with the +/- buttons. Same real tiles and footprint.
class CitizenFullMap extends StatefulWidget {
  final double? lat, lon;
  final bool footprint;
  /// Active incidents shown as labelled hotspot pins at their real coordinates.
  final List<MapBlob> pins;
  const CitizenFullMap({super.key, this.lat, this.lon, this.footprint = false, this.pins = const []});
  @override
  State<CitizenFullMap> createState() => _CitizenFullMapState();
}

class _CitizenFullMapState extends State<CitizenFullMap> {
  late double lat = widget.lat ?? 30.0444, lon = widget.lon ?? 31.2357;
  double zoomF = 14;
  double _startZoom = 14;
  /// Point the user tapped to report from (screen-accurate Web-Mercator).
  double? selLat, selLon;
  int get zoom => zoomF.round().clamp(5, 18);
  void _pan(Offset d) {
    final mpp = 156543.03392 * math.cos(lat * math.pi / 180) / math.pow(2, zoom);
    setState(() {
      lat = (lat + d.dy * mpp / 110574).clamp(-85.0, 85.0);
      lon = (lon - d.dx * mpp / (111320 * math.cos(lat * math.pi / 180))).clamp(-180.0, 180.0);
    });
  }
  void _zoom(int d) => setState(() => zoomF = (zoom + d).clamp(5, 18).toDouble());
  // Same projection RealMapTiles renders with, so the pin lands under the finger.
  double get _world => 256.0 * math.pow(2, zoom).toDouble();
  double _mercY(double la) => (1 - math.log(math.tan(la * math.pi / 180) + 1 / math.cos(la * math.pi / 180)) / math.pi) / 2;
  Offset _toScreen(double la, double lo, Size s) => Offset(s.width / 2 + ((lo + 180) / 360 - (lon + 180) / 360) * _world, s.height / 2 + (_mercY(la) - _mercY(lat)) * _world);
  (double, double) _fromScreen(Offset p, Size s) {
    final lo = ((p.dx - s.width / 2) / _world + (lon + 180) / 360) * 360 - 180;
    final t = math.pi * (1 - 2 * (_mercY(lat) + (p.dy - s.height / 2) / _world));
    final la = math.atan((math.exp(t) - math.exp(-t)) / 2) * 180 / math.pi;
    return (la.clamp(-85.0, 85.0), lo.clamp(-180.0, 180.0));
  }
  @override
  Widget build(BuildContext context) {
    final scr = MediaQuery.of(context).size;
    final selAt = selLat == null ? null : _toScreen(selLat!, selLon!, scr);
    return Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      backgroundColor: const Color(0xFF211E1A),
      body: Stack(children: [
        Positioned.fill(child: Listener(
          // Mouse wheel / trackpad zoom on web and desktop.
          onPointerSignal: (e) { if (e is PointerScrollEvent) _zoom(e.scrollDelta.dy < 0 ? 1 : -1); },
          child: GestureDetector(
            // Drag to pan, pinch to zoom, double-tap to zoom in, tap to pick a report point.
            onScaleStart: (_) => _startZoom = zoomF,
            onScaleUpdate: (d) {
              if (d.pointerCount > 1) setState(() => zoomF = (_startZoom + math.log(d.scale) / math.ln2).clamp(5.0, 18.0));
              _pan(d.focalPointDelta);
            },
            onDoubleTap: () => _zoom(1),
            onTapUp: (d) {
              final (la, lo) = _fromScreen(d.localPosition, scr);
              setState(() { selLat = la; selLon = lo; });
            },
            child: RealMapTiles(lat: widget.lat, lon: widget.lon, zoom: zoom, footprint: widget.footprint, free: true, viewLat: lat, viewLon: lon, blobs: widget.pins),
          ),
        )),
        if (selAt != null)
          Positioned(left: selAt.dx - 17, top: selAt.dy - 34, child: const IgnorePointer(child: Icon(Icons.location_on, size: 34, color: Tf.orangeB, shadows: [Shadow(color: Colors.black54, blurRadius: 6)]))),
        Positioned(top: 14, right: 14, child: SafeArea(child: Material(
          color: Colors.white, shape: const CircleBorder(),
          child: InkWell(customBorder: const CircleBorder(), onTap: () => Navigator.of(context).pop(), child: const Padding(padding: EdgeInsets.all(10), child: Icon(Icons.arrow_forward, size: 22, color: Tf.ink))),
        ))),
        if (selLat == null)
          Positioned(top: 14, left: 14, child: SafeArea(child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(color: const Color(0xE6FFFFFF), borderRadius: BorderRadius.circular(16)),
            child: const Text('اضغط على أي نقطة للبلاغ منها', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Tf.ink)),
          ))),
        if (selLat != null)
          Positioned(bottom: 18, right: 14, left: 64, child: SafeArea(child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 14)]),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('بلّغ عن حريق من النقطة دي', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Tf.ink)),
              const SizedBox(height: 4),
              Text('${selLat!.toStringAsFixed(5)}, ${selLon!.toStringAsFixed(5)}', textDirection: TextDirection.ltr, textAlign: TextAlign.right, style: const TextStyle(fontSize: 12, color: Tf.muted)),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: SizedBox(height: 44, child: ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: Tf.orangeB, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), elevation: 0),
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CitizenReportWizard(prefillLat: selLat, prefillLon: selLon))),
                  child: const Text('بدء البلاغ', style: TextStyle(fontWeight: FontWeight.w800)),
                ))),
                const SizedBox(width: 8),
                SizedBox(height: 44, child: TextButton(onPressed: () => setState(() { selLat = null; selLon = null; }), child: const Text('إلغاء', style: TextStyle(color: Tf.muted, fontWeight: FontWeight.w800)))),
              ]),
            ]),
          ))),
        Positioned(bottom: 18, left: 14, child: SafeArea(child: Column(children: [
          Material(color: Colors.white, shape: const CircleBorder(), child: InkWell(customBorder: const CircleBorder(), onTap: () => _zoom(1), child: const Padding(padding: EdgeInsets.all(10), child: Icon(Icons.add, size: 22, color: Tf.ink)))),
          const SizedBox(height: 8),
          Material(color: Colors.white, shape: const CircleBorder(), child: InkWell(customBorder: const CircleBorder(), onTap: () => _zoom(-1), child: const Padding(padding: EdgeInsets.all(10), child: Icon(Icons.remove, size: 22, color: Tf.ink)))),
        ]))),
      ]),
    ),
  );
  }
}

/// Citizen "بلاغاتي" (frames r4c10, r5c2): real own reports with status chips.
class CitizenMyReports extends StatefulWidget {
  const CitizenMyReports({super.key});
  @override
  State<CitizenMyReports> createState() => _CitizenMyReportsState();
}

class _CitizenMyReportsState extends State<CitizenMyReports> {
  int f = 0;
  @override
  Widget build(BuildContext context) => AgencyScreen(
    root: true,
    title: 'بلاغاتي',
    load: () => Api.call('GET', '/incidents?mine=1'),
    content: (c, d, r) {
      final all = ((d['incidents'] as List?) ?? []).cast<Map<String, dynamic>>();
      bool closed(Map i) => ['closed', 'rejected', 'merged'].contains(i['status']);
      final items = all.where((i) => f == 0 || (f == 1 ? !closed(i) : closed(i))).toList();
      return [
        agencyChips(const ['الكل', 'مفتوح', 'مغلق'], f, (v) => setState(() => f = v)),
        const SizedBox(height: 12),
        if (items.isEmpty)
          const Padding(padding: EdgeInsets.only(top: 60), child: Column(children: [
            Text('مفيش بلاغات لسه', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
            SizedBox(height: 8),
            Text('أول بلاغ ليك هيظهر هنا', style: TextStyle(color: Tf.muted)),
          ]))
        else
          for (final i in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () async {
                    await Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => IncidentDetail(id: i['id'], role: 'citizen')));
                    await r();
                  },
                  child: Padding(padding: const EdgeInsets.all(14), child: Row(children: [
                    Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: const Color(0xFFFFF1D6), borderRadius: BorderRadius.circular(12)), child: Text('${statusNames[i['status']] ?? i['status']}', style: const TextStyle(color: Color(0xFFD98A0B), fontWeight: FontWeight.w800, fontSize: 12))),
                    const SizedBox(width: 10),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text('#${i['seq']} · ${i['area'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                      Text('${i['createdAt'] ?? ''}'.split('T').first, style: const TextStyle(color: Tf.muted, fontSize: 12.5)),
                    ])),
                  ])),
                ),
              ),
            ),
      ];
    },
    bottom: (c, d, r) => [
      primary('بلّغ عن حريق', () async {
        await Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => const CitizenReportWizard()));
        await r();
      }),
    ],
  );
}

/// Citizen tracking (frames r5c3 to r5c8) built from the real status history
/// and dispatches. Rejected and info-requested show their own result screens.
class CitizenTrack extends StatelessWidget {
  final String id;
  const CitizenTrack({super.key, required this.id});
  static const _steps = ['تم الاستلام', 'المراجعة', 'التأكيد', 'الاستجابة', 'الإغلاق'];
  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
    future: Api.call('GET', '/incidents/$id'),
    builder: (c, snap) {
      if (snap.hasError) {
        return AgencyScreen(title: 'بلاغ', content: (_, __, ___) => [const Padding(padding: EdgeInsets.only(top: 60), child: Center(child: Text('تعذر تحميل البلاغ. تأكد من الاتصال.')))]);
      }
      if (!snap.hasData) return const Scaffold(backgroundColor: Tf.cream, body: Center(child: CircularProgressIndicator()));
      final i = snap.data!['incident'] as Map<String, dynamic>;
      final ds = (snap.data!['dispatches'] as List? ?? []).cast<Map>();
      final st = '${i['status']}';
      final mine = i['reporterId'] == Api.user?['id'];
      if (st == 'rejected') {
        return ResultScreen(
          ok: false, light: true, title: 'تم رفض البلاغ #${i['seq']}', subtitle: 'السبب: ${(i['reason'] ?? 'غير مذكور')}',
          actionLabel: 'بلّغ تاني', onAction: () => Navigator.of(c).pushReplacement(MaterialPageRoute<void>(builder: (_) => const CitizenReportWizard())),
          secondaryLabel: 'رجوع', onSecondary: () => Navigator.of(c).pop(),
        );
      }
      if (st == 'info-requested' && mine) {
        return ResultScreen(
          ok: false, warn: true, light: true, title: 'محتاجين معلومات', subtitle: '${i['reason'] ?? ''}'.isEmpty ? 'الضابط طلب معلومات إضافية' : '${i['reason']}',
          actionLabel: 'إرسال المعلومات', onAction: () async {
            await Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => UpdateForm(id: id, incident: true)));
            if (c.mounted) Navigator.of(c).pushReplacement(MaterialPageRoute<void>(builder: (_) => CitizenTrack(id: id)));
          },
          secondaryLabel: 'رجوع', onSecondary: () => Navigator.of(c).pop(),
        );
      }
      final active = ds.where((d) => !['declined'].contains(d['status'])).toList();
      if (st == 'closed') {
        final cl = i['closure'] as Map?;
        final a = DateTime.tryParse('${i['createdAt']}'), b = DateTime.tryParse('${cl?['at']}');
        final mins = a != null && b != null ? b.difference(a).inMinutes : null;
        final dur = mins == null ? 'غير متاح' : mins >= 120 ? '${(mins / 60).round()} س' : '$mins د';
        return ResultScreen(
          ok: true, glow: true, title: 'تم إغلاق الحادث', subtitle: 'بلاغ #${i['seq']}',
          rows: [('المدة', dur), ('الفريق', active.isEmpty ? 'غير متاح' : '${active.first['teamName'] ?? active.first['teamId'] ?? ''}')],
          actionLabel: 'التحديثات', onAction: () => Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => _History(i: i))),
          secondaryLabel: 'رجوع', onSecondary: () => Navigator.of(c).pop(),
        );
      }
      var cur = switch (st) { 'new' || 'info-requested' => 1, 'verified' || 'merged' => 2, 'dispatched' => 3, 'closed' => 5, _ => 1 };
      final labels = [..._steps];
      if (cur == 3 && ds.any((d) => ['enroute', 'arrived'].contains(d['status']))) labels[3] = 'الفريق في الطريق';
      if (st == 'verified') labels[2] = 'تم التأكيد';
      return AgencyScreen(
        title: 'بلاغ #${i['seq']}',
        content: (cx, _, r) => [
          Container(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
            child: Column(children: [
              for (var n = 0; n < 5; n++)
                Padding(padding: const EdgeInsets.only(bottom: 14), child: Row(children: [
                  Expanded(child: Text(labels[n], textAlign: TextAlign.right, style: TextStyle(fontSize: 15, fontWeight: n == cur ? FontWeight.w800 : FontWeight.w800, color: n <= cur ? Tf.ink : Tf.muted))),
                  const SizedBox(width: 12),
                  Container(width: 16, height: 16, decoration: BoxDecoration(shape: BoxShape.circle, color: n < cur ? const Color(0xFF1FBF68) : n == cur ? Tf.orangeB : const Color(0xFFD5D0C8))),
                ])),
            ]),
          ),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
            child: Column(children: [
              _kv('النوع', '${i['type'] ?? 'غير محدد'}'),
              const Divider(height: 1),
              _kv('الموقع', '${i['area'] ?? ''}'),
              const Divider(height: 1),
              _kv('الأولوية', i['severity'] == null ? 'غير محددة' : (statusNames['${i['severity']}'] ?? '${i['severity']}')),
            ]),
          ),
          if (active.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (final d in active)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
                child: Row(children: [
                  Text(statusNames['${d['status']}'] ?? '${d['status']}', style: const TextStyle(color: Color(0xFFD98A0B), fontWeight: FontWeight.w800, fontSize: 12)),
                  const SizedBox(width: 10),
                  Expanded(child: Text('${d['kind'] == 'ems' ? 'الإسعاف' : 'الإطفاء'} · ${d['teamName'] ?? d['teamId'] ?? ''}', textAlign: TextAlign.right, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800))),
                ]),
              ),
          ],
        ],
        bottom: (cx, _, r) => [
          primary('التحديثات', () => Navigator.of(cx).push(MaterialPageRoute<void>(builder: (_) => _History(i: i)))),
          AgencyGhost('رجوع', () => Navigator.of(cx).pop()),
        ],
      );
    },
  );
  static Widget _kv(String k, String v) => Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), child: Row(children: [
    Expanded(child: Text(v, textAlign: TextAlign.left, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800))), const SizedBox(width: 10), Text(k, style: const TextStyle(color: Tf.muted)),
  ]));
}

class _History extends StatelessWidget {
  final Map<String, dynamic> i;
  const _History({required this.i});
  @override
  Widget build(BuildContext context) {
    final h = ((i['history'] as List?) ?? []).cast<Map>().reversed.toList();
    return AgencyScreen(
      title: 'تحديثات الحادث',
      content: (c, _, r) => [
        Container(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 4),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
          child: Column(children: [
            if (h.isEmpty) const Padding(padding: EdgeInsets.only(bottom: 14), child: Text('مفيش تحديثات')),
            for (var n = 0; n < h.length; n++)
              Padding(padding: const EdgeInsets.only(bottom: 14), child: Row(children: [
                Expanded(child: Text('${'${h[n]['at']}'.contains('T') ? '${h[n]['at']}'.split('T')[1].substring(0, 5) : ''} · ${statusNames['${h[n]['status']}'] ?? h[n]['status']}', textAlign: TextAlign.right, style: TextStyle(fontWeight: n == 0 ? FontWeight.w800 : FontWeight.w800, color: n == 0 ? Tf.ink : Tf.muted))),
                const SizedBox(width: 12),
                Container(width: 16, height: 16, decoration: BoxDecoration(shape: BoxShape.circle, color: n == 0 ? Tf.orangeB : const Color(0xFF1FBF68))),
              ])),
          ]),
        ),
      ],
      bottom: (c, _, r) => [AgencyGhost('رجوع', () => Navigator.of(c).pop())],
    );
  }
}

/// Citizen alerts (r6c5 and r6c6): real alerts with severity chips; cancelled
/// alerts are marked ended. The fixed demo alert is not shown to citizens.
class CitizenAlerts extends StatelessWidget {
  const CitizenAlerts({super.key});
  static const _sev = {'critical': ('عاجل', Color(0xFFE5334A)), 'high': ('عاجل', Color(0xFFE5334A)), 'medium': ('تنبيه', Color(0xFFE18910)), 'low': ('معلومة', Color(0xFF1FBF68))};
  @override
  Widget build(BuildContext context) => AgencyScreen(
    root: true,
    title: 'التنبيهات',
    load: () => Api.call('GET', '/alerts'),
    content: (c, d, r) {
      final items = ((d['alerts'] as List?) ?? []).cast<Map<String, dynamic>>().where((a) => a['id'] != 'AL-demo').toList();
      if (items.isEmpty) return [const Padding(padding: EdgeInsets.only(top: 60), child: Center(child: Text('مفيش تنبيهات حاليًا', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800))))];
      return [
        for (final a in items)
          Builder(builder: (_) {
            final ended = a['cancelledAt'] != null;
            final sv = ended ? ('انتهى', const Color(0xFF1FBF68)) : (_sev['${a['severity']}'] ?? ('تنبيه', const Color(0xFFE18910)));
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Material(
                color: Colors.white, borderRadius: BorderRadius.circular(18),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => _AlertView(a: a))),
                  child: Padding(padding: const EdgeInsets.all(14), child: Row(children: [
                    Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: sv.$2.withValues(alpha: .12), borderRadius: BorderRadius.circular(12)), child: Text(sv.$1, style: TextStyle(color: sv.$2, fontWeight: FontWeight.w800, fontSize: 12))),
                    const SizedBox(width: 10),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text('${a['title'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                      Text('${a['area'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Tf.muted, fontSize: 12.5)),
                    ])),
                    const SizedBox(width: 8),
                    Container(width: 4, height: 38, color: sv.$2),
                  ])),
                ),
              ),
            );
          }),
      ];
    },
    bottom: (c, d, r) => [primary('إرشادات السلامة', () => Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => const CitizenSafety())))],
  );
}

class _AlertView extends StatelessWidget {
  final Map<String, dynamic> a;
  const _AlertView({required this.a});
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'تنبيه',
    content: (c, _, r) => [
      Text('${a['title'] ?? ''}', textAlign: TextAlign.right, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
      const SizedBox(height: 10),
      if ('${a['body'] ?? ''}'.isNotEmpty) Text('${a['body']}', textAlign: TextAlign.right),
      const SizedBox(height: 14),
      Container(
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
        child: Column(children: [
          CitizenTrack._kv('المنطقة', '${a['area'] ?? ''}'), const Divider(height: 1),
          CitizenTrack._kv('الخطورة', statusNames['${a['severity']}'] ?? '${a['severity'] ?? ''}'), const Divider(height: 1),
          CitizenTrack._kv('الحالة', a['cancelledAt'] != null ? 'انتهى الخطر' : 'ساري'), const Divider(height: 1),
          CitizenTrack._kv('المسافة', 'غير متاح'),
        ]),
      ),
    ],
    bottom: (c, _, r) => [AgencyGhost('رجوع', () => Navigator.of(c).pop())],
  );
}

/// Safety guide (r6c10) and emergency numbers (r7c3). Static general guidance,
/// not live data.
class CitizenSafety extends StatefulWidget {
  const CitizenSafety({super.key});
  @override
  State<CitizenSafety> createState() => _CitizenSafetyState();
}

class _CitizenSafetyState extends State<CitizenSafety> {
  int tab = 0;
  static const _tips = [
    [('استعد لحقيبة طوارئ', 'مستندات + مياه + أدوية'), ('اقفل الغاز والكهرباء', 'قبل ما تخرج')],
    [('ابتعد عن الحريق والدخان', 'ولا تقترب للتصوير'), ('اتصل بالطوارئ', 'المطافي 180 · الإسعاف 123')],
    [('متدخلش المبنى', 'قبل ما الجهات المختصة تقول إنه آمن'), ('بلّغ عن أي تغيّر', 'من بلاغاتي')],
  ];
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'إرشادات السلامة',
    content: (c, _, r) => [
      agencyChips(const ['قبل', 'أثناء', 'بعد'], tab, (v) => setState(() => tab = v)),
      const SizedBox(height: 12),
      for (final t in _tips[tab])
        Container(
          margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: const BorderDirectional(end: BorderSide(color: Tf.orangeB, width: 4))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(t.$1, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(t.$2, style: const TextStyle(color: Tf.muted, fontSize: 12.5)),
          ]),
        ),
      const SizedBox(height: 4),
      const Text('إرشادات عامة ثابتة، وليست بيانات حية.', textAlign: TextAlign.right, style: TextStyle(color: Tf.muted, fontSize: 12)),
    ],
    bottom: (c, _, r) => [primary('أرقام الطوارئ', () => Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => const _Numbers())))],
  );
}

class _Numbers extends StatelessWidget {
  const _Numbers();
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'أرقام الطوارئ',
    content: (c, _, r) => [
      Container(
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
        child: Column(children: [
          for (final e in const [('المطافي', '180'), ('الإسعاف', '123'), ('الشرطة', '122')]) ...[
            Padding(padding: const EdgeInsets.all(16), child: Row(children: [Text(e.$2, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)), const Spacer(), Text(e.$1, style: const TextStyle(fontWeight: FontWeight.w800))])),
            if (e.$1 != 'الشرطة') const Divider(height: 1),
          ],
        ]),
      ),
    ],
    bottom: (c, _, r) => [AgencyGhost('رجوع', () => Navigator.of(c).pop())],
  );
}

/// Citizen alert settings (r7c4). Persisted on the account via PUT /me/prefs.
/// Not applied to delivery: there is no live location or external push.
/// 64-point circle of [km] around the citizen's home area (central Cairo),
/// drawn as a map polygon so the picker visually changes the map extent.
List<List<double>> _radiusCircle(int km) {
  const cLat = 30.0444, cLon = 31.2357;
  final dLat = km / 111.0;
  final dLon = km / (111.0 * math.cos(cLat * math.pi / 180));
  return [for (var i = 0; i < 64; i++) [cLat + dLat * math.sin(2 * math.pi * i / 64), cLon + dLon * math.cos(2 * math.pi * i / 64)]];
}

class CitizenAlertSettings extends StatefulWidget {
  const CitizenAlertSettings({super.key});
  @override
  State<CitizenAlertSettings> createState() => _CitizenAlertSettingsState();
}

class _CitizenAlertSettingsState extends State<CitizenAlertSettings> {
  bool alerts = true, evac = true, sound = false, loaded = false, busy = false;
  int radius = 0;
  static const _km = [5, 10, 25];
  @override
  void initState() {
    super.initState();
    Api.call('GET', '/me').then((d) {
      final p = (d['user']?['prefs'] as Map?) ?? {};
      if (!mounted) return;
      setState(() {
        alerts = p['alerts'] != false;
        evac = p['evac'] != false;
        sound = p['sound'] == true;
        radius = math.max(0, _km.indexOf((p['radiusKm'] as num?)?.toInt() ?? 5));
        loaded = true;
      });
    }).catchError((_) { if (mounted) setState(() => loaded = true); });
  }

  Widget _sw(String t, bool v, ValueChanged<bool> on) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, 3))]),
    child: Row(children: [Switch(value: v, onChanged: on), const SizedBox(width: 8), Expanded(child: Text(t, textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Tf.ink)))]),
  );

  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'إعدادات التنبيهات',
    content: (c, _, r) => [
      if (!loaded) const Center(child: CircularProgressIndicator()),
      _sw('تنبيهات الحرائق القريبة', alerts, (v) => setState(() => alerts = v)),
      _sw('تنبيهات الإخلاء', evac, (v) => setState(() => evac = v)),
      _sw('الصوت الحرج', sound, (v) => setState(() => sound = v)),
      const Padding(padding: EdgeInsets.only(top: 8, bottom: 8), child: Text('نطاق التنبيه', textAlign: TextAlign.right, style: TextStyle(color: Tf.muted, fontWeight: FontWeight.w800))),
      agencyChips([for (final k in _km) '$k كم'], radius, (v) => setState(() => radius = v)),
      const SizedBox(height: 12),
      ClipRRect(borderRadius: BorderRadius.circular(18), child: SizedBox(height: 200, child: RealMapTiles(polygon: _radiusCircle(_km[radius])))),
      const SizedBox(height: 12),
      const Text('الدايرة على الخريطة بتوريك نطاق التنبيه المختار حوالين منطقتك (القاهرة). الإعدادات بتتحفظ على حسابك؛ إرسال الإشعارات الفعلي لسه غير موصول.', textAlign: TextAlign.right, style: TextStyle(color: Tf.muted, fontSize: 12)),
    ],
    bottom: (c, _, r) => [
      primary(busy ? '...' : 'حفظ', busy ? null : () async {
        setState(() => busy = true);
        final n = Navigator.of(c);
        try {
          await Api.call('PUT', '/me/prefs', {'prefs': {'alerts': alerts, 'evac': evac, 'sound': sound, 'radiusKm': _km[radius]}});
          if (!mounted) return;
          n.push(MaterialPageRoute<void>(builder: (ctx) => ResultScreen(ok: true, glow: true, title: 'تم الحفظ', subtitle: 'اتحفظت إعدادات التنبيهات', actionLabel: 'رجوع', onAction: () => Navigator.of(ctx).popUntil((r) => r.isFirst))));
        } on ApiError catch (e) {
          if (mounted) ScaffoldMessenger.of(n.context).showSnackBar(SnackBar(content: Text(e.message)));
        } finally {
          if (mounted) setState(() => busy = false);
        }
      }),
    ],
  );
}

/// Citizen account (r11c7): the PDF's row list over the real pages.
class CitizenAccount extends StatelessWidget {
  final Future<void> Function() onLogout;
  const CitizenAccount({super.key, required this.onLogout});
  @override
  Widget build(BuildContext context) => AgencyScreen(
    root: true,
    title: '',
    load: () => Api.call('GET', '/me'),
    lead: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('حسابي', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, fontVariations: [FontVariation('wght', 900)], color: Tf.ink)),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(DateTime.now().hour < 12 ? 'صباح الخير' : 'مساء الخير', style: const TextStyle(fontSize: 12, color: Tf.muted)),
          Text('${Api.user?['name'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Tf.ink)),
        ])),
        const SizedBox(width: 12),
        CircleAvatar(radius: 24, backgroundColor: const Color(0xFF2F6B57), child: Text(_initials('${Api.user?['name'] ?? 'م'}'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14))),
      ]),
    ]),
    content: (c, d, r) {
      final u = (d['user'] as Map<String, dynamic>?) ?? {};
      void go(Widget w) async { await Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => w)); await r(); }
      final rows = <(String, VoidCallback)>[
        ('المعلومات الشخصية', () => go(ProfileForm(user: u))),
        ('كلمة السر', () => go(const PasswordForm())),
        ('الإشعارات', () => go(const CitizenNotifPrefs())),
        ('إعدادات التنبيهات', () => go(const CitizenAlertSettings())),
        ('المناطق المحفوظة', () => go(const SavedAreas())),
        ('المساعدة', () => go(const CitizenHelp())),
        ('حذف الحساب', () => go(CitizenDeleteAccount(onDone: onLogout))),
      ];
      return [
        Container(
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
          child: Column(children: [
            for (var n = 0; n < rows.length; n++) ...[
              InkWell(onTap: rows[n].$2, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17), child: Row(children: [const Icon(Icons.chevron_left, size: 18, color: Tf.muted), const Spacer(), Text(rows[n].$1, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))]))),
              if (n < rows.length - 1) const Divider(height: 1),
            ],
          ]),
        ),
        const SizedBox(height: 12),
        AgencyGhost('تسجيل خروج', () async {
          final ok = await showModalBottomSheet<bool>(
            context: c,
            backgroundColor: Colors.white,
            shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
            builder: (ctx) => Directionality(textDirection: TextDirection.rtl, child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: const Color(0xFFE2DCD2), borderRadius: BorderRadius.circular(2)))),
                const SizedBox(height: 18),
                const Text('تسجيل الخروج؟', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, fontVariations: [FontVariation('wght', 900)])),
                const SizedBox(height: 8),
                const Text('هتحتاج تدخل تاني.', style: TextStyle(color: Tf.muted, fontSize: 13)),
                const SizedBox(height: 18),
                GradientButton('تأكيد', () => Navigator.pop(ctx, true)),
                const SizedBox(height: 10),
                AgencyGhost('إلغاء', () => Navigator.pop(ctx, false)),
              ]),
            )),
          );
          if (ok == true) await onLogout();
        }),
      ];
    },
  );
}

/// Citizen "الإشعارات" (frame cit_19): four toggles saved on the account.
class CitizenNotifPrefs extends StatefulWidget {
  const CitizenNotifPrefs({super.key});
  @override
  State<CitizenNotifPrefs> createState() => _CitizenNotifPrefsState();
}

class _CitizenNotifPrefsState extends State<CitizenNotifPrefs> {
  static const _items = [('nearby', 'الحرائق القريبة'), ('updates', 'تحديثات بلاغاتي'), ('analysis', 'نتائج التحليل'), ('forecast', 'توقعات الذكاء الاصطناعي')];
  final Map<String, bool> v = {};
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'الإشعارات',
    load: () => Api.call('GET', '/me'),
    content: (c, d, r) {
      final p = (d['user']?['prefs'] as Map?) ?? {};
      return [
        for (final e in _items)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, 3))]),
            child: Row(children: [
              Switch(
                value: v[e.$1] ?? (e.$1 == 'forecast' ? p[e.$1] != false : p[e.$1] != false),
                onChanged: (x) async {
                  setState(() => v[e.$1] = x);
                  try { await Api.call('PUT', '/me/prefs', {'prefs': {e.$1: x}}); } on ApiError catch (err) {
                    if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(err.message)));
                  }
                },
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(e.$2, textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Tf.ink))),
            ]),
          ),
      ];
    },
    bottom: (c, d, r) => [AgencyGhost('تفاصيل التنبيهات', () => openPage(c, const CitizenAlertSettings()))],
  );
}

/// Citizen "المساعدة" (frame cit_19): FAQ, contact, safety guidance.
class CitizenHelp extends StatelessWidget {
  const CitizenHelp({super.key});
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'المساعدة',
    content: (c, d, r) => [
      for (final e in [
        ('الأسئلة الشائعة', () => openPage(c, const CitizenFaq())),
        ('تواصل معنا', () => openPage(c, const CitizenContact())),
        ('إرشادات السلامة', () => openPage(c, const SafetyPage())),
      ])
        Container(
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: e.$2,
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17), child: Row(children: [const Icon(Icons.chevron_left, size: 18, color: Tf.muted), const Spacer(), Text(e.$1, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))])),
          ),
        ),
    ],
  );
}

class CitizenFaq extends StatelessWidget {
  const CitizenFaq({super.key});
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'الأسئلة الشائعة',
    content: (c, d, r) => [
      for (final q in const [
        ('كيف أرسل بلاغًا؟', 'من الرئيسية اختر بلّغ عن حريق، اكتب المنطقة والإحداثيات والوصف ثم راجع البيانات وأكد الإرسال.'),
        ('كيف أتابع البلاغ؟', 'افتح بلاغاتي ثم البلاغ لعرض الحالة وسجل التحديثات. اسحب لتحديث البيانات.'),
        ('إزاي أغيّر كلمة السر؟', 'من حسابي اختر كلمة السر واكتب الحالية ثم الجديدة.'),
      ])
        Container(
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
          child: Theme(data: Theme.of(c).copyWith(dividerColor: Colors.transparent), child: ExpansionTile(
            title: Text(q.$1, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [Text(q.$2, style: const TextStyle(color: Tf.muted, fontSize: 13))],
          )),
        ),
    ],
  );
}

class CitizenContact extends StatelessWidget {
  const CitizenContact({super.key});
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'تواصل معنا',
    content: (c, d, r) => [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
        child: const Column(children: [
          Row(children: [Text('الدعم', style: TextStyle(color: Tf.muted, fontWeight: FontWeight.w700)), Spacer(), SelectableText('ekhalaf978@gmail.com', style: TextStyle(fontWeight: FontWeight.w800))]),
          Divider(height: 24),
          Row(children: [Text('الطوارئ', style: TextStyle(color: Tf.muted, fontWeight: FontWeight.w700)), Spacer(), Text('180', style: TextStyle(fontWeight: FontWeight.w800))]),
        ]),
      ),
    ],
  );
}

/// Delete account (frame cit_20): warning, confirm and cancel. Needs the password.
class CitizenDeleteAccount extends StatefulWidget {
  final Future<void> Function() onDone;
  const CitizenDeleteAccount({super.key, required this.onDone});
  @override
  State<CitizenDeleteAccount> createState() => _CitizenDeleteAccountState();
}

class _CitizenDeleteAccountState extends State<CitizenDeleteAccount> {
  final pw = TextEditingController();
  bool busy = false;
  String? err;
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'حذف الحساب',
    content: (c, d, r) => [
      const SizedBox(height: 24),
      Center(child: Stack(alignment: Alignment.center, children: [
        for (final x in const [(176.0, .08), (144.0, .14)]) Container(width: x.$1, height: x.$1, decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFFF59E0B).withValues(alpha: x.$2))),
        Container(width: 104, height: 104, decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [Color(0xFFFFC95E), Color(0xFFF59E0B)])), child: const Icon(Icons.warning_amber_rounded, color: Colors.white, size: 52)),
      ])),
      const SizedBox(height: 22),
      const Text('هيتم حذف حسابك وبياناتك نهائيًا ومش هتقدر ترجعه. اكتب كلمة السر للتأكيد.', textAlign: TextAlign.center, style: TextStyle(color: Tf.muted, fontSize: 14, fontWeight: FontWeight.w700)),
      const SizedBox(height: 18),
      TextField(controller: pw, obscureText: true, textDirection: TextDirection.ltr, decoration: InputDecoration(hintText: 'كلمة السر', filled: true, fillColor: Colors.white, errorText: err, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none))),
    ],
    bottom: (c, d, r) => [
      Material(
        color: const Color(0xFFFCE0E4),
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: busy ? null : () async {
            setState(() { busy = true; err = null; });
            final nav = Navigator.of(c);
            try {
              await Api.call('POST', '/me/delete', {'current': pw.text});
              nav.popUntil((r) => r.isFirst);
              await widget.onDone();
            } on ApiError catch (e) {
              if (mounted) setState(() { err = e.message; busy = false; });
            }
          },
          child: Container(height: 54, alignment: Alignment.center, decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFE5484D))), child: Text(busy ? '...' : 'تأكيد الحذف', style: const TextStyle(color: Color(0xFFC2304A), fontWeight: FontWeight.w800, fontSize: 16))),
        ),
      ),
      const SizedBox(height: 10),
      AgencyGhost('إلغاء', () => Navigator.of(c).pop()),
    ],
  );
}

/// Citizen analysis (r7c9-r8c8): area analysis requests computed from the real
/// local FIRMS archive (GET /firms/series) plus the trained risk model forecast.
const _arMonths = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];
String _arDate(String iso) {
  final d = DateTime.tryParse(iso);
  return d == null ? iso : '${d.day} ${_arMonths[d.month - 1]}';
}

Widget _anaKv(String k, String v) => Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(children: [Text(k, style: const TextStyle(color: Tf.muted)), const Spacer(), Flexible(child: Text(v, style: const TextStyle(fontWeight: FontWeight.w800), textAlign: TextAlign.end))]));
Widget _ghostBtn(String label, VoidCallback on) => Center(child: TextButton(onPressed: on, child: Text(label, style: const TextStyle(color: Tf.orangeB, fontWeight: FontWeight.w800))));

Widget _pctText(num v, {Color? color}) => Text('${v >= 0 ? '+' : ''}$v%', textDirection: TextDirection.ltr, style: TextStyle(color: color, fontWeight: FontWeight.w800));

Widget _anaPctKv(String k, num? delta) => Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(children: [
  Text(k, style: const TextStyle(color: Tf.muted)),
  const Spacer(),
  delta == null ? const Text('غير متاح', style: TextStyle(fontWeight: FontWeight.w800)) : _pctText(delta, color: delta >= 0 ? Tf.orangeB : const Color(0xFF2FCB8F)),
]));
/// Bar label: the week's real start date (day/month) from the series, so each
/// bar is identifiable; falls back to a week number only if the date is absent.
String _weekLabel(String from, int i) {
  final p = from.split('-');
  if (p.length == 3) {
    final d = int.tryParse(p[2]), m = int.tryParse(p[1]);
    if (d != null && m != null) return '$d/$m';
  }
  return 'أسبوع ${i + 1}';
}

/// Bumped when a new analysis or prediction is saved so open history lists reload.
final ValueNotifier<int> historyTick = ValueNotifier<int>(0);

class _TickListener extends StatefulWidget {
  const _TickListener(this.reload);
  final Future<void> Function() reload;
  @override
  State<_TickListener> createState() => _TickListenerState();
}

class _TickListenerState extends State<_TickListener> {
  void _on() => widget.reload();
  @override
  void initState() {
    super.initState();
    historyTick.addListener(_on);
  }

  @override
  void dispose() {
    historyTick.removeListener(_on);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// /firms/series filters saved on an analysis or forecast record.
String _anaExtra(Map a) => '&radiusKm=${a['radiusKm'] ?? 5}&sources=${a['sources'] ?? 'all'}&years=${a['years'] ?? 5}${a['lat'] == null ? '' : '&lat=${a['lat']}&lon=${a['lon']}'}';
String _anaScope(Map a) {
  final src = a['sources'] == 'modis' ? 'MODIS' : a['sources'] == 'viirs' ? 'VIIRS' : 'MODIS + VIIRS';
  final y = (a['years'] as num?)?.toInt() ?? 5;
  return '$src · آخر $y ${y == 1 ? 'سنة' : 'سنين'} · ${a['lat'] == null ? 'كل المنطقة' : 'نطاق ${a['radiusKm'] ?? 5} كم'} · رصد آخر ${a['days'] ?? 30} يوم';
}

Widget _anaCard(Widget w) => Container(padding: const EdgeInsets.all(14), margin: const EdgeInsets.only(bottom: 10), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8)]), child: w);

class CitizenStats extends StatelessWidget {
  const CitizenStats({super.key});
  @override
  Widget build(BuildContext context) => AgencyScreen(root: true, title: 'التحليل', load: () async {
    Map<String, dynamic> mine = const {};
    try { mine = (await Api.call('GET', '/analysis/mine')).cast<String, dynamic>(); } catch (_) {}
    return {...mine, 'risk': await riskModel()};
  }, content: (c, d, r) {
    final analyses = ((d['analyses'] as List?) ?? []).cast<Map>().where((a) => a['kind'] != 'forecast').toList();
    final risk = (d['risk'] as Map?)?.cast<String, dynamic>();
    final top = risk == null ? <MapEntry<String, Map<String, dynamic>>>[] : topRiskRegions(risk).where((e) => e.value['p30'] != null).take(2).toList();
    return [
      _TickListener(r),
      _anaCard(Column(children: [Text('${analyses.length}', style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w900, color: Tf.orangeB)), const Text('تحليلات سابقة', style: TextStyle(color: Tf.muted))])),
      Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => openPage(c, CitizenRiskForecast(region: top.isEmpty ? 'المعادي' : top.first.key)),
          child: Container(
        decoration: BoxDecoration(
          gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFF2E6), Color(0xFFFFECDD)]),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFF0B99D)),
        ),
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(width: 46, height: 46, decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Tf.orangeA, Tf.orangeB])), child: const Icon(Icons.auto_awesome, color: Colors.white, size: 22)),
            const SizedBox(width: 10),
            const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('توقع الحرائق بالذكاء الاصطناعي', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: Color(0xFF1B1612))), Text('أعرف المناطق الأكثر عرضة للخطر', style: TextStyle(color: Tf.muted, fontSize: 12))])),
          ]),
          const SizedBox(height: 12),
          if (risk == null)
            const Text('توقعات الذكاء الاصطناعي غير متاحة حاليًا.', style: TextStyle(color: Tf.muted))
          else if (top.isEmpty)
            const Text('لا نشاط مسجل تاريخيًا.', style: TextStyle(color: Tf.muted))
          else
            Wrap(spacing: 10, runSpacing: 8, children: [for (final (i, e) in top.indexed) Container(decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7), child: Row(mainAxisSize: MainAxisSize.min, children: [Container(width: 9, height: 9, decoration: const BoxDecoration(color: Color(0xFFEF4444), shape: BoxShape.circle)), const SizedBox(width: 6), Text('${e.key} #${i + 1}', style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF1B1612)))]))]),
          const SizedBox(height: 6),
        ]),
          ),
        ),
      ),
      for (final a in analyses.take(5))
        EdgeCard('${shown(a['region'])} · آخر ${a['days'] ?? 30} يوم', subtitle: a['status'] == 'done' ? 'اكتمل' : 'قيد المعالجة', chip: a['status'] == 'done' ? 'جاهز' : 'جاري', chipColor: a['status'] == 'done' ? const Color(0xFFDDF5E8) : const Color(0xFFFEF1DB), edge: a['status'] == 'done' ? const Color(0xFF22C55E) : const Color(0xFFF59E0B), onTap: () => openPage(c, CitizenAnalysisResult(region: '${a['region']}', days: (a['days'] as num?)?.toInt() ?? 30, extra: _anaExtra(a), scope: _anaScope(a)))),
      if (analyses.isEmpty) emptyState('لا توجد تحليلات بعد — اطلب أول تحليل لمنطقتك.'),
      primary('طلب تحليل جديد', () => openPage(c, const CitizenAnalysisWizard())),
    ];
  });
}

class CitizenAnalysisWizard extends StatefulWidget {
  const CitizenAnalysisWizard({super.key, this.kind = 'analysis'});
  /// 'analysis' = observed past fires (result: the analysis screen). 'forecast' = AI prediction (result: the risk results screen).
  final String kind;
  @override
  State<CitizenAnalysisWizard> createState() => _CitizenAnalysisWizardState();
}

class _CitizenAnalysisWizardState extends State<CitizenAnalysisWizard> {
  int step = 0, days = 30, years = 5, radiusKm = 5;
  String? region, gov;
  String sources = 'all';
  bool busy = false;
  String err = '';
  static const titles = ['المنطقة', 'مكان بعينه', 'المدة والبيانات', 'مراجعة الطلب'];
  static const _fTitles = ['المنطقة', 'موقع التوقع', 'بيانات التوقع', 'مراجعة التوقع'];
  bool get _f => widget.kind == 'forecast';
  static const _radii = [1, 5, 10, 25];
  static const _years = [1, 3, 5];
  static const _srcs = ['all', 'modis', 'viirs'];
  Future<void> _submit(double? la, double? lo) async {
    if (region == null) return;
    await Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) => CitizenAnalyzing(kind: widget.kind, region: region!, days: days, lat: la, lon: lo, radiusKm: radiusKm, sources: sources, years: years)));
  }

  Widget _pick(String? value, List<String> items, Map<String, String> labels, ValueChanged<String?> onChanged) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
    child: DropdownButtonHideUnderline(child: DropdownButton<String>(isExpanded: true, value: value, items: [for (final g in items) DropdownMenuItem(value: g, child: Text(labels[g] ?? g))], onChanged: onChanged)),
  );
  @override
  Widget build(BuildContext context) => AgencyScreen(title: _f ? 'توقع جديد' : 'تحليل جديد', load: () async => (await Api.call('GET', '/firms/series')).cast<String, dynamic>(), content: (c, d, r) {
    final bounds = ((d['bounds'] as Map?) ?? {}).cast<String, dynamic>();
    final groups = ((d['groups'] as Map?) ?? {}).map((k, v) => MapEntry('$k', (v as List).cast<String>()));
    final govs = groups.keys.toList();
    gov ??= govs.contains('القاهرة') ? 'القاهرة' : (govs.isEmpty ? null : govs.first);
    final districts = gov == null ? <String>[] : (groups[gov] ?? const <String>[]);
    final regionItems = gov == null ? <String>[] : <String>[gov!, ...districts];
    if (region == null || !regionItems.contains(region)) region = gov == 'القاهرة' && districts.contains('المعادي') ? 'المعادي' : gov;
    final b = region == null ? null : (bounds[region] as List?)?.cast<num>();
    final polygon = b == null ? null : <List<double>>[[b[0] + 0.0, b[2] + 0.0], [b[0] + 0.0, b[3] + 0.0], [b[1] + 0.0, b[3] + 0.0], [b[1] + 0.0, b[2] + 0.0]];
    final center = b == null ? null : ((b[0] + b[1]) / 2, (b[2] + b[3]) / 2);
    final start = DateTime.now().subtract(Duration(days: days));
    Widget seg(int i) => Expanded(child: Container(height: 4, margin: const EdgeInsets.symmetric(horizontal: 2), decoration: BoxDecoration(color: i <= step ? Tf.orangeB : const Color(0xFFE4DCD2), borderRadius: BorderRadius.circular(2))));
    final srcLabel = sources == 'modis' ? 'MODIS' : sources == 'viirs' ? 'VIIRS' : 'MODIS + VIIRS';
    return [
      Row(children: [for (var i = 0; i < 4; i++) seg(i)]),
      const SizedBox(height: 6),
      Text((_f ? _fTitles : titles)[step], style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      if (step == 0) ...[
        const Text('المحافظة', style: TextStyle(color: Tf.muted)),
        const SizedBox(height: 6),
        _pick(gov, govs, const {}, (v) => setState(() { gov = v; region = null; })),
        const SizedBox(height: 10),
        const Text('المنطقة', style: TextStyle(color: Tf.muted)),
        const SizedBox(height: 6),
        _pick(region, regionItems, {if (gov != null) gov!: 'كل مناطق $gov'}, (v) => setState(() => region = v)),
        const SizedBox(height: 10),
        if (polygon != null) SizedBox(height: 190, child: ClipRRect(borderRadius: BorderRadius.circular(18), child: RealMapTiles(lat: center?.$1, lon: center?.$2, polygon: polygon, zoom: 11))),
      ],
      if (step == 1) ...[
        if (center != null) SizedBox(height: 200, child: ClipRRect(borderRadius: BorderRadius.circular(18), child: RealMapTiles(lat: center.$1, lon: center.$2, polygon: polygon, zoom: 12))),
        const SizedBox(height: 8),
        Text('مركز ${shown(region)}${center == null ? '' : ' · ${center.$1.toStringAsFixed(2)} شمال، ${center.$2.toStringAsFixed(2)} شرق'}', textAlign: TextAlign.right, style: const TextStyle(color: Tf.muted, fontSize: 12.5, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        Text(_f ? 'نطاق التوقع' : 'نطاق التحليل', textAlign: TextAlign.right, style: TextStyle(color: Tf.muted, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        agencyChips([for (final k in _radii) '$k كم'], _radii.indexOf(radiusKm), (i) => setState(() => radiusKm = _radii[i])),
        const SizedBox(height: 8),
        Text(_f ? 'التوقع للمنطقة، والرصد اللي بيظهر جنبه بيتحسب جوه دايرة $radiusKm كم حوالين النقطة دي.' : 'بيتحسب بس النقاط الحرارية جوه دايرة $radiusKm كم حوالين النقطة دي.', textAlign: TextAlign.right, style: const TextStyle(color: Tf.muted, fontSize: 12)),
      ],
      if (step == 2) ...[
        Text(_f ? 'فترة الرصد السابق' : 'فترة البيانات', textAlign: TextAlign.right, style: TextStyle(color: Tf.muted, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        agencyChips(const ['7 أيام', '14 يوم', '30 يوم'], const [7, 14, 30].indexOf(days), (i) => setState(() => days = const [7, 14, 30][i])),
        const SizedBox(height: 6),
        Text(_f ? 'التوقع نفسه لـ 30 يوم قدام؛ الاختيار ده بيحدد فترة الرصد السابق اللي بتظهر جنبه.' : 'الاختيار ده بيحدد الفترة اللي بنحلل فيها الحرائق المرصودة.', textAlign: TextAlign.right, style: const TextStyle(color: Tf.muted, fontSize: 12)),
        const SizedBox(height: 12),
        Text(_f ? 'سنين البيانات التاريخية' : 'سنين البيانات', textAlign: TextAlign.right, style: TextStyle(color: Tf.muted, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        agencyChips(const ['سنة', '3 سنوات', '5 سنوات'], _years.indexOf(years), (i) => setState(() => years = _years[i])),
        const SizedBox(height: 12),
        const Text('المصادر', textAlign: TextAlign.right, style: TextStyle(color: Tf.muted, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        agencyChips(const ['MODIS + VIIRS', 'MODIS', 'VIIRS'], _srcs.indexOf(sources), (i) => setState(() => sources = _srcs[i])),
      ],
      if (step == 3) ...[
        _anaCard(Column(children: [
          _anaKv('المنطقة', shown(region)),
          _anaKv('النطاق', '$radiusKm كم حوالين مركز المنطقة'),
          _anaKv(_f ? 'الرصد السابق' : 'الفترة', 'آخر $days يوم (${_arDate(start.toIso8601String().substring(0, 10))} - ${_arDate(DateTime.now().toIso8601String().substring(0, 10))})'),
          _anaKv('البيانات', '$srcLabel · آخر $years ${years == 1 ? 'سنة' : 'سنين'}'),
          _anaKv(_f ? 'التوقع' : 'الوقت', _f ? 'الـ 30 يوم الجاية' : 'فوري'),
        ])),
      ],
      if (err.isNotEmpty) Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: const Color(0xFFFCE0E4), borderRadius: BorderRadius.circular(10)), child: Text(err)),
      primary(busy ? 'جارٍ الإرسال…' : (step < 3 ? 'التالي' : (_f ? 'احسب التوقع' : 'إرسال الطلب')), busy ? null : () {
        if (step < 3) { setState(() => step++); } else { _submit(center?.$1, center?.$2); }
      }),
      _ghostBtn(step == 3 ? 'تعديل' : 'رجوع', step == 0 ? () => Navigator.of(context).pop() : () => setState(() => step--)),
    ];
  });
}

class CitizenAnalysisResult extends StatefulWidget {
  final String region;
  final int days, view;
  /// Extra /firms/series filters (radius, sources, years, pin) so this screen counts exactly what the results screen counted.
  final String extra;
  /// What those filters were, shown under the count.
  final String? scope;
  /// The area's risk index (0-100) from the model, for the empty state.
  final int? riskIndex;
  const CitizenAnalysisResult({super.key, required this.region, this.days = 30, this.view = 0, this.extra = '', this.scope, this.riskIndex});
  @override
  State<CitizenAnalysisResult> createState() => _CitizenAnalysisResultState();
}

class _CitizenAnalysisResultState extends State<CitizenAnalysisResult> {
  int grain = 0;
  bool _emptyView = false;
  @override
  Widget build(BuildContext context) {
    const titles = ['نتائج التحليل', 'أعداد الحرائق', 'التغير عبر الزمن'];
    return AgencyScreen(bottom: widget.view == 0 && widget.days > 0 && _emptyView ? (c, _, r) => [primary('تحليل جديد', () => Navigator.of(c).pop())] : widget.view == 2 ? (c, _, r) => [primary('الأنماط التاريخية', () => openPage(c, CitizenPatterns(region: widget.region, days: widget.days, extra: widget.extra)))] : null, title: widget.view == 0 ? (_emptyView ? 'نتائج التحليل' : '${widget.region} · ${widget.days} يوم') : titles[widget.view], load: () async => (await Api.call('GET', '/firms/series?region=${Uri.encodeComponent(widget.region)}&days=${widget.days}${widget.extra}')).cast<String, dynamic>(), content: (c, d, r) {
      final total = (d['total'] as num?)?.toInt() ?? 0;
      final daily = ((d['daily'] as List?) ?? []).cast<Map>();
      final weekly = [for (final w in ((d['weekly'] as List?) ?? [])) w is Map ? ((w['count'] as num?) ?? 0) : (w as num? ?? 0)];
      final weeklyFrom = [for (final w in ((d['weekly'] as List?) ?? [])) w is Map ? '${w['from'] ?? ''}' : ''];
      final peak = (d['peakDay'] as Map?)?.cast<String, dynamic>();
      final avg = (d['avgPerDay'] as num?)?.toDouble() ?? 0;
      final tm = (d['thisMonth'] as Map?)?.cast<String, dynamic>();
      final lm = (d['lastMonth'] as Map?)?.cast<String, dynamic>();
      if (total == 0 && widget.view == 0) {
        if (!_emptyView) WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) setState(() => _emptyView = true); });
        return [
          const SizedBox(height: 40),
          _cGlowCheck(),
          const SizedBox(height: 22),
          const Text('مفيش حرائق مرصودة', textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, fontVariations: [FontVariation('wght', 900)], color: Tf.ink)),
          const SizedBox(height: 10),
          Text('مفيش رصد فعلي في ${widget.region} خلال آخر ${widget.days} يوم', textAlign: TextAlign.center, style: const TextStyle(color: Tf.muted, fontSize: 14)),
          if (widget.scope != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(widget.scope!, textAlign: TextAlign.center, style: const TextStyle(color: Tf.muted, fontSize: 11))),
          if (widget.riskIndex != null) ...[
            const SizedBox(height: 14),
            Text('مؤشر الخطر ${widget.riskIndex}/100', textAlign: TextAlign.center, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: _CitizenAiRegionsState.bandColor(widget.riskIndex!))),
            const SizedBox(height: 4),
            const Text('المؤشر توقع للـ 30 يوم الجاية من نموذج الخطر، ومش بيعتمد على الرصد الأخير', textAlign: TextAlign.center, style: TextStyle(color: Tf.muted, fontSize: 12)),
          ],
        ];
      }
      return [
        if (widget.view == 0) ...[
          _anaCard(Column(children: [
            Text('$total', style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w900, color: Tf.orangeB)),
            const Text('حريق مرصود', style: TextStyle(color: Tf.muted)),
            if (widget.scope != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(widget.scope!, textAlign: TextAlign.center, style: const TextStyle(color: Tf.muted, fontSize: 11))),
            if (tm?['deltaPct'] != null) Text('(${((tm!['deltaPct'] as num) >= 0 ? '+' : '')}${tm['deltaPct']}%)', textDirection: TextDirection.ltr, style: TextStyle(color: (tm['deltaPct'] as num) >= 0 ? Tf.orangeB : const Color(0xFF3DBB8A), fontWeight: FontWeight.w800)),
          ])),
          _anaCard(MiniLineChart([for (final x in daily) (x['count'] as num)])),
          _anaCard(Column(children: [
            _anaKv('أعلى يوم', peak == null ? 'غير متاح' : '${_arDate('${peak['date']}')} (${peak['count']} حريق)'),
            _anaKv('المتوسط', '${avg.toStringAsFixed(1)}/يوم'),
          ])),
          primary('الرسوم والمقارنة', () => openPage(c, CitizenAnalysisResult(region: widget.region, days: widget.days, view: 1, extra: widget.extra, scope: widget.scope, riskIndex: widget.riskIndex))),
          Padding(padding: const EdgeInsets.only(top: 2), child: Container(decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8)]), child: Material(color: Colors.transparent, child: InkWell(borderRadius: BorderRadius.circular(16), onTap: () => _showShareSheet(c, widget.region, widget.days), child: const Padding(padding: EdgeInsets.symmetric(vertical: 14), child: Text('مشاركة', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w800, color: Tf.ink))))))),
        ],
        if (widget.view == 1) ...[
          agencyChips(['أسبوعي', 'يومي'], grain, (i) => setState(() => grain = i)),
          const SizedBox(height: 8),
          _anaCard(grain == 0 ? MiniBarChart([for (var i = 0; i < weekly.length; i++) (_weekLabel(i < weeklyFrom.length ? weeklyFrom[i] : '', i), weekly[i])]) : MiniLineChart([for (final x in daily) (x['count'] as num)])),
          primary('التغير عبر الزمن', () => openPage(c, CitizenAnalysisResult(region: widget.region, days: widget.days, view: 2, extra: widget.extra, scope: widget.scope, riskIndex: widget.riskIndex))),
        ],
        if (widget.view == 2) ...[
          _anaCard(MiniLineChart([for (final x in daily) (x['count'] as num)])),
          _anaCard(Column(children: [_anaPctKv('الشهر الماضي', lm?['deltaPct'] as num?), const Divider(height: 1, color: Color(0xFFF0EAE0)), _anaPctKv('هذا الشهر', tm?['deltaPct'] as num?)])),
        ],
      ];
    });
  }
}

/// Share sheet (design r9c2): export a real rendered report page / copy its link.
void _showShareSheet(BuildContext context, String region, int days) {
  Future<String> createShare() async {
    final r = (await Api.call('POST', '/analysis/share', {'region': region, 'days': days})).cast<String, dynamic>();
    return '${Api.base}${r['url']}';
  }
  showModalBottomSheet(context: context, backgroundColor: Colors.white, shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))), builder: (s) => Padding(
    padding: const EdgeInsets.fromLTRB(22, 14, 22, 26),
    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Center(child: Container(width: 44, height: 4, decoration: BoxDecoration(color: const Color(0xFFE4DCD2), borderRadius: BorderRadius.circular(2)))),
      const SizedBox(height: 14),
      const Text('مشاركة التقرير', textAlign: TextAlign.right, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
      const Text('اختار الطريقة', textAlign: TextAlign.right, style: TextStyle(color: Tf.muted)),
      const SizedBox(height: 16),
      primary('تصدير PDF', () async {
        try { opener.openUrl(await createShare()); } catch (_) {}
      }),
      const SizedBox(height: 8),
      _ghostBtn('نسخ الرابط', () async {
        try {
          await Clipboard.setData(ClipboardData(text: await createShare()));
          if (s.mounted) {
            Navigator.of(s).pop();
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('الرابط اتنسخ')));
          }
        } catch (_) {}
      }),
    ]),
  ));
}

/// Analyzing interstitial (design r8c3): real steps while the request runs,
/// then the dark green "report ready" screen (r8c5). No prototype shortcuts.
class CitizenAnalyzing extends StatefulWidget {
  final String kind;
  final String region;
  final int days;
  final double? lat, lon;
  final int radiusKm;
  final String sources;
  final int years;
  const CitizenAnalyzing({super.key, this.kind = 'analysis', required this.region, required this.days, this.lat, this.lon, this.radiusKm = 5, this.sources = 'all', this.years = 5});
  @override
  State<CitizenAnalyzing> createState() => _CitizenAnalyzingState();
}

class _CitizenAnalyzingState extends State<CitizenAnalyzing> {
  int step = 0;
  String err = '';
  static const _steps = ['جلب بيانات الأقمار', 'تحليل النموذج', 'إعداد التقرير'];
  static const _fSteps = ['جلب بيانات الأقمار', 'تحليل الرصد السابق', 'حساب توقع الـ 30 يوم'];
  List<String> get _stepList => widget.kind == 'forecast' ? _fSteps : _steps;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    try {
      await Api.call('POST', '/analysis', {'region': widget.region, 'days': widget.days, 'lat': widget.lat, 'lon': widget.lon, 'radiusKm': widget.radiusKm, 'sources': widget.sources, 'years': widget.years, 'kind': widget.kind});
      historyTick.value++;
      if (!mounted) return;
      setState(() => step = 1);
      final ser = await Api.call('GET', '/firms/series?region=${Uri.encodeComponent(widget.region)}&days=${widget.days}&radiusKm=${widget.radiusKm}&sources=${widget.sources}&years=${widget.years}${widget.lat == null ? '' : '&lat=${widget.lat}&lon=${widget.lon}'}');
      if (!mounted) return;
      setState(() => step = 2);
      await Future<void>.delayed(const Duration(milliseconds: 600));
      if (!mounted) return;
      // The prediction the citizen asked for: the model's risk index per area,
      // filtered and ranked (design r9c10). The historical counts stay reachable
      // from "توقعاتي السابقة".
      if (widget.kind != 'forecast') {
        final rec = {'sources': widget.sources, 'years': widget.years, 'lat': widget.lat, 'lon': widget.lon, 'radiusKm': widget.radiusKm, 'days': widget.days};
        await Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => CitizenAnalysisResult(
          region: widget.region, days: widget.days,
          extra: '&radiusKm=${widget.radiusKm}&sources=${widget.sources}&years=${widget.years}${widget.lat == null ? '' : '&lat=${widget.lat}&lon=${widget.lon}'}',
          scope: _anaScope(rec),
        )));
        return;
      }
      final src = widget.sources == 'modis' ? 'MODIS' : widget.sources == 'viirs' ? 'VIIRS' : 'MODIS + VIIRS';
      await Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => CitizenAiRegions(
        region: widget.region,
        days: widget.days,
        extra: '&radiusKm=${widget.radiusKm}&sources=${widget.sources}&years=${widget.years}${widget.lat == null ? '' : '&lat=${widget.lat}&lon=${widget.lon}'}',
        series: ser,
        summary: '$src · آخر ${widget.years} ${widget.years == 1 ? 'سنة' : 'سنين'} · ${widget.lat == null ? 'كل المنطقة' : 'نطاق ${widget.radiusKm} كم'} · رصد آخر ${widget.days} يوم',
      )));
    } catch (e) {
      if (mounted) setState(() => err = '$e');
    }
  }

  Widget _dot(int i) {
    if (err.isEmpty && i == step) {
      return Container(width: 18, height: 18, decoration: BoxDecoration(color: Tf.orangeB, shape: BoxShape.circle, boxShadow: [BoxShadow(color: Tf.orangeB.withValues(alpha: .45), blurRadius: 12)]));
    }
    if (i < step) {
      return Container(width: 18, height: 18, decoration: const BoxDecoration(color: Color(0xFF22C55E), shape: BoxShape.circle), child: const Icon(Icons.check, color: Colors.white, size: 12));
    }
    return Container(width: 14, height: 14, decoration: const BoxDecoration(color: Color(0xFFDDD5CA), shape: BoxShape.circle));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Tf.cream,
    body: SafeArea(child: Padding(
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Flexible(child: Text(widget.kind == 'forecast' ? 'جاري حساب التوقع' : 'جاري التحليل', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900))),
          const Spacer(),
          Material(color: Colors.white, shape: const CircleBorder(), child: InkWell(customBorder: const CircleBorder(), onTap: () => Navigator.of(context).pop(), child: const SizedBox(width: 38, height: 38, child: Icon(Icons.chevron_right, size: 20, color: Tf.ink, semanticLabel: 'رجوع')))),
        ]),
        const SizedBox(height: 18),
        _anaCard(Column(children: [
          for (var i = 0; i < _stepList.length; i++)
            Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Row(children: [
              _dot(i),
              const Spacer(),
              Text(_stepList[i], style: TextStyle(fontWeight: i == step && err.isEmpty ? FontWeight.w800 : FontWeight.w400, color: i <= step && err.isEmpty ? Tf.ink : Tf.muted)),
            ])),
        ])),
        if (err.isNotEmpty) ...[
          Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: const Color(0xFFFCE0E4), borderRadius: BorderRadius.circular(10)), child: Text(err)),
          primary('حاول تاني', () { setState(() { err = ''; step = 0; }); _run(); }),
          _ghostBtn('رجوع', () => Navigator.of(context).pop()),
        ],
      ]),
    )),
  );
}

/// Historical patterns (design r8c9): real day-of-week x daypart heatmap from
/// the FIRMS archive for the selected region and period.
class CitizenPatterns extends StatelessWidget {
  final String region;
  final int days;
  final String extra;
  const CitizenPatterns({super.key, required this.region, required this.days, this.extra = ''});
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'الأنماط التاريخية',
    load: () async => (await Api.call('GET', '/firms/series?region=${Uri.encodeComponent(region)}&days=$days$extra')).cast<String, dynamic>(),
    content: (c, d, r) {
      final total = (d['total'] as num?)?.toInt() ?? 0;
      final pat = [for (final row in ((d['pattern'] as List?) ?? [])) [for (final x in (row as List)) (x as num).toInt()]];
      if (total == 0 || pat.length != 7) {
        return [
          emptyState('مفيش بيانات كفاية للفترة دي في $region.'),
          primary('رجوع', () => Navigator.of(c).pop()),
        ];
      }
      final mx = pat.fold<int>(0, (a, row) => row.fold(a, (x, y) => y > x ? y : x));
      // Columns are weekdays Monday..Sunday (the backend's pattern order), rows are
      // day parts. Labels and a legend make the grid readable at a glance.
      const dows = ['اثنين', 'ثلاثاء', 'أربعاء', 'خميس', 'جمعة', 'سبت', 'أحد'];
      const parts = ['الفجر', 'الصبح', 'الظهر', 'العصر', 'الليل'];
      return [
        _anaCard(Padding(padding: const EdgeInsets.all(4), child: Column(children: [
          for (var b = 0; b < 5; b++)
            Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Row(children: [
              SizedBox(width: 38, child: Text(parts[b], style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Tf.muted))),
              for (var dow = 0; dow < 7; dow++)
                Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: AspectRatio(aspectRatio: 1, child: Container(decoration: BoxDecoration(
                  color: Tf.orangeB.withValues(alpha: mx == 0 || pat[dow][b] == 0 ? 0.10 : 0.18 + 0.82 * math.sqrt(pat[dow][b] / mx)),
                  borderRadius: BorderRadius.circular(8),
                ))))),
            ])),
          Padding(padding: const EdgeInsets.only(top: 5), child: Row(children: [
            const SizedBox(width: 38),
            for (var dow = 0; dow < 7; dow++)
              Expanded(child: Text(dows[dow], textAlign: TextAlign.center, style: const TextStyle(fontSize: 9, color: Tf.muted))),
          ])),
          const SizedBox(height: 10),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Text('أقل نشاط', style: TextStyle(fontSize: 10, color: Tf.muted)),
            for (final a in const [0.10, 0.30, 0.50, 0.72, 1.0])
              Container(width: 15, height: 15, margin: const EdgeInsets.symmetric(horizontal: 2.5), decoration: BoxDecoration(color: Tf.orangeB.withValues(alpha: a), borderRadius: BorderRadius.circular(4))),
            const Text('أكثر نشاط', style: TextStyle(fontSize: 10, color: Tf.muted)),
          ]),
        ]))),
        primary('أهم النتائج', () => openPage(c, CitizenKeyResults(region: region, days: days, extra: extra))),
      ];
    },
  );
}

/// Key results (design r8c10): real findings derived from the same data.
class CitizenKeyResults extends StatelessWidget {
  final String region;
  final int days;
  final String extra;
  const CitizenKeyResults({super.key, required this.region, required this.days, this.extra = ''});
  static const _parts = ['الفجر', 'الصبح', 'الظهر', 'العصر', 'الليل'];
  @override
  Widget build(BuildContext context) => AgencyScreen(
    bottom: (c, d, r) => [primary('توقعات الخطر', () => openPage(c, CitizenRiskForecast(region: region)))],
    title: 'أهم النتائج',
    load: () async => (await Api.call('GET', '/firms/series?region=${Uri.encodeComponent(region)}&days=$days$extra')).cast<String, dynamic>(),
    content: (c, d, r) {
      final total = (d['total'] as num?)?.toInt() ?? 0;
      final peak = (d['peakDay'] as Map?)?.cast<String, dynamic>();
      final pat = [for (final row in ((d['pattern'] as List?) ?? [])) [for (final x in (row as List)) (x as num).toInt()]];
      final items = <Widget>[];
      if (peak != null && ((peak['count'] as num?) ?? 0) > 0) {
        items.add(EdgeCard('ذروة ${_arDate('${peak['date']}')}', subtitle: '${peak['count']} حريق', chip: 'مؤكد', chipColor: const Color(0xFFDDF5E8), edge: const Color(0xFF22C55E)));
      }
      if (total > 0 && pat.length == 7) {
        final sums = [for (var b = 0; b < 5; b++) pat.fold<int>(0, (a, row) => a + row[b])];
        var bi = 0;
        for (var b = 1; b < 5; b++) { if (sums[b] > sums[bi]) bi = b; }
        if (sums[bi] > 0) {
          items.add(EdgeCard('تركّز في فترة ${_parts[bi]}', subtitle: '${(sums[bi] * 100 / total).round()}% من الحرائق', chip: 'نمط', chipColor: const Color(0xFFFEF1DB), edge: const Color(0xFFF59E0B)));
        }
      }
      if (items.isEmpty) {
        return [
          emptyState('مفيش نتائج للفترة دي في $region.'),
          primary('رجوع', () => Navigator.of(c).pop()),
        ];
      }
      return items;
    },
  );
}


Widget _cGlowCheck() => Center(
  child: Stack(alignment: Alignment.center, children: [
    for (final r in const [(176.0, .08), (144.0, .14)]) Container(width: r.$1, height: r.$1, decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFF2FBF86).withValues(alpha: r.$2))),
    Container(
      width: 104,
      height: 104,
      decoration: BoxDecoration(shape: BoxShape.circle, gradient: const LinearGradient(colors: [Color(0xFF2FBF86), Color(0xFF1F8A63)], begin: Alignment.topRight, end: Alignment.bottomLeft), boxShadow: [BoxShadow(color: const Color(0xFF2FBF86).withValues(alpha: .4), blurRadius: 36, spreadRadius: 2)]),
      child: const Icon(Icons.check_rounded, color: Colors.white, size: 52),
    ),
  ]),
);

const _riskRed = Color(0xFFE8453C);

/// Risk forecast (design r9c1): the region outline on a real map, the model's
/// level and its 30-day probability. Numbers come from the trained FIRMS model.
class CitizenRiskForecast extends StatelessWidget {
  final String region;
  const CitizenRiskForecast({super.key, required this.region});
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'توقعات الخطر',
    load: () async {
      final risk = (await Api.call('GET', '/risk/egypt')).cast<String, dynamic>();
      final ser = (await Api.call('GET', '/firms/series')).cast<String, dynamic>();
      return {'risk': risk, 'bounds': ser['bounds']};
    },
    bottom: (c, d, r) => [
      primary('تفعيل تنبيهات المنطقة', () => openPage(c, const CitizenAlertSettings())),
      AgencyGhost('توقع تفصيلي بالذكاء الاصطناعي', () => openPage(c, const CitizenAiMap())),
    ],
    content: (c, d, r) {
      final reg = (((d['risk'] as Map)['regions'] as Map?)?[region] as Map?) ?? {};
      final p = reg['p30'] as num?;
      final level = '${reg['level'] ?? ''}';
      final b = ((d['bounds'] as Map?)?[region] as List?)?.map((e) => (e as num).toDouble()).toList();
      final filled = p == null ? 0 : level == 'مرتفع' ? 3 : level == 'متوسط' ? 2 : 1;
      final label = p == null ? 'التوقع غير متاح' : level == 'مرتفع' ? 'خطورة متوقعة عالية' : level == 'متوسط' ? 'خطورة متوقعة متوسطة' : 'خطورة متوقعة منخفضة';
      return [
        ClipRRect(borderRadius: BorderRadius.circular(20), child: SizedBox(height: 190, child: RealMapTiles(
          polygon: b == null ? null : [[b[0], b[2]], [b[0], b[3]], [b[1], b[3]], [b[1], b[2]]],
          lat: b == null ? 30.0444 : (b[0] + b[1]) / 2, lon: b == null ? 31.2357 : (b[2] + b[3]) / 2, severity: 'high',
        ))),
        const SizedBox(height: 12),
        Text(label, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, fontVariations: [FontVariation('wght', 900)], color: _riskRed)),
        const SizedBox(height: 10),
        Row(children: [
          for (var i = 0; i < 5; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(child: Container(height: 10.5, decoration: BoxDecoration(
              gradient: i < filled ? const LinearGradient(colors: [Color(0xFFF59A00), Color(0xFFF0543A)]) : null,
              color: i < filled ? null : const Color(0xFFE4DCD2),
              borderRadius: BorderRadius.circular(4),
            ))),
          ],
        ]),
        const SizedBox(height: 14),
        Text(p == null ? 'مفيش بيانات كافية في أرشيف FIRMS لحساب الاحتمال في $region.' : 'المرتبة #${riskRank((d['risk'] as Map).cast<String, dynamic>(), region)} بين المناطق في تقدير النشاط خلال 30 يوم (ترتيب نسبي).', style: const TextStyle(color: Tf.muted, fontSize: 15, fontWeight: FontWeight.w700)),
      ];
    },
  );
}

/// Forecast map (design r9c4): one glowing hotspot per region that has a real
/// 30-day probability. Regions without enough archive data are left off.
class CitizenAiMap extends StatelessWidget {
  const CitizenAiMap({super.key});
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: '',
    lead: Align(alignment: AlignmentDirectional.centerStart, child: Material(color: Colors.white, borderRadius: BorderRadius.circular(18), child: InkWell(borderRadius: BorderRadius.circular(18), onTap: () => Navigator.of(context).pop(), child: const Padding(padding: EdgeInsets.symmetric(horizontal: 22, vertical: 14), child: Text('رجوع ›', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, fontVariations: [FontVariation('wght', 900)], color: Tf.ink)))))),
    load: () async {
      final risk = (await Api.call('GET', '/risk/egypt')).cast<String, dynamic>();
      final ser = (await Api.call('GET', '/firms/series')).cast<String, dynamic>();
      return {'risk': risk, 'bounds': ser['bounds']};
    },
    bottom: (c, d, r) => [
      primary('توقع جديد', () => openPage(c, const CitizenAnalysisWizard(kind: 'forecast'))),
      AgencyGhost('توقعاتي السابقة', () => openPage(c, const CitizenPrevious())),
      AgencyGhost('كيف بيشتغل التوقع؟', () => openPage(c, const CitizenAiHow())),
    ],
    content: (c, d, r) {
      final regs = ((d['risk'] as Map)['regions'] as Map).cast<String, dynamic>();
      final bounds = (d['bounds'] as Map).cast<String, dynamic>();
      final blobs = <MapBlob>[];
      final riskView = <String, dynamic>{'regions': regs};
      regs.forEach((name, v) {
        final p = (v as Map)['p30'] as num?;
        final b = (bounds[name] as List?)?.map((e) => (e as num).toDouble()).toList();
        if (p == null || b == null || name == 'القاهرة الكبرى') return;
        // Framed on Greater Cairo like the design: only districts inside this view.
        final cla = (b[0] + b[1]) / 2, clo = (b[2] + b[3]) / 2;
        if (cla < 29.78 || cla > 30.2 || clo < 31.05 || clo > 31.6) return;
        final col = p >= .6 ? const Color(0xFFE5483C) : p >= .3 ? const Color(0xFFF2A81D) : const Color(0xFF3B9EFF);
        blobs.add(MapBlob((b[0] + b[1]) / 2, (b[2] + b[3]) / 2, col, '#${riskRank(riskView, name)}\n$name'));
      });
      return [
        ClipRRect(borderRadius: BorderRadius.circular(20), child: SizedBox(height: 260, child: Stack(children: [
          Positioned.fill(child: RealMapTiles(lat: 29.97, lon: 31.3, zoom: 10, blobs: blobs)),
          Positioned.fill(child: Material(color: Colors.transparent, child: InkWell(onTap: () => openPage(c, const CitizenAiRegions())))),
          Positioned(top: 10, right: 10, child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: const Color(0xCC110F0E), borderRadius: BorderRadius.circular(12)), child: const Text('توقع 30 يوم · ترتيب نسبي', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800)))),
          Positioned(bottom: 8, right: 8, child: Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: const Color(0xCC110F0E), borderRadius: BorderRadius.circular(12)), child: Row(mainAxisSize: MainAxisSize.min, textDirection: TextDirection.rtl, children: [
            for (final e in const [('مرتفع', Color(0xFFE5483C)), ('متوسط', Color(0xFFF2A81D)), ('منخفض', Color(0xFF3B9EFF))]) ...[
              Text(e.$1, style: const TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.w800)),
              const SizedBox(width: 3),
              Container(width: 7, height: 7, decoration: BoxDecoration(color: e.$2, shape: BoxShape.circle)),
              const SizedBox(width: 7),
            ],
          ]))),
        ]))),
        const SizedBox(height: 16),
        const Text('توقع الحرائق بالذكاء الاصطناعي', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, fontVariations: [FontVariation('wght', 900)], color: Tf.ink)),
        const SizedBox(height: 8),
      ];
    },
  );
}

/// How the forecast works (design r9c4 third button). Plain description of the
/// real pipeline: FIRMS VIIRS/MODIS history in, 30-day probability per area out.
class CitizenAiHow extends StatelessWidget {
  const CitizenAiHow({super.key});
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'كيف بيشتغل التوقع؟',
    content: (c, d, r) => const [
      Text('المصدر', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Tf.muted)),
      SizedBox(height: 6),
      Text('بيانات VIIRS وMODIS من FIRMS: نقاط الحرارة المسجلة في المنطقة على مدار السنين.', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Tf.ink, height: 1.6)),
      SizedBox(height: 16),
      Text('المدة', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Tf.muted)),
      SizedBox(height: 6),
      Text('التوقع لـ 30 يوم قدام، مقارنة بأرشيف الحرائق نفسه في نفس المنطقة.', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Tf.ink, height: 1.6)),
      SizedBox(height: 16),
      Text('النتيجة', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Tf.muted)),
      SizedBox(height: 6),
      Text('نسبة احتمالية لكل منطقة، والمناطق الأعلى عرضة للخطر بتظهر الأول على الخريطة.', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Tf.ink, height: 1.6)),
    ],
  );
}


/// Per-region AI forecast results (design r9c10): the map with each area's risk
/// index, filter chips and one row per area. Numbers come from the model's p30
/// weighted by recent activity (see /api/risk/egypt); nothing is hardcoded.
class CitizenAiRegions extends StatefulWidget {
  const CitizenAiRegions({super.key, this.summary, this.region, this.series, this.days = 30, this.extra = ''});
  final int days;
  final String extra;
  /// What the wizard asked for, shown so the choices are visible on the result.
  final String? summary;
  final String? region;
  /// Real /firms/series output for the chosen area, window, years, sources and radius.
  final Map<String, dynamic>? series;
  @override
  State<CitizenAiRegions> createState() => _CitizenAiRegionsState();
}

class _CitizenAiRegionsState extends State<CitizenAiRegions> {
  int filter = 0;
  bool allEgypt = false;
  static const _bands = ['الكل', 'مرتفع', 'متوسط', 'منخفض'];
  static String bandLabel(int s) => s >= 80 ? 'خطر مرتفع جدًا' : s >= 60 ? 'خطر مرتفع' : s >= 35 ? 'خطر متوسط' : 'خطر منخفض';
  static Color bandColor(int s) => s >= 80 ? const Color(0xFFE5483C) : s >= 60 ? const Color(0xFFF0763F) : s >= 35 ? const Color(0xFFF2A81D) : const Color(0xFF3B9EFF);
  static bool inBand(int s, int f) => f == 0 || (f == 1 && s >= 60) || (f == 2 && s >= 35 && s < 60) || (f == 3 && s < 35);
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'توقع الحرائق',
    load: () async {
      final risk = (await Api.call('GET', '/risk/egypt')).cast<String, dynamic>();
      final ser = (await Api.call('GET', '/firms/series')).cast<String, dynamic>();
      // Scope = the governorate of the chosen area (from the model's own region groups).
      final groups = ((ser['groups'] as Map?) ?? {}).cast<String, dynamic>();
      final sel = widget.region;
      String? gov;
      if (sel != null) {
        if (groups.containsKey(sel)) {
          gov = sel;
        } else {
          groups.forEach((g, l) { if (gov == null && (l as List).contains(sel)) gov = g; });
        }
      }
      List<String>? scope;
      if (sel != null) {
        scope = <String>{if (gov != null) ...((groups[gov] as List).cast<String>()), sel, if (gov != null) gov!}.toList();
      }
      Map<String, dynamic>? picked = widget.series;
      if (picked == null && sel != null) {
        try { picked = (await Api.call('GET', '/firms/series?region=${Uri.encodeComponent(sel)}&days=${widget.days}${widget.extra}')).cast<String, dynamic>(); } catch (_) {}
      }
      return {'risk': risk, 'bounds': ser['bounds'], 'scope': scope, 'gov': gov ?? sel, 'series': picked};
    },
    bottom: (c, d, r) {
      final area = widget.region ?? 'القاهرة';
      return [
        primary('توقع الشهر الجاي لـ $area', () => openPage(c, CitizenMonthForecast(region: area, gov: '${d['gov'] ?? ''}'))),
      ];
    },
    content: (c, d, r) {
      final rows = _rows(d).where((e) => (allEgypt || e.$4) && inBand(e.$2, filter)).toList();
      if (!allEgypt && widget.region != null) {
        rows.sort((a, b) => a.$1 == widget.region ? -1 : b.$1 == widget.region ? 1 : b.$2.compareTo(a.$2));
      }
      final selB = (((d['bounds'] as Map?) ?? {})[widget.region] as List?)?.map((x) => (x as num).toDouble()).toList();
      final mLat = (!allEgypt && selB != null) ? (selB[0] + selB[1]) / 2 : (allEgypt ? 26.8 : 29.97);
      final mLon = (!allEgypt && selB != null) ? (selB[2] + selB[3]) / 2 : (allEgypt ? 30.0 : 31.3);
      final bounds = ((d['bounds'] as Map?) ?? {}).cast<String, dynamic>();
      final blobs = <MapBlob>[];
      for (final e in rows) {
        final b = (bounds[e.$1] as List?)?.map((x) => (x as num).toDouble()).toList();
        if (b == null) continue;
        final cla = (b[0] + b[1]) / 2, clo = (b[2] + b[3]) / 2;
        blobs.add(MapBlob(cla, clo, bandColor(e.$2), '${e.$2}\n${e.$1}'));
      }
      return [
        Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, 3))]),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (d['series'] != null) ...[_pickedBody(d), const Divider(height: 22, color: Color(0xFFEFE7DC))],
            _topBody(d),
          ]),
        ),
        ClipRRect(borderRadius: BorderRadius.circular(20), child: SizedBox(height: 230, child: Stack(children: [
          Positioned.fill(child: RealMapTiles(lat: mLat, lon: mLon, zoom: allEgypt ? 6 : 10, blobs: blobs)),
          Positioned(top: 10, right: 10, child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: const Color(0xCC110F0E), borderRadius: BorderRadius.circular(12)), child: const Text('توقع 30 يوم · AI', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800)))),
        ]))),
        const SizedBox(height: 10),
        agencyChips(['${d['gov'] ?? 'القاهرة'}', 'كل مصر'], allEgypt ? 1 : 0, (i) => setState(() => allEgypt = i == 1)),
        const SizedBox(height: 6),
        agencyChips(_bands, filter, (i) => setState(() => filter = i)),
        const SizedBox(height: 6),
        for (final e in rows.take(allEgypt ? 12 : 40))
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, 3))]),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(e.$1, textAlign: TextAlign.right, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Tf.ink))),
                Text('${e.$2}/100', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: bandColor(e.$2))),
              ]),
              const SizedBox(height: 6),
              ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: e.$2 / 100, minHeight: 6, backgroundColor: const Color(0xFFEFE7DC), valueColor: AlwaysStoppedAnimation<Color>(bandColor(e.$2)))),
              const SizedBox(height: 4),
              Text(bandLabel(e.$2), style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: bandColor(e.$2))),
            ]),
          ),
      ];
    },
  );

  /// Detections for exactly what the citizen picked (area, window, years, sources, radius).
  Widget _pickedBody(Map<String, dynamic> d) {
    final s = (d['series'] as Map).cast<String, dynamic>();
    final mine = _rows(d).where((e) => e.$1 == widget.region).toList();
    final daily = [for (final x in ((s['daily'] as List?) ?? [])) ((x as Map)['count'] as num?) ?? 0];
    final total = (s['total'] as num?)?.toInt() ?? 0;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(child: Text('الرصد حسب اختياراتك', textAlign: TextAlign.right, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Tf.muted))),
          Text(widget.region ?? '', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, color: Tf.ink)),
        ]),
        if (mine.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 4), child: Row(children: [
          Text('${mine.first.$2}/100', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, height: 1.1, color: bandColor(mine.first.$2))),
          const SizedBox(width: 8),
          Flexible(child: Text('مؤشر الخطر · ${bandLabel(mine.first.$2)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: bandColor(mine.first.$2)))),
        ])),
        Text('$total حريق مرصود', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, height: 1.2, color: Tf.ink)),
        if (total == 0)
          const Padding(padding: EdgeInsets.symmetric(vertical: 6), child: Text('غير متاح — مفيش رصد بالاختيارات دي', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Tf.muted)))
        else ...[const SizedBox(height: 4), SizedBox(width: double.infinity, child: MiniLineChart(daily, height: 56))],
        const SizedBox(height: 4),
        if (widget.summary != null) Text(widget.summary!, textAlign: TextAlign.right, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Tf.muted)),
    ]);
  }

  /// Top-risk card: the leading area's score plus a comparison bar chart of the
  /// strongest areas (design r8c6/r8c7 chart language, real model scores).
  Widget _topBody(Map<String, dynamic> d) {
    final scoped = _rows(d).where((e) => allEgypt || e.$4).toList();
    final rows = scoped.take(6).toList();
    if (!allEgypt && widget.region != null && rows.isNotEmpty && !rows.any((e) => e.$1 == widget.region)) {
      final m = scoped.where((e) => e.$1 == widget.region).toList();
      if (m.isNotEmpty) { rows.removeLast(); rows.add(m.first); }
    }
    if (rows.isEmpty) return const SizedBox.shrink();
    final top = rows.first;
    final gl = '${d['gov'] ?? 'القاهرة'}';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(allEgypt ? 'أعلى المناطق خطرًا في مصر' : 'أعلى المناطق خطرًا في $gl', textAlign: TextAlign.right, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Tf.muted))),
          Text(top.$1, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, color: Tf.ink)),
        ]),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${top.$2}/100', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900, height: 1.1, color: bandColor(top.$2))),
          const SizedBox(width: 8),
          Flexible(child: Padding(padding: const EdgeInsets.only(bottom: 5), child: Text(bandLabel(top.$2), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: bandColor(top.$2))))),
        ]),
        const SizedBox(height: 6),
        MiniBarChart([for (final e in rows) (e.$1, e.$2)], height: 96),
        const SizedBox(height: 2),
        const Text('مؤشر الخطر الإقليمي من 100 · توقع 30 يوم · لا يتأثر باختيارات البيانات', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Tf.muted)),
    ]);
  }

  /// (name, score, level, inCairo) for every region the model scores.
  List<(String, int, String, bool)> _rows(Map<String, dynamic> d) {
    final regs = ((d['risk'] as Map)['regions'] as Map).cast<String, dynamic>();
    final bounds = ((d['bounds'] as Map?) ?? {}).cast<String, dynamic>();
    final out = <(String, int, String, bool)>[];
    regs.forEach((name, v) {
      if (v is! Map || name == 'القاهرة الكبرى') return;
      final s = v['score'];
      if (s is! num) return;
      final b = (bounds[name] as List?)?.map((x) => (x as num).toDouble()).toList();
      var cairo = false;
      final sc = (d['scope'] as List?)?.cast<String>();
      if (sc != null) {
        cairo = sc.contains(name);
      } else if (b != null) {
        final cla = (b[0] + b[1]) / 2, clo = (b[2] + b[3]) / 2;
        cairo = cla >= 29.78 && cla <= 30.2 && clo >= 31.05 && clo <= 31.6;
      }
      out.add((name, s.round(), '${v['level'] ?? ''}', cairo));
    });
    out.sort((a, b) => b.$2.compareTo(a.$2));
    return out;
  }
}

/// Past AI predictions (design: توقعاتي السابقة): only records made through the prediction wizard.
class CitizenPrevious extends StatelessWidget {
  const CitizenPrevious({super.key});
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'توقعاتي السابقة',
    load: () async => (await Api.call('GET', '/analysis/mine')).cast<String, dynamic>(),
    content: (c, d, r) {
      final l = ((d['analyses'] as List?) ?? []).cast<Map>().where((a) => a['kind'] == 'forecast').toList();
      if (l.isEmpty) return [emptyState('مفيش توقعات سابقة لسه.')];
      return [for (final a in l) EdgeCard('${a['region']} · توقع 30 يوم', subtitle: _arDate('${a['at']}'.substring(0, 10)), onTap: () => openPage(c, CitizenAiRegions(region: '${a['region']}', days: (a['days'] as num?)?.toInt() ?? 30, extra: _anaExtra(a), summary: _anaScope(a))))];
    },
  );
}

String _monthOf(String ym) {
  final m = int.tryParse(ym.length >= 7 ? ym.substring(5, 7) : '') ?? 0;
  return m >= 1 && m <= 12 ? _arMonths[m - 1] : ym;
}

/// Month-ahead count forecast for the area from the trained count model
/// (/firms/forecast): expected detections this month and next, with the last
/// six real months beside them. Falls back to the governorate, then all Egypt,
/// when the model has no row for the exact area, and says which one it used.
class CitizenMonthForecast extends StatelessWidget {
  final String region, gov;
  const CitizenMonthForecast({super.key, required this.region, this.gov = ''});
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'توقع الشهر الجاي',
    load: () async {
      for (final r in <String>{region, if (gov.isNotEmpty) gov, 'كل مصر'}) {
        try {
          final f = (await Api.call('GET', '/firms/forecast?region=${Uri.encodeQueryComponent(r)}')).cast<String, dynamic>();
          return {'f': f, 'used': r};
        } on ApiError catch (e) {
          if (e.code != 404) rethrow;
        }
      }
      return {'f': null, 'used': region};
    },
    content: (c, d, r) {
      final f = (d['f'] as Map?)?.cast<String, dynamic>();
      if (f == null) return [emptyState('غير متاح — التوقع الشهري مش موجود للمنطقة دي.')];
      final used = '${d['used']}';
      final next = (f['nextMonth'] as Map).cast<String, dynamic>();
      final cur = (f['thisMonth'] as Map).cast<String, dynamic>();
      final hist = ((f['history'] as List?) ?? []).cast<Map>().where((h) => h['count'] != null).toList();
      final trend = '${f['trend']}';
      final delta = (f['deltaPct'] as num?)?.toInt();
      final tLabel = trend == 'rising' ? 'في زيادة' : trend == 'falling' ? 'في نزول' : 'ثابت تقريبًا';
      final tColor = trend == 'rising' ? const Color(0xFFE5483C) : trend == 'falling' ? const Color(0xFF2FCB8F) : Tf.muted;
      final pn = (next['predicted'] as num).toInt();
      final avgN = (next['histAvg'] as num?)?.toInt();
      final through = '${f['basis']?['dataThrough'] ?? ''}';
      final soFar = through.length >= 7 && through.substring(0, 7).compareTo('${cur['ym']}') >= 0 ? (cur['soFar'] as num?)?.toInt() : null;
      return [
        _anaCard(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text('${next['label']} · الشهر الجاي', textAlign: TextAlign.right, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Tf.muted))),
            Text(used, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, color: Tf.ink)),
          ]),
          const SizedBox(height: 6),
          Center(child: Text('$pn', style: const TextStyle(fontSize: 48, fontWeight: FontWeight.w900, height: 1.1, color: Tf.orangeB))),
          const Center(child: Text('حريق متوقع رصده', style: TextStyle(color: Tf.muted))),
          const SizedBox(height: 6),
          Center(child: Text(delta == null ? tLabel : '$tLabel (${delta >= 0 ? '+' : ''}$delta%) عن الشهر ده', textDirection: TextDirection.rtl, style: TextStyle(fontWeight: FontWeight.w800, color: tColor))),
          if (used != region) Padding(padding: const EdgeInsets.only(top: 6), child: Center(child: Text('التوقع الشهري متاح على مستوى $used مش $region', style: const TextStyle(fontSize: 11, color: Tf.muted)))),
        ])),
        _anaCard(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('آخر 6 شهور والتوقع', textAlign: TextAlign.right, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Tf.muted)),
          const SizedBox(height: 8),
          MiniBarChart([
            for (final h in hist) (_monthOf('${h['ym']}'), (h['count'] as num)),
            ('${cur['label']}*', (cur['predicted'] as num)),
            ('${next['label']}*', next['predicted'] as num),
          ], height: 130),
          const SizedBox(height: 4),
          const Text('* توقع', textAlign: TextAlign.right, style: TextStyle(fontSize: 11, color: Tf.muted)),
        ])),
        _anaCard(Column(children: [
          _anaKv('المتوسط التاريخي لشهر ${next['label']}', avgN == null ? 'غير متاح' : '$avgN حريق'),
          const Divider(height: 1, color: Color(0xFFF0EAE0)),
          _anaKv('الشهر الحالي (${cur['label']}) لحد دلوقتي', soFar == null ? 'غير متاح' : '$soFar من ${cur['predicted']} متوقع'),
          const Divider(height: 1, color: Color(0xFFF0EAE0)),
          _anaKv('احتمال نشاط فوق الطبيعي', '${next['probAbove']}%'),
        ])),
      ];
    },
  );
}
