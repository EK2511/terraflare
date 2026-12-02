// ignore_for_file: use_build_context_synchronously
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'admin_flow.dart' show ResultScreen;
import 'api.dart';
import 'flow.dart';
import 'design.dart';
import 'roles.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'agency.dart';

const _w800 = [FontVariation('wght', 800)];

String _ago(dynamic iso) {
  final d = DateTime.tryParse(iso?.toString() ?? '');
  if (d == null) return '';
  final m = DateTime.now().toUtc().difference(d.toUtc()).inMinutes;
  if (m < 1) return 'الآن';
  if (m < 60) return 'منذ $m د';
  if (m < 1440) return 'منذ ${m ~/ 60} س';
  return 'منذ ${m ~/ 1440} يوم';
}

bool _isActive(Map i) => ['verified', 'dispatched'].contains(i['status']);
/// Arabic count agreement: 1 بلاغ جديد, 2 بلاغان جديدان, 3-10 بلاغات جديدة, 11+ بلاغ جديد.
String newReportsPhrase(int n) => n == 0 ? 'لا بلاغات جديدة' : n == 1 ? 'بلاغ جديد' : n == 2 ? 'بلاغان جديدان' : n <= 10 ? '$n بلاغات جديدة' : '$n بلاغ جديد';
bool _isNew(Map i) => i['status'] == 'new' && i['duplicateOf'] == null;
bool _isDup(Map i) => i['duplicateOf'] != null && ['new', 'info-requested'].contains(i['status']);
bool _isMissing(Map i) => i['status'] == 'info-requested';

class OfficerHome extends StatefulWidget {
  final AppFlow flow;
  const OfficerHome(this.flow, {super.key});
  @override
  State<OfficerHome> createState() => _OfficerHomeState();
}

class _OfficerHomeState extends State<OfficerHome> {
  int selected = 0;
  Future<void> logout() async {
    await Api.logout();
    widget.flow.history.clear();
    widget.flow.go(const Loc('shared', 11), push: false);
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      OfficerHomeTab(goReports: () => setState(() => selected = 1), goIncidents: () => setState(() => selected = 2)),
      const OfficerReports(),
      const OfficerIncidents(),
      const OfficerAlerts(),
      OfficerAccount(onLogout: logout),
    ];
    return PopScope(
      canPop: selected == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) setState(() => selected = 0);
      },
      child: Scaffold(
        body: KeyedSubtree(key: ValueKey('officer:$selected'), child: pages[selected]),
        bottomNavigationBar: PillNav(
          selected: selected,
          onSelected: (v) => setState(() => selected = v),
          labels: const ['الرئيسية', 'البلاغات', 'الحوادث', 'التنبيهات', 'حسابي'],
          icons: const [Icons.home_outlined, Icons.description_outlined, Icons.local_fire_department_outlined, Icons.notifications_outlined, Icons.person_outline],
        ),
      ),
    );
  }
}

class OfficerHomeTab extends StatelessWidget {
  final VoidCallback goReports, goIncidents;
  const OfficerHomeTab({super.key, required this.goReports, required this.goIncidents});
  @override
  Widget build(BuildContext context) {
    final name = '${Api.user?['name'] ?? ''}';
    final hour = DateTime.now().hour;
    return AgencyScreen(
      title: '',
      root: true,
      lead: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(hour < 12 ? 'صباح الخير' : 'مساء الخير', style: const TextStyle(color: Tf.muted, fontSize: 12.5)),
            Text(name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, fontVariations: _w800, color: Tf.ink)),
          ]),
        ),
        const SizedBox(width: 12),
        Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF2E5B4A)),
          child: Text(name.replaceAll('م. ', '').split(' ').map((p) => p.isEmpty ? '' : p[0]).take(2).join('.'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
        ),
      ]),
      load: () async {
        final inc = await Api.call('GET', '/incidents');
        Map<String, dynamic> res = {};
        try { res = await Api.call('GET', '/resources'); } catch (_) {}
        return {'incidents': inc['incidents'] ?? [], 'resources': res['resources'] ?? []};
      },
      content: (c, d, reload) {
        final items = (d['incidents'] as List).cast<Map<String, dynamic>>();
        const sevRank = {'critical': 0, 'high': 1, 'medium': 2, 'low': 3};
        final active = items.where(_isActive).toList()..sort((a, b) => (sevRank[a['severity']] ?? 4).compareTo(sevRank[b['severity']] ?? 4));
        final fresh = items.where(_isNew).length;
        final reqs = (d['resources'] as List).cast<Map<String, dynamic>>().where((r) => r['status'] == 'requested').toList();
        return [
          IncidentMapCard(severity: active.isEmpty ? null : active.first['severity'], lat: active.isEmpty ? null : (active.first['lat'] as num?)?.toDouble(), lon: active.isEmpty ? null : (active.first['lon'] as num?)?.toDouble()),
          const SizedBox(height: 8),
          if (active.isNotEmpty)
            EdgeCard('${shown(active.first['area'])} · #${active.first['seq']}',
                subtitle: '${shown(active.first['type'])} نشط · ${statusName(active.first['status'])}',
                edge: const Color(0xFFE5486A), chip: 'نشط', chipColor: const Color(0xFFFCE0E4), onTap: goIncidents),
          EdgeCard(newReportsPhrase(fresh),
              subtitle: fresh == 0 ? 'كل البلاغات اتراجعت' : 'بانتظار مراجعتك',
              edge: const Color(0xFFE8A020), chip: fresh == 0 ? null : 'راجع', chipColor: const Color(0xFFFCEBC8), onTap: goReports),
          if (reqs.isNotEmpty)
            EdgeCard('طلب موارد ${reqs.first['status'] == 'requested' ? 'عاجل' : ''}'.trim(),
                subtitle: '${shown(reqs.first['type'])} · ${reqs.first['quantity']}',
                edge: const Color(0xFFE5486A), chip: 'عاجل', chipColor: const Color(0xFFFCE0E4), onTap: () => openPage(c, const ResourceRequests())),
        ];
      },
    );
  }
}

class OfficerReports extends StatefulWidget {
  const OfficerReports({super.key});
  @override
  State<OfficerReports> createState() => _OfficerReportsState();
}

class _OfficerReportsState extends State<OfficerReports> {
  int tab = 0;
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'البلاغات',
    failTitle: 'تعذّر تحميل البلاغات',
    root: true,
    load: () => Api.call('GET', '/incidents'),
    content: (c, d, reload) {
      final all = (d['incidents'] as List).cast<Map<String, dynamic>>().where((i) => _isNew(i) || _isDup(i) || _isMissing(i)).toList();
      final seqOf = {for (final i in (d['incidents'] as List)) '${(i as Map)['id']}': '${i['seq']}'};
      final shownList = all.where((i) => tab == 0 || (tab == 1 && _isNew(i)) || (tab == 2 && _isDup(i)) || (tab == 3 && _isMissing(i))).toList();
      return [
        agencyChips(const ['الكل', 'جديد', 'مكرر', 'ناقص'], tab, (v) => setState(() => tab = v)),
        const SizedBox(height: 10),
        if (shownList.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 60),
            child: Column(children: [
              Container(
                width: 104,
                height: 104,
                decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [Color(0xFF3DBB8A), Color(0xFF1F8A63)])),
                child: const Icon(Icons.check, color: Colors.white, size: 52),
              ),
              const SizedBox(height: 22),
              const Text('كل البلاغات اتراجعت', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, fontVariations: _w800)),
              const SizedBox(height: 8),
              const Text('هنبلغك أول ما يوصل بلاغ جديد', style: TextStyle(color: Tf.muted)),
            ]),
          )
        else
          for (final i in shownList)
            Builder(builder: (_) {
              Future<void> go() async {
                await openPage(c, OfficerIncident(id: '${i['id']}', seq: i['seq']));
                await reload();
              }
              return Semantics(
                button: true,
                label: '#${i['seq']}',
                onTap: go,
                child: EdgeCard(
                  '#${i['seq']} · ${shown(i['area'])}',
                  subtitle: _isDup(i) ? 'يشبه #${seqOf['${i['duplicateOf']}'] ?? ''} · ${_ago(i['createdAt'])}' : _isMissing(i) ? 'بدون موقع دقيق · ${_ago(i['createdAt'])}' : '${shown(i['type'])} · ${_ago(i['createdAt'])}',
                  edge: _isNew(i) ? const Color(0xFFD64560) : const Color(0xFFE8A020),
                  chip: _isNew(i) ? 'جديد' : _isDup(i) ? 'مكرر' : 'ناقص',
                  chipColor: _isNew(i) ? const Color(0xFFFBE4D6) : const Color(0xFFFCEBC8),
                  onTap: go,
                ),
              );
            }),
      ];
    },
  );
}


String _fmtMin(int m) => m < 1 ? 'أقل من دقيقة' : m < 60 ? '$m د' : '${m ~/ 60} س ${m % 60} د';

Widget _icon(IconData ic, Color a, Color b) => Center(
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

Widget _notice(String title, String sub) => Column(children: [
  const SizedBox(height: 14),
  Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, fontVariations: [FontVariation('wght', 900)], color: Tf.ink)),
  const SizedBox(height: 10),
  Text(sub, textAlign: TextAlign.center, style: const TextStyle(color: Tf.muted, fontSize: 14, height: 1.6)),
  const SizedBox(height: 18),
]);

Future<void> _dark(BuildContext c, String title, String sub, String action, {bool ok = true}) =>
    Navigator.of(c).push(MaterialPageRoute<void>(builder: (ctx) => ResultScreen(
      ok: ok, title: title, subtitle: sub, glow: true, actionLabel: action,
      onAction: () => Navigator.of(ctx).popUntil((r) => r.isFirst),
    )));

/// Officer incident entry: routes by real state (duplicate / missing / verify).
class OfficerIncident extends StatelessWidget {
  final String id;
  final dynamic seq;
  const OfficerIncident({super.key, required this.id, this.seq});
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'بلاغ #${seq ?? ''}'.trim(),
    load: () => Api.call('GET', '/incidents/$id'),
    content: (c, d, reload) {
      final i = d['incident'] as Map<String, dynamic>;
      final rp = (d['reporter'] as Map?)?['name'];
      final nearby = d['nearby'] ?? 0;
      final atts = (i['attachments'] as List? ?? []);
      return [
        IncidentMapCard(severity: i['severity'], lat: (i['lat'] as num?)?.toDouble(), lon: (i['lon'] as num?)?.toDouble()),
        const SizedBox(height: 10),
        agencyRows([
          ['المُبلّغ', shown(rp)],
          ['الوقت', _ago(i['createdAt'])],
          ['النوع', '${shown(i['type'])} · ${statusName(i['severity'])}'],
          ['الحالة', statusName(i['status'])],
          ['الموقع', '${i['lat']}, ${i['lon']}'],
        ]),
        if ((i['notes'] ?? '').toString().isNotEmpty) agencyNote('ملاحظة المُبلّغ: ${i['notes']}'),
        if (nearby > 0) agencyNote('$nearby ${nearby == 1 ? 'بلاغ آخر' : 'بلاغات أخرى'} من نفس المنطقة${atts.isEmpty ? '' : ''}'),
      ];
    },
    bottom: (c, d, reload) {
      final i = d['incident'] as Map<String, dynamic>;
      final open = ['new', 'info-requested'].contains(i['status']);
      Future<void> then(Widget w) async { await openPage(c, w); await reload(); }
      return [
        if (open) primary('تحقق من الحادث', () => then(i['duplicateOf'] != null ? OfficerDuplicate(d: d) : i['status'] == 'info-requested' || i['lat'] == null ? OfficerMissing(d: d) : OfficerVerify(d: d))),
        AgencyGhost('المرفقات', () => openPage(c, OfficerAttachments(incident: i))),
      ];
    },
  );
}

class OfficerAttachments extends StatelessWidget {
  final Map<String, dynamic> incident;
  const OfficerAttachments({super.key, required this.incident});
  @override
  Widget build(BuildContext context) {
    final atts = (incident['attachments'] as List? ?? []).cast<Map>();
    return AgencyScreen(
      title: 'المرفقات',
      content: (c, d, r) => [
        if (atts.isEmpty)
          emptyState('لا توجد مرفقات على هذا البلاغ.')
        else
          GridView.count(
            crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 1.35,
            children: [
              for (var k = 0; k < atts.length; k++)
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Stack(fit: StackFit.expand, children: [
                    Image.memory(base64Decode('${atts[k]['data']}'), fit: BoxFit.cover),
                    Positioned(left: 8, bottom: 6, child: Text('صورة ${k + 1}', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800, shadows: [Shadow(blurRadius: 4)]))),
                  ]),
                ),
            ],
          ),
        const SizedBox(height: 12),
        agencyRows([
          ['الصور', '${atts.length}'],
          ['الفيديو', 'غير متاح'],
        ]),
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text('ملاحظة المُبلّغ: ${shown(incident['notes'])}', style: const TextStyle(color: Tf.muted, fontSize: 13)),
        ),
      ],
      bottom: (c, d, r) => [AgencyGhost('رجوع', () => Navigator.of(c).pop())],
    );
  }
}

Future<void> _decide(BuildContext c, String id, Map<String, dynamic> body) => Api.call('POST', '/incidents/$id/verify', body);

class OfficerDuplicate extends StatelessWidget {
  final Map<String, dynamic> d;
  const OfficerDuplicate({super.key, required this.d});
  @override
  Widget build(BuildContext context) {
    final i = d['incident'] as Map<String, dynamic>;
    final o = (d['duplicate'] as Map?)?.cast<String, dynamic>() ?? {};
    final dist = (math.sqrt(math.pow(((i['lat'] as num) - (o['lat'] as num? ?? 0)) * 111000, 2) + math.pow(((i['lon'] as num) - (o['lon'] as num? ?? 0)) * 96000, 2))).round();
    final t1 = DateTime.tryParse('${i['createdAt']}'), t2 = DateTime.tryParse('${o['createdAt']}');
    final gap = t1 != null && t2 != null ? t1.difference(t2).inMinutes.abs() : 0;
    final same = o['reporterId'] == i['reporterId'];
    final cands = (d['duplicates'] as List? ?? []).cast<Map<String, dynamic>>();
    final hit = cands.where((x) => x['id'] == o['id']).firstOrNull;
    return AgencyScreen(
      title: 'بلاغ مكرر؟',
      content: (c, _, r) => [
        const SizedBox(height: 12),
        _icon(Icons.warning_amber_rounded, const Color(0xFFF5B83D), const Color(0xFFE8901A)),
        _notice('احتمال تكرار', '#${i['seq']} يشبه #${o['seq']} — نفس الموقع خلال ${_fmtMin(gap)}'),
        agencyRows([['المسافة', '$dist م'], ['الفارق', _fmtMin(gap)], ['المُبلّغ', same ? 'نفس المُبلّغ' : 'مختلف'], if (hit != null) ['تشابه النص', '${hit['textPct']}%']]),
      ],
      bottom: (c, _, r) => [
        primary('دمج مع #${o['seq']}', () async {
          if (!await agencyConfirm(c, 'تأكيد دمج البلاغين', ['دمج #${i['seq']} داخل #${o['seq']}.', 'البلاغ المدموج يتقفل ويفضل الحادث الأصلي.'], 'تأكيد الدمج')) return;
          try {
            await _decide(c, '${i['id']}', {'decision': 'merge', 'into': o['id']});
            if (c.mounted) await _dark(c, 'تم دمج البلاغين', '#${i['seq']} اتضم لـ #${o['seq']} — الحادث بقى مدعوم بـ ${(d['nearby'] ?? 0) + 1} بلاغات', 'تحقق من الحادث');
            if (c.mounted) Navigator.of(c).maybePop();
          } on ApiError catch (e) { if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(e.message))); }
        }),
        AgencyGhost('بلاغ منفصل', () async {
          try {
            await _decide(c, '${i['id']}', {'decision': 'separate'});
            if (c.mounted) Navigator.of(c).pop();
          } on ApiError catch (e) { if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(e.message))); }
        }),
      ],
    );
  }
}

class OfficerMissing extends StatelessWidget {
  final Map<String, dynamic> d;
  const OfficerMissing({super.key, required this.d});
  @override
  Widget build(BuildContext context) {
    final i = d['incident'] as Map<String, dynamic>;
    final hasPhoto = (i['attachments'] as List? ?? []).isNotEmpty;
    final hasType = (i['type'] ?? '').toString().isNotEmpty;
    final hasLoc = (i['area'] ?? '').toString().isNotEmpty;
    Widget item(String t, bool ok) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(children: [
        Icon(ok ? Icons.circle : Icons.radio_button_unchecked, size: 18, color: ok ? const Color(0xFF3DBB8A) : Tf.muted),
        const SizedBox(width: 10),
        Text(t, style: TextStyle(fontSize: 13, color: ok ? const Color(0xFF1F8A63) : Tf.muted, fontWeight: ok ? FontWeight.w800 : FontWeight.w500)),
      ]),
    );
    return AgencyScreen(
      title: 'بلاغ #${i['seq']}',
      content: (c, _, r) => [
        const SizedBox(height: 12),
        _icon(Icons.warning_amber_rounded, const Color(0xFFF5B83D), const Color(0xFFE8901A)),
        _notice('بلاغ ناقص', [if (!hasLoc) 'الموقع غير دقيق', if (!hasPhoto) 'مفيش صور'].isEmpty ? 'البيانات مكتملة' : [if (!hasLoc) 'الموقع غير دقيق', if (!hasPhoto) 'مفيش صور'].join(' و')),
        item('الموقع الدقيق', hasLoc),
        item('صور أو فيديو', hasPhoto),
        item('نوع الحريق', hasType),
      ],
      bottom: (c, _, r) => [
        primary('طلب معلومات إضافية', () => _askInfo(c, i)),
        AgencyGhost('رفض البلاغ', () async {
          if (!await agencyConfirm(c, 'تأكيد رفض البلاغ', ['رفض #${i['seq']} وإبلاغ المُبلّغ.'], 'تأكيد الرفض')) return;
          try {
            await _decide(c, '${i['id']}', {'decision': 'reject', 'reason': 'بلاغ ناقص'});
            if (c.mounted) await _dark(c, 'تم رفض البلاغ', 'اتبلّغ المُبلّغ بسبب الرفض.', 'رجوع للبلاغات', ok: false);
            if (c.mounted) Navigator.of(c).maybePop();
          } on ApiError catch (e) { if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(e.message))); }
        }),
      ],
    );
  }
}

Future<void> _askInfo(BuildContext c, Map<String, dynamic> i) async {
  final ok = await showModalBottomSheet<bool>(
    context: c,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(child: Container(width: 44, height: 4, decoration: BoxDecoration(color: const Color(0xFFE5DCCF), borderRadius: BorderRadius.circular(4)))),
        const SizedBox(height: 18),
        const Text('طلب معلومات من المُبلّغ', textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, fontVariations: _w800)),
        const SizedBox(height: 8),
        const Text('هنطلب الموقع الدقيق وصور — مهلة الرد 15 دقيقة', textAlign: TextAlign.center, style: TextStyle(color: Tf.muted, fontSize: 13)),
        const SizedBox(height: 14),
        primary('إرسال الطلب', () => Navigator.of(ctx).pop(true)),
        const SizedBox(height: 4),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFFF1ECE4), foregroundColor: Tf.ink, minimumSize: const Size(0, 52), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('إلغاء', style: TextStyle(fontWeight: FontWeight.w800)),
        ),
      ]),
    ),
  );
  if (ok != true || !c.mounted) return;
  try {
    await _decide(c, '${i['id']}', {'decision': 'request-info', 'reason': 'مطلوب الموقع الدقيق وصور'});
    if (c.mounted) await _dark(c, 'تم إرسال الطلب', 'هنبلغك لما المواطن يرد.', 'رجوع للبلاغات');
    if (c.mounted) Navigator.of(c).maybePop();
  } on ApiError catch (e) {
    if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(e.message)));
  }
}

class OfficerVerify extends StatelessWidget {
  final Map<String, dynamic> d;
  const OfficerVerify({super.key, required this.d});
  @override
  Widget build(BuildContext context) {
    final i = d['incident'] as Map<String, dynamic>;
    final conf = i['confidence'];
    return AgencyScreen(
      title: 'التحقق من الحادث',
      content: (c, _, r) => [
        IncidentMapCard(severity: i['severity'], lat: (i['lat'] as num?)?.toDouble(), lon: (i['lon'] as num?)?.toDouble()),
        const SizedBox(height: 10),
        agencyRows([
          ['بلاغات المواطنين', '${(d['nearby'] ?? 0) + 1}'],
          ['رصد الأقمار', 'غير متاح'],
          ['الثقة', conf == null ? 'غير متاح' : '$conf%'],
        ]),
        agencyNote('مفيش رصد قمر صناعي مطابق — الاعتماد هنا على بلاغات المواطنين فقط.'),
        ..._dupCandidates(c, i, (d['duplicates'] as List? ?? []).cast<Map<String, dynamic>>()),
      ],
      bottom: (c, _, r) => [
        primary('تأكيد بدون رصد', () => openPage(c, OfficerDecision(incident: i, confirm: true, hasSat: false))),
        AgencyGhost('رفض', () => openPage(c, OfficerDecision(incident: i, confirm: false, hasSat: false))),
        AgencyGhost('طلب معلومات إضافية', () => openPage(c, OfficerInfoSource(incident: i))),
      ],
    );
  }
}


/// Similar-report candidates on the verify screen: score from time + distance +
/// Arabic text similarity (backend duplicate_rules.js, no ML). Each row can be
/// merged into its candidate after a confirmation.
List<Widget> _dupCandidates(BuildContext c, Map<String, dynamic> i, List<Map<String, dynamic>> cands) {
  if (cands.isEmpty) return const [];
  return [
    const SizedBox(height: 8),
    agencyNote('بلاغات مشابهة محتملة — تشابه محسوب من المسافة والوقت وتشابه النص.'),
    Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
      child: Column(children: [
        for (final x in cands)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(children: [
              Expanded(child: Text('#${x['seq']} · تشابه ${x['score']}% · ${x['distanceM']} م · من ${x['ageMin']} د', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800))),
              TextButton(
                onPressed: () async {
                  if (!await agencyConfirm(c, 'تأكيد دمج البلاغين', ['دمج #${i['seq']} داخل #${x['seq']}.', 'البلاغ المدموج يتقفل ويفضل الحادث الأصلي.'], 'تأكيد الدمج')) return;
                  try {
                    await _decide(c, '${i['id']}', {'decision': 'merge', 'into': x['id']});
                    if (c.mounted) await _dark(c, 'تم دمج البلاغين', '#${i['seq']} اتضم لـ #${x['seq']}', 'تحقق من الحادث');
                    if (c.mounted) Navigator.of(c).maybePop();
                  } on ApiError catch (e) { if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(e.message))); }
                },
                child: const Text('دمج', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFFD95F1E))),
              ),
            ]),
          ),
      ]),
    ),
  ];
}

class OfficerInfoSource extends StatelessWidget {
  final Map<String, dynamic> incident;
  const OfficerInfoSource({super.key, required this.incident});
  @override
  Widget build(BuildContext context) {
    Widget opt(String t, VoidCallback on) => Semantics(
      button: true, label: t, onTap: on,
      child: InkWell(onTap: on, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16), child: Row(children: [const Icon(Icons.chevron_left, size: 18, color: Tf.muted), const Spacer(), Text(t, style: const TextStyle(fontWeight: FontWeight.w800, fontVariations: _w800, fontSize: 14))]))),
    );
    return AgencyScreen(
      title: 'طلب معلومات إضافية',
      content: (c, _, r) => [
        const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('اختار مصدر المعلومات', style: TextStyle(color: Tf.muted, fontSize: 13))),
        Container(
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
          child: Column(children: [
            opt('من المواطن (موقع دقيق أو صور)', () => _askInfo(c, incident)),
            const Divider(height: 1, color: Color(0xFFF0EAE1)),
            opt('من القمر الصناعي (MODIS / VIIRS)', () => openPage(c, OfficerSatellite(incident: incident))),
          ]),
        ),
      ],
      bottom: (c, _, r) => [AgencyGhost('رجوع', () => Navigator.of(c).pop())],
    );
  }
}

class OfficerSatellite extends StatefulWidget {
  final Map<String, dynamic> incident;
  const OfficerSatellite({super.key, required this.incident});
  @override
  State<OfficerSatellite> createState() => _OfficerSatelliteState();
}

class _OfficerSatelliteState extends State<OfficerSatellite> {
  int period = 0, source = 0;
  bool busy = false;

  static double _km(num lat1, num lon1, num lat2, num lon2) {
    const r = 6371.0, p = 0.017453292519943295;
    final a = 0.5 - math.cos((lat2 - lat1) * p) / 2 + math.cos(lat1 * p) * math.cos(lat2 * p) * (1 - math.cos((lon2 - lon1) * p)) / 2;
    return 2 * r * math.asin(math.sqrt(a));
  }

  Future<void> _fetch(BuildContext c) async {
    setState(() => busy = true);
    try {
      final d = await Api.call('GET', '/firms/egypt?window=7d');
      final days = period == 0 ? 1 : (period == 1 ? 3 : 7);
      final cutoff = DateTime.now().toUtc().subtract(Duration(days: days)).toIso8601String().substring(0, 10);
      final pts = ((d['points'] as List?) ?? []).cast<Map<String, dynamic>>().where((p) {
        if (source == 0 && !'${p['instrument']}'.startsWith('viirs')) return false;
        if (source == 1 && p['instrument'] != 'modis') return false;
        return '${p['date']}'.compareTo(cutoff) >= 0;
      }).toList();
      final ilat = (widget.incident['lat'] as num?)?.toDouble(), ilon = (widget.incident['lon'] as num?)?.toDouble();
      final near = (ilat == null || ilon == null) ? <Map<String, dynamic>>[] : pts.where((p) => _km(ilat, ilon, (p['lat'] as num).toDouble(), (p['lon'] as num).toDouble()) <= 50).toList();
      if (!mounted) return;
      Navigator.of(c).push(MaterialPageRoute<void>(builder: (ctx) => near.isNotEmpty
          ? ResultScreen(
              ok: true, glow: true, light: true, title: 'تم استرجاع البيانات',
              subtitle: '${near.length} نقطة حرارة في نطاق 50 كم من البلاغ (${pts.length} في مصر كلها) — بيانات NASA FIRMS، وهي رصد حراري وليست حرائق مؤكدة',
              actionLabel: 'تم', onAction: () { var n = 0; Navigator.of(ctx).popUntil((r) => n++ >= 2); },
            )
          : ResultScreen(
              ok: false, warn: true, glow: true, light: true, title: 'مفيش رصد قريب',
              subtitle: 'مفيش نقاط حرارة في نطاق 50 كم خلال الفترة دي (${pts.length} في مصر كلها) — بيانات NASA FIRMS',
              actionLabel: 'تم', onAction: () { var n = 0; Navigator.of(ctx).popUntil((r) => n++ >= 2); },
            )));
    } catch (_) {
      if (!mounted) return;
      Navigator.of(c).push(MaterialPageRoute<void>(builder: (ctx) => ResultScreen(
        ok: false, glow: true, light: true, title: 'تعذّر استرجاع البيانات', subtitle: 'المصدر مش متاح دلوقتي',
        actionLabel: 'إعادة المحاولة', onAction: () => Navigator.of(ctx).pop(),
        secondaryLabel: 'متابعة بدون بيانات', onSecondary: () { var n = 0; Navigator.of(ctx).popUntil((r) => n++ >= 3); },
      )));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
  @override
  Widget build(BuildContext context) {
    Widget label(String t) => Padding(padding: const EdgeInsets.only(top: 14, bottom: 8), child: Text(t, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, fontVariations: _w800, color: Tf.ink)));
    return AgencyScreen(
      title: 'طلب بيانات الأقمار',
      content: (c, _, r) => [
        label('المنطقة'),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
          child: Text('${shown(widget.incident['area'])} (من إحداثيات البلاغ)', style: const TextStyle(color: Tf.muted, fontSize: 13)),
        ),
        label('الفترة'),
        agencyChips(const ['آخر 24 ساعة', '3 أيام', '7 أيام'], period, (v) => setState(() => period = v)),
        label('المصدر'),
        agencyChips(const ['VIIRS', 'MODIS', 'الاثنين'], source, (v) => setState(() => source = v)),
        agencyNote('مصدر البيانات: NASA FIRMS لمصر (MODIS + VIIRS)، بيانات حقيقية بتحديث يومي. النقاط رصد حراري وليست حرائق مؤكدة.'),
      ],
      bottom: (c, _, r) => [
        primary(busy ? 'جاري جلب البيانات...' : 'إرسال الطلب', busy ? null : () => _fetch(c)),
        AgencyGhost('رجوع', () => Navigator.of(c).pop()),
      ],
    );
  }
}

class OfficerDecision extends StatefulWidget {
  final Map<String, dynamic> incident;
  final bool confirm, hasSat;
  const OfficerDecision({super.key, required this.incident, required this.confirm, required this.hasSat});
  @override
  State<OfficerDecision> createState() => _OfficerDecisionState();
}

class _OfficerDecisionState extends State<OfficerDecision> {
  int chip = 0;
  bool notify = true, busy = false;
  final ctl = TextEditingController();
  List<String> get chips => widget.confirm ? const ['بلاغات متطابقة', 'رصد قمر صناعي', 'معاينة ميدانية'] : const ['بلاغ كاذب', 'تحت السيطرة', 'بلاغ ناقص', 'خارج الاختصاص'];
  @override
  Widget build(BuildContext context) {
    final conf = widget.confirm;
    return AgencyScreen(
      title: conf ? 'تأكيد الحادث' : 'رفض الحادث',
      content: (c, _, r) => [
        Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(conf ? 'سجّل سبب القرار — هيتحفظ في سجل الحادث' : 'سبب الرفض', style: const TextStyle(color: Tf.muted, fontSize: 13))),
        agencyChips(chips, chip, (v) => setState(() => chip = v)),
        Padding(padding: const EdgeInsets.only(top: 16, bottom: 8), child: Text(conf ? 'السبب (إجباري)' : 'ملاحظات (إجبارية)', style: const TextStyle(fontSize: 12.5, color: Tf.muted))),
        TextField(
          controller: ctl,
          maxLines: conf ? 2 : 3,
          decoration: InputDecoration(filled: true, fillColor: Colors.white, hintText: conf ? 'اكتب السبب' : 'اكتب ملاحظاتك', border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none)),
        ),
        if (conf)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Semantics(
              button: true, label: 'إبلاغ المواطنين المُبلّغين', onTap: () => setState(() => notify = !notify),
              child: InkWell(
                onTap: () => setState(() => notify = !notify),
                child: Row(children: [
                  Icon(notify ? Icons.circle : Icons.radio_button_unchecked, size: 18, color: notify ? const Color(0xFF3DBB8A) : Tf.muted),
                  const SizedBox(width: 10),
                  Text('إبلاغ المواطنين المُبلّغين', style: TextStyle(color: notify ? const Color(0xFF1F8A63) : Tf.muted, fontWeight: FontWeight.w800, fontSize: 13)),
                ]),
              ),
            ),
          ),
      ],
      bottom: (c, _, r) => [
        conf
            ? primary(busy ? 'جاري التسجيل...' : 'تأكيد وتسجيل القرار', busy ? null : () => _go(c))
            : Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFBE0DE), foregroundColor: const Color(0xFFC2304A), minimumSize: const Size(0, 54), elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFFF1B8B8)))),
                  onPressed: busy ? null : () => _go(c),
                  child: const Text('رفض وتسجيل القرار', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
        AgencyGhost('رجوع', () => Navigator.of(c).pop()),
      ],
    );
  }

  Future<void> _go(BuildContext c) async {
    final i = widget.incident;
    final text = ctl.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content: Text('اكتب السبب الأول')));
      return;
    }
    setState(() => busy = true);
    try {
      await _decide(c, '${i['id']}', {'decision': widget.confirm ? 'confirm' : 'reject', 'reason': '${chips[chip]} — $text', 'notifyReporter': notify});
      if (!c.mounted) return;
      await Navigator.of(c).push(MaterialPageRoute<void>(builder: (ctx) => ResultScreen(
        ok: widget.confirm, glow: true,
        title: widget.confirm ? 'تم تأكيد الحادث #${i['seq']}' : 'تم رفض الحادث',
        subtitle: widget.confirm ? 'اتسجّل القرار والسبب في السجل' : 'اتسجّل القرار ${notify ? 'واتبلّغ المواطن' : ''}'.trim(),
        actionLabel: widget.confirm ? 'مراجعة الخطورة والأولوية' : 'رجوع للبلاغات',
        onAction: widget.confirm ? () => Navigator.of(ctx).pushReplacement(MaterialPageRoute<void>(builder: (_) => OfficerAssess(id: '${i['id']}', seq: i['seq']))) : () => Navigator.of(ctx).popUntil((r) => r.isFirst),
        secondaryLabel: 'سجل القرارات',
        onSecondary: () => Navigator.of(ctx).pushReplacement(MaterialPageRoute<void>(builder: (_) => OfficerLog(id: '${i['id']}', seq: i['seq']))),
      )));
    } on ApiError catch (e) {
      if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}

const _sevNames = {'critical': 'حرج', 'high': 'عالي', 'medium': 'متوسط', 'low': 'منخفض'};
const _sevKeys = ['critical', 'high', 'medium', 'low'];

String _hhmm(dynamic iso) {
  final d = DateTime.tryParse('$iso')?.toLocal();
  if (d == null) return 'غير متاح';
  return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

Future<bool> _sheetConfirm(BuildContext c, String title, String sub, String ok) async =>
    await showModalBottomSheet<bool>(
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
            child: const Text('رجوع', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ]),
      ),
    ) ??
    false;

class OfficerLog extends StatelessWidget {
  final String id;
  final dynamic seq;
  const OfficerLog({super.key, required this.id, this.seq});
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'سجل القرارات',
    load: () => Api.call('GET', '/incidents/$id'),
    content: (c, d, r) {
      final i = d['incident'] as Map<String, dynamic>;
      final dec = (i['decisions'] as List? ?? []).cast<Map>();
      final disp = (d['dispatches'] as List? ?? []).cast<Map>();
      final steps = <(String, bool)>[
        ('استلام بلاغ #${i['seq']} · ${_hhmm(i['createdAt'])}', true),
        for (final x in dec)
          ('${{'confirm': 'تأكيد الحادث', 'reject': 'رفض البلاغ', 'request-info': 'طلب معلومات إضافية', 'merge': 'دمج البلاغ', 'priority': 'تعديل الأولوية', 'close': 'إغلاق الحادث', 'reopen': 'إعادة فتح الحادث'}[x['decision']] ?? x['decision']} · ${_hhmm(x['at'])}', true),
        for (final x in disp) ('طلب استجابة (${x['kind'] == 'ems' ? 'إسعاف' : 'مطافي'}) · ${statusName(x['status'])}', true),
      ];
      final last = dec.isEmpty ? null : dec.last;
      return [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
          child: Column(children: [
            for (var k = 0; k < steps.length; k++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(children: [
                  Expanded(child: Text(steps[k].$1, style: TextStyle(fontSize: 13.5, fontWeight: k == steps.length - 1 ? FontWeight.w800 : FontWeight.w500, color: Tf.ink))),
                  const SizedBox(width: 12),
                  Icon(Icons.circle, size: 12, color: k == steps.length - 1 ? const Color(0xFFE5602A) : const Color(0xFF3DBB8A)),
                ]),
              ),
          ]),
        ),
        const SizedBox(height: 10),
        if (last == null)
          emptyState('لا توجد قرارات مسجلة على هذا البلاغ.')
        else
          agencyRows([
            ['القرار', {'confirm': 'تأكيد', 'reject': 'رفض', 'request-info': 'طلب معلومات', 'merge': 'دمج', 'priority': 'تعديل أولوية', 'close': 'إغلاق', 'reopen': 'إعادة فتح'}['${last['decision']}'] ?? '${last['decision']}'],
            ['السبب', shown(last['reason'])],
            ['الوقت', _hhmm(last['at'])],
          ]),
      ];
    },
    bottom: (c, d, r) => [primary('رجوع', () => Navigator.of(c).pop())],
  );
}

class OfficerAssess extends StatelessWidget {
  final String id;
  final dynamic seq;
  const OfficerAssess({super.key, required this.id, this.seq});
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'تقييم الخطورة',
    load: () async {
      final inc = (await Api.call('GET', '/incidents/$id')).cast<String, dynamic>();
      Map<String, dynamic> risk = const {}, bounds = const {};
      try { risk = (await riskModel()) ?? const {}; } catch (_) {}
      try { bounds = (((await Api.call('GET', '/firms/series'))['bounds']) as Map?)?.cast<String, dynamic>() ?? const {}; } catch (_) {}
      return {...inc, 'risk': risk, 'bounds': bounds};
    },
    content: (c, d, r) {
      final i = d['incident'] as Map<String, dynamic>;
      // The model's region containing the incident point (smallest matching box).
      final la = (i['lat'] as num?)?.toDouble(), lo = (i['lon'] as num?)?.toDouble();
      String? reg; Map<String, dynamic>? rv;
      if (la != null && lo != null) {
        double bestArea = double.infinity;
        ((d['bounds'] as Map?) ?? {}).forEach((k, v) {
          final b = (v as List?)?.cast<num>();
          if (b == null || b.length < 4) return;
          if (la >= b[0] && la < b[1] && lo >= b[2] && lo < b[3]) {
            final a = (b[1] - b[0]) * (b[3] - b[2]);
            if (a < bestArea) { bestArea = a.toDouble(); reg = '$k'; }
          }
        });
        final regs = ((d['risk'] as Map?)?['regions'] as Map?)?.cast<String, dynamic>();
        rv = reg == null ? null : (regs?[reg] as Map?)?.cast<String, dynamic>();
      }
      final rank = reg == null ? 0 : riskRank(((d['risk'] as Map?)?.cast<String, dynamic>()) ?? const {}, reg!);
      final modeled = rv != null && rv['p30'] != null;
      return [
        Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_sevNames[i['severity']] ?? 'غير محدد', style: const TextStyle(color: Color(0xFFD64560), fontWeight: FontWeight.w800, fontSize: 16))),
        agencyNote(modeled
          ? 'تقييم النموذج لمنطقة $reg: ${rv['level']}${rank > 0 ? ' (ترتيب نسبي #$rank بين المناطق)' : ''}. الأولوية النهائية من قرار الضابط.'
          : 'البلاغ خارج مناطق النموذج، لا يوجد تقييم آلي. الأولوية الحالية من قرار الضابط.'),
        const SizedBox(height: 10),
        agencyRows([
          ['بلاغات مجاورة', '${d['nearby'] ?? 0}'],
          if (modeled) ...[
            ['منطقة النموذج', '$reg'],
            ['مستوى النموذج', '${rv['level']}'],
          ],
          ['الأولوية الحالية', _sevNames[i['severity']] ?? 'غير محدد'],
          ['الحالة', statusName(i['status'])],
        ]),
      ];
    },
    bottom: (c, d, r) => [
      primary('تأكيد الأولوية', () => openPage(c, OfficerUnits(id: id))),
      AgencyGhost('تعديل الأولوية', () => openPage(c, OfficerPriority(incident: d['incident'] as Map<String, dynamic>))),
    ],
  );
}

class OfficerPriority extends StatefulWidget {
  final Map<String, dynamic> incident;
  const OfficerPriority({super.key, required this.incident});
  @override
  State<OfficerPriority> createState() => _OfficerPriorityState();
}

class _OfficerPriorityState extends State<OfficerPriority> {
  late int sel = math.max(0, _sevKeys.indexOf('${widget.incident['severity']}'));
  final ctl = TextEditingController();
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'تعديل الأولوية',
    content: (c, _, r) => [
      Padding(padding: const EdgeInsets.only(bottom: 10), child: Text('الأولوية المقترحة: ${_sevNames[widget.incident['severity']] ?? 'غير محدد'}', style: const TextStyle(color: Tf.muted, fontSize: 13))),
      agencyChips([for (final k in _sevKeys) _sevNames[k]!], sel, (v) => setState(() => sel = v)),
      const Padding(padding: EdgeInsets.only(top: 16, bottom: 8), child: Text('سبب التعديل (إجباري)', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800))),
      TextField(controller: ctl, maxLines: 2, decoration: InputDecoration(filled: true, fillColor: Colors.white, hintText: 'اكتب السبب', border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none))),
      agencyNote('التعديل يغيّر ترتيب الاستجابة والجهات المقترحة.'),
    ],
    bottom: (c, _, r) => [
      primary('حفظ التعديل', () async {
        if (ctl.text.trim().length < 3) {
          ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content: Text('اكتب سبب التعديل')));
          return;
        }
        if (!await _sheetConfirm(c, 'تأكيد تعديل الأولوية؟', 'هتتحدّث الجهات المقترحة وهتتبلغ الفرق', 'تأكيد التعديل')) return;
        try {
          await Api.call('POST', '/incidents/${widget.incident['id']}/priority', {'severity': _sevKeys[sel], 'reason': ctl.text.trim()});
          if (!c.mounted) return;
          await Navigator.of(c).push(MaterialPageRoute<void>(builder: (ctx) => ResultScreen(
            ok: true, glow: true, title: 'تم اعتماد الأولوية', subtitle: 'اتحدّثت قائمة الجهات المقترحة',
            actionLabel: 'اختيار جهات الاستجابة',
            onAction: () => Navigator.of(ctx).pushReplacement(MaterialPageRoute<void>(builder: (_) => OfficerUnits(id: '${widget.incident['id']}'))),
            secondaryLabel: 'تعديل ثاني', onSecondary: () => Navigator.of(ctx).pop(),
          )));
        } on ApiError catch (e) {
          if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(e.message)));
        }
      }),
      AgencyGhost('رجوع', () => Navigator.of(c).pop()),
    ],
  );
}

class OfficerUnits extends StatefulWidget {
  final String id;
  const OfficerUnits({super.key, required this.id});
  @override
  State<OfficerUnits> createState() => _OfficerUnitsState();
}

class _OfficerUnitsState extends State<OfficerUnits> {
  bool fire = true, ems = true;
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'الجهات المقترحة',
    load: () async {
      final t = await Api.call('GET', '/teams');
      final i = await Api.call('GET', '/incidents/${widget.id}');
      return {'teams': t['teams'] ?? [], 'incident': i['incident'], 'dispatches': i['dispatches'] ?? []};
    },
    content: (c, d, r) {
      final teams = (d['teams'] as List).cast<Map>();
      final nf = teams.where((t) => t['role'] == 'firefighter' || '${t['kind']}' == 'firefighter').length;
      final ne = teams.where((t) => t['role'] == 'ems' || '${t['kind']}' == 'ems').length;
      final sev = _sevNames[(d['incident'] as Map)['severity']] ?? '';
      return [
        Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('الأنسب حسب الخطورة ($sev)', style: const TextStyle(color: Tf.muted, fontSize: 13))),
        EdgeCard('المطافي · $nf وحدات', subtitle: 'الوحدات النشطة المسجّلة (المسافة غير متاحة بدون GPS)', edge: const Color(0xFFD64560), chip: fire ? 'موصى' : 'مستبعد', chipColor: const Color(0xFFFBE4D6)),
        EdgeCard('الإسعاف · $ne وحدات', subtitle: 'الوحدات النشطة المسجّلة (المسافة غير متاحة بدون GPS)', edge: const Color(0xFFD64560), chip: ems ? 'موصى' : 'مستبعد', chipColor: const Color(0xFFFBE4D6)),
        const EdgeCard('الدفاع المدني', subtitle: 'غير موصول بالنظام', edge: Color(0xFF9A8F84), chip: 'غير متاح', chipColor: Color(0xFFEFE8DF)),
      ];
    },
    bottom: (c, d, r) => [
      primary('اعتماد وإرسال الطلب', () async {
        if (!fire && !ems) {
          ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content: Text('اختار جهة واحدة على الأقل')));
          return;
        }
        if (!await _sheetConfirm(c, 'إرسال طلب استجابة؟', 'هيتبعت ${[if (fire) 'للمطافي', if (ems) 'للإسعاف'].join(' و')} فورًا مع تفاصيل الحادث', 'إرسال الآن')) return;
        final sent = <String>[];
        String? err;
        for (final k in [if (fire) 'firefighter', if (ems) 'ems']) {
          try {
            await Api.call('POST', '/incidents/${widget.id}/dispatch', {'kind': k});
            sent.add(k);
          } on ApiError catch (e) {
            err = e.message;
          }
        }
        if (!c.mounted) return;
        if (sent.isEmpty) {
          ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(err ?? 'تعذّر الإرسال')));
          return;
        }
        await Navigator.of(c).push(MaterialPageRoute<void>(builder: (ctx) => ResultScreen(
          ok: true, glow: true, title: 'تم إرسال طلب الاستجابة',
          subtitle: '${sent.map((k) => k == 'ems' ? 'إسعاف' : 'مطافي').join(' + ')} — بانتظار قبول الجهة${err == null ? '' : '\n$err'}',
          actionLabel: 'رجوع للبلاغات', onAction: () => Navigator.of(ctx).popUntil((r) => r.isFirst),
        )));
      }),
      AgencyGhost('تعديل الجهات', () => openPage(c, OfficerUnitEdit(fire: fire, ems: ems, on: (f, e) => setState(() { fire = f; ems = e; })))),
    ],
  );
}

class OfficerUnitEdit extends StatefulWidget {
  final bool fire, ems;
  final void Function(bool, bool) on;
  const OfficerUnitEdit({super.key, required this.fire, required this.ems, required this.on});
  @override
  State<OfficerUnitEdit> createState() => _OfficerUnitEditState();
}

class _OfficerUnitEditState extends State<OfficerUnitEdit> {
  late bool f = widget.fire, e = widget.ems;
  @override
  Widget build(BuildContext context) {
    Widget tile(String t, bool v, ValueChanged<bool>? on, {String? sub}) => Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
      child: SwitchListTile(
        value: v, onChanged: on, activeThumbColor: Colors.white, activeTrackColor: const Color(0xFFE5602A),
        title: Text(t, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
        subtitle: sub == null ? null : Text(sub, style: const TextStyle(fontSize: 11.5)),
      ),
    );
    return AgencyScreen(
      title: 'تعديل الجهات',
      content: (c, _, r) => [
        tile('المطافي', f, (v) => setState(() => f = v)),
        tile('الإسعاف', e, (v) => setState(() => e = v)),
        tile('الدفاع المدني', false, null, sub: 'غير موصول بالنظام'),
        tile('الشرطة', false, null, sub: 'غير موصول بالنظام'),
      ],
      bottom: (c, _, r) => [primary('حفظ', () { widget.on(f, e); Navigator.of(c).pop(); })],
    );
  }
}

const _kinds = [('info', 'معلومة', 'low'), ('warning', 'تحذير', 'high'), ('evacuate', 'إخلاء', 'critical')];
String _kindName(dynamic k) => _kinds.firstWhere((x) => x.$1 == k, orElse: () => _kinds[0]).$2;

Future<List<Map<String, dynamic>>> _drafts() async {
  final p = await SharedPreferences.getInstance();
  return (jsonDecode(p.getString('officer.alert.drafts') ?? '[]') as List).cast<Map<String, dynamic>>();
}

Future<void> _saveDrafts(List<Map<String, dynamic>> l) async =>
    (await SharedPreferences.getInstance()).setString('officer.alert.drafts', jsonEncode(l));

class OfficerAlerts extends StatefulWidget {
  const OfficerAlerts({super.key});
  @override
  State<OfficerAlerts> createState() => _OfficerAlertsState();
}

class _OfficerAlertsState extends State<OfficerAlerts> {
  int tab = 1;
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'التنبيهات',
    failTitle: 'تعذّر تحميل التنبيهات',
    root: true,
    load: () async {
      final a = await Api.call('GET', '/alerts');
      return {'alerts': a['alerts'] ?? [], 'drafts': await _drafts()};
    },
    content: (c, d, reload) {
      final sent = (d['alerts'] as List).cast<Map<String, dynamic>>();
      final drafts = (d['drafts'] as List).cast<Map<String, dynamic>>();
      return [
        agencyChips(const ['المقترحة', 'المرسلة', 'المسودات'], tab, (v) => setState(() => tab = v)),
        const SizedBox(height: 10),
        if (tab == 0) emptyState('لا توجد تنبيهات مقترحة. اقتراح التنبيهات الآلي غير متصل بالنظام حاليًا.'),
        if (tab == 1) ...[
          if (sent.isEmpty) emptyState('لا توجد تنبيهات مرسلة.'),
          for (final a in sent)
            EdgeCard(shown(a['title']),
                subtitle: '${shown(a['area'])}${a['radiusKm'] == null ? '' : ' · نطاق ${a['radiusKm']} كم'} · ${_ago(a['at'])}',
                edge: a['severity'] == 'critical' ? const Color(0xFFD64560) : const Color(0xFFE8A020),
                chip: a['cancelledAt'] != null ? 'أُلغي' : 'أُرسل', chipColor: a['cancelledAt'] != null ? const Color(0xFFEFE8DF) : const Color(0xFFDDF5E8),
                onTap: () => openPage(c, OfficerAlertView(alert: a))),
        ],
        if (tab == 2) ...[
          if (drafts.isEmpty) emptyState('لا توجد مسودات محفوظة على هذا الجهاز.'),
          for (var k = 0; k < drafts.length; k++)
            EdgeCard(shown(drafts[k]['title']), subtitle: '${_kindName(drafts[k]['kind'])} · نطاق ${drafts[k]['radiusKm']} كم', edge: const Color(0xFF9A8F84), chip: 'مسودة', chipColor: const Color(0xFFEFE8DF),
                onTap: () async { await openPage(c, OfficerAlertForm(draft: drafts[k], draftIndex: k)); await reload(); }),
        ],
      ];
    },
    bottom: (c, d, reload) => [primary('طلب تنبيه جديد', () async { await openPage(c, const OfficerAlertForm()); await reload(); })],
  );
}

class OfficerAlertView extends StatelessWidget {
  final Map<String, dynamic> alert;
  const OfficerAlertView({super.key, required this.alert});
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'مراجعة التنبيه',
    content: (c, _, r) => [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
        child: Text(shown(alert['body'] == '' ? alert['title'] : '${alert['title']}\n${alert['body']}'), style: const TextStyle(fontSize: 14, height: 1.6)),
      ),
      const SizedBox(height: 10),
      agencyRows([
        ['النوع', _kindName(alert['kind'])],
        ['الحالة', alert['cancelledAt'] != null ? 'ملغي' : 'ساري'],
        ['الوقت', _ago(alert['at'])],
        ['النطاق', alert['radiusKm'] == null ? 'غير محدد' : '${alert['radiusKm']} كم'],
        ['المنطقة', shown(alert['area'])],
        ['المستلمون', alert['recipients'] == null ? 'غير متاح' : '${alert['recipients']}'],
      ]),
    ],
    bottom: (c, _, r) => [
      if (alert['cancelledAt'] == null) ...[
        primary('إرسال تحديث', () => openPage(c, OfficerAlertForm(draft: {'title': '', 'area': alert['area'], 'kind': alert['kind'] ?? 'info', 'radiusKm': alert['radiusKm'] ?? 1}))),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFBE0DE), foregroundColor: const Color(0xFFC2304A), minimumSize: const Size(0, 54), elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFFF1B8B8)))),
            onPressed: () async {
              if (!await _sheetConfirm(c, 'إلغاء التنبيه؟', 'هيتبعت إشعار للمواطنين إن الخطر انتهى', 'تأكيد الإلغاء')) return;
              try {
                await Api.call('POST', '/alerts/${alert['id']}/cancel');
                if (!c.mounted) return;
                await Navigator.of(c).push(MaterialPageRoute<void>(builder: (ctx) => ResultScreen(ok: true, glow: true, title: 'تم إلغاء التنبيه', subtitle: 'اتبعت إشعار انتهاء الخطر للمواطنين', actionLabel: 'رجوع للتنبيهات', onAction: () => Navigator.of(ctx).popUntil((r) => r.isFirst))));
              } on ApiError catch (e) {
                if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(e.message)));
              }
            },
            child: const Text('إلغاء التنبيه', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ),
      ],
      AgencyGhost('رجوع', () => Navigator.of(c).pop()),
    ],
  );
}

class OfficerAlertForm extends StatefulWidget {
  final Map<String, dynamic>? draft;
  final int? draftIndex;
  const OfficerAlertForm({super.key, this.draft, this.draftIndex});
  @override
  State<OfficerAlertForm> createState() => _OfficerAlertFormState();
}

class _OfficerAlertFormState extends State<OfficerAlertForm> {
  late int kind = widget.draft == null ? 0 : math.max(0, _kinds.indexWhere((k) => k.$1 == widget.draft!['kind']));
  late int radius = widget.draft == null ? 0 : math.max(0, const [1, 3, 5].indexOf(widget.draft!['radiusKm'] as int));
  late final TextEditingController text = TextEditingController(text: '${widget.draft?['title'] ?? ''}');
  late final TextEditingController area = TextEditingController(text: '${widget.draft?['area'] ?? ''}');
  Widget label(String t) => Padding(padding: const EdgeInsets.only(top: 14, bottom: 8), child: Text(t, style: const TextStyle(fontSize: 12.5, color: Tf.muted)));
  InputDecoration deco(String h) => InputDecoration(filled: true, fillColor: Colors.white, hintText: h, border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none));
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'طلب / تعديل تنبيه',
    content: (c, _, r) => [
      label('نوع التنبيه'),
      agencyChips([for (final k in _kinds) k.$2], kind, (v) => setState(() => kind = v)),
      label('النطاق'),
      agencyChips(const ['1 كم', '3 كم', '5 كم'], radius, (v) => setState(() => radius = v)),
      label('المنطقة'),
      TextField(controller: area, decoration: deco('مثال: المعادي')),
      label('نص التنبيه'),
      TextField(controller: text, maxLines: 3, decoration: deco('حريق نشط في المعادي...')),
    ],
    bottom: (c, _, r) => [
      primary('اعتماد وإرسال', () async {
        if (text.text.trim().isEmpty || area.text.trim().isEmpty) {
          ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content: Text('اكتب المنطقة ونص التنبيه')));
          return;
        }
        if (!await _sheetConfirm(c, 'إرسال التنبيه؟', 'هيوصل لمواطني التطبيق المسجّلين كإشعار — مش هينفع تسحبه بعد الإرسال', 'إرسال الآن')) return;
        try {
          final res = await Api.call('POST', '/alerts', {'title': text.text.trim(), 'body': '', 'area': area.text.trim(), 'severity': _kinds[kind].$3, 'kind': _kinds[kind].$1, 'radiusKm': const [1, 3, 5][radius]});
          if (widget.draftIndex != null) {
            final l = await _drafts();
            l.removeAt(widget.draftIndex!);
            await _saveDrafts(l);
          }
          if (!c.mounted) return;
          await Navigator.of(c).push(MaterialPageRoute<void>(builder: (ctx) => ResultScreen(
            ok: true, glow: true, title: 'تم إرسال التنبيه', subtitle: 'وصل لـ ${(res['alert'] as Map)['recipients']} مواطن مسجّل (إشعار داخل التطبيق)',
            actionLabel: 'رجوع للتنبيهات', onAction: () => Navigator.of(ctx).popUntil((r) => r.isFirst),
          )));
        } on ApiError catch (e) {
          if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(e.message)));
        }
      }),
      AgencyGhost('حفظ كمسودة', () async {
        final l = await _drafts();
        final m = {'title': text.text.trim(), 'area': area.text.trim(), 'kind': _kinds[kind].$1, 'radiusKm': const [1, 3, 5][radius]};
        if (widget.draftIndex != null) { l[widget.draftIndex!] = m; } else { l.insert(0, m); }
        await _saveDrafts(l);
        if (c.mounted) Navigator.of(c).pop();
      }),
    ],
  );
}

class OfficerIncidents extends StatefulWidget {
  const OfficerIncidents({super.key});
  @override
  State<OfficerIncidents> createState() => _OfficerIncidentsState();
}

class _OfficerIncidentsState extends State<OfficerIncidents> {
  int tab = 0;
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'الحوادث',
    failTitle: 'تعذّر تحميل الحوادث',
    root: true,
    load: () => Api.call('GET', '/incidents'),
    content: (c, d, reload) {
      bool inTab(Map i) => tab == 0 ? ['verified', 'dispatched', 'controlled'].contains(i['status']) : tab == 1 ? ['new', 'info-requested'].contains(i['status']) : i['status'] == 'closed';
      final items = (d['incidents'] as List).cast<Map<String, dynamic>>().where(inTab).toList();
      return [
        agencyChips(const ['نشطة', 'قيد التحقق', 'مغلقة'], tab, (v) => setState(() => tab = v)),
        const SizedBox(height: 10),
        if (items.isEmpty) emptyState('لا توجد حوادث في هذه القائمة.'),
        for (final i in items)
          Builder(builder: (_) {
            Future<void> go() async { await openPage(c, OfficerHub(id: '${i['id']}')); await reload(); }
            return Semantics(
              button: true, label: 'حادث #${i['seq']}', onTap: go,
              child: EdgeCard('${shown(i['area'])} · #${i['seq']}', subtitle: '${_sevNames[i['severity']] ?? ''} · ${statusName(i['status'])}',
                  edge: i['severity'] == 'critical' ? const Color(0xFFD64560) : i['severity'] == 'high' ? const Color(0xFFE8A020) : const Color(0xFF9A8F84),
                  chip: _sevNames[i['severity']], chipColor: i['severity'] == 'critical' ? const Color(0xFFFCE0E4) : const Color(0xFFFCEBC8), onTap: go),
            );
          }),
      ];
    },
  );
}

class OfficerHub extends StatelessWidget {
  final String id;
  const OfficerHub({super.key, required this.id});
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'الحادث',
    failTitle: 'تعذّر تحميل الحادث',
    load: () => Api.call('GET', '/incidents/$id'),
    content: (c, d, r) {
      final i = d['incident'] as Map<String, dynamic>;
      final disp = (d['dispatches'] as List).cast<Map<String, dynamic>>();
      final st = '${i['status']}';
      final arrived = disp.any((x) => ['arrived', 'controlled', 'closed'].contains(x['status']));
      final steps = <(String, bool, bool)>[
        ('تم التحقق', true, false),
        ('الاستجابة', disp.isNotEmpty, st == 'dispatched' && !arrived),
        ('السيطرة', st == 'controlled' || st == 'closed' || disp.any((x) => ['controlled', 'closed'].contains(x['status'])), false),
        ('الإغلاق', st == 'closed', false),
      ];
      Widget row(String t, VoidCallback on) => Semantics(button: true, label: t, onTap: on, child: InkWell(onTap: on, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14), child: Row(children: [const Icon(Icons.chevron_left, size: 18, color: Tf.muted), const Spacer(), Text(t, style: const TextStyle(fontWeight: FontWeight.w800, fontVariations: _w800, fontSize: 14))]))));
      return [
        Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('${shown(i['area'])} · #${i['seq']}  —  ${_sevNames[i['severity']] ?? ''}', style: const TextStyle(color: Color(0xFFD64560), fontWeight: FontWeight.w800, fontSize: 15))),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
          child: Column(children: [
            for (final s in steps)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(children: [
                  Expanded(child: Text(s.$1, style: TextStyle(fontSize: 14, fontWeight: s.$3 ? FontWeight.w800 : FontWeight.w500, color: s.$2 || s.$3 ? Tf.ink : Tf.muted))),
                  Icon(Icons.circle, size: 12, color: s.$3 ? const Color(0xFFE5602A) : s.$2 ? const Color(0xFF3DBB8A) : const Color(0xFFD8D0C5)),
                ]),
              ),
          ]),
        ),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
          child: Column(children: [
            row('تحديثات الميدان', () => openPage(c, OfficerField(id: id))),
            const Divider(height: 1, color: Color(0xFFF0EAE1)),
            row('متابعة الاستجابة', () => openPage(c, OfficerTrack(id: id))),
            const Divider(height: 1, color: Color(0xFFF0EAE1)),
            row('تفاصيل البلاغ', () => openPage(c, OfficerIncident(id: id, seq: i['seq']))),
            const Divider(height: 1, color: Color(0xFFF0EAE1)),
            row('سجل القرارات', () => openPage(c, OfficerLog(id: id, seq: i['seq']))),
          ]),
        ),
      ];
    },
    bottom: (c, d, r) {
      final st = '${(d['incident'] as Map)['status']}';
      return [
        if (['controlled', 'dispatched'].contains(st)) primary('مراجعة الإغلاق', () async { await openPage(c, OfficerClosure(id: id)); await r(); }),
        if (st == 'closed') ...[
          primary('ملخص الحادث', () => openPage(c, OfficerSummary(id: id))),
          AgencyGhost('إعادة فتح الحادث', () async { await openPage(c, OfficerReopen(id: id)); await r(); }),
        ],
      ];
    },
  );
}

class OfficerField extends StatelessWidget {
  final String id;
  const OfficerField({super.key, required this.id});
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'تحديثات الميدان',
    failTitle: 'تعذّر تحميل التحديثات',
    load: () async {
      final i = await Api.call('GET', '/incidents/$id');
      final res = await Api.call('GET', '/resources');
      final dids = (i['dispatches'] as List).map((x) => x['id']).toSet();
      return {'incident': i['incident'], 'dispatches': i['dispatches'], 'resources': (res['resources'] as List).where((r) => dids.contains(r['dispatchId'])).toList()};
    },
    content: (c, d, r) {
      final disp = (d['dispatches'] as List).cast<Map<String, dynamic>>();
      final res = (d['resources'] as List).cast<Map<String, dynamic>>();
      final ups = <Map<String, dynamic>>[
        for (final x in disp) for (final u in (x['updates'] as List? ?? []).cast<Map>()) {'kind': x['kind'], 'at': u['at'], 'text': '${u['notes'] ?? u['text'] ?? u['message'] ?? ''}', 'pct': u['progress'], 'spread': u['spread'], 'trapped': u['trapped'], 'hazard': u['hazard']},
      ];
      if (ups.isEmpty && res.isEmpty) return [emptyState('لا توجد تحديثات من الميدان حتى الآن.')];
      return [
        for (final r in res)
          Semantics(
            button: true, label: 'طلب موارد', onTap: () => openPage(c, OfficerResource(r: r)),
            child: EdgeCard('طلب موارد', subtitle: '${shown(r['type'])} × ${r['quantity']} · ${statusName(r['status'])}', edge: const Color(0xFFD64560), chip: r['status'] == 'requested' ? 'عاجل' : statusName(r['status']), chipColor: const Color(0xFFFCE0E4), onTap: () => openPage(c, OfficerResource(r: r))),
          ),
        for (final u in ups)
          if (u['kind'] != 'ems' && (u['spread'] == 'يزيد' || u['hazard'] == true || u['trapped'] == true))
            EdgeCard('المطافي · الانتشار', subtitle: '${u['text']} · ${_ago(u['at'])}', edge: const Color(0xFFD64560), chip: 'خطر', chipColor: const Color(0xFFFCE0E4), onTap: () => openPage(c, OfficerSpread(incident: d['incident'] as Map<String, dynamic>, update: u)))
          else
            EdgeCard(u['kind'] == 'ems' ? 'الإسعاف' : 'المطافي', subtitle: '${u['text']} · ${_ago(u['at'])}', edge: u['kind'] == 'ems' ? const Color(0xFF9A8F84) : const Color(0xFFE8A020), chip: 'تحديث', chipColor: const Color(0xFFEFE8DF)),
      ];
    },
    bottom: (c, d, r) => [AgencyGhost('رجوع', () => Navigator.of(c).pop())],
  );
}

class OfficerResource extends StatelessWidget {
  final Map<String, dynamic> r;
  const OfficerResource({super.key, required this.r});
  @override
  Widget build(BuildContext context) {
    final open = r['status'] == 'requested';
    return AgencyScreen(
      title: 'طلب موارد إضافية',
      content: (c, _, x) => [
        agencyRows([
          ['المطلوب', '${shown(r['type'])} × ${r['quantity']}'],
          ['السبب', shown(r['notes'])],
          ['الحالة', r['status'] == 'requested' && r['forwardedAt'] != null ? 'أُحيل للجهة الحكومية' : statusName(r['status'])],
          if (r['decisionNotes'] != null && '${r['decisionNotes']}'.isNotEmpty) ['ملاحظات القرار', '${r['decisionNotes']}'],
        ]),
      ],
      bottom: (c, _, x) => [
        if (open) ...[
          if (r['forwardedAt'] == null) primary('إحالة للجهة الحكومية', () async {
            if (!await agencyConfirm(c, 'إحالة الطلب للجهة الحكومية؟', ['${r['quantity']} ${shown(r['type'])}.', 'الجهة الحكومية هتوافق وتوفّر الموارد.'], 'تأكيد الإحالة')) return;
            try {
              await Api.call('POST', '/resources/${r['id']}/forward', {});
              if (!c.mounted) return;
              await Navigator.of(c).push(MaterialPageRoute<void>(builder: (ctx) => ResultScreen(ok: true, glow: true, title: 'تمت إحالة الطلب', subtitle: 'الجهة الحكومية هتوفّر الموارد وتبلّغ الفريق', rows: const [('إحالة الطلب', 'تمت'), ('موافقة الجهة', 'بانتظار'), ('تجهيز الموارد', 'بانتظار')], actionLabel: 'رجوع للحوادث', onAction: () => Navigator.of(ctx).popUntil((r) => r.isFirst))));
            } on ApiError catch (e) {
              if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(e.message)));
            }
          }),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFBE0DE), foregroundColor: const Color(0xFFC2304A), minimumSize: const Size(0, 54), elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFFF1B8B8)))),
              onPressed: () => openPage(c, OfficerResourceReject(r: r)),
              child: const Text('رفض الطلب', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ),
        ],
        AgencyGhost('رجوع', () => Navigator.of(c).pop()),
      ],
    );
  }
}

class OfficerResourceReject extends StatefulWidget {
  final Map<String, dynamic> r;
  const OfficerResourceReject({super.key, required this.r});
  @override
  State<OfficerResourceReject> createState() => _OfficerResourceRejectState();
}

class _OfficerResourceRejectState extends State<OfficerResourceReject> {
  int chip = 0;
  final ctl = TextEditingController();
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'رفض الطلب',
    content: (c, _, x) => [
      const Padding(padding: EdgeInsets.only(bottom: 10), child: Text('سبب الرفض', style: TextStyle(color: Tf.muted, fontSize: 13))),
      agencyChips(const ['متوفر في الموقع', 'غير مبرر', 'خارج الصلاحية'], chip, (v) => setState(() => chip = v)),
      const Padding(padding: EdgeInsets.only(top: 16, bottom: 8), child: Text('ملاحظات (إجبارية)', style: TextStyle(fontSize: 12.5, color: Tf.muted))),
      TextField(controller: ctl, maxLines: 2, decoration: InputDecoration(filled: true, fillColor: Colors.white, hintText: 'اكتب ملاحظاتك', border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none))),
    ],
    bottom: (c, _, x) => [
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: FilledButton(
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFBE0DE), foregroundColor: const Color(0xFFC2304A), minimumSize: const Size(0, 54), elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFFF1B8B8)))),
          onPressed: () async {
            if (ctl.text.trim().isEmpty) {
              ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content: Text('اكتب الملاحظات')));
              return;
            }
            const names = ['متوفر في الموقع', 'غير مبرر', 'خارج الصلاحية'];
            try {
              await Api.call('POST', '/resources/${widget.r['id']}/decision', {'status': 'declined', 'notes': '${names[chip]} — ${ctl.text.trim()}'});
              if (!c.mounted) return;
              await Navigator.of(c).push(MaterialPageRoute<void>(builder: (ctx) => ResultScreen(ok: false, glow: true, title: 'تم رفض الطلب', subtitle: 'اتسجّل السبب واتبلّغ الفريق', actionLabel: 'رجوع للحوادث', onAction: () => Navigator.of(ctx).popUntil((r) => r.isFirst))));
            } on ApiError catch (e) {
              if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(e.message)));
            }
          },
          child: const Text('تأكيد الرفض', style: TextStyle(fontWeight: FontWeight.w800)),
        ),
      ),
      AgencyGhost('رجوع', () => Navigator.of(c).pop()),
    ],
  );
}

Color _dispEdge(dynamic s) => ['arrived', 'controlled', 'closed'].contains(s) ? const Color(0xFF3DBB8A) : s == 'enroute' ? const Color(0xFFE8A020) : s == 'declined' ? const Color(0xFFD64560) : const Color(0xFFE5602A);
Color _dispChip(dynamic s) => ['arrived', 'controlled', 'closed'].contains(s) ? const Color(0xFFDDF5E8) : s == 'enroute' ? const Color(0xFFFCEBC8) : s == 'declined' ? const Color(0xFFFCE0E4) : const Color(0xFFFBE4D6);

class OfficerTrack extends StatelessWidget {
  final String id;
  const OfficerTrack({super.key, required this.id});
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'متابعة الاستجابة',
    failTitle: 'تعذّر تحميل الاستجابة',
    load: () => Api.call('GET', '/incidents/$id'),
    content: (c, d, r) {
      final i = d['incident'] as Map<String, dynamic>;
      final disp = (d['dispatches'] as List).cast<Map<String, dynamic>>();
      return [
        IncidentMapCard(severity: i['severity'], lat: (i['lat'] as num?)?.toDouble(), lon: (i['lon'] as num?)?.toDouble()),
        const SizedBox(height: 8),
        if (disp.isEmpty) emptyState('لم يُرسل طلب استجابة لهذا الحادث بعد.'),
        for (final x in disp)
          EdgeCard('${x['kind'] == 'ems' ? 'الإسعاف' : 'المطافي'} · ${x['teamName'] ?? 'أي وحدة متاحة'}',
              subtitle: '${_ago((x['history'] as List).last['at'])} · ${statusName(x['status'])}',
              edge: _dispEdge(x['status']), chip: statusName(x['status']), chipColor: _dispChip(x['status']),
              onTap: x['status'] == 'requested' && _minsSince((x['history'] as List).first['at']) >= 3 ? () => openPage(c, OfficerNoReply(d: x, seq: i['seq'])) : ['requested', 'accepted', 'enroute'].contains(x['status']) ? () => openPage(c, OfficerCancel(d: x, seq: i['seq'])) : null),
      ];
    },
    bottom: (c, d, r) => [
      primary('تحديثات الميدان', () => openPage(c, IncidentDetail(id: id, role: 'officer'))),
      AgencyGhost('تنسيق مباشر', () => openPage(c, const OfficerCoordinate())),
      AgencyGhost('تفاصيل الحادث', () => openPage(c, OfficerIncident(id: id, seq: (d['incident'] as Map)['seq']))),
    ],
  );
}

class OfficerCoordinate extends StatelessWidget {
  const OfficerCoordinate({super.key});
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'تنسيق مباشر',
    content: (c, _, r) => [
      agencyRows(const [['غرفة عمليات المطافي', '180'], ['الإسعاف', '123'], ['الشرطة', '122']]),
      agencyNote('أرقام الطوارئ الرسمية. الاتصال بيتم خارج التطبيق ومش بيتسجل فيه.'),
    ],
    bottom: (c, _, r) => [AgencyGhost('رجوع', () => Navigator.of(c).pop())],
  );
}

class OfficerClosure extends StatelessWidget {
  final String id;
  const OfficerClosure({super.key, required this.id});
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'مراجعة الإغلاق',
    failTitle: 'تعذّر تحميل التقارير',
    load: () => Api.call('GET', '/incidents/$id'),
    content: (c, d, r) {
      final i = d['incident'] as Map<String, dynamic>;
      final ds = (d['dispatches'] as List).cast<Map<String, dynamic>>().where((x) => x['status'] != 'declined').toList();
      final open = ds.where((x) => x['status'] != 'closed').toList();
      if (ds.isEmpty || open.isNotEmpty) {
        return [
          const SizedBox(height: 24),
          _icon(Icons.warning_amber_rounded, const Color(0xFFF5B83D), const Color(0xFFE8901A)),
          _notice('لا يمكن الإغلاق الآن', ds.isEmpty ? 'لا توجد جهات استجابة على الحادث' : 'تقرير ${open.map((x) => x['kind'] == 'ems' ? 'الإسعاف' : 'المطافي').join(' و')} لسه ما وصلش'),
        ];
      }
      final secs = DateTime.tryParse('${i['createdAt']}');
      final endAt = DateTime.now();
      final dur = secs == null ? null : endAt.difference(secs.toLocal());
      return [
        for (final x in ds)
          EdgeCard('تقرير ${x['kind'] == 'ems' ? 'الإسعاف' : 'المطافي'} النهائي',
              subtitle: shown(x['finalReport']), edge: const Color(0xFF3DBB8A), chip: 'مستلم', chipColor: const Color(0xFFDDF5E8),
              onTap: () => openPage(c, OfficerRevision(d: x, seq: i['seq']))),
        const SizedBox(height: 8),
        agencyRows([
          ['مدة الاستجابة', dur == null ? 'غير متاح' : _fmtMin(dur.inMinutes)],
          ['الخسائر', 'غير مسجّلة في النظام'],
        ]),
      ];
    },
    bottom: (c, d, r) {
      final ds = (d['dispatches'] as List).cast<Map<String, dynamic>>().where((x) => x['status'] != 'declined').toList();
      final ready = ds.isNotEmpty && ds.every((x) => x['status'] == 'closed');
      return [
        if (ready) primary('اعتماد الإغلاق', () => openPage(c, OfficerCloseConfirm(id: id, seq: (d['incident'] as Map)['seq']))) else AgencyGhost('رجوع للحادث', () => Navigator.of(c).pop()),
      ];
    },
  );
}

class OfficerCloseConfirm extends StatefulWidget {
  final String id;
  final dynamic seq;
  const OfficerCloseConfirm({super.key, required this.id, this.seq});
  @override
  State<OfficerCloseConfirm> createState() => _OfficerCloseConfirmState();
}

class _OfficerCloseConfirmState extends State<OfficerCloseConfirm> {
  final ctl = TextEditingController();
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'تأكيد الإغلاق',
    load: () => Api.call('GET', '/incidents/${widget.id}'),
    content: (c, d, r) {
      final ds = ((d['dispatches'] as List?) ?? const []).cast<Map<String, dynamic>>().where((x) => x['status'] != 'declined').toList();
      bool done(String k) => ds.where((x) => x['kind'] == k).every((x) => x['status'] == 'closed');
      final rows = <(String, bool)>[
        ('تقرير المطافي نهائي', ds.any((x) => x['kind'] == 'firefighter') && done('firefighter')),
        ('تقرير الإسعاف نهائي', ds.any((x) => x['kind'] == 'ems') && done('ems')),
        ('كل تقارير الجهات مكتملة', ds.isNotEmpty && ds.every((x) => x['status'] == 'closed')),
      ];
      return [
      for (final r in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(children: [
            Container(width: 22, height: 22, decoration: BoxDecoration(shape: BoxShape.circle, color: r.$2 ? const Color(0xFF22C55E) : const Color(0xFFD9D4CC))),
            const SizedBox(width: 10),
            Text(r.$2 ? r.$1 : '${r.$1} (غير متاح)', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: r.$2 ? const Color(0xFF16A34A) : Tf.muted)),
          ]),
        ),
      const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('ملاحظات الإغلاق (إجبارية)', style: TextStyle(fontSize: 12.5, color: Tf.muted))),
      TextField(controller: ctl, maxLines: 3, decoration: InputDecoration(filled: true, fillColor: Colors.white, hintText: 'تم إخماد الحريق', border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none))),
      agencyNote('الإغلاق هيبلّغ الجهات والمواطن المُبلّغ.'),
    ];
    },
    bottom: (c, _, r) => [
      primary('تأكيد الإغلاق', () async {
        if (ctl.text.trim().length < 3) {
          ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content: Text('اكتب ملاحظات الإغلاق')));
          return;
        }
        try {
          await Api.call('POST', '/incidents/${widget.id}/closure', {'decision': 'close', 'notes': ctl.text.trim()});
          if (!c.mounted) return;
          await Navigator.of(c).push(MaterialPageRoute<void>(builder: (ctx) => ResultScreen(
            ok: true, glow: true, title: 'تم إغلاق الحادث', subtitle: 'اتبلّغت الجهات والمواطنين المُبلّغين',
            actionLabel: 'ملخص الحادث',
            onAction: () => Navigator.of(ctx).pushReplacement(MaterialPageRoute<void>(builder: (_) => OfficerSummary(id: widget.id))),
            secondaryLabel: 'الرئيسية', onSecondary: () => Navigator.of(ctx).popUntil((r) => r.isFirst),
          )));
        } on ApiError catch (e) {
          if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(e.message)));
        }
      }),
      AgencyGhost('رجوع', () => Navigator.of(c).pop()),
    ],
  );
}

class OfficerSummary extends StatelessWidget {
  final String id;
  const OfficerSummary({super.key, required this.id});
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'ملخص الحادث',
    failTitle: 'تعذّر تحميل الملخص',
    load: () => Api.call('GET', '/incidents/$id'),
    content: (c, d, r) {
      final i = d['incident'] as Map<String, dynamic>;
      final t0 = DateTime.tryParse('${i['createdAt']}');
      final t1 = DateTime.tryParse('${(i['closure'] as Map?)?['at']}');
      return [
        agencyRows([
          ['الحادث', '${shown(i['area'])} · #${i['seq']}'],
          ['الحالة', statusName(i['status'])],
          ['مدة الاستجابة', t0 == null || t1 == null ? 'غير متاح' : _fmtMin(t1.difference(t0).inMinutes)],
          ['القرارات', '${(i['decisions'] as List? ?? []).length}'],
        ]),
        agencyNote('الملخص محفوظ في سجل القرارات.'),
      ];
    },
    bottom: (c, d, r) => [primary('رجوع للحوادث', () => Navigator.of(c).popUntil((r) => r.isFirst))],
  );
}

class OfficerReopen extends StatefulWidget {
  final String id;
  const OfficerReopen({super.key, required this.id});
  @override
  State<OfficerReopen> createState() => _OfficerReopenState();
}

class _OfficerReopenState extends State<OfficerReopen> {
  int chip = 0;
  final ctl = TextEditingController();
  static const names = ['اشتعال مجدد', 'تقرير ناقص', 'انتشار لمنطقة جديدة'];
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'إعادة فتح الحادث',
    content: (c, _, r) => [
      const Padding(padding: EdgeInsets.only(bottom: 10), child: Text('سبب إعادة الفتح', style: TextStyle(color: Tf.muted, fontSize: 13))),
      agencyChips(names, chip, (v) => setState(() => chip = v)),
      const Padding(padding: EdgeInsets.only(top: 16, bottom: 8), child: Text('ملاحظات (إجبارية)', style: TextStyle(fontSize: 12.5, color: Tf.muted))),
      TextField(controller: ctl, maxLines: 2, decoration: InputDecoration(filled: true, fillColor: Colors.white, hintText: 'ظهور دخان من المبنى', border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none))),
      agencyNote('هيتبلغ فريق المطافي والجهات المعنية.'),
    ],
    bottom: (c, _, r) => [
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: FilledButton(
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFBE0DE), foregroundColor: const Color(0xFFC2304A), minimumSize: const Size(0, 54), elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFFF1B8B8)))),
          onPressed: () async {
            if (ctl.text.trim().length < 3) {
              ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content: Text('اكتب الملاحظات')));
              return;
            }
            try {
              await Api.call('POST', '/incidents/${widget.id}/closure', {'decision': 'reopen', 'reason': names[chip], 'notes': ctl.text.trim()});
              if (!c.mounted) return;
              await Navigator.of(c).push(MaterialPageRoute<void>(builder: (ctx) => ResultScreen(
                ok: false, warn: true, light: true, title: 'تمت إعادة فتح الحادث', subtitle: 'الحادث رجع نشط واتبلغت الفرق',
                actionLabel: 'متابعة الحادث', onAction: () => Navigator.of(ctx).popUntil((r) => r.isFirst),
              )));
            } on ApiError catch (e) {
              if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(e.message)));
            }
          },
          child: const Text('إعادة فتح الحادث', style: TextStyle(fontWeight: FontWeight.w800)),
        ),
      ),
      AgencyGhost('رجوع', () => Navigator.of(c).pop()),
    ],
  );
}

class OfficerAccount extends StatelessWidget {
  final Future<void> Function() onLogout;
  const OfficerAccount({super.key, required this.onLogout});
  @override
  Widget build(BuildContext context) {
    final name = '${Api.user?['name'] ?? ''}';
    Widget row(String t, VoidCallback on) => Semantics(button: true, label: t, onTap: on, child: InkWell(onTap: on, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15), child: Row(children: [const Icon(Icons.chevron_left, size: 18, color: Tf.muted), const Spacer(), Text(t, style: const TextStyle(fontWeight: FontWeight.w800, fontVariations: _w800, fontSize: 14))]))));
    return AgencyScreen(
      title: '',
      root: true,
      lead: Row(children: [
        CircleAvatar(radius: 22, backgroundColor: const Color(0xFF2E5B4A), child: Text(name.replaceAll('م. ', '').split(' ').map((p) => p.isEmpty ? '' : p[0]).take(2).join('.'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13))),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('حسابي', style: TextStyle(color: Tf.muted, fontSize: 12.5)),
          Text(name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, fontVariations: _w800, color: Tf.ink)),
        ])),
      ]),
      content: (c, _, r) => [
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
          child: Column(children: [
            row('بياناتي', () => openPage(c, const OfficerProfile())),
            const Divider(height: 1, color: Color(0xFFF0EAE1)),
            row('الإشعارات', () => openPage(c, const OfficerNotifPrefs())),
            const Divider(height: 1, color: Color(0xFFF0EAE1)),
            row('المساعدة', () => openPage(c, const OfficerHelp())),
          ]),
        ),
      ],
      bottom: (c, _, r) => [
        AgencyGhost('تسجيل خروج', () async {
          if (await _sheetConfirm(c, 'تسجيل الخروج؟', 'هتحتاج تدخل تاني', 'تأكيد')) await onLogout();
        }),
      ],
    );
  }
}

class OfficerProfile extends StatefulWidget {
  const OfficerProfile({super.key});
  @override
  State<OfficerProfile> createState() => _OfficerProfileState();
}

class _OfficerProfileState extends State<OfficerProfile> {
  late final phone = TextEditingController(text: '${Api.user?['phone'] ?? ''}');
  late final email = TextEditingController(text: '${Api.user?['email'] ?? ''}');
  InputDecoration deco() => InputDecoration(filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none));
  @override
  Widget build(BuildContext context) {
    final u = Api.user ?? {};
    return AgencyScreen(
      title: 'بياناتي',
      content: (c, _, r) => [
        agencyRows([
          ['الجهة', shown(u['organization'])],
          ['الرقم الوظيفي', shown(u['teamCode'])],
          ['الصلاحية', 'مسؤول حوادث'],
        ]),
        const Padding(padding: EdgeInsets.only(top: 14, bottom: 8), child: Text('الموبايل', style: TextStyle(fontSize: 12.5, color: Tf.muted))),
        TextField(controller: phone, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr, decoration: deco()),
        const Padding(padding: EdgeInsets.only(top: 14, bottom: 8), child: Text('البريد', style: TextStyle(fontSize: 12.5, color: Tf.muted))),
        TextField(controller: email, keyboardType: TextInputType.emailAddress, textDirection: TextDirection.ltr, decoration: deco()),
        agencyNote('الجهة والصلاحية بتتعدل من الإدارة فقط.'),
      ],
      bottom: (c, _, r) => [
        primary('حفظ', () async {
          try {
            final res = await Api.call('PUT', '/me', {'name': Api.user?['name'], 'phone': phone.text.trim(), 'email': email.text.trim()});
            Api.user = Map<String, dynamic>.from(res['user']);
            await Api.persistSession();
            if (c.mounted) {
              ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content: Text('تم حفظ بياناتك')));
              Navigator.of(c).pop();
            }
          } on ApiError catch (e) {
            if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(e.message)));
          }
        }),
      ],
    );
  }
}

class OfficerNotifications extends StatefulWidget {
  const OfficerNotifications({super.key});
  @override
  State<OfficerNotifications> createState() => _OfficerNotificationsState();
}

class _OfficerNotificationsState extends State<OfficerNotifications> {
  int tab = 0;
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'الإشعارات',
    failTitle: 'تعذّر تحميل الإشعارات',
    load: () async {
      final r = await Api.call('GET', '/notifications');
      return r;
    },
    content: (c, d, r) {
      final all = (d['notifications'] as List? ?? []).cast<Map<String, dynamic>>();
      bool res(Map n) => '${n['title']}'.contains('موارد');
      final items = all.where((n) => tab == 0 || (tab == 1 && !res(n)) || (tab == 2 && res(n))).toList();
      return [
        agencyChips(const ['الكل', 'الحوادث', 'الموارد'], tab, (v) => setState(() => tab = v)),
        const SizedBox(height: 10),
        if (items.isEmpty) emptyState('لا توجد إشعارات.'),
        for (final n in items)
          EdgeCard(shown(n['title']), subtitle: '${shown(n['body'])} · ${_ago(n['at'] ?? n['createdAt'])}', edge: n['read'] == true ? const Color(0xFF9A8F84) : const Color(0xFFD64560), chip: n['read'] == true ? null : 'جديد', chipColor: const Color(0xFFFCE0E4)),
      ];
    },
    bottom: (c, d, r) => [primary('رجوع للرئيسية', () async { try { await Api.call('POST', '/notifications/read'); } catch (_) {} if (c.mounted) Navigator.of(c).popUntil((x) => x.isFirst); })],
  );
}

class OfficerHelp extends StatelessWidget {
  const OfficerHelp({super.key});
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'المساعدة والدعم',
    content: (c, _, r) => [
      agencyRows(const [['البدء', 'راجع البلاغ ثم تحقّق منه'], ['التنسيق', 'أكّد الحادث ثم أرسل الاستجابة'], ['الإغلاق', 'راجع التقارير أولًا']]),
      const Padding(padding: EdgeInsets.only(top: 14, bottom: 8), child: Text('التواصل مع الإدارة', style: TextStyle(fontSize: 12.5, color: Tf.muted))),
      Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)), child: const Text('admin@terraflare.eg', textDirection: TextDirection.ltr, style: TextStyle(color: Tf.muted))),
      const Padding(padding: EdgeInsets.only(top: 14, bottom: 8), child: Text('معلومة مهمة', style: TextStyle(fontSize: 12.5, color: Tf.muted))),
      Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)), child: const Text('لا يتم إغلاق الحادث قبل اكتمال تقارير الجهات.', style: TextStyle(color: Tf.muted))),
      agencyNote('القرارات والتنبيهات بتتسجل في سجل الحادث.'),
    ],
    bottom: (c, _, r) => [primary('الرجوع لحسابي', () => Navigator.of(c).pop())],
  );
}


class OfficerNotifPrefs extends StatefulWidget {
  const OfficerNotifPrefs({super.key});
  @override
  State<OfficerNotifPrefs> createState() => _OfficerNotifPrefsState();
}

class _OfficerNotifPrefsState extends State<OfficerNotifPrefs> {
  Map<String, bool> prefs = {};
  String? error;
  bool busy = false;
  static const items = [('newReports', 'بلاغات جديدة'), ('resources', 'طلبات موارد'), ('closures', 'تقارير الإغلاق'), ('field', 'تحديثات الميدان')];
  @override
  void initState() {
    super.initState();
    Api.call('GET', '/officer/prefs').then((d) {
      final p = (d['prefs'] as Map).map((k, v) => MapEntry(k.toString(), v == true));
      if (mounted) setState(() => prefs = p);
    }).catchError((e) {
      if (mounted) setState(() => error = e is ApiError ? e.message : 'تعذر تحميل البيانات');
    });
  }

  Future<void> save() async {
    setState(() { busy = true; error = null; });
    try {
      await Api.call('POST', '/officer/prefs', {'prefs': prefs});
    } on ApiError catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext c) => AgencyScreen(
    title: 'الإشعارات',
    content: (c, d, r) => [
      if (error != null) Text(error!, style: const TextStyle(color: Color(0xFFC2304A))),
      if (prefs.isEmpty && error == null) const Center(child: CircularProgressIndicator()),
      if (prefs.isNotEmpty)
        for (final it in items)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
            child: SwitchListTile(
              value: prefs[it.$1] ?? true,
              activeTrackColor: Tf.orangeB,
              title: Text(it.$2, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
              onChanged: (v) { setState(() => prefs[it.$1] = v); save(); },
            ),
          ),
    ],
    bottom: (c, d, r) => [
      primary('رجوع', () => Navigator.of(c).pop()),
      AgencyGhost('عرض الإشعارات', () => openPage(c, const OfficerNotifications())),
    ],
  );
}


/// Escalation screen driven by a real field update (spread increasing, hazard or trapped people).
class OfficerSpread extends StatelessWidget {
  final Map<String, dynamic> incident;
  final Map<String, dynamic> update;
  const OfficerSpread({super.key, required this.incident, required this.update});
  @override
  Widget build(BuildContext context) => ResultScreen(
    ok: false, glow: true,
    title: update['spread'] == 'يزيد' ? 'الحريق بينتشر' : 'خطر في الموقع',
    subtitle: '${update['text']}'.isEmpty ? 'تحديث من فريق المطافي' : '${update['text']}',
    rows: [
      ('الموقع', shown(incident['area'])),
      ('الخطر', update['trapped'] == true ? 'ناس محاصرين' : update['hazard'] == true ? 'غاز أو انفجار' : 'مرتفع'),
    ],
    actionLabel: 'رفع الأولوية',
    onAction: () => openPage(context, OfficerPriority(incident: incident)),
    secondaryLabel: 'إرسال تنبيه جديد',
    onSecondary: () => openPage(context, const OfficerAlertForm()),
  );
}

int _minsSince(dynamic at) {
  final t = DateTime.tryParse('$at');
  return t == null ? 0 : DateTime.now().toUtc().difference(t.toUtc()).inMinutes;
}

/// Shown for a dispatch request that no team has answered for 3 minutes or more.
class OfficerCancel extends StatefulWidget {
  final Map<String, dynamic> d;
  final dynamic seq;
  const OfficerCancel({super.key, required this.d, this.seq});
  @override
  State<OfficerCancel> createState() => _OfficerCancelState();
}

class _OfficerCancelState extends State<OfficerCancel> {
  final ctl = TextEditingController();
  bool busy = false;
  Future<void> _go(BuildContext c) async {
    if (ctl.text.trim().isEmpty) return;
    setState(() => busy = true);
    try {
      await Api.call('POST', '/dispatches/${widget.d['id']}/cancel', {'reason': ctl.text.trim()});
      if (!mounted) return;
      Navigator.of(c).push(MaterialPageRoute<void>(builder: (ctx) => ResultScreen(
        ok: false, warn: true, glow: true, light: true, title: 'تم إلغاء الطلب',
        subtitle: 'اتبعت إشعار للجهة بإلغاء الطلب #${widget.seq ?? ''}',
        actionLabel: 'تم', onAction: () { var n = 0; Navigator.of(ctx).popUntil((r) => n++ >= 2); },
      )));
    } on ApiError catch (e) {
      if (mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'إلغاء الطلب',
    content: (c, _, r) => [
      EdgeCard('${widget.d['kind'] == 'ems' ? 'الإسعاف' : 'المطافي'} · ${widget.d['teamName'] ?? 'أي وحدة متاحة'}', subtitle: statusName('${widget.d['status']}'), edge: const Color(0xFFD98A0B)),
      const SizedBox(height: 10),
      TextField(
        controller: ctl, maxLines: 2,
        decoration: InputDecoration(filled: true, fillColor: Colors.white, hintText: 'سبب الإلغاء (إجباري)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none)),
      ),
    ],
    bottom: (c, _, r) => [
      primary(busy ? 'جاري الإلغاء...' : 'تأكيد الإلغاء', busy ? null : () => _go(c)),
      AgencyGhost('رجوع', () => Navigator.of(c).pop()),
    ],
  );
}

class OfficerRevision extends StatefulWidget {
  final Map<String, dynamic> d;
  final dynamic seq;
  const OfficerRevision({super.key, required this.d, this.seq});
  @override
  State<OfficerRevision> createState() => _OfficerRevisionState();
}

class _OfficerRevisionState extends State<OfficerRevision> {
  final ctl = TextEditingController();
  bool busy = false;
  Future<void> _go(BuildContext c) async {
    if (ctl.text.trim().isEmpty) return;
    setState(() => busy = true);
    try {
      await Api.call('POST', '/dispatches/${widget.d['id']}/report/revision', {'note': ctl.text.trim()});
      if (!mounted) return;
      Navigator.of(c).push(MaterialPageRoute<void>(builder: (ctx) => ResultScreen(
        ok: true, glow: true, light: true, title: 'اتبعت طلب التعديل',
        subtitle: 'الجهة هتشوف ملاحظتك وتعدّل التقرير',
        actionLabel: 'تم', onAction: () { var n = 0; Navigator.of(ctx).popUntil((r) => n++ >= 2); },
      )));
    } on ApiError catch (e) {
      if (mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'طلب تعديل التقرير',
    content: (c, _, r) => [
      EdgeCard('تقرير ${widget.d['kind'] == 'ems' ? 'الإسعاف' : 'المطافي'}', subtitle: shown(widget.d['finalReport']), edge: const Color(0xFF3DBB8A), chip: 'مستلم', chipColor: const Color(0xFFDDF5E8)),
      const SizedBox(height: 10),
      TextField(
        controller: ctl, maxLines: 3,
        decoration: InputDecoration(filled: true, fillColor: Colors.white, hintText: 'اكتب المطلوب تعديله (إجباري)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none)),
      ),
    ],
    bottom: (c, _, r) => [
      primary(busy ? 'جاري الإرسال...' : 'إرسال طلب التعديل', busy ? null : () => _go(c)),
      AgencyGhost('رجوع', () => Navigator.of(c).pop()),
    ],
  );
}

class OfficerNoReply extends StatelessWidget {
  final Map<String, dynamic> d;
  final dynamic seq;
  const OfficerNoReply({super.key, required this.d, this.seq});
  @override
  Widget build(BuildContext context) => ResultScreen(
    ok: false, warn: true, light: true, topFlex: 3,
    title: 'لا رد من الجهة',
    subtitle: 'مفيش رد خلال ${_minsSince((d['history'] as List).first['at'])} دقائق',
    actionLabel: 'إعادة الإرسال',
    onAction: () async {
      try {
        await Api.call('POST', '/dispatches/${d['id']}/resend', {});
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اتبعت تذكير للجهة')));
          Navigator.of(context).pop();
        }
      } on ApiError catch (e) {
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    },
    secondaryLabel: 'اتصال مباشر',
    onSecondary: () => openPage(context, const OfficerCoordinate()),
  );
}
