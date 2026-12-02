// ignore_for_file: use_build_context_synchronously
import 'dart:async';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'admin_flow.dart' show ResultScreen;
import 'agency.dart';
import 'api.dart';
import 'design.dart';
import 'flow.dart';
import 'roles.dart';

const _w800 = [FontVariation('wght', 800)];
const _red = Color(0xFFD64560);
const _green = Color(0xFF3DBB8A);
const _amber2 = Color(0xFFE8A020);

String _eAgo(dynamic iso) {
  final d = DateTime.tryParse(iso?.toString() ?? '');
  if (d == null) return '';
  final m = DateTime.now().toUtc().difference(d.toUtc()).inMinutes;
  if (m < 1) return 'الآن';
  if (m < 60) return 'منذ $m د';
  if (m < 1440) return 'منذ ${m ~/ 60} س';
  return 'منذ ${m ~/ 1440} يوم';
}

String _eTime(dynamic iso) {
  final d = DateTime.tryParse('$iso')?.toLocal();
  if (d == null) return '';
  return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

String _eDur(int m) => m < 1 ? 'أقل من دقيقة' : m < 60 ? '$m دقيقة' : '${m ~/ 60} س ${m % 60} د';

final emsRev = ValueNotifier<int>(0);

const _active = ['accepted', 'enroute', 'arrived', 'controlled'];

Map? _hist(Map d, String status) {
  for (final h in (d['history'] as List? ?? [])) {
    if (h is Map && h['status'] == status) return h;
  }
  return null;
}

Widget _eIcon(IconData ic, Color a, Color b) => Center(
  child: Stack(alignment: Alignment.center, children: [
    for (final r in const [(176.0, .08), (144.0, .14)]) Container(width: r.$1, height: r.$1, decoration: BoxDecoration(shape: BoxShape.circle, color: a.withValues(alpha: r.$2))),
    Container(
      width: 104,
      height: 104,
      decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [a, b], begin: Alignment.topRight, end: Alignment.bottomLeft), boxShadow: [BoxShadow(color: a.withValues(alpha: .4), blurRadius: 36, spreadRadius: 2)]),
      child: Icon(ic, color: Colors.white, size: 52),
    ),
  ]),
);

Widget _eNotice(String title, String sub) => Column(children: [
  const SizedBox(height: 14),
  Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, fontVariations: [FontVariation('wght', 900)], color: Tf.ink)),
  const SizedBox(height: 10),
  Text(sub, textAlign: TextAlign.center, style: const TextStyle(color: Tf.muted, fontSize: 14, height: 1.6)),
  const SizedBox(height: 18),
]);

Future<void> _eResult(BuildContext c, String title, String sub, String action, {bool ok = true, bool warn = false, bool? light, List<(String, String)> rows = const [], VoidCallback? onAction, String? second, VoidCallback? onSecond, int pops = 0}) =>
    Navigator.of(c).push(MaterialPageRoute<void>(builder: (ctx) => ResultScreen(
      ok: ok, warn: warn, light: light ?? (!ok || warn), title: title, subtitle: sub, glow: true, actionLabel: action, rows: rows,
      onAction: () { emsRev.value++; if (pops > 0) { for (var k = 0; k < pops; k++) { Navigator.of(ctx).pop(); } } else { Navigator.of(ctx).popUntil((r) => r.isFirst); } onAction?.call(); },
      secondaryLabel: second,
      onSecondary: onSecond == null ? null : () { Navigator.of(ctx).popUntil((r) => r.isFirst); onSecond(); },
    )));

Future<bool> _eSheet(BuildContext c, String title, String sub, String ok) async => await showModalBottomSheet<bool>(
  context: c,
  backgroundColor: Colors.white,
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
  builder: (ctx) => Padding(
    padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Center(child: Container(width: 44, height: 4, decoration: BoxDecoration(color: const Color(0xFFE5DCCF), borderRadius: BorderRadius.circular(4)))),
      const SizedBox(height: 18),
      Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, fontVariations: _w800)),
      const SizedBox(height: 8),
      Text(sub, textAlign: TextAlign.center, style: const TextStyle(color: Tf.muted, fontSize: 13)),
      const SizedBox(height: 14),
      primary(ok, () => Navigator.of(ctx).pop(true)),
      const SizedBox(height: 4),
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: const Color(0xFFF1ECE4), foregroundColor: Tf.ink, minimumSize: const Size(0, 52), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
        onPressed: () => Navigator.of(ctx).pop(false),
        child: const Text('إلغاء', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
    ]),
  ),
) ?? false;

InputDecoration _eDeco([String? hint]) => InputDecoration(hintText: hint, filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none));

Widget _eLabel(String t) => Padding(padding: const EdgeInsets.only(top: 14, bottom: 8), child: Text(t, style: const TextStyle(fontSize: 12.5, color: Tf.muted)));

Widget _eSteps(int n, [int total = 3]) => Padding(
  padding: const EdgeInsets.only(bottom: 14),
  child: Row(textDirection: TextDirection.rtl, children: [
    for (var i = 0; i < total; i++) Expanded(child: Container(height: 4, margin: const EdgeInsets.symmetric(horizontal: 3), decoration: BoxDecoration(color: i < n ? Tf.orangeB : const Color(0xFFE5DCCF), borderRadius: BorderRadius.circular(4)))),
  ]),
);

Widget _eSwitch(String t, bool v, ValueChanged<bool> on) => InkWell(
  onTap: () => on(!v),
  borderRadius: BorderRadius.circular(18),
  child: Container(
  margin: const EdgeInsets.only(top: 8),
  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
  child: Row(children: [
    Semantics(toggled: v, label: t, child: Switch(value: v, onChanged: on, activeTrackColor: Tf.orangeB)),
    const Spacer(),
    Text(t, style: const TextStyle(fontWeight: FontWeight.w800, fontVariations: _w800, fontSize: 14)),
  ]),
),
);

Widget _eTimeline(List<(String, String, int)> steps) => Container(
  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
  child: Column(children: [
    for (var i = 0; i < steps.length; i++)
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          Text(steps[i].$2, style: const TextStyle(fontSize: 12, color: Tf.muted)),
          const Spacer(),
          Text(steps[i].$1, style: TextStyle(fontSize: 14, fontWeight: steps[i].$3 == 1 ? FontWeight.w800 : FontWeight.w500, fontVariations: steps[i].$3 == 1 ? _w800 : null, color: steps[i].$3 == 0 ? Tf.muted : Tf.ink)),
          const SizedBox(width: 12),
          Container(width: 12, height: 12, decoration: BoxDecoration(shape: BoxShape.circle, color: steps[i].$3 == 2 ? _green : steps[i].$3 == 1 ? const Color(0xFFE5602A) : const Color(0xFFD8D0C5))),
        ]),
      ),
  ]),
);

Widget _eCounter(String t, int v, ValueChanged<int> on) => Container(
  margin: const EdgeInsets.only(bottom: 8),
  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
  child: Row(textDirection: TextDirection.rtl, children: [
    Text(t, style: const TextStyle(color: Tf.muted, fontSize: 13)),
    const Spacer(),
    IconButton(tooltip: 'زيادة $t', onPressed: () => on(v + 1), icon: const Icon(Icons.add, size: 18)),
    Text('$v', style: const TextStyle(fontWeight: FontWeight.w800, fontVariations: _w800, fontSize: 15)),
    IconButton(tooltip: 'نقص $t', onPressed: v > 0 ? () => on(v - 1) : null, icon: const Icon(Icons.remove, size: 18)),
  ]),
);

String _eInitials(String n) {
  final p = n.trim().split(RegExp(r'\s+'));
  return p.length > 1 ? '${p[0][0]}.${p[1][0]}' : (n.isEmpty ? '؟' : n[0]);
}

const _sevNames = {'critical': 'حرجة', 'high': 'عالية', 'medium': 'متوسطة', 'low': 'منخفضة'};

// ---------------------------------------------------------------- shell

class EmsHome extends StatefulWidget {
  final AppFlow flow;
  const EmsHome(this.flow, {super.key});
  @override
  State<EmsHome> createState() => _EmsHomeState();
}

class _EmsHomeState extends State<EmsHome> {
  int selected = 0;
  Future<void> logout() async {
    await Api.logout();
    widget.flow.history.clear();
    widget.flow.go(const Loc('shared', 11), push: false);
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      EmsHomeTab(goRequests: () => setState(() => selected = 1)),
      const EmsRequests(),
      const EmsUpdates(),
      EmsAccount(onLogout: logout),
    ];
    return PopScope(
      canPop: selected == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) setState(() => selected = 0);
      },
      child: Scaffold(
        body: ValueListenableBuilder<int>(valueListenable: emsRev, builder: (_, rev, __) => KeyedSubtree(key: ValueKey('ems:$selected:$rev'), child: pages[selected])),
        bottomNavigationBar: PillNav(
          selected: selected,
          onSelected: (v) => setState(() => selected = v),
          labels: const ['الرئيسية', 'الطلبات', 'التحديثات', 'الفريق'],
          icons: const [Icons.home_outlined, Icons.description_outlined, Icons.notifications_outlined, Icons.person_outline],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- home

class EmsHomeTab extends StatefulWidget {
  final VoidCallback goRequests;
  const EmsHomeTab({super.key, required this.goRequests});
  @override
  State<EmsHomeTab> createState() => _EmsHomeTabState();
}

class _EmsHomeTabState extends State<EmsHomeTab> {
  static const _states = ['available', 'busy', 'off'];
  static const _labels = ['متاح', 'مشغول', 'خارج الخدمة'];
  Future<void> setAvail(BuildContext c, String v, Future<void> Function() r) async {
    try {
      final res = await Api.call('PUT', '/me/availability', {'availability': v});
      Api.user = Map<String, dynamic>.from(res['user']);
      await Api.persistSession();
      setState(() {});
      await r();
    } on ApiError catch (e) {
      ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Widget stat(String n, String l) => Expanded(
    child: Container(
      margin: const EdgeInsets.symmetric(horizontal: 4),
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
      child: Column(children: [
        Text(n, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, fontVariations: _w800, color: Color(0xFFE5602A))),
        const SizedBox(height: 2),
        Text(l, style: const TextStyle(fontSize: 11.5, color: Tf.muted)),
      ]),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final u = Api.user ?? {};
    final name = '${u['name'] ?? ''}';
    final avail = '${u['availability'] ?? 'available'}';
    final idx = _states.indexOf(avail).clamp(0, 2);
    return AgencyScreen(
      title: '',
      root: true,
      failTitle: 'تعذّر تحميل الطلبات',
      load: () => Api.call('GET', '/dispatches'),
      lead: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('فريق الإسعاف', style: TextStyle(color: Tf.muted, fontSize: 12.5)),
          Text(name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, fontVariations: _w800, color: Tf.ink)),
        ])),
        const SizedBox(width: 12),
        CircleAvatar(radius: 22, backgroundColor: const Color(0xFF2E5B4A), child: Text(_eInitials(name), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13))),
      ]),
      content: (c, d, r) {
        final all = (d['dispatches'] as List).cast<Map<String, dynamic>>();
        final mine = all.where((x) => x['teamId'] == u['id']).toList();
        final fresh = all.where((x) => x['status'] == 'requested').toList();
        final act = mine.where((x) => _active.contains(x['status'])).toList();
        final pending = mine.where((x) => x['status'] == 'closed' && (x['incident'] as Map?)?['status'] != 'closed').toList();
        final today = DateTime.now();
        final todayN = mine.where((x) {
          final t = DateTime.tryParse('${x['createdAt']}')?.toLocal();
          return t != null && t.year == today.year && t.month == today.month && t.day == today.day;
        }).length;
        final done = mine.where((x) => x['status'] == 'closed').length;
        Widget statsRow() => Row(textDirection: TextDirection.rtl, children: [stat('$todayN', 'طلبات اليوم'), stat('${act.length}', 'نشطة'), stat('$done', 'مكتملة')]);
        Widget history() => Padding(padding: const EdgeInsets.only(top: 12), child: AgencyGhost('سجل الطلبات', widget.goRequests));
        return [
          agencyChips(_labels, idx, (v) => setAvail(c, _states[v], r)),
          const SizedBox(height: 10),
          if (avail == 'busy' || avail == 'off') ...[
            const SizedBox(height: 14),
            _eIcon(Icons.check_rounded, _green, const Color(0xFF1F8A63)),
            _eNotice(avail == 'busy' ? 'الفريق مشغول' : 'الفريق خارج الخدمة', avail == 'busy' ? 'حدّث الحالة إلى متاح لاستقبال طلبات جديدة' : 'غيّر الحالة إلى متاح عند بدء الوردية'),
            statsRow(),
            if (act.isNotEmpty) _missionCard(c, act.first, r, current: true),
            history(),
          ] else if (pending.isNotEmpty && act.isEmpty && fresh.isEmpty) ...[
            const SizedBox(height: 14),
            _eIcon(Icons.warning_amber_rounded, const Color(0xFFF2B233), const Color(0xFFE08A12)),
            _eNotice('التقرير قيد المراجعة', 'انتهت الاستجابة، بانتظار قرار الضابط'),
            statsRow(),
            const SizedBox(height: 12),
            AgencyGhost('متابعة التقرير', () async { await openPage(c, EmsCompleted(id: '${pending.first['id']}')); await r(); }),
          ] else ...[
            if (act.isNotEmpty || fresh.isNotEmpty) ...[
              statsRow(),
              const SizedBox(height: 10),
              IncidentMapCard(severity: ((act.isNotEmpty ? act.first : fresh.first)['incident'] as Map?)?['severity'], lat: (((act.isNotEmpty ? act.first : fresh.first)['incident'] as Map?)?['lat'] as num?)?.toDouble(), lon: (((act.isNotEmpty ? act.first : fresh.first)['incident'] as Map?)?['lon'] as num?)?.toDouble(), label: 'مسار الوصول', routeFrom: _teamBase()),
              const SizedBox(height: 10),
            ],
            for (final x in fresh) _missionCard(c, x, r, current: false),
            for (final x in act) _missionCard(c, x, r, current: true),
            if (act.isEmpty && fresh.isEmpty) ...[
              const SizedBox(height: 24),
              _eIcon(Icons.check_rounded, _green, const Color(0xFF1F8A63)),
              _eNotice('مفيش طلبات حاليًا', 'الفريق جاهز — هنبلغك أول ما يوصل طلب'),
              statsRow(),
              history(),
            ],
          ],
        ];
      },
    );
  }

  Widget _missionCard(BuildContext c, Map<String, dynamic> d, Future<void> Function() r, {required bool current}) {
    final i = (d['incident'] as Map?) ?? {};
    Future<void> go() async {
      await openPage(c, current ? EmsMission(id: '${d['id']}') : EmsNewMission(id: '${d['id']}'));
      await r();
    }
    return Semantics(
      button: true,
      label: '${current ? 'طلب نشط' : 'طلب جديد'} #${i['seq']}',
      onTap: go,
      excludeSemantics: true,
      child: EdgeCard(
        '${current ? 'طلب نشط' : 'طلب جديد'} · #${i['seq']}',
        subtitle: '${shown(i['area'])} · ${current ? statusName(d['status']) : _eAgo(d['createdAt'])}',
        edge: _red,
        chip: current ? 'نشط' : 'عاجل',
        chipColor: const Color(0xFFFCE0E4),
        onTap: go,
      ),
    );
  }
}

// ---------------------------------------------------------------- new request

class EmsNewMission extends StatelessWidget {
  final String id;
  const EmsNewMission({super.key, required this.id});
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'طلب جديد',
    failTitle: 'تعذّر تحميل الطلب',
    load: () => Api.call('GET', '/dispatches/$id'),
    content: (c, d, r) {
      final dp = d['dispatch'] as Map<String, dynamic>;
      final i = (dp['incident'] as Map?) ?? {};
      return [
        IncidentMapCard(severity: i['severity'], lat: (i['lat'] as num?)?.toDouble(), lon: (i['lon'] as num?)?.toDouble()),
        const SizedBox(height: 10),
        Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('خطورة ${_sevNames[i['severity']] ?? 'غير محددة'} · #${i['seq']}', style: const TextStyle(color: _red, fontWeight: FontWeight.w800, fontSize: 15))),
        SeverityBar(severity: i['severity']),
        const SizedBox(height: 10),
        agencyRows([
          ['النوع', shown(i['type'])],
          ['الموقع', shown(i['area'])],
          ['المسافة', 'غير متاح'],
          ['الاحتياج', '${dp['need'] ?? ''}'.isEmpty ? 'غير متاح' : '${dp['need']}'],
        ]),
        agencyNote('بلاغ مواطن أكّده الضابط.'),
      ];
    },
    bottom: (c, d, r) {
      final dp = d['dispatch'] as Map<String, dynamic>;
      final i = (dp['incident'] as Map?) ?? {};
      return [
        primary('قبول الطلب', () async {
          try {
            await Api.call('POST', '/dispatches/$id/status', {'status': 'accepted'});
            if (!c.mounted) return;
            await Navigator.of(c).pushReplacement(MaterialPageRoute<void>(builder: (ctx) => ResultScreen(
              ok: true, glow: true, title: 'تم قبول الطلب', subtitle: 'الضابط اتبلّغ — تحرك فورًا',
              rows: [('الطلب', '#${i['seq']}'), ('الوصول المتوقع', 'غير متاح')],
              actionLabel: 'بدء التحرك',
              onAction: () async {
                await Api.call('POST', '/dispatches/$id/status', {'status': 'enroute'});
                if (!ctx.mounted) return;
                Navigator.of(ctx).pushReplacement(MaterialPageRoute<void>(builder: (_) => EmsMission(id: id)));
              },
            )));
          } on ApiError catch (_) {
            if (!c.mounted) return;
            await Navigator.of(c).pushReplacement(MaterialPageRoute<void>(builder: (ctx) => ResultScreen(ok: false, light: true, glow: true, title: 'اتلغى الطلب', subtitle: 'الطلب اتقبل من فريق تاني أو الضابط لغاه', actionLabel: 'رجوع', onAction: () => Navigator.of(ctx).popUntil((x) => x.isFirst))));
          }
        }),
        AgencyGhost('تفاصيل الاحتياج الطبي', () => openPage(c, EmsMedicalNeed(dispatch: Map<String, dynamic>.from(dp)))),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Material(
            color: const Color(0xFFFCE9E9),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: Color(0xFFF2C4C4))),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => openPage(c, EmsReject(id: id)),
              child: const SizedBox(height: 52, child: Center(child: Text('رفض الطلب', style: TextStyle(color: Color(0xFFC2304A), fontWeight: FontWeight.w800, fontSize: 15)))),
            ),
          ),
        ),
      ];
    },
  );
}

class EmsMedicalNeed extends StatelessWidget {
  final Map<String, dynamic> dispatch;
  const EmsMedicalNeed({super.key, required this.dispatch});
  @override
  Widget build(BuildContext context) {
    final i = (dispatch['incident'] as Map?) ?? {};
    return AgencyScreen(
      title: 'الاحتياج الطبي',
      content: (c, _, r) => [
        agencyRows([
          ['المصابين المتوقع', 'غير متاح'],
          ['الحالة', '${dispatch['need'] ?? ''}'.isEmpty ? 'غير متاح' : '${dispatch['need']}'],
          ['الخطورة', _sevNames[i['severity']] ?? 'غير محددة'],
        ]),
        agencyNote('الأرقام التقديرية بتيجي من الضابط وفريق المطافي.'),
      ],
      bottom: (c, _, r) => [primary('رجوع', () => Navigator.of(c).pop())],
    );
  }
}

class EmsReject extends StatefulWidget {
  final String id;
  const EmsReject({super.key, required this.id});
  @override
  State<EmsReject> createState() => _EmsRejectState();
}

class _EmsRejectState extends State<EmsReject> {
  static const reasons = ['مشغولين بحالة', 'عربية معطلة', 'بعيد جدًا', 'أخرى'];
  int pick = -1;
  final notes = TextEditingController();
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'رفض الطلب',
    content: (c, _, r) => [
      _eLabel('سبب الرفض'),
      agencyChips(reasons, pick, (v) => setState(() => pick = v)),
      _eLabel('السبب'),
      TextField(controller: notes, maxLines: 3, decoration: _eDeco('اكتب السبب')),
    ],
    bottom: (c, _, r) => [
      primary('تأكيد الرفض', () async {
        if (pick < 0) {
          ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content: Text('اختار سبب الرفض')));
          return;
        }
        try {
          final t = notes.text.trim();
          await Api.call('POST', '/dispatches/${widget.id}/status', {'status': 'declined', 'notes': t.isEmpty ? reasons[pick] : '${reasons[pick]} — $t'});
          if (c.mounted) await _eResult(c, 'تم تسجيل الرفض', 'الطلب اتحوّل لفريق تاني', 'الرئيسية', ok: false, warn: true);
        } on ApiError catch (e) {
          if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(e.message)));
        }
      }),
      AgencyGhost('رجوع', () => Navigator.of(c).pop()),
    ],
  );
}

// ---------------------------------------------------------------- mission

class EmsElapsed extends StatefulWidget {
  final DateTime? from;
  const EmsElapsed({super.key, required this.from});
  @override
  State<EmsElapsed> createState() => _EmsElapsedState();
}

class _EmsElapsedState extends State<EmsElapsed> {
  Timer? _t;
  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) { if (mounted) setState(() {}); });
  }
  @override
  void dispose() { _t?.cancel(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final f = widget.from;
    if (f == null) return const Text('غير متاح', textDirection: TextDirection.ltr, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800));
    final s = DateTime.now().toUtc().difference(f.toUtc()).inSeconds.clamp(0, 359999);
    final txt = '${(s ~/ 3600).toString().padLeft(2, '0')}:${((s % 3600) ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
    return Text(txt, textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800));
  }
}

class EmsMission extends StatelessWidget {
  final String id;
  const EmsMission({super.key, required this.id});

  Future<bool> _advance(String status) async {
    await Api.call('POST', '/dispatches/$id/status', {'status': status});
    return true;
  }

  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'الطلب',
    failTitle: 'تعذّر تحميل الطلب',
    load: () => Api.call('GET', '/dispatches/$id'),
    content: (c, d, r) {
      final dp = d['dispatch'] as Map<String, dynamic>;
      final i = (dp['incident'] as Map?) ?? {};
      final st = '${dp['status']}';
      const order = ['accepted', 'enroute', 'arrived', 'controlled', 'closed'];
      final at = order.indexOf(st);
      String t(String s) => _eTime(_hist(dp, s)?['at']);
      final steps = <(String, String, int)>[
        ('تم القبول', t('accepted'), 2),
        ('في الطريق', t('enroute'), at >= 1 ? 2 : at == 0 ? 1 : 0),
        ('وصلنا الموقع', t('arrived'), at >= 2 ? 2 : at == 1 ? 1 : 0),
        ('بدء الإسعاف', t('controlled'), at >= 3 ? 2 : at == 2 ? 1 : 0),
        ('اكتملت', t('closed'), at >= 4 ? 2 : 0),
      ];
      final started = DateTime.tryParse('${_hist(dp, 'accepted')?['at']}');
      final ups = (dp['updates'] as List? ?? []).cast<Map>();
      final injured = ups.reversed.map((u) => u['injured']).firstWhere((v) => v != null, orElse: () => null);
      return [
        IncidentMapCard(severity: i['severity'], lat: (i['lat'] as num?)?.toDouble(), lon: (i['lon'] as num?)?.toDouble()),
        const SizedBox(height: 10),
        Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('#${i['seq']} · ${shown(i['area'])}', style: const TextStyle(color: _red, fontWeight: FontWeight.w800, fontSize: 15))),
        _eTimeline(steps),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(textDirection: TextDirection.rtl, children: [
                const Text('مدة الاستجابة', style: TextStyle(color: Tf.muted, fontSize: 12)),
                const Spacer(),
                EmsElapsed(from: started),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
              child: Row(textDirection: TextDirection.rtl, children: [
                const Text('المصابين', style: TextStyle(color: Tf.muted, fontSize: 12)),
                const Spacer(),
                Text(injured == null ? 'غير متاح' : '$injured', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
              ]),
            ),
          ]),
        ),
      ];
    },
    bottom: (c, d, r) {
      final dp = d['dispatch'] as Map<String, dynamic>;
      final st = '${dp['status']}';
      final i = (dp['incident'] as Map?) ?? {};
      Future<bool> go(String status, {String? title, String? sub, List<(String, String)> rows = const [], String? action}) async {
        try {
          await _advance(status);
          await r();
          if (title != null && c.mounted) {
            await _eResult(c, title, sub ?? '', action ?? 'رجوع للطلب', rows: rows, pops: 1);
            await r();
          }
          return true;
        } on ApiError catch (e) {
          if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(e.message)));
          return false;
        }
      }
      return [
        if (st == 'accepted') primary('في الطريق', () => go('enroute')),
        if (st == 'enroute') primary('وصلنا الموقع', () async {
          final started = DateTime.tryParse('${_hist(dp, 'accepted')?['at']}');
          final mins = started == null ? null : DateTime.now().toUtc().difference(started.toUtc()).inMinutes;
          final ok0 = await go('arrived', title: 'تم تسجيل الوصول', sub: 'الضابط اتبلّغ', action: 'بدء الإسعاف', rows: [
            ('الموقع', shown(i['area'])),
            ('مدة الوصول', mins == null ? 'غير متاح' : _eDur(mins)),
          ]);
          if (ok0) {
            try { await _advance('controlled'); await r(); } on ApiError catch (_) {}
          }
        }),
        if (st == 'arrived') primary('بدء الإسعاف', () => go('controlled')),
        if (st == 'controlled') ...[
          primary('تحديث طبي', () async { await openPage(c, EmsMedicalUpdate(id: id)); await r(); }),
          const SizedBox(height: 6),
          AgencyGhost('إنهاء الاستجابة', () async { await openPage(c, EmsFinish(id: id, dispatch: dp)); await r(); }),
        ],
      ];
    },
  );
}

// ---------------------------------------------------------------- medical update

class EmsMedicalUpdate extends StatefulWidget {
  final String id;
  const EmsMedicalUpdate({super.key, required this.id});
  @override
  State<EmsMedicalUpdate> createState() => _EmsMedicalUpdateState();
}

class _EmsMedicalUpdateState extends State<EmsMedicalUpdate> {
  static const aids = ['إسعافات أولية', 'إنعاش', 'تثبيت إصابة', 'أكسجين'];
  static const hospitals = ['مستشفى المعادي العسكري', 'مستشفى الحروق — السلام', 'مستشفى القصر العيني'];
  int step = 0, aid = 0, injured = 1;
  bool transport = false;
  String hospital = '';
  Map<String, String>? photo;
  final notes = TextEditingController();

  Future<void> _pick() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
    if (r == null || r.files.isEmpty) return;
    final f = r.files.first;
    if (f.bytes == null || f.size > 2 * 1024 * 1024) return;
    setState(() => photo = {'name': f.name, 'data': base64Encode(f.bytes!)});
  }

  Future<void> send(BuildContext c) async {
    final hosp = hospital.trim();
    final text = [aids[aid], 'المصابين $injured', if (transport) 'نقل لمستشفى${hosp.isEmpty ? '' : ' $hosp'}', if (notes.text.trim().isNotEmpty) notes.text.trim()].join(' · ');
    Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => const Scaffold(backgroundColor: Color(0xFF1A0F10), body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [CircularProgressIndicator(color: Tf.orangeB), SizedBox(height: 24), Text('جاري إرسال التحديث', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800))])))));
    try {
      await Api.call('POST', '/dispatches/${widget.id}/updates', {'notes': text, 'injured': injured, 'hospital': transport ? hosp : '', 'medicalNeeds': aids[aid], if (photo != null) 'attachment': photo});
      if (!c.mounted) return;
      Navigator.of(c).pop();
      await _eResult(c, 'تم إرسال التحديث', 'الضابط شاف التحديث', 'رجوع للاستجابة', pops: 2);
    } catch (_) {
      if (!c.mounted) return;
      Navigator.of(c).pop();
      final retry = await Navigator.of(c).push<bool>(MaterialPageRoute<bool>(builder: (ctx) => ResultScreen(
        ok: false, light: true, glow: true, title: 'فشل إرسال التحديث', subtitle: 'الاتصال ضعيف',
        actionLabel: 'إعادة المحاولة', onAction: () => Navigator.of(ctx).pop(true),
        secondaryLabel: 'رجوع', onSecondary: () => Navigator.of(ctx).pop(false),
      )));
      if (retry == true && c.mounted) await send(c);
    }
  }

  @override
  Widget build(BuildContext context) => AgencyScreen(
    key: ValueKey('emed$step'),
    title: ['مساعدة طبية', 'تفاصيل التحديث'][step],
    content: (c, _, r) => [
      _eSteps(step + 1, 2),
      if (step == 0) ...[
        _eLabel('نوع المساعدة'),
        agencyChips(aids, aid, (v) => setState(() => aid = v)),
        _eLabel('عدد المصابين'),
        _eCounter('المصابين', injured, (v) => setState(() => injured = v)),
        _eSwitch('نقل لمستشفى', transport, (v) => setState(() => transport = v)),
      ] else ...[
        _eLabel('ملاحظات الاستجابة'),
        TextField(controller: notes, maxLines: 2, decoration: _eDeco('حالتين مستقرتين وحالة تحتاج نقل')),
        const SizedBox(height: 12),
        Row(textDirection: TextDirection.rtl, children: [
          InkWell(onTap: _pick, borderRadius: BorderRadius.circular(18), child: Container(width: 110, height: 90, decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: Tf.orangeB.withValues(alpha: .6))), child: const Center(child: Icon(Icons.add, color: Tf.orangeB, size: 28)))),
          const SizedBox(width: 10),
          if (photo != null)
            Stack(children: [
              ClipRRect(borderRadius: BorderRadius.circular(18), child: Image.memory(base64Decode(photo!['data']!), width: 110, height: 90, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(width: 110, height: 90, color: const Color(0xFF2F6B57)))),
              PositionedDirectional(bottom: 6, end: 6, child: Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(8)), child: const Text('صورة 1', style: TextStyle(color: Colors.white, fontSize: 11)))),
              PositionedDirectional(top: 4, start: 4, child: InkWell(onTap: () => setState(() => photo = null), child: const CircleAvatar(radius: 11, backgroundColor: Colors.black54, child: Icon(Icons.close, size: 13, color: Colors.white)))),
            ]),
        ]),
        if (transport) ...[
          _eLabel('المستشفى'),
          InkWell(
            onTap: () async {
              final h = await Navigator.of(c).push<String>(MaterialPageRoute<String>(builder: (_) => const EmsHospitals()));
              if (h != null) setState(() => hospital = h);
            },
            borderRadius: BorderRadius.circular(16),
            child: Container(
              width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
              child: Row(textDirection: TextDirection.rtl, children: [
                Expanded(child: Text(hospital.isEmpty ? 'اختيار المستشفى' : hospital, textDirection: TextDirection.rtl, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: hospital.isEmpty ? Tf.muted : Tf.ink))),
                const Icon(Icons.chevron_left, color: Tf.muted),
              ]),
            ),
          ),
        ],
      ],
    ],
    bottom: (c, _, r) => [
      if (step == 0) primary('التالي', () => setState(() => step = 1)) else primary('إرسال التحديث', () => send(c)),
      if (step == 0) AgencyGhost('رجوع', () => Navigator.of(c).pop()) else AgencyGhost('رجوع', () => setState(() => step = 0)),
    ],
  );
}

class EmsHospitals extends StatelessWidget {
  const EmsHospitals({super.key});
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'اختيار المستشفى',
    content: (c, _, r) => [
      Container(
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
        child: Column(children: [
          for (var i = 0; i < _EmsMedicalUpdateState.hospitals.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            ListTile(
              onTap: () => Navigator.of(c).pop(_EmsMedicalUpdateState.hospitals[i]),
              title: Text(_EmsMedicalUpdateState.hospitals[i], textDirection: TextDirection.rtl, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
              trailing: const Icon(Icons.chevron_left, color: Tf.muted),
            ),
          ],
        ]),
      ),
    ],
  );
}

class EmsUpdateDetails extends StatelessWidget {
  final Map<String, dynamic> update;
  const EmsUpdateDetails({super.key, required this.update});
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'تفاصيل التحديث',
    content: (c, _, r) => [
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
        child: Text('${update['notes'] ?? ''}', style: const TextStyle(fontSize: 14, height: 1.7)),
      ),
      if (update['attachment'] is Map) ...[
        const SizedBox(height: 10),
        ClipRRect(borderRadius: BorderRadius.circular(18), child: Image.memory(base64Decode('${(update['attachment'] as Map)['data']}'), height: 140, width: double.infinity, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink())),
      ],
      const SizedBox(height: 10),
      agencyRows([
        ['الوقت', _eTime(update['at'])],
        if (update['injured'] != null) ['المصابين', '${update['injured']}'],
        if ('${update['hospital'] ?? ''}'.isNotEmpty) ['المستشفى', '${update['hospital']}'],
        if ('${update['medicalNeeds'] ?? ''}'.isNotEmpty) ['نوع المساعدة', '${update['medicalNeeds']}'],
      ]),
    ],
    bottom: (c, _, r) => [primary('رجوع', () => Navigator.of(c).pop())],
  );
}

// ---------------------------------------------------------------- finish

class EmsFinish extends StatefulWidget {
  final String id;
  final Map<String, dynamic> dispatch;
  const EmsFinish({super.key, required this.id, required this.dispatch});
  @override
  State<EmsFinish> createState() => _EmsFinishState();
}

class _EmsFinishState extends State<EmsFinish> {
  static const outcomes = ['نقل لمستشفى', 'علاج بالموقع', 'لا إصابات'];
  int step = 0, out = 0, injured = 1, deaths = 0, treated = 1;
  final hospital = TextEditingController();
  final summary = TextEditingController();
  late final DateTime started = DateTime.tryParse('${_hist(widget.dispatch, 'accepted')?['at']}')?.toLocal() ?? DateTime.now();
  final DateTime ended = DateTime.now();
  int get mins => ended.difference(started).inMinutes;

  Future<void> send(BuildContext c) async {
    try {
      await Api.call('POST', '/dispatches/${widget.id}/status', {
        'status': 'closed',
        'notes': summary.text.trim().isEmpty ? outcomes[out] : summary.text.trim(),
        'report': {'outcome': outcomes[out], 'startedAt': started.toUtc().toIso8601String(), 'personnel': int.tryParse(RegExp(r'\d+').firstMatch('${(Api.user?['team'] as Map?)?['members'] ?? ''}')?.group(0) ?? '') ?? 0, 'vehicles': ((Api.user?['team'] as Map?)?['vehicles'] ?? ((Api.user?['team'] as Map?)?['vehicle'] != null ? 1 : 0)), 'injured': injured, 'deaths': deaths, 'treated': treated, 'hospital': hospital.text.trim(), 'summary': summary.text.trim()},
      });
      if (!c.mounted) return;
      await Navigator.of(c).push(MaterialPageRoute<void>(builder: (ctx) => ResultScreen(
        ok: true, glow: true, title: 'تم إرسال التقرير', subtitle: 'يتطلب تأكيد الضابط لإغلاق الحادث',
        rows: [('الحالة', 'قيد المراجعة'), ('الطلب', '#${(widget.dispatch['incident'] as Map?)?['seq'] ?? ''}')],
        actionLabel: 'الرئيسية', onAction: () { emsRev.value++; Navigator.of(ctx).popUntil((x) => x.isFirst); },
      )));
    } on ApiError {
      if (!c.mounted) return;
      final retry = await Navigator.of(c).push<bool>(MaterialPageRoute<bool>(builder: (ctx) => ResultScreen(
        ok: false, light: true, glow: true, title: 'تعذّر إرسال التقرير', subtitle: 'بيانات التقرير محفوظة — حاول مرة أخرى',
        actionLabel: 'إعادة المحاولة', onAction: () => Navigator.of(ctx).pop(true),
        secondaryLabel: 'رجوع', onSecondary: () => Navigator.of(ctx).pop(false),
      )));
      if (retry == true && c.mounted) await send(c);
    }
  }

  @override
  Widget build(BuildContext context) => AgencyScreen(
    key: ValueKey('efin$step'),
    title: ['إنهاء الاستجابة', 'تفاصيل نهائية', 'مراجعة وإرسال'][step],
    content: (c, _, r) => [
      _eSteps(step + 1),
      if (step == 0) ...[
        _eLabel('نتيجة الاستجابة'),
        agencyChips(outcomes, out, (v) => setState(() => out = v)),
        const SizedBox(height: 12),
        agencyRows([['بدأت', _eTime(started.toUtc().toIso8601String())], ['انتهت', _eTime(ended.toUtc().toIso8601String())], ['المدة', _eDur(mins)]]),
      ] else if (step == 1) ...[
        Builder(builder: (_) {
          final team = (Api.user?['team'] as Map?) ?? {};
          final medics = '${team['members'] ?? ''}';
          final vehicles = team['vehicles'] ?? (team['vehicle'] != null ? 1 : null);
          return agencyRows([
            ['المسعفين', medics.isEmpty ? 'غير متاح' : medics],
            ['المركبات', vehicles == null ? 'غير متاح' : '$vehicles'],
          ]);
        }),
        const SizedBox(height: 4),
        _eCounter('المصابين', injured, (v) => setState(() => injured = v)),
        _eCounter('المتوفين', deaths, (v) => setState(() => deaths = v)),
        _eCounter('عدد من تم إسعافهم', treated, (v) => setState(() => treated = v)),
        if (out == 0) ...[
          _eLabel('المستشفى'),
          TextField(controller: hospital, decoration: _eDeco('اسم المستشفى')),
        ],
        _eLabel('ملخص الاستجابة'),
        TextField(controller: summary, maxLines: 3, decoration: _eDeco('ملخص الاستجابة')),
      ] else ...[
        agencyRows([
          ['النتيجة', outcomes[out]],
          ['المدة', _eDur(mins)],
          ['المصابين · متوفون', '$injured · $deaths'],
          ['تم إسعافهم', '$treated'],
          if (out == 0 && hospital.text.trim().isNotEmpty) ['المستشفى', hospital.text.trim()],
          if (summary.text.trim().isNotEmpty) ['الملخص', summary.text.trim()],
        ]),
        agencyNote('التقرير بيروح للضابط علشان يراجعه ويقفل الحادث.'),
      ],
    ],
    bottom: (c, _, r) => [
      if (step < 2) primary('التالي', () => setState(() => step++)) else primary('إرسال التقرير للضابط', () => send(c)),
      if (step == 2) AgencyGhost('تعديل', () => setState(() => step = 1)),
      if (step == 0) AgencyGhost('رجوع', () => Navigator.of(c).pop()),
    ],
  );
}

// ---------------------------------------------------------------- requests

class EmsRequests extends StatefulWidget {
  const EmsRequests({super.key});
  @override
  State<EmsRequests> createState() => _EmsRequestsState();
}

class _EmsRequestsState extends State<EmsRequests> {
  int tab = 0;
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'الطلبات',
    root: true,
    failTitle: 'تعذّر تحميل الطلبات',
    load: () => Api.call('GET', '/dispatches'),
    content: (c, d, r) {
      final uid = Api.user?['id'];
      final all = (d['dispatches'] as List).cast<Map<String, dynamic>>().where((x) => x['teamId'] == uid || x['status'] == 'requested').toList();
      final items = all.where((x) {
        final st = '${x['status']}';
        if (tab == 1) return st == 'requested';
        if (tab == 2) return _active.contains(st);
        if (tab == 3) return st == 'closed';
        return st != 'declined';
      }).toList();
      return [
        agencyChips(const ['الكل', 'جديد', 'نشط', 'مكتمل'], tab, (v) => setState(() => tab = v)),
        const SizedBox(height: 10),
        if (items.isEmpty) emptyState('لا توجد طلبات.'),
        for (final x in items) _row(c, x, r),
      ];
    },
  );

  Widget _row(BuildContext c, Map<String, dynamic> x, Future<void> Function() r) {
    final i = (x['incident'] as Map?) ?? {};
    final st = '${x['status']}';
    final closed = st == 'closed';
    final review = closed && i['status'] != 'closed';
    final isNew = st == 'requested';
    Future<void> go() async {
      await openPage(c, isNew ? EmsNewMission(id: '${x['id']}') : closed ? EmsCompleted(id: '${x['id']}') : EmsMission(id: '${x['id']}'));
      await r();
    }
    return Semantics(
      button: true, label: '#${i['seq']} ${shown(i['area'])}', onTap: go, excludeSemantics: true,
      child: EdgeCard(
        '${shown(i['area'])} · #${i['seq']}',
        subtitle: closed ? '${_eAgo(x['report']?['at'] ?? x['createdAt'])} · ${shown(x['report']?['outcome'])}' : '${statusName(st)} · ${_eAgo(x['createdAt'])}',
        edge: closed ? _green : _red,
        chip: review ? 'قيد المراجعة' : closed ? 'مكتمل' : isNew ? 'جديد' : 'نشط',
        chipColor: review ? const Color(0xFFFFF0D0) : closed ? const Color(0xFFDDF3E8) : const Color(0xFFFCE0E4),
        onTap: go,
      ),
    );
  }
}

class EmsCompleted extends StatelessWidget {
  final String id;
  const EmsCompleted({super.key, required this.id});
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'طلب مكتمل',
    titleFrom: (d) => 'طلب مكتمل · #${((d['dispatch'] as Map?)?['incident'] as Map?)?['seq'] ?? ''}',
    failTitle: 'تعذّر تحميل الطلب',
    load: () => Api.call('GET', '/dispatches/$id'),
    content: (c, d, r) {
      final dp = d['dispatch'] as Map<String, dynamic>;
      final i = (dp['incident'] as Map?) ?? {};
      final rep = (dp['report'] as Map?) ?? {};
      final closedByOfficer = i['status'] == 'closed';
      final a = DateTime.tryParse('${_hist(dp, 'accepted')?['at']}');
      final z = DateTime.tryParse('${rep['at'] ?? _hist(dp, 'closed')?['at']}');
      final mins = a == null || z == null ? null : z.difference(a).inMinutes;
      final injured = rep['injured'], deaths = rep['deaths'];
      return [
        _eTimeline([
          ('تم القبول', _eTime(_hist(dp, 'accepted')?['at']), 2),
          ('وصلنا الموقع', _eTime(_hist(dp, 'arrived')?['at']), _hist(dp, 'arrived') != null ? 2 : 0),
          ('تم الإسعاف', _eTime(rep['at'] ?? _hist(dp, 'closed')?['at']), 2),
          ('أُغلق الحادث', closedByOfficer ? _eTime((i['closure'] as Map?)?['at']) : 'بانتظار الضابط', closedByOfficer ? 2 : 1),
        ]),
        const SizedBox(height: 10),
        agencyRows([
          ['المكان', shown(i['area'])],
          ['النتيجة', rep['outcome'] == null || '${rep['outcome']}'.isEmpty ? 'غير متاح' : '${rep['outcome']}'],
          ['المدة', mins == null ? 'غير متاح' : _eDur(mins)],
          ['المصابين · المتوفون', injured == null && deaths == null ? 'غير متاح' : '${injured ?? 0} · ${deaths ?? 0}'],
          if ('${rep['hospital'] ?? ''}'.isNotEmpty) ['المستشفى', '${rep['hospital']}'],
        ]),
      ];
    },
    bottom: (c, d, r) => [primary('رجوع', () => Navigator.of(c).pop())],
  );
}

// ---------------------------------------------------------------- updates

class EmsUpdates extends StatefulWidget {
  const EmsUpdates({super.key});
  @override
  State<EmsUpdates> createState() => _EmsUpdatesState();
}

void _emsNotifResult(BuildContext c, Map<String, dynamic> n, List<Map<String, dynamic>> dispatches) {
  final data = (n['data'] as Map?)?.cast<String, dynamic>() ?? const {};
  final kind = '${data['kind'] ?? ''}';
  final body = shown(n['body']);
  Map<String, dynamic> findD() => dispatches.firstWhere((x) => x['id'] == data['dispatchId'] || x['incidentId'] == data['incidentId'], orElse: () => const {});
  if (kind == 'cancel') {
    Navigator.of(c).push(MaterialPageRoute<void>(builder: (ctx) => ResultScreen(ok: false, warn: true, glow: true, title: 'تم إلغاء الطلب', subtitle: body, actionLabel: 'تم', onAction: () => Navigator.of(ctx).pop())));
  } else if (kind == 'revision') {
    Navigator.of(c).push(MaterialPageRoute<void>(builder: (ctx) => ResultScreen(ok: false, warn: true, glow: true, title: 'الضابط طلب تعديل', subtitle: body, actionLabel: 'تعديل التقرير', onAction: () {
      Navigator.of(ctx).pop();
      final d = findD();
      if (d.isNotEmpty) openPage(c, EmsFinish(id: '${d['id']}', dispatch: d));
    }, secondaryLabel: 'لاحقًا', onSecondary: () => Navigator.of(ctx).pop())));
  } else if (kind == 'closed') {
    Navigator.of(c).push(MaterialPageRoute<void>(builder: (ctx) => ResultScreen(ok: true, glow: true, title: 'تم إغلاق الحادث', subtitle: body, actionLabel: 'تم', onAction: () => Navigator.of(ctx).pop())));
  } else if (kind == 'reopen') {
    Navigator.of(c).push(MaterialPageRoute<void>(builder: (ctx) => ResultScreen(ok: false, warn: true, glow: true, title: 'تمت إعادة فتح الحادث', subtitle: body, actionLabel: 'فتح المهمة', onAction: () {
      Navigator.of(ctx).pop();
      final d = findD();
      if (d.isNotEmpty) openPage(c, EmsMission(id: '${d['id']}'));
    }, secondaryLabel: 'لاحقًا', onSecondary: () => Navigator.of(ctx).pop())));
  }
}

class _EmsUpdatesState extends State<EmsUpdates> {
  int tab = 0;
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'التحديثات',
    root: true,
    failTitle: 'تعذّر تحميل التحديثات',
    load: () async {
      final n = await Api.call('GET', '/notifications');
      final d = await Api.call('GET', '/dispatches');
      return {'n': n['notifications'], 'd': d['dispatches']};
    },
    content: (c, d, r) {
      final uid = Api.user?['id'];
      final officer = (d['n'] as List).cast<Map<String, dynamic>>();
      final mine = (d['d'] as List).cast<Map<String, dynamic>>().where((x) => x['teamId'] == uid);
      final sent = <Map<String, dynamic>>[
        for (final x in mine)
          for (final u in (x['updates'] as List? ?? []).cast<Map>()) {'text': '${u['notes']}', 'at': u['at'], 'update': u},
      ]..sort((a, b) => '${b['at']}'.compareTo('${a['at']}'));
      return [
        agencyChips(const ['الكل', 'من الضابط', 'منّي'], tab, (v) => setState(() => tab = v)),
        const SizedBox(height: 10),
        if (tab == 0 && officer.isEmpty && sent.isEmpty) emptyState('لا توجد تحديثات.'),
        if (tab == 1 && officer.isEmpty) emptyState('لا توجد رسائل من الضابط.'),
        if (tab == 2 && sent.isEmpty) emptyState('لا توجد تحديثات مرسلة.'),
        if (tab == 0 || tab == 2)
          for (final u in sent)
            Semantics(
              button: true, label: 'تم إرسال تحديث طبي', onTap: () => openPage(c, EmsUpdateDetails(update: Map<String, dynamic>.from(u['update'] as Map))), excludeSemantics: true,
              child: EdgeCard('تم إرسال تحديث طبي', subtitle: '${_eAgo(u['at'])} · أُرسل', edge: _green, chip: 'تم', chipColor: const Color(0xFFDDF3E8), onTap: () => openPage(c, EmsUpdateDetails(update: Map<String, dynamic>.from(u['update'] as Map)))),
            ),
        if (tab != 2)
          for (final n in officer)
            EdgeCard('${shown(n['title'])}: ${shown(n['body'])}', subtitle: _eAgo(n['at']), edge: '${n['title']}'.contains('إلغاء') || '${(n['data'] as Map? ?? {})['kind']}' == 'revision' ? _amber2 : _red, chip: '${n['title']}'.contains('إلغاء') ? 'مُلغي' : 'رسالة', chipColor: '${n['title']}'.contains('إلغاء') || '${(n['data'] as Map? ?? {})['kind']}' == 'revision' ? const Color(0xFFFFF0D0) : const Color(0xFFFCE0E4), onTap: '${(n['data'] as Map? ?? {})['kind']}' == '' ? null : () => _emsNotifResult(c, n, (d['d'] as List).cast<Map<String, dynamic>>())),
      ];
    },
  );
}

// ---------------------------------------------------------------- account

class EmsAccount extends StatelessWidget {
  final Future<void> Function() onLogout;
  const EmsAccount({super.key, required this.onLogout});
  @override
  Widget build(BuildContext context) {
    final name = '${Api.user?['name'] ?? ''}';
    Widget row(String t, VoidCallback on) => Semantics(button: true, label: t, onTap: on, child: InkWell(onTap: on, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15), child: Row(children: [const Icon(Icons.chevron_left, size: 18, color: Tf.muted), const Spacer(), Text(t, style: const TextStyle(fontWeight: FontWeight.w800, fontVariations: _w800, fontSize: 14))]))));
    return AgencyScreen(
      title: '',
      root: true,
      lead: Row(children: [
        CircleAvatar(radius: 22, backgroundColor: const Color(0xFF2E5B4A), child: Text(_eInitials(name), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13))),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('بيانات الفريق', style: TextStyle(color: Tf.muted, fontSize: 12.5)),
          Text(name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, fontVariations: _w800, color: Tf.ink)),
        ])),
      ]),
      content: (c, _, r) => [
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
          child: Column(children: [
            row('معلومات الفريق', () => openPage(c, const EmsTeamInfo())),
            const Divider(height: 1, color: Color(0xFFF0EAE1)),
            row('الإشعارات', () => openPage(c, const EmsNotifPrefs())),
          ]),
        ),
      ],
      bottom: (c, _, r) => [
        AgencyGhost('تسجيل خروج', () async {
          if (await _eSheet(c, 'تسجيل الخروج؟', 'هتحتاج تدخل تاني', 'تأكيد')) await onLogout();
        }),
      ],
    );
  }
}

class EmsTeamInfo extends StatelessWidget {
  const EmsTeamInfo({super.key});
  @override
  Widget build(BuildContext context) {
    final u = Api.user ?? {};
    final t = (u['team'] as Map?) ?? {};
    String v(dynamic x) => x == null || '$x'.isEmpty ? 'غير متاح' : '$x';
    return AgencyScreen(
      title: 'معلومات الفريق',
      content: (c, _, r) => [
        agencyRows([
          ['الفريق', v(u['name'])],
          ['الجهة', v(t['authority'])],
          ['الأفراد', v(t['members'])],
          ['المركبة', v(t['vehicle'])],
        ]),
        agencyNote('تعديل بيانات الفريق بتواصل مع إدارة النظام.'),
      ],
      bottom: (c, _, r) => [primary('رجوع', () => Navigator.of(c).pop())],
    );
  }
}

class EmsNotifPrefs extends StatefulWidget {
  const EmsNotifPrefs({super.key});
  @override
  State<EmsNotifPrefs> createState() => _EmsNotifPrefsState();
}

class _EmsNotifPrefsState extends State<EmsNotifPrefs> {
  static const items = [('newMissions', 'طلبات إسعاف جديدة'), ('officerMessages', 'رسائل الضابط'), ('cancelAlerts', 'إلغاء الطلبات'), ('criticalSound', 'الصوت الحرج')];
  late final Map<String, bool> v = {for (final i in items) i.$1: ((Api.user?['prefs'] as Map?)?[i.$1] ?? true) == true};
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'الإشعارات',
    content: (c, _, r) => [for (final i in items) _eSwitch(i.$2, v[i.$1]!, (x) => setState(() => v[i.$1] = x))],
    bottom: (c, _, r) => [
      primary('حفظ', () async {
        try {
          final res = await Api.call('PUT', '/me/prefs', {'prefs': v});
          Api.user = {...?Api.user, 'prefs': res['prefs']};
          await Api.persistSession();
          if (c.mounted) {
            await Navigator.of(c).pushReplacement(MaterialPageRoute<void>(builder: (ctx) => ResultScreen(
              ok: true, glow: true, title: 'تم حفظ الإعدادات', subtitle: 'تم تحديث تفضيلات الإشعارات',
              actionLabel: 'رجوع للفريق', onAction: () => Navigator.of(ctx).pop(),
            )));
          }
        } on ApiError catch (e) {
          if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(e.message)));
        }
      }),
    ],
  );
}

/// The signed-in team's base [lat, lon] from its profile, or null when unknown.
List<double>? _teamBase() {
  final b = (Api.user?['team'] as Map?)?['base'] as Map?;
  final la = (b?['lat'] as num?)?.toDouble(), lo = (b?['lon'] as num?)?.toDouble();
  return la == null || lo == null ? null : [la, lo];
}
