// ignore_for_file: use_build_context_synchronously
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

String _fAgo(dynamic iso) {
  final d = DateTime.tryParse(iso?.toString() ?? '');
  if (d == null) return '';
  final m = DateTime.now().toUtc().difference(d.toUtc()).inMinutes;
  if (m < 1) return 'الآن';
  if (m < 60) return 'منذ $m د';
  if (m < 1440) return 'منذ ${m ~/ 60} س';
  return 'منذ ${m ~/ 1440} يوم';
}

String _fTime(dynamic iso) {
  final d = DateTime.tryParse('$iso')?.toLocal();
  if (d == null) return '';
  return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

String _fDur(int m) => m < 1 ? 'أقل من دقيقة' : m < 60 ? '$m دقيقة' : '${m ~/ 60} س ${m % 60} د';

final ffRev = ValueNotifier<int>(0);

const _active = ['accepted', 'enroute', 'arrived', 'controlled'];

Map? _hist(Map d, String status) {
  for (final h in (d['history'] as List? ?? [])) {
    if (h is Map && h['status'] == status) return h;
  }
  return null;
}

Widget _fIcon(IconData ic, Color a, Color b) => Center(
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

Widget _fNotice(String title, String sub) => Column(children: [
  const SizedBox(height: 14),
  Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, fontVariations: [FontVariation('wght', 900)], color: Tf.ink)),
  const SizedBox(height: 10),
  Text(sub, textAlign: TextAlign.center, style: const TextStyle(color: Tf.muted, fontSize: 14, height: 1.6)),
  const SizedBox(height: 18),
]);

Future<void> _fResult(BuildContext c, String title, String sub, String action, {bool ok = true, bool? light, bool warn = false, List<(String, String)> rows = const [], VoidCallback? onAction, String? second, VoidCallback? onSecond, int pops = 0, int secondPops = 0}) =>
    Navigator.of(c).push(MaterialPageRoute<void>(builder: (ctx) => ResultScreen(
      ok: ok, light: light ?? !ok, warn: warn, title: title, subtitle: sub, glow: true, actionLabel: action, rows: rows,
      onAction: () { ffRev.value++; if (pops > 0) { for (var k = 0; k < pops; k++) { Navigator.of(ctx).pop(); } } else { Navigator.of(ctx).popUntil((r) => r.isFirst); } onAction?.call(); },
      secondaryLabel: second,
      onSecondary: onSecond == null ? null : () { if (secondPops > 0) { for (var k = 0; k < secondPops; k++) { Navigator.of(ctx).pop(); } } else { Navigator.of(ctx).popUntil((r) => r.isFirst); } onSecond(); },
    )));

Future<bool> _fSheet(BuildContext c, String title, String sub, String ok) async => await showModalBottomSheet<bool>(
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

InputDecoration _fDeco([String? hint]) => InputDecoration(hintText: hint, filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none));

Widget _fLabel(String t) => Padding(padding: const EdgeInsets.only(top: 14, bottom: 8), child: Text(t, style: const TextStyle(fontSize: 12.5, color: Tf.muted)));

Widget _fSteps(int n) => Padding(
  padding: const EdgeInsets.only(bottom: 14),
  child: Row(textDirection: TextDirection.rtl, children: [
    for (var i = 0; i < 3; i++) Expanded(child: Container(height: 4, margin: const EdgeInsets.symmetric(horizontal: 3), decoration: BoxDecoration(color: i < n ? Tf.orangeB : const Color(0xFFE5DCCF), borderRadius: BorderRadius.circular(4)))),
  ]),
);

Widget _fSwitch(String t, bool v, ValueChanged<bool> on) => Container(
  margin: const EdgeInsets.only(top: 8),
  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
  child: Row(children: [
    Semantics(toggled: v, label: t, child: Switch(value: v, onChanged: on, activeTrackColor: Tf.orangeB)),
    const Spacer(),
    Text(t, style: const TextStyle(fontWeight: FontWeight.w800, fontVariations: _w800, fontSize: 14)),
  ]),
);

Widget _fTimeline(List<(String, String, int)> steps) => Container(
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

// ---------------------------------------------------------------- shell

class FirefighterHome extends StatefulWidget {
  final AppFlow flow;
  const FirefighterHome(this.flow, {super.key});
  @override
  State<FirefighterHome> createState() => _FirefighterHomeState();
}

class _FirefighterHomeState extends State<FirefighterHome> {
  int selected = 0;
  Future<void> logout() async {
    await Api.logout();
    widget.flow.history.clear();
    widget.flow.go(const Loc('shared', 11), push: false);
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      FfHomeTab(goTasks: () => setState(() => selected = 1)),
      const FfTasks(),
      const FfUpdates(),
      FfAccount(onLogout: logout),
    ];
    return PopScope(
      canPop: selected == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) setState(() => selected = 0);
      },
      child: Scaffold(
        body: ValueListenableBuilder<int>(valueListenable: ffRev, builder: (_, rev, __) => KeyedSubtree(key: ValueKey('ff:$selected:$rev'), child: pages[selected])),
        bottomNavigationBar: PillNav(
          selected: selected,
          onSelected: (v) => setState(() => selected = v),
          labels: const ['الرئيسية', 'المهام', 'التحديثات', 'الفريق'],
          icons: const [Icons.home_outlined, Icons.description_outlined, Icons.notifications_outlined, Icons.person_outline],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- home

class FfHomeTab extends StatefulWidget {
  final VoidCallback goTasks;
  const FfHomeTab({super.key, required this.goTasks});
  @override
  State<FfHomeTab> createState() => _FfHomeTabState();
}

class _FfHomeTabState extends State<FfHomeTab> {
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
      failTitle: 'تعذّر تحميل المهام',
      load: () => Api.call('GET', '/dispatches'),
      lead: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('وحدة الاستجابة', style: TextStyle(color: Tf.muted, fontSize: 12.5)),
          Text(name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, fontVariations: _w800, color: Tf.ink)),
        ])),
        const SizedBox(width: 12),
        CircleAvatar(radius: 22, backgroundColor: const Color(0xFF2E5B4A), child: Text(_fInitials(name), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13))),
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
        Widget statsRow() => Row(textDirection: TextDirection.rtl, children: [stat('$todayN', 'مهام اليوم'), stat('${act.length}', 'نشطة'), stat('$done', 'مكتملة')]);
        Widget history() => Padding(padding: const EdgeInsets.only(top: 12), child: AgencyGhost('سجل المهام', widget.goTasks));
        return [
          agencyChips(_labels, idx, (v) => setAvail(c, _states[v], r)),
          const SizedBox(height: 10),
          if (avail == 'busy' || avail == 'off') ...[
            const SizedBox(height: 14),
            _fIcon(Icons.warning_amber_rounded, const Color(0xFFF2B233), const Color(0xFFE08A12)),
            _fNotice(avail == 'busy' ? 'الفريق مشغول' : 'الفريق خارج الخدمة', avail == 'busy' ? 'الفريق غير جاهز لاستلام مهام جديدة حاليًا' : 'لن يتم إسناد مهام جديدة لحد ما تفعّل الإتاحة'),
            statsRow(),
            if (act.isNotEmpty) _missionCard(c, act.first, r, current: true),
            history(),
          ] else if (pending.isNotEmpty && act.isEmpty && fresh.isEmpty) ...[
            const SizedBox(height: 14),
            _fIcon(Icons.warning_amber_rounded, const Color(0xFFF2B233), const Color(0xFFE08A12)),
            _fNotice('التقرير قيد المراجعة', 'انتهت الاستجابة، بانتظار قرار الضابط'),
            statsRow(),
            const SizedBox(height: 12),
            AgencyGhost('متابعة التقرير', () async { await openPage(c, FfCompleted(id: '${pending.first['id']}')); await r(); }),
          ] else ...[
            if (act.isNotEmpty || fresh.isNotEmpty) ...[statsRow(), const SizedBox(height: 12)],
            if (act.isNotEmpty) ...[IncidentMapCard(severity: (act.first['incident'] as Map?)?['severity'], lat: ((act.first['incident'] as Map?)?['lat'] as num?)?.toDouble(), lon: ((act.first['incident'] as Map?)?['lon'] as num?)?.toDouble()), _missionCard(c, act.first, r, current: true)]
            else if (fresh.isNotEmpty) ...[IncidentMapCard(severity: (fresh.first['incident'] as Map?)?['severity'], lat: ((fresh.first['incident'] as Map?)?['lat'] as num?)?.toDouble(), lon: ((fresh.first['incident'] as Map?)?['lon'] as num?)?.toDouble()), _missionCard(c, fresh.first, r, current: false)]
            else ...[
              const SizedBox(height: 24),
              _fIcon(Icons.check_rounded, _green, const Color(0xFF1F8A63)),
              _fNotice('مفيش مهام حاليًا', 'الفريق جاهز — هنبلغك أول ما توصل مهمة'),
              statsRow(),
            ],
            if (act.isEmpty && fresh.isEmpty) history(),
          ],
        ];
      },
    );
  }

  Widget _missionCard(BuildContext c, Map<String, dynamic> d, Future<void> Function() r, {required bool current}) {
    final i = (d['incident'] as Map?) ?? {};
    Future<void> go() async {
      await openPage(c, current ? FfMission(id: '${d['id']}') : FfNewMission(id: '${d['id']}'));
      await r();
    }
    return Semantics(
      button: true,
      label: '${current ? 'مهمة جارية' : 'مهمة جديدة'} #${i['seq']}',
      onTap: go,
      excludeSemantics: true,
      child: EdgeCard(
        '${current ? 'مهمة جارية' : 'مهمة جديدة'} · #${i['seq']}',
        subtitle: '${shown(i['area'])} · ${current ? statusName(d['status']) : _fAgo(d['createdAt'])}',
        edge: _red,
        chip: current ? 'جارية' : 'عاجل',
        chipColor: const Color(0xFFFCE0E4),
        onTap: go,
      ),
    );
  }
}

String _fInitials(String n) {
  final p = n.trim().split(RegExp(r'\s+'));
  return p.length > 1 ? '${p[0][0]}.${p[1][0]}' : (n.isEmpty ? '؟' : n[0]);
}

// ---------------------------------------------------------------- new mission

const _sevNames = {'critical': 'حرجة', 'high': 'عالية', 'medium': 'متوسطة', 'low': 'منخفضة'};

class FfNewMission extends StatelessWidget {
  final String id;
  const FfNewMission({super.key, required this.id});
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'مهمة جديدة',
    failTitle: 'تعذّر تحميل المهمة',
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
          ['المصدر', 'تأكيد الضابط'],
        ]),
        agencyNote('بلاغ مواطن أكّده الضابط.'),
      ];
    },
    bottom: (c, d, r) {
      final dp = d['dispatch'] as Map<String, dynamic>;
      final i = (dp['incident'] as Map?) ?? {};
      return [
        primary('قبول المهمة', () async {
          try {
            await Api.call('POST', '/dispatches/$id/status', {'status': 'accepted'});
            if (!c.mounted) return;
            await Navigator.of(c).pushReplacement(MaterialPageRoute<void>(builder: (_) => FfMission(id: id)));
          } on ApiError catch (_) {
            if (!c.mounted) return;
            await Navigator.of(c).pushReplacement(MaterialPageRoute<void>(builder: (ctx) => ResultScreen(ok: false, light: true, glow: true, title: 'اتلغت المهمة', subtitle: 'المهمة اتقبلت من فريق تاني أو الضابط لغاها', actionLabel: 'رجوع', onAction: () => Navigator.of(ctx).popUntil((x) => x.isFirst))));
          }
        }),
        AgencyGhost('تفاصيل الحادث', () => openPage(c, FfIncidentDetails(incident: Map<String, dynamic>.from(i)))),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Material(
            color: const Color(0xFFFCE9E9),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: Color(0xFFF2C4C4))),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => openPage(c, FfReject(id: id)),
              child: const SizedBox(height: 52, child: Center(child: Text('رفض المهمة', style: TextStyle(color: Color(0xFFC2304A), fontWeight: FontWeight.w800, fontSize: 15)))),
            ),
          ),
        ),
      ];
    },
  );
}

class FfIncidentDetails extends StatelessWidget {
  final Map<String, dynamic> incident;
  const FfIncidentDetails({super.key, required this.incident});
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'تفاصيل الحادث',
    content: (c, _, r) => [
      agencyRows([
        ['النوع', shown(incident['type'])],
        ['الخطورة', _sevNames[incident['severity']] ?? 'غير محددة'],
        ['الموقع', shown(incident['area'])],
        ['عدد الأشخاص في خطر', 'غير متاح'],
        ['الوصف', incident['notes'] == null || '${incident['notes']}'.isEmpty ? 'لا يوجد وصف' : '${incident['notes']}'],
      ]),
      agencyNote('بلاغ مواطن أكّده الضابط — رصد VIIRS غير متصل في النسخة الحالية.'),
    ],
    bottom: (c, _, r) => [primary('رجوع', () => Navigator.of(c).pop())],
  );
}

class FfReject extends StatefulWidget {
  final String id;
  const FfReject({super.key, required this.id});
  @override
  State<FfReject> createState() => _FfRejectState();
}

class _FfRejectState extends State<FfReject> {
  static const reasons = ['الفريق مشغول', 'عطل بالمركبة', 'بعيد جدًا', 'أخرى'];
  int pick = -1;
  final notes = TextEditingController();
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'رفض المهمة',
    content: (c, _, r) => [
      _fLabel('سبب الرفض'),
      agencyChips(reasons, pick, (v) => setState(() => pick = v)),
      _fLabel('ملاحظات'),
      TextField(controller: notes, maxLines: 3, decoration: _fDeco('اكتب ملاحظات (اختياري)')),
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
          if (c.mounted) await _fResult(c, 'تم إبلاغ الضابط', 'هيتم تحويل المهمة لفريق تاني', 'الرئيسية', ok: false, warn: true);
        } on ApiError catch (e) {
          if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(e.message)));
        }
      }),
      AgencyGhost('رجوع', () => Navigator.of(c).pop()),
    ],
  );
}

// ---------------------------------------------------------------- mission

class FfMission extends StatelessWidget {
  final String id;
  const FfMission({super.key, required this.id});

  Future<void> advance(BuildContext c, String status, Future<void> Function() r, {String? title, String? sub, List<(String, String)> rows = const []}) async {
    try {
      await Api.call('POST', '/dispatches/$id/status', {'status': status});
      await r();
      if (title != null && c.mounted) {
        await _fResult(c, title, sub ?? '', 'تقييم الحريق', rows: rows, pops: 1);
      }
    } on ApiError catch (e) {
      if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'المهمة',
    failTitle: 'تعذّر تحميل المهمة',
    load: () => Api.call('GET', '/dispatches/$id'),
    content: (c, d, r) {
      final dp = d['dispatch'] as Map<String, dynamic>;
      final i = (dp['incident'] as Map?) ?? {};
      final st = '${dp['status']}';
      final order = ['accepted', 'enroute', 'arrived', 'controlled'];
      final at = order.indexOf(st);
      String t(String s) => _fTime(_hist(dp, s)?['at']);
      final steps = <(String, String, int)>[
        ('تم القبول', t('accepted'), 2),
        ('في الطريق', t('enroute'), at >= 1 ? 2 : at == 0 ? 1 : 0),
        ('وصلنا', t('arrived'), at >= 2 ? 2 : at == 1 ? 1 : 0),
        ('جاري الإخماد', '', at >= 3 ? 2 : at == 2 ? 1 : 0),
        ('تحت السيطرة', t('controlled'), at >= 3 ? 2 : 0),
      ];
      final started = DateTime.tryParse('${_hist(dp, 'accepted')?['at']}');
      final mins = started == null ? 0 : DateTime.now().toUtc().difference(started.toUtc()).inMinutes;
      final res = (dp['resources'] as List? ?? []).cast<Map>();
      return [
        Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('#${i['seq']} · ${shown(i['area'])}', style: const TextStyle(color: _red, fontWeight: FontWeight.w800, fontSize: 15))),
        if (i['lat'] != null && i['lon'] != null) ...[
          IncidentMapCard(severity: i['severity'], lat: (i['lat'] as num?)?.toDouble(), lon: (i['lon'] as num?)?.toDouble()),
          const SizedBox(height: 10),
        ],
        _fTimeline(steps),
        const SizedBox(height: 10),
        agencyRows([
          ['مدة الاستجابة', _fDur(mins)],
          ['الفريق', '${Api.user?['name'] ?? ''}'],
        ]),
        for (final x in res.reversed)
          Semantics(
            button: true, label: 'طلب ${shown(x['type'])}', onTap: () => openPage(c, FfResourceTrack(rid: '${x['id']}', did: id)), excludeSemantics: true,
            child: EdgeCard('طلب ${shown(x['type'])}', subtitle: '${_fAgo(x['at'])} · ${statusName(x['status'])}', edge: _amber2, chip: statusName(x['status']), chipColor: const Color(0xFFFFF0D0), onTap: () async { await openPage(c, FfResourceTrack(rid: '${x['id']}', did: id)); await r(); }),
          ),
      ];
    },
    bottom: (c, d, r) {
      final dp = d['dispatch'] as Map<String, dynamic>;
      final st = '${dp['status']}';
      final i = (dp['incident'] as Map?) ?? {};
      return [
        if (st == 'accepted') primary('في الطريق', () => advance(c, 'enroute', r)),
        if (st == 'enroute') primary('وصلنا الموقع', () {
          final t0 = DateTime.tryParse('${_hist(dp, 'accepted')?['at']}');
          final mins = t0 == null ? 0 : DateTime.now().toUtc().difference(t0.toUtc()).inMinutes;
          advance(c, 'arrived', r, title: 'تم تسجيل الوصول', sub: 'الضابط والمواطن اتبلّغوا', rows: [('الموقع', shown(i['area'])), ('مدة الوصول', _fDur(mins))]);
        }),
        if (st == 'arrived' || st == 'controlled') ...[
          primary('تحديث ميداني', () async { await openPage(c, FfFieldUpdate(id: id)); await r(); }),
          if (st == 'arrived') AgencyGhost('تحت السيطرة', () => advance(c, 'controlled', r)),
          const SizedBox(height: 6),
          AgencyGhost('طلب موارد إضافية', () async { await openPage(c, FfResourceRequest(id: id, area: '${i['area']}')); await r(); }),
          const SizedBox(height: 6),
          AgencyGhost('إنهاء الاستجابة', () async { await openPage(c, FfFinish(id: id, dispatch: dp)); await r(); }),
        ],
      ];
    },
  );
}

class FfFieldUpdate extends StatefulWidget {
  final String id;
  const FfFieldUpdate({super.key, required this.id});
  @override
  State<FfFieldUpdate> createState() => _FfFieldUpdateState();
}

class _FfFieldUpdateState extends State<FfFieldUpdate> {
  static const fire = ['مشتعل', 'ينتشر', 'تحت السيطرة', 'تم الإخماد'];
  static const spread = ['ثابت', 'يزيد', 'يقل'];
  int f = 0, s = 0;
  bool trapped = false, hazard = false;
  final notes = TextEditingController();

  Future<void> send(BuildContext c) async {
    final text = [fire[f], 'الانتشار ${spread[s]}', if (trapped) 'ناس محاصرين', if (hazard) 'خطر غاز أو انفجار', if (notes.text.trim().isNotEmpty) notes.text.trim()].join(' · ');
    try {
      Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => const Scaffold(backgroundColor: Color(0xFF1A0F10), body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [CircularProgressIndicator(color: Tf.orangeB), SizedBox(height: 24), Text('جاري إرسال التحديث', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800))])))));
      await Api.call('POST', '/dispatches/${widget.id}/updates', {'notes': text, 'fireState': fire[f], 'spread': spread[s], 'trapped': trapped, 'hazard': hazard});
      if (!c.mounted) return;
      Navigator.of(c).pop();
      await _fResult(c, 'تم إرسال التحديث', 'الضابط شافه واتحدّثت حالة الحادث', 'العودة للمهمة', pops: 2, second: 'سجل التحديثات', onSecond: () => openPage(c, const FfUpdates()));
    } catch (e) {
      if (!c.mounted) return;
      Navigator.of(c).pop();
      await _fResult(c, 'فشل إرسال التحديث', 'الاتصال ضعيف — اتحفظ التحديث', 'إعادة المحاولة', ok: false, pops: 1, onAction: () => send(c), second: 'رجوع', secondPops: 1, onSecond: () {});
    }
  }

  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'تحديث ميداني',
    content: (c, _, r) => [
      _fLabel('حالة الحريق'),
      agencyChips(fire, f, (v) => setState(() => f = v)),
      _fLabel('الانتشار'),
      agencyChips(spread, s, (v) => setState(() => s = v)),
      _fSwitch('ناس محاصرين', trapped, (v) => setState(() => trapped = v)),
      _fSwitch('خطر غاز أو انفجار', hazard, (v) => setState(() => hazard = v)),
      _fLabel('ملاحظات'),
      TextField(controller: notes, maxLines: 3, decoration: _fDeco('اكتب ملاحظات (اختياري)')),
    ],
    bottom: (c, _, r) => [primary('إرسال التحديث', () => send(c))],
  );
}

// ---------------------------------------------------------------- resources

class FfResourceRequest extends StatefulWidget {
  final String id, area;
  const FfResourceRequest({super.key, required this.id, required this.area});
  @override
  State<FfResourceRequest> createState() => _FfResourceRequestState();
}

class _FfResourceRequestState extends State<FfResourceRequest> {
  static const needs = ['مركبة إطفاء', 'أفراد', 'معدات', 'إسعاف'];
  int step = 0, need = 0, pri = 1;
  final details = TextEditingController();
  @override
  Widget build(BuildContext context) => AgencyScreen(
    key: ValueKey('rr$step'),
    title: step == 0 ? 'طلب موارد' : 'مراجعة الطلب',
    content: (c, _, r) => [
      _fSteps(step == 0 ? 1 : 2),
      if (step == 0) ...[
        _fLabel('الاحتياج'),
        agencyChips(needs, need, (v) => setState(() => need = v)),
        _fLabel('الأولوية'),
        agencyChips(const ['عاجل', 'عادي'], pri, (v) => setState(() => pri = v)),
        _fLabel('تفاصيل'),
        TextField(controller: details, maxLines: 2, decoration: _fDeco('مثال: مركبة إضافية + 4 أفراد')),
      ] else ...[
        agencyRows([
          ['الاحتياج', needs[need]],
          ['الأولوية', pri == 0 ? 'عاجل' : 'عادي'],
          ['الموقع', widget.area],
          if (details.text.trim().isNotEmpty) ['التفاصيل', details.text.trim()],
        ]),
        agencyNote('الطلب بيروح للضابط والجهة الحكومية للموافقة.'),
      ],
    ],
    bottom: (c, _, r) => [
      if (step == 0) primary('التالي', () => setState(() => step = 1)) else ...[
        primary('إرسال الطلب', () async {
          try {
            final res = await Api.call('POST', '/dispatches/${widget.id}/resources', {'type': needs[need], 'quantity': 1, 'priority': pri == 0 ? 'urgent' : 'normal', 'notes': details.text.trim()});
            if (!c.mounted) return;
            await Navigator.of(c).pushReplacement(MaterialPageRoute<void>(builder: (_) => FfResourceTrack(rid: '${(res['resource'] as Map)['id']}', did: widget.id)));
          } on ApiError catch (e) {
            if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(e.message)));
          }
        }),
        AgencyGhost('تعديل', () => setState(() => step = 0)),
      ],
    ],
  );
}

class FfResourceTrack extends StatelessWidget {
  final String rid, did;
  const FfResourceTrack({super.key, required this.rid, required this.did});
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'طلب #${rid.length > 6 ? rid.substring(rid.length - 5) : rid}',
    failTitle: 'تعذّر تحميل الطلب',
    load: () async {
      final d = await Api.call('GET', '/dispatches/$did');
      final list = ((d['dispatch'] as Map)['resources'] as List).cast<Map>();
      return {'r': list.firstWhere((x) => x['id'] == rid)};
    },
    content: (c, d, r) {
      final x = d['r'] as Map;
      final st = '${x['status']}';
      final decided = st != 'requested';
      final ok = ['accepted', 'partial', 'fulfilled'].contains(st);
      return [
        _fTimeline([
          ('تم الإرسال', _fTime(x['at']), 2),
          ('مراجعة الضابط', decided ? _fTime(x['decidedAt']) : '', decided ? 2 : 1),
          ('موافقة الجهة', st == 'fulfilled' ? _fTime(x['fulfilledAt']) : '', st == 'fulfilled' ? 2 : ok ? 1 : 0),
          ('الدعم في الطريق', '', st == 'fulfilled' ? 2 : 0),
        ]),
        const SizedBox(height: 10),
        agencyRows([
          ['الاحتياج', shown(x['type'])],
          ['الحالة', statusName(st)],
          if ('${x['decisionNotes'] ?? ''}'.isNotEmpty) ['ملاحظات القرار', '${x['decisionNotes']}'],
        ]),
      ];
    },
    bottom: (c, d, r) {
      final x = d['r'] as Map;
      final st = '${x['status']}';
      return [
        if (st == 'accepted' || st == 'partial' || st == 'fulfilled') primary('عرض النتيجة', () => _fResult(c, 'تمت الموافقة', '${shown(x['type'])} · الكمية المعتمدة ${x['approvedQuantity'] ?? x['quantity']}', 'العودة للمهمة', pops: 1)),
        if (st == 'declined') primary('عرض النتيجة', () => _fResult(c, 'تم رفض الطلب', '${'${x['decisionNotes'] ?? ''}'.isEmpty ? 'مفيش وحدات متاحة حاليًا' : x['decisionNotes']}', 'طلب بديل', ok: false, pops: 1)),
        AgencyGhost('العودة للمهمة', () => Navigator.of(c).pop()),
      ];
    },
  );
}

// ---------------------------------------------------------------- finish

class FfFinish extends StatefulWidget {
  final String id;
  final Map<String, dynamic> dispatch;
  const FfFinish({super.key, required this.id, required this.dispatch});
  @override
  State<FfFinish> createState() => _FfFinishState();
}

class _FfFinishState extends State<FfFinish> {
  static const outcomes = ['تم الإخماد', 'تحت السيطرة', 'إنذار كاذب', 'تسليم لفريق ثاني'];
  int step = 0, out = 0, people = 1, vehicles = 1;
  bool injuries = false;
  final summary = TextEditingController();
  late final DateTime started = DateTime.tryParse('${_hist(widget.dispatch, 'accepted')?['at']}')?.toLocal() ?? DateTime.now();
  final DateTime ended = DateTime.now();
  int get mins => ended.difference(started).inMinutes;

  Widget counter(String t, int v, ValueChanged<int> on) => Container(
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

  Future<void> send(BuildContext c) async {
    try {
      await Api.call('POST', '/dispatches/${widget.id}/status', {
        'status': 'closed',
        'notes': summary.text.trim().isEmpty ? outcomes[out] : summary.text.trim(),
        'report': {'outcome': outcomes[out], 'startedAt': started.toUtc().toIso8601String(), 'personnel': people, 'vehicles': vehicles, 'injuries': injuries, 'summary': summary.text.trim()},
      });
      if (!c.mounted) return;
      await Navigator.of(c).push(MaterialPageRoute<void>(builder: (ctx) => ResultScreen(
        ok: true, glow: true, title: 'تم إرسال التقرير', subtitle: 'بانتظار تأكيد الضابط لإغلاق الحادث',
        rows: [('الحالة', 'قيد المراجعة'), ('الحادث', '#${(widget.dispatch['incident'] as Map?)?['seq'] ?? ''}')],
        actionLabel: 'الرئيسية', onAction: () { ffRev.value++; Navigator.of(ctx).popUntil((x) => x.isFirst); },
      )));
    } on ApiError {
      if (!c.mounted) return;
      final retry = await Navigator.of(c).push<bool>(MaterialPageRoute<bool>(builder: (ctx) => ResultScreen(
        ok: false, light: true, glow: true, title: 'فشل إرسال التقرير', subtitle: 'الاتصال ضعيف — التقرير محفوظ للمحاولة تاني',
        actionLabel: 'إعادة المحاولة', onAction: () => Navigator.of(ctx).pop(true),
        secondaryLabel: 'مراجعة التقرير', onSecondary: () => Navigator.of(ctx).pop(false),
      )));
      if (retry == true && c.mounted) await send(c);
    }
  }

  @override
  Widget build(BuildContext context) => AgencyScreen(
    key: ValueKey('fin$step'),
    title: ['إنهاء الاستجابة', 'تفاصيل نهائية', 'مراجعة وإرسال'][step],
    content: (c, _, r) => [
      _fSteps(step + 1),
      if (step == 0) ...[
        _fLabel('نتيجة الاستجابة'),
        agencyChips(outcomes, out, (v) => setState(() => out = v)),
        const SizedBox(height: 12),
        agencyRows([['بدأت', _fTime(started.toUtc().toIso8601String())], ['انتهت', _fTime(ended.toUtc().toIso8601String())], ['المدة', _fDur(mins)]]),
      ] else if (step == 1) ...[
        counter('الأفراد', people, (v) => setState(() => people = v)),
        counter('المركبات', vehicles, (v) => setState(() => vehicles = v)),
        _fSwitch('إصابات', injuries, (v) => setState(() => injuries = v)),
        _fLabel('ملخص الاستجابة'),
        TextField(controller: summary, maxLines: 3, decoration: _fDeco('ملخص الاستجابة')),
      ] else ...[
        agencyRows([
          ['النتيجة', outcomes[out]],
          ['المدة', _fDur(mins)],
          ['الأفراد · المركبات', '$people · $vehicles'],
          ['إصابات', injuries ? 'يوجد — مُبلَّغ عنها' : 'لا يوجد'],
          if (summary.text.trim().isNotEmpty) ['الملخص', summary.text.trim()],
        ]),
        agencyNote('التقرير بيروح للضابط علشان يراجعه ويقفل الحادث.'),
      ],
    ],
    bottom: (c, _, r) => [
      if (step < 2) primary('التالي', () => setState(() => step++)) else primary('إرسال التقرير للضابط', () => send(c)),
      if (step == 2) AgencyGhost('تعديل', () => setState(() => step = 1)),
    ],
  );
}

// ---------------------------------------------------------------- tasks

class FfTasks extends StatefulWidget {
  const FfTasks({super.key});
  @override
  State<FfTasks> createState() => _FfTasksState();
}

class _FfTasksState extends State<FfTasks> {
  int tab = 0;
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'المهام',
    root: true,
    failTitle: 'تعذّر تحميل المهام',
    load: () => Api.call('GET', '/dispatches'),
    content: (c, d, r) {
      final uid = Api.user?['id'];
      final all = (d['dispatches'] as List).cast<Map<String, dynamic>>().where((x) => x['teamId'] == uid || x['status'] == 'requested').toList();
      bool isActive(Map x) => x['status'] == 'requested' || _active.contains(x['status']);
      final items = all.where((x) => tab == 0 ? x['status'] != 'declined' : tab == 1 ? isActive(x) : x['status'] == 'closed').toList();
      return [
        agencyChips(const ['الكل', 'نشطة', 'مكتملة'], tab, (v) => setState(() => tab = v)),
        const SizedBox(height: 10),
        if (items.isEmpty) emptyState('لا توجد مهام.'),
        for (final x in items) _row(c, x, r),
      ];
    },
  );

  Widget _row(BuildContext c, Map<String, dynamic> x, Future<void> Function() r) {
    final i = (x['incident'] as Map?) ?? {};
    final st = '${x['status']}';
    final closed = st == 'closed';
    final review = closed && i['status'] != 'closed';
    Future<void> go() async {
      await openPage(c, st == 'requested' ? FfNewMission(id: '${x['id']}') : closed ? FfCompleted(id: '${x['id']}') : FfMission(id: '${x['id']}'));
      await r();
    }
    return Semantics(
      button: true, label: '#${i['seq']} ${shown(i['area'])}', onTap: go, excludeSemantics: true,
      child: EdgeCard(
        '#${i['seq']} · ${shown(i['area'])}',
        subtitle: closed ? '${_fAgo(x['report']?['at'] ?? x['createdAt'])} · ${shown(i['type'])}' : '${statusName(st)} · ${_fAgo(x['createdAt'])}',
        edge: closed ? _green : _red,
        chip: review ? 'قيد المراجعة' : closed ? 'مكتملة' : 'نشطة',
        chipColor: review ? const Color(0xFFFFF0D0) : closed ? const Color(0xFFDDF3E8) : const Color(0xFFFCE0E4),
        onTap: go,
      ),
    );
  }
}

class FfCompleted extends StatelessWidget {
  final String id;
  const FfCompleted({super.key, required this.id});
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'مهمة مكتملة',
    failTitle: 'تعذّر تحميل المهمة',
    load: () => Api.call('GET', '/dispatches/$id'),
    content: (c, d, r) {
      final dp = d['dispatch'] as Map<String, dynamic>;
      final i = (dp['incident'] as Map?) ?? {};
      final rep = (dp['report'] as Map?) ?? {};
      final closedByOfficer = i['status'] == 'closed';
      final a = DateTime.tryParse('${_hist(dp, 'accepted')?['at']}');
      final z = DateTime.tryParse('${rep['at'] ?? _hist(dp, 'closed')?['at']}');
      final mins = a == null || z == null ? null : z.difference(a).inMinutes;
      return [
        _fTimeline([
          ('تم القبول', _fTime(_hist(dp, 'accepted')?['at']), 2),
          ('وصلنا الموقع', _fTime(_hist(dp, 'arrived')?['at']), _hist(dp, 'arrived') != null ? 2 : 0),
          ('تم الإخماد', _fTime(rep['at'] ?? _hist(dp, 'closed')?['at']), 2),
          ('أغلق الحادث', closedByOfficer ? _fTime((i['closure'] as Map?)?['at']) : 'بانتظار الضابط', closedByOfficer ? 2 : 1),
        ]),
        const SizedBox(height: 10),
        agencyRows([
          ['المكان', shown(i['area'])],
          ['النوع', shown(i['type'])],
          ['النتيجة', rep['outcome'] == null || '${rep['outcome']}'.isEmpty ? 'غير متاح' : '${rep['outcome']}'],
          ['المدة', mins == null ? 'غير متاح' : _fDur(mins)],
          ['الأفراد · المركبات', rep.isEmpty ? 'غير متاح' : '${rep['personnel']} · ${rep['vehicles']}'],
        ]),
      ];
    },
    bottom: (c, d, r) => [primary('رجوع', () => Navigator.of(c).pop())],
  );
}

// ---------------------------------------------------------------- updates

class FfUpdates extends StatefulWidget {
  const FfUpdates({super.key});
  @override
  State<FfUpdates> createState() => _FfUpdatesState();
}

void _ffNotifResult(BuildContext c, Map<String, dynamic> n, List<Map<String, dynamic>> dispatches) {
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
      if (d.isNotEmpty) openPage(c, FfFinish(id: '${d['id']}', dispatch: d));
    }, secondaryLabel: 'لاحقًا', onSecondary: () => Navigator.of(ctx).pop())));
  } else if (kind == 'closed') {
    Navigator.of(c).push(MaterialPageRoute<void>(builder: (ctx) => ResultScreen(ok: true, glow: true, title: 'تم إغلاق الحادث', subtitle: body, actionLabel: 'تم', onAction: () => Navigator.of(ctx).pop())));
  } else if (kind == 'reopen') {
    Navigator.of(c).push(MaterialPageRoute<void>(builder: (ctx) => ResultScreen(ok: false, warn: true, glow: true, title: 'تمت إعادة فتح الحادث', subtitle: body, actionLabel: 'فتح المهمة', onAction: () {
      Navigator.of(ctx).pop();
      final d = findD();
      if (d.isNotEmpty) openPage(c, FfMission(id: '${d['id']}'));
    }, secondaryLabel: 'لاحقًا', onSecondary: () => Navigator.of(ctx).pop())));
  }
}

class _FfUpdatesState extends State<FfUpdates> {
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
      final field = <Map<String, dynamic>>[
        for (final x in (d['d'] as List).cast<Map<String, dynamic>>().where((x) => x['teamId'] == uid))
          for (final u in (x['updates'] as List? ?? []).cast<Map>()) {'text': '${u['notes']}', 'at': u['at'], 'seq': (x['incident'] as Map?)?['seq']},
      ]..sort((a, b) => '${b['at']}'.compareTo('${a['at']}'));
      return [
        agencyChips(const ['الكل', 'ميداني', 'من الضابط'], tab, (v) => setState(() => tab = v)),
        const SizedBox(height: 10),
        if ((tab == 0 || tab == 2) && officer.isEmpty && (tab == 2 || field.isEmpty)) emptyState('لا توجد تحديثات.'),
        if (tab == 1 && field.isEmpty) emptyState('لا توجد تحديثات ميدانية.'),
        if (tab == 0 || tab == 1)
          for (final u in field) EdgeCard(shown(u['text']), subtitle: '${_fAgo(u['at'])} · أُرسل', edge: _green, chip: 'تم', chipColor: const Color(0xFFDDF3E8)),
        if (tab == 0 || tab == 2)
          for (final n in officer) EdgeCard('${shown(n['title'])}: ${shown(n['body'])}', subtitle: _fAgo(n['at']), edge: '${(n['data'] as Map? ?? {})['kind']}' == 'cancel' || '${(n['data'] as Map? ?? {})['kind']}' == 'revision' || '${(n['data'] as Map? ?? {})['kind']}' == 'reopen' ? const Color(0xFFD98A0B) : _red, chip: '${(n['data'] as Map? ?? {})['kind']}' == 'cancel' ? 'مُلغي' : 'رسالة', chipColor: '${(n['data'] as Map? ?? {})['kind']}' == 'cancel' ? const Color(0xFFFFF0D0) : const Color(0xFFFCE0E4), onTap: '${(n['data'] as Map? ?? {})['kind']}' == '' ? null : () => _ffNotifResult(c, n, (d['d'] as List).cast<Map<String, dynamic>>())),
      ];
    },
  );
}

// ---------------------------------------------------------------- account

class FfAccount extends StatelessWidget {
  final Future<void> Function() onLogout;
  const FfAccount({super.key, required this.onLogout});
  @override
  Widget build(BuildContext context) {
    final name = '${Api.user?['name'] ?? ''}';
    Widget row(String t, VoidCallback on) => Semantics(button: true, label: t, onTap: on, child: InkWell(onTap: on, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15), child: Row(children: [const Icon(Icons.chevron_left, size: 18, color: Tf.muted), const Spacer(), Text(t, style: const TextStyle(fontWeight: FontWeight.w800, fontVariations: _w800, fontSize: 14))]))));
    return AgencyScreen(
      title: '',
      root: true,
      lead: Row(children: [
        CircleAvatar(radius: 22, backgroundColor: const Color(0xFF2E5B4A), child: Text(_fInitials(name), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13))),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('حساب الفريق', style: TextStyle(color: Tf.muted, fontSize: 12.5)),
          Text(name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, fontVariations: _w800, color: Tf.ink)),
        ])),
      ]),
      content: (c, _, r) => [
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
          child: Column(children: [
            row('معلومات الفريق', () => openPage(c, const FfTeamInfo())),
            const Divider(height: 1, color: Color(0xFFF0EAE1)),
            row('الإشعارات', () => openPage(c, const FfNotifPrefs())),
          ]),
        ),
      ],
      bottom: (c, _, r) => [
        AgencyGhost('تسجيل خروج', () async {
          if (await _fSheet(c, 'تسجيل الخروج؟', 'هتحتاج تدخل تاني', 'تأكيد')) await onLogout();
        }),
      ],
    );
  }
}

class FfTeamInfo extends StatelessWidget {
  const FfTeamInfo({super.key});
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
          ['الكود', v(u['teamCode'])],
          ['الوحدة', v(t['station'])],
          ['الأفراد', v(t['members'])],
          ['المركبات', v(t['vehicles'])],
        ]),
        agencyNote('لتعديل بيانات الفريق تواصل مع إدارة النظام.'),
      ],
      bottom: (c, _, r) => [primary('رجوع', () => Navigator.of(c).pop())],
    );
  }
}

class FfNotifPrefs extends StatefulWidget {
  const FfNotifPrefs({super.key});
  @override
  State<FfNotifPrefs> createState() => _FfNotifPrefsState();
}

class _FfNotifPrefsState extends State<FfNotifPrefs> {
  static const items = [('newMissions', 'مهام جديدة'), ('officerMessages', 'رسائل الضابط'), ('resourceReplies', 'ردود طلبات الموارد'), ('criticalSound', 'الصوت الحرج')];
  late final Map<String, bool> v = {for (final i in items) i.$1: ((Api.user?['prefs'] as Map?)?[i.$1] ?? true) == true};
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'الإشعارات',
    content: (c, _, r) => [for (final i in items) _fSwitch(i.$2, v[i.$1]!, (x) => setState(() => v[i.$1] = x))],
    bottom: (c, _, r) => [
      primary('حفظ', () async {
        try {
          final res = await Api.call('PUT', '/me/prefs', {'prefs': v});
          Api.user = {...?Api.user, 'prefs': res['prefs']};
          await Api.persistSession();
          if (c.mounted) {
            ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content: Text('تم حفظ الإشعارات')));
            Navigator.of(c).pop();
          }
        } on ApiError catch (e) {
          if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(e.message)));
        }
      }),
    ],
  );
}
