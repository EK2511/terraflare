import 'package:flutter/material.dart';
import 'dart:math' as math;
import 'api.dart';
import 'design.dart';
import 'roles.dart';
import 'admin_flow.dart';

const _w800 = [FontVariation('wght', 800)];

String _relTime(dynamic at) {
  final t = DateTime.tryParse(at?.toString() ?? '')?.toLocal();
  if (t == null) return '';
  final m = DateTime.now().difference(t).inMinutes;
  if (m < 1) return 'الآن';
  if (m < 60) return 'منذ $m د';
  final h = m ~/ 60;
  if (h < 24) return 'منذ $h س';
  final d = h ~/ 24;
  if (d == 1) return 'منذ يوم';
  if (d == 2) return 'منذ يومين';
  if (d <= 10) return 'منذ $d أيام';
  return 'منذ $d يوم';
}

/// Figma-style screen: big title on the start side, round back chip, no AppBar.
class AgencyScreen extends StatefulWidget {
  final String title;
  final String Function(Map<String, dynamic> d)? titleFrom;
  final bool root;
  final Future<Map<String, dynamic>> Function()? load;
  final List<Widget> Function(BuildContext, Map<String, dynamic>, Future<void> Function()) content;
  final List<Widget> Function(BuildContext, Map<String, dynamic>, Future<void> Function())? bottom;
  final Widget? lead;
  final String? failTitle;
  const AgencyScreen({super.key, required this.title, this.titleFrom, required this.content, this.load, this.bottom, this.root = false, this.lead, this.failTitle});
  @override
  State<AgencyScreen> createState() => _AgencyScreenState();
}

class _AgencyScreenState extends State<AgencyScreen> {
  Map<String, dynamic>? data;
  String? error;
  bool loading = false;
  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    if (widget.load == null) {
      setState(() => data = {});
      return;
    }
    setState(() => loading = true);
    try {
      final d = await widget.load!();
      if (mounted) setState(() { data = d; error = null; });
    } on ApiError catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = 'تعذر تحميل البيانات. حاول تاني.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Tf.cream,
    body: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
            child: widget.lead ??
                Row(
                  children: [
                    if (!widget.root) ...[
                      Material(
                        color: Colors.white,
                        shape: const CircleBorder(),
                        elevation: 2,
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => Navigator.of(context).maybePop(),
                          child: const SizedBox(width: 38, height: 38, child: Icon(Icons.chevron_right, size: 20, color: Tf.ink, semanticLabel: 'رجوع')),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(child: Text(widget.titleFrom?.call(data ?? {}) ?? widget.title, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, fontVariations: [FontVariation('wght', 900)], color: Tf.ink))),
                  ],
                ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 16),
                children: [
                  if (loading && data == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
                  if (error != null && widget.failTitle != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 40),
                      child: Column(children: [
                        Stack(alignment: Alignment.center, children: [
                          for (final r in const [(176.0, .08), (144.0, .14)]) Container(width: r.$1, height: r.$1, decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFFE5566D).withValues(alpha: r.$2))),
                          Container(width: 104, height: 104, decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [Color(0xFFE5566D), Color(0xFFC2304A)])), child: const Icon(Icons.close, color: Colors.white, size: 52)),
                        ]),
                        const SizedBox(height: 26),
                        Text(widget.failTitle!, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, fontVariations: _w800, color: Tf.ink)),
                        const SizedBox(height: 8),
                        const Text('تأكد من الاتصال', style: TextStyle(color: Tf.muted)),
                        const SizedBox(height: 40),
                        SizedBox(width: double.infinity, child: primary('إعادة المحاولة', refresh)),
                      ]),
                    )
                  else if (error != null)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: const Color(0xFFFBE4D6), borderRadius: BorderRadius.circular(16)),
                      child: Column(children: [Text(error!, textAlign: TextAlign.center), TextButton(onPressed: refresh, child: const Text('إعادة المحاولة'))]),
                    ),
                  if (data != null) ...widget.content(context, data!, refresh),
                ],
              ),
            ),
          ),
          if (data != null && widget.bottom != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.bottom!(context, data!, refresh)),
            ),
        ],
      ),
    ),
  );
}

Widget agencyRows(List<List<String>> rows) => Container(
  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
  child: Column(
    children: [
      for (var i = 0; i < rows.length; i++) ...[
        if (i > 0) const Divider(height: 1, color: Color(0xFFF0EAE1)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Expanded(child: Text(rows[i][0], style: const TextStyle(color: Tf.muted, fontSize: 13))),
              const SizedBox(width: 12),
              Expanded(child: Text(rows[i][1], textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w800, fontVariations: _w800, fontSize: 13))),
            ],
          ),
        ),
      ],
    ],
  ),
);

Widget agencyNote(String text) => Container(
  margin: const EdgeInsets.only(top: 10),
  padding: const EdgeInsets.all(14),
  decoration: BoxDecoration(color: const Color(0xFFF5E6D6), borderRadius: BorderRadius.circular(16)),
  child: Text(text, style: const TextStyle(fontSize: 12, height: 1.6, color: Color(0xFFC2304A))),
);

Widget agencyChips(List<String> labels, int selected, ValueChanged<int> on) => Wrap(
  spacing: 8,
  runSpacing: 8,
  textDirection: TextDirection.rtl,
  children: [
    for (var i = 0; i < labels.length; i++)
      Semantics(
        button: true,
        selected: i == selected,
        label: labels[i],
        onTap: () => on(i),
        excludeSemantics: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => on(i),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(color: i == selected ? Tf.orangeB : Colors.white, borderRadius: BorderRadius.circular(18)),
            child: Text(labels[i], style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: i == selected ? Colors.white : Tf.ink)),
          ),
        ),
      ),
  ],
);

Color _sevColor(dynamic s) => s == 'critical' || s == 'high' ? const Color(0xFFE5566D) : s == 'medium' ? const Color(0xFFE8A020) : const Color(0xFF3DBB8A);

String _initials(String n) {
  final p = n.trim().split(RegExp(r'\s+'));
  return p.length > 1 ? '${p[0][0]}.${p[1][0]}' : (n.isEmpty ? '؟' : n[0]);
}

class AgencyHome extends StatelessWidget {
  final VoidCallback goAlerts, goIncidents;
  const AgencyHome({super.key, required this.goAlerts, required this.goIncidents});
  @override
  Widget build(BuildContext c) {
    final name = Api.user?['name']?.toString() ?? 'ممثل الجهة';
    final org = (Api.user?['organization'] ?? '').toString();
    return AgencyScreen(
      title: '',
      root: true,
      lead: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('ممثل الجهة الحكومية', style: TextStyle(fontSize: 11, color: Tf.muted)),
                Text(org.isEmpty ? name : org, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, fontVariations: _w800)),
              ],
            ),
          ),
          CircleAvatar(radius: 22, backgroundColor: const Color(0xFF1F5C46), child: Text(_initials(name), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800))),
        ],
      ),
      load: () async {
        final s = await Api.call('GET', '/agency/summary');
        final i = await Api.call('GET', '/incidents');
        final a = await Api.call('GET', '/alerts');
        return {...s, 'list': i['incidents'], 'alerts': a['alerts'], 'risk': await riskModel()};
      },
      content: (c, d, reload) {
        final list = (d['list'] as List? ?? []).where((x) => x['status'] != 'closed' && x['status'] != 'rejected').take(2).toList();
        final alerts = d['alerts'] as List? ?? [];
        return [
          Row(children: [
            Expanded(child: StatCard('${(d['incidents'] ?? 0) - (d['closed'] ?? 0)}', 'حوادث مسندة')),
            const SizedBox(width: 10),
            Expanded(child: StatCard('${d['pendingResources'] ?? 0}', 'طلبات دعم')),
            const SizedBox(width: 10),
            Expanded(child: StatCard('${alerts.length}', 'تحذيرات منشورة')),
          ]),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: () => openPage(c, const AgencyForecastPage()),
            child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFFFBE4D6), Color(0xFFF7D2B8)], begin: Alignment.topRight, end: Alignment.bottomLeft),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFF2B88F)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  const Expanded(child: Text('توقعات الذكاء الاصطناعي', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, fontVariations: _w800))),
                  Container(width: 36, height: 36, decoration: const BoxDecoration(shape: BoxShape.circle, color: Tf.orangeA), child: const Icon(Icons.auto_awesome, color: Colors.white, size: 18)),
                ]),
                const SizedBox(height: 4),
                Text(d['risk'] == null ? 'نموذج التنبؤ غير متاح حاليًا. التحذيرات المعروضة نشرها المسؤولون فقط.' : topRiskText((d['risk'] as Map).cast<String, dynamic>()), style: const TextStyle(fontSize: 11, color: Tf.muted)),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final a in alerts.take(3))
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [Text(shown(a['area']).isEmpty ? 'تحذير' : shown(a['area']), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)), const SizedBox(width: 6), CircleAvatar(radius: 4, backgroundColor: _sevColor(a['severity']))]),
                    ),
                ]),
              ],
            ),
            ),
          ),
          const SizedBox(height: 6),
          if (list.isEmpty) emptyState('لا توجد حوادث مفتوحة.'),
          for (final i in list)
            EdgeCard('حادث مسند · #${i['seq']}', subtitle: '${shown(i['area'])} · ${shown(i['type'])}', chip: i['severity'] == 'high' || i['severity'] == 'critical' ? 'عاجل' : 'نشط', edge: _sevColor(i['severity']), chipColor: i['severity'] == 'high' || i['severity'] == 'critical' ? const Color(0xFFFCE0E4) : const Color(0xFFFCEBC8), onTap: () => openPage(c, AgencyIncidents(initial: i))),
        ];
      },
      bottom: (c, d, r) => [AgencyGhost('عرض التحذير الوارد', goAlerts)],
    );
  }
}

class AgencyIncidents extends StatefulWidget {
  final Map? initial;
  const AgencyIncidents({super.key, this.initial});
  @override
  State<AgencyIncidents> createState() => _AgencyIncidentsState();
}

class _AgencyIncidentsState extends State<AgencyIncidents> {
  int f = 0;
  static const labels = ['الكل', 'عاجلة', 'نشطة', 'مكتملة'];
  @override
  Widget build(BuildContext c) => AgencyScreen(
    title: 'الحوادث المسندة',
    root: widget.initial == null,
    load: () => Api.call('GET', '/incidents'),
    content: (c, d, reload) {
      var list = (d['incidents'] as List? ?? []).where((x) => x['status'] != 'rejected').toList();
      bool urgent(x) => x['severity'] == 'high' || x['severity'] == 'critical';
      list = switch (f) {
        1 => list.where((x) => x['status'] != 'closed' && urgent(x)).toList(),
        2 => list.where((x) => x['status'] != 'closed').toList(),
        3 => list.where((x) => x['status'] == 'closed').toList(),
        _ => list,
      };
      return [
        Align(alignment: AlignmentDirectional.centerStart, child: agencyChips(labels, f, (i) => setState(() => f = i))),
        const SizedBox(height: 10),
        if (list.isEmpty) emptyState('لا توجد حوادث في هذا التصنيف.'),
        for (final i in list)
          EdgeCard(
            '#${i['seq']} · ${shown(i['type'])}',
            subtitle: _relTime(i['createdAt']).isEmpty ? shown(i['area']) : '${shown(i['area'])} · ${_relTime(i['createdAt'])}',
            chip: i['status'] == 'closed' ? 'مكتمل' : urgent(i) ? 'عاجل' : 'نشط',
            edge: i['status'] == 'closed' ? const Color(0xFF3DBB8A) : _sevColor(i['severity']),
            chipColor: i['status'] == 'closed' ? const Color(0xFFDDF5E8) : urgent(i) ? const Color(0xFFFCE0E4) : const Color(0xFFFCEBC8),
            onTap: () => openPage(c, AgencyIncidentPage(inc: Map<String, dynamic>.from(i as Map))),
          ),
      ];
    },
  );
}

class AgencyResourcesHub extends StatelessWidget {
  const AgencyResourcesHub({super.key});
  @override
  Widget build(BuildContext c) => AgencyScreen(
    title: 'الموارد والدعم',
    root: true,
    load: () async {
      final r = await Api.call('GET', '/agency/requests');
      final rep = await Api.call('GET', '/agency/report');
      Map reg = const {};
      try { reg = await Api.call('GET', '/agency/registry'); } catch (_) {}
      return {...r, 'coordination': rep['coordination'] ?? [], 'registry': reg};
    },
    content: (c, d, reload) {
      final items = d['requests'] as List? ?? [];
      final co = d['coordination'] as List? ?? [];
      int n(String s) => items.where((r) => r['status'] == s).length;
      final depts = co.map((x) => x['department'].toString()).toSet().length;
      final reg = d['registry'] as Map? ?? const {};
      final totals = reg['totals'] as Map? ?? const {};
      int avail(String f, String used) {
        final t = (totals[f] as num?)?.toInt();
        if (t == null) return -1;
        return t - ((totals[used] as num?)?.toInt() ?? 0);
      }
      final sup = avail('supportUnits', 'supportUnitsCommitted'), per = avail('personnel', 'personnelDeployed'), veh = avail('vehicles', 'vehiclesInUse');
      return [
        Row(children: [
          Expanded(child: StatCard(sup < 0 ? '—' : '$sup', 'وحدات دعم')),
          const SizedBox(width: 10),
          Expanded(child: StatCard(per < 0 ? '—' : '$per', 'أفراد')),
          const SizedBox(width: 10),
          Expanded(child: StatCard(veh < 0 ? '—' : '$veh', 'مركبات')),
        ]),
        const SizedBox(height: 8),
        EdgeCard('طلبات مساعدة إضافية', subtitle: 'طلبات بانتظار قرارك', chip: '${n('requested')}', onTap: () async { await openPage(c, const AgencyRequests()); await reload(); }),
        EdgeCard('تنسيق مع جهات أخرى', subtitle: 'سجل خطط التنسيق', edge: const Color(0xFFD64560), chip: '$depts جهات', onTap: () => openPage(c, AgencyCoordinationList(entries: co))),
        EdgeCard('توفير موارد لحادث', subtitle: 'الطلبات المعتمدة', edge: const Color(0xFF3DBB8A), chip: '${n('accepted') + n('partial')}', chipColor: const Color(0xFFDDF5E8), onTap: () async { await openPage(c, const AgencyRequests()); await reload(); }),
      ];
    },
  );
}

class AgencyGhost extends StatelessWidget {
  final String text;
  final VoidCallback? onTap;
  const AgencyGhost(this.text, this.onTap, {super.key});
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: Color(0xFFEADFD2))),
    elevation: 2,
    shadowColor: const Color(0x22000000),
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: SizedBox(height: 52, child: Center(child: Text(text, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, fontVariations: _w800, color: Tf.ink)))),
    ),
  );
}

Future<void> agencyResult(BuildContext c, String title, String subtitle, String action, {VoidCallback? then, String? ghostLabel, VoidCallback? onGhost}) =>
    Navigator.of(c).push(MaterialPageRoute<void>(builder: (ctx) => ResultScreen(ok: true, title: title, subtitle: subtitle, actionLabel: action, onAction: () { Navigator.of(ctx).pop(); then?.call(); }, secondaryLabel: ghostLabel, onSecondary: onGhost == null ? null : () { Navigator.of(ctx).pop(); onGhost(); })));

class AgencyOrgPage extends StatelessWidget {
  final Future<void> Function() onLogout;
  const AgencyOrgPage({super.key, required this.onLogout});
  @override
  Widget build(BuildContext c) {
    final name = Api.user?['name']?.toString() ?? '';
    final org = (Api.user?['organization'] ?? '').toString();
    Widget row(String t, VoidCallback on) => InkWell(
      onTap: on,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(children: [const Icon(Icons.chevron_left, size: 18, color: Tf.muted), const Spacer(), Text(t, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14))]),
      ),
    );
    return AgencyScreen(
      title: 'الجهة',
      root: true,
      content: (c, d, r) => [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('حساب ممثل الجهة الحكومية', style: TextStyle(fontSize: 11, color: Tf.muted)),
              Text(org.isEmpty ? name : org, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, fontVariations: _w800)),
            ])),
            CircleAvatar(radius: 22, backgroundColor: const Color(0xFF1F5C46), child: Text(_initials(name), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800))),
          ]),
        ),
        Container(
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
          child: Column(children: [
            row('معلومات الجهة', () => openPage(c, const AgencyInfoPage())),
            const Divider(height: 1, color: Color(0xFFF0EAE1)),
            row('بيانات التواصل والتشغيل', () => openPage(c, const AgencyEditPage())),
            const Divider(height: 1, color: Color(0xFFF0EAE1)),
            row('نتائج الاستجابة', () => openPage(c, const AgencyResults())),
            const Divider(height: 1, color: Color(0xFFF0EAE1)),
            row('الإشعارات', () => openPage(c, const AgencyNotifPrefs())),
          ]),
        ),
      ],
      bottom: (c, d, r) => [AgencyGhost('تسجيل خروج', () async {
        final ok = await showModalBottomSheet<bool>(
          context: c,
          backgroundColor: Colors.white,
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
          builder: (ctx) => Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: const Color(0xFFE2DCD2), borderRadius: BorderRadius.circular(2)))),
              const SizedBox(height: 18),
              const Text('تسجيل الخروج؟', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, fontVariations: _w800)),
              const SizedBox(height: 8),
              const Text('هتحتاج تدخل تاني.', style: TextStyle(color: Tf.muted, fontSize: 13)),
              const SizedBox(height: 18),
              GradientButton('تأكيد', () => Navigator.pop(ctx, true)),
              const SizedBox(height: 10),
              AgencyGhost('إلغاء', () => Navigator.pop(ctx, false)),
            ]),
          ),
        );
        if (ok == true) await onLogout();
      })],
    );
  }
}

class AgencyInfoPage extends StatelessWidget {
  const AgencyInfoPage({super.key});
  @override
  Widget build(BuildContext c) => AgencyScreen(
    title: 'معلومات الجهة',
    load: () => Api.call('GET', '/agency/profile'),
    content: (c, d, r) {
      final u = d['user'] as Map? ?? {};
      return [
        agencyRows([
          ['الجهة', shown(u['organization'])],
          ['الكود', shown(u['teamCode'])],
          ['ممثل الجهة الحكومية', shown(u['name'])],
          ['المنصب', shown(u['position'])],
          ['الحالة', u['status'] == 'active' ? 'مفعّل' : statusName(u['status'])],
        ]),
      ];
    },
    bottom: (c, d, r) => [
      GradientButton('تعديل بيانات التواصل', () async { await openPage(c, const AgencyEditPage()); await r(); }),
      const SizedBox(height: 10),
      AgencyGhost('رجوع', () => Navigator.of(c).maybePop()),
    ],
  );
}

class AgencyEditPage extends StatefulWidget {
  const AgencyEditPage({super.key});
  @override
  State<AgencyEditPage> createState() => _AgencyEditPageState();
}

class _AgencyEditPageState extends State<AgencyEditPage> {
  final phone = TextEditingController(), email = TextEditingController(), cover = TextEditingController();
  String hours = '24';
  String? error;
  bool busy = false, loaded = false;
  @override
  void initState() {
    super.initState();
    Api.call('GET', '/agency/profile').then((d) {
      final p = d['profile'] as Map;
      if (!mounted) return;
      setState(() {
        phone.text = p['opsPhone'] ?? '';
        email.text = p['opsEmail'] ?? '';
        cover.text = p['coverage'] ?? '';
        hours = p['hours'] ?? '24';
        loaded = true;
      });
    }).catchError((e) {
      if (mounted) setState(() { error = e is ApiError ? e.message : 'تعذر تحميل البيانات'; loaded = true; });
    });
  }

  Future<void> save() async {
    setState(() { busy = true; error = null; });
    try {
      await Api.call('POST', '/agency/profile', {'opsPhone': phone.text, 'opsEmail': email.text, 'hours': hours, 'coverage': cover.text});
      if (!mounted) return;
      await agencyResult(context, 'تم حفظ بيانات الجهة', 'التعديلات محفوظة في حساب الجهة', 'معلومات الجهة', then: () => Navigator.of(context).maybePop());
    } on ApiError catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget label(String t) => Padding(padding: const EdgeInsets.only(top: 12, bottom: 6), child: Text(t, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)));
  Widget field(TextEditingController ctl, String hint, {TextInputType? kb}) => TextField(
    controller: ctl,
    keyboardType: kb,
    textDirection: TextDirection.ltr,
    decoration: InputDecoration(hintText: hint, filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none)),
  );
  @override
  Widget build(BuildContext c) => AgencyScreen(
    title: 'تعديل بيانات الجهة',
    content: (c, d, r) => [
      if (!loaded) const Center(child: CircularProgressIndicator()),
      if (error != null) Text(error!, style: const TextStyle(color: Color(0xFFC2304A))),
      label('رقم غرفة العمليات'),
      field(phone, '+20 2 1234 0123', kb: TextInputType.phone),
      label('البريد التشغيلي'),
      field(email, 'ops@civildef.gov.eg', kb: TextInputType.emailAddress),
      label('ساعات التشغيل'),
      agencyChips(const ['24 ساعة', 'نهاري', 'حسب الطلب'], const ['24', 'day', 'onrequest'].indexOf(hours), (i) => setState(() => hours = const ['24', 'day', 'onrequest'][i])),
      label('نطاق التغطية'),
      TextField(controller: cover, decoration: InputDecoration(hintText: 'القاهرة الكبرى', filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none))),
    ],
    bottom: (c, d, r) => [GradientButton('حفظ', busy ? null : save), const SizedBox(height: 10), AgencyGhost('إلغاء', () => Navigator.of(c).maybePop())],
  );
}

class AgencyNotifPrefs extends StatefulWidget {
  const AgencyNotifPrefs({super.key});
  @override
  State<AgencyNotifPrefs> createState() => _AgencyNotifPrefsState();
}

class _AgencyNotifPrefsState extends State<AgencyNotifPrefs> {
  Map<String, bool> prefs = {};
  String? error;
  bool busy = false;
  static const items = [('alerts', 'تحذيرات الذكاء الاصطناعي'), ('incidents', 'حوادث جديدة مسندة'), ('resources', 'طلبات الدعم الإضافي'), ('reports', 'تقارير النتائج')];
  @override
  void initState() {
    super.initState();
    Api.call('GET', '/agency/profile').then((d) {
      final p = (d['profile']['prefs'] as Map).map((k, v) => MapEntry(k.toString(), v == true));
      if (mounted) setState(() => prefs = p);
    }).catchError((e) {
      if (mounted) setState(() => error = e is ApiError ? e.message : 'تعذر تحميل البيانات');
    });
  }

  Future<void> save() async {
    setState(() { busy = true; error = null; });
    try {
      await Api.call('POST', '/agency/profile', {'prefs': prefs});
      if (!mounted) return;
      await agencyResult(context, 'تم حفظ تفضيلات الإشعارات', 'تفضيلاتك اتحدّثت بنجاح', 'الجهة', then: () => Navigator.of(context).maybePop());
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
              value: prefs[it.$1] ?? false,
              activeTrackColor: Tf.orangeB,
              title: Text(it.$2, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
              onChanged: (v) => setState(() => prefs[it.$1] = v),
            ),
          ),
      agencyNote('التفضيلات تُحفظ في حسابك. إرسال الإشعارات الخارجية غير متصل بعد.'),
    ],
    bottom: (c, d, r) => [GradientButton('حفظ', busy || prefs.isEmpty ? null : save)],
  );
}

String _kindName(String k) => k == 'firefighter' ? 'إطفاء' : k == 'ems' ? 'إسعاف' : k == 'officer' ? 'شرطة' : 'جهة دعم';
String _sevLabel(dynamic s) => s == 'critical' ? 'خطورة حرجة' : s == 'high' ? 'خطورة عالية' : s == 'medium' ? 'خطورة متوسطة' : 'خطورة منخفضة';
String reqStatus(dynamic s) => s == 'accepted' ? 'معتمد' : s == 'partial' ? 'اعتماد جزئي' : s == 'declined' ? 'مرفوض' : s == 'fulfilled' ? 'تم توفيره' : 'جديد';
Color _reqEdge(dynamic s) => s == 'accepted' || s == 'fulfilled' ? const Color(0xFF3DBB8A) : s == 'declined' ? const Color(0xFFD64560) : s == 'partial' ? const Color(0xFFE8A020) : const Color(0xFFF7853E);
Color _reqChipColor(dynamic s) => s == 'accepted' || s == 'fulfilled' ? const Color(0xFFDDF5E8) : s == 'declined' ? const Color(0xFFFCE0E4) : s == 'partial' ? const Color(0xFFFCEBC8) : const Color(0xFFFBE4D6);

class IncidentMapCard extends StatelessWidget {
  final dynamic severity;
  final String label;
  final double? lat, lon;
  /// Optional team base [lat, lon]: draws a dashed route from the base to the incident.
  final List<double>? routeFrom;
  /// Optional hotspot blobs (e.g. live FIRMS thermal points).
  final List<MapBlob> blobs;
  final int zoom;
  const IncidentMapCard({super.key, this.severity, this.label = 'VIIRS غير متصل', this.lat, this.lon, this.routeFrom, this.blobs = const [], this.zoom = 15});
  @override
  Widget build(BuildContext c) => ClipRRect(
    borderRadius: BorderRadius.circular(24),
    child: SizedBox(
      height: 210,
      child: Stack(
        children: [
          Positioned.fill(child: RealMapTiles(lat: lat, lon: lon, severity: severity, footprint: routeFrom == null && blobs.isEmpty, routeFrom: routeFrom, blobs: blobs, zoom: zoom)),
          Positioned(
            top: 10,
            right: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(color: const Color(0xCC110F0E), borderRadius: BorderRadius.circular(12)),
              child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800)),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Real dark map tiles (CartoDB / OpenStreetMap) served through the backend's
/// tile cache, centered on the incident's real coordinates with a marker.
/// A soft glowing hotspot drawn on [RealMapTiles] at a real coordinate.
class MapBlob {
  final double lat, lon;
  final Color color;
  final String label;
  const MapBlob(this.lat, this.lon, this.color, this.label);
}

class RealMapTiles extends StatelessWidget {
  final double? lat, lon;
  final dynamic severity;
  final int zoom;
  /// Optional boundary as [lat, lon] pairs; the map then fits it and draws it.
  final List<List<double>>? polygon;
  /// When true and only a point is known, derive an estimated detection
  /// footprint (octagon ~350 m across) from the point's own coordinates.
  final bool footprint;
  /// Optional start point [lat, lon] of a route to (lat, lon).
  final List<double>? routeFrom;
  /// Optional hotspot blobs with labels (forecast map).
  final List<MapBlob> blobs;
  /// Free (user-driven) view: centre on [viewLat],[viewLon] at exactly [zoom] instead of
  /// fitting the boundary; the marker and footprint stay at their own coordinates.
  final bool free;
  final double? viewLat, viewLon;
  const RealMapTiles({super.key, this.lat, this.lon, this.severity, this.zoom = 15, this.polygon, this.footprint = false, this.routeFrom, this.blobs = const [], this.free = false, this.viewLat, this.viewLon});
  @override
  Widget build(BuildContext context) {
    var la = lat ?? 30.0444, lo = lon ?? 31.2357; // default: central Cairo
    var poly = polygon != null && polygon!.length >= 3 ? polygon! : null;
    final rf = routeFrom != null && lat != null && lon != null ? routeFrom : null;
    if (poly == null && rf != null) {
      // Fit the route: a thin box around base and incident.
      poly = [[lat!, lon!], [rf[0], rf[1]], [lat!, lon!]];
    }
    if (poly == null && footprint && lat != null && lon != null) poly = _footprint(lat!, lon!);
    if (free) {
      la = viewLat ?? la;
      lo = viewLon ?? lo;
    } else if (poly != null) {
      la = (poly.map((p) => p[0]).reduce(math.min) + poly.map((p) => p[0]).reduce(math.max)) / 2;
      lo = (poly.map((p) => p[1]).reduce(math.min) + poly.map((p) => p[1]).reduce(math.max)) / 2;
    }
    final mc = severity == 'critical' || severity == 'high'
        ? const Color(0xFFF0763F)
        : severity == 'medium'
        ? const Color(0xFFF4B01F)
        : const Color(0xFFF7853E);
    return LayoutBuilder(builder: (context, bc) {
      final w = bc.maxWidth.isFinite ? bc.maxWidth : 390.0;
      final h = bc.maxHeight.isFinite ? bc.maxHeight : 148.0;
      var zoom = this.zoom;
      if (poly != null && !free) {
        double mx(double lon) => (lon + 180) / 360;
        double my(double lat) => (1 - math.log(math.tan(lat * math.pi / 180) + 1 / math.cos(lat * math.pi / 180)) / math.pi) / 2;
        final dx = (poly.map((p) => mx(p[1])).reduce(math.max) - poly.map((p) => mx(p[1])).reduce(math.min)).abs();
        final dy = (poly.map((p) => my(p[0])).reduce(math.max) - poly.map((p) => my(p[0])).reduce(math.min)).abs();
        zoom = 17;
        while (zoom > 3 && (dx * 256 * math.pow(2, zoom) > w * .8 || dy * 256 * math.pow(2, zoom) > h * .8)) {
          zoom--;
        }
      }
      final scale = math.pow(2, zoom).toDouble();
      final latRad = la * math.pi / 180;
      final tx = (lo + 180) / 360 * scale;
      final ty = (1 - math.log(math.tan(latRad) + 1 / math.cos(latRad)) / math.pi) / 2 * scale;
      final cx = tx * 256, cy = ty * 256;
      final ox = cx - w / 2, oy = cy - h / 2;
      final x0 = (ox / 256).floor(), x1 = ((ox + w) / 256).floor();
      final y0 = (oy / 256).floor(), y1 = ((oy + h) / 256).floor();
      final max = scale.toInt();
      final children = <Widget>[Positioned.fill(child: Container(color: const Color(0xFF0B1B17)))];
      for (var x = x0; x <= x1; x++) {
        for (var y = y0; y <= y1; y++) {
          if (x < 0 || y < 0 || x >= max || y >= max) continue;
          children.add(Positioned(
            left: x * 256 - ox,
            top: y * 256 - oy,
            width: 256,
            height: 256,
            child: ColorFiltered(
              // Dark map look: invert the OSM tile and tint it toward the app's deep green.
              colorFilter: const ColorFilter.matrix(<double>[
                -0.55, 0, 0, 0, 150,
                0, -0.60, 0, 0, 165,
                0, 0, -0.58, 0, 150,
                0, 0, 0, 1, 0,
              ]),
              child: Image.network(
                '${Api.base}/api/tiles/$zoom/$x/$y.png',
                fit: BoxFit.none,
                gaplessPlayback: true,
                errorBuilder: (_, e, s) => Container(color: const Color(0xFF0B1B17)),
                loadingBuilder: (ctx, child, p) => p == null ? child : Container(color: const Color(0xFF0B1B17)),
              ),
            ),
          ));
        }
      }
      if (rf != null) {
        Offset pt(double la2, double lo2) => Offset(((lo2 + 180) / 360 * scale) * 256 - ox, ((1 - math.log(math.tan(la2 * math.pi / 180) + 1 / math.cos(la2 * math.pi / 180)) / math.pi) / 2 * scale) * 256 - oy);
        children.add(Positioned.fill(child: CustomPaint(painter: _RoutePainter(pt(rf[0], rf[1]), pt(lat!, lon!)))));
      } else if (poly != null) {
        final pts = [for (final p in poly) Offset(((p[1] + 180) / 360 * scale) * 256 - ox, ((1 - math.log(math.tan(p[0] * math.pi / 180) + 1 / math.cos(p[0] * math.pi / 180)) / math.pi) / 2 * scale) * 256 - oy)];
        children.add(Positioned.fill(child: CustomPaint(painter: _PolyPainter(pts))));
      }
      for (final b in blobs) {
        final bx = ((b.lon + 180) / 360 * scale) * 256 - ox, by = ((1 - math.log(math.tan(b.lat * math.pi / 180) + 1 / math.cos(b.lat * math.pi / 180)) / math.pi) / 2 * scale) * 256 - oy;
        children.add(Positioned(left: bx - 30, top: by - 30, width: 60, height: 60, child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [b.color.withValues(alpha: .75), b.color.withValues(alpha: 0)])),
          child: Directionality(textDirection: TextDirection.rtl, child: Text(b.label, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w900, height: 1.15))),
        )));
      }
      if (blobs.isEmpty && (poly == null || footprint)) {
      Offset? at;
      if (free && lat != null && lon != null) {
        at = Offset(((lon! + 180) / 360 * scale) * 256 - ox, ((1 - math.log(math.tan(lat! * math.pi / 180) + 1 / math.cos(lat! * math.pi / 180)) / math.pi) / 2 * scale) * 256 - oy);
      }
      Widget placed(Widget w, double size) => at == null ? Center(child: w) : Positioned(left: at.dx - size / 2, top: at.dy - size / 2, width: size, height: size, child: Center(child: w));
      children.add(placed(
        Container(
          width: 92,
          height: 92,
          decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [mc.withValues(alpha: .53), mc.withValues(alpha: 0)])),
        ),
        92,
      ));
      children.add(placed(
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white, border: Border.all(color: mc, width: 3)),
        ),
        14,
      ));
      }
      children.add(const Positioned(left: 6, bottom: 3, child: Text('© OpenStreetMap', style: TextStyle(color: Color(0x99FFFFFF), fontSize: 8))));
      return Directionality(
        textDirection: TextDirection.ltr,
        child: Stack(fit: StackFit.expand, children: children),
      );
    });
  }
}

class SeverityBar extends StatelessWidget {
  final dynamic severity;
  const SeverityBar({super.key, this.severity});
  @override
  Widget build(BuildContext c) {
    // Design (agy_03 / cit r6c6): filled segments run from the RIGHT (RTL),
    // each filled segment an orange->red gradient; empties gray on the left.
    // high: 4 filled, medium: 2, low: 1, critical: 5.
    final filled = severity == 'critical' ? 5 : severity == 'high' ? 4 : severity == 'medium' ? 2 : 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Design (agy_03): label is dark red #B91C1C for every severity, ~22pt heavy.
        Text(_sevLabel(severity), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, fontVariations: _w800, color: Color(0xFFB91C1C))),
        const SizedBox(height: 10),
        Row(
          children: [
            for (var i = 0; i < 5; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(child: Container(height: 10.5, decoration: BoxDecoration(
                gradient: i < filled ? const LinearGradient(colors: [Color(0xFFF59A00), Color(0xFFF0543A)]) : null,
                color: i < filled ? null : const Color(0xFFE4DCD2),
                borderRadius: BorderRadius.circular(4),
              ))),
            ],
          ],
        ),
      ],
    );
  }
}

class AgencyIncidentPage extends StatelessWidget {
  final Map inc;
  const AgencyIncidentPage({super.key, required this.inc});
  @override
  Widget build(BuildContext c) => AgencyScreen(
    title: 'حادث #${inc['seq']}',
    load: () => Api.call('GET', '/incidents/${inc['id']}'),
    content: (c, d, reload) {
      final i = d['incident'] as Map<String, dynamic>;
      final ds = d['dispatches'] as List? ?? [];
      final teams = ds.isEmpty ? 'لم تُسند فرق' : ds.map((x) => _kindName(x['kind'].toString())).toSet().join(' + ');
      return [
        IncidentMapCard(severity: i['severity'], lat: (i['lat'] as num?)?.toDouble(), lon: (i['lon'] as num?)?.toDouble()),
        const SizedBox(height: 12),
        SeverityBar(severity: i['severity']),
        const SizedBox(height: 12),
        agencyRows([
          ['النوع', shown(i['type'])],
          ['المكان', shown(i['area'])],
          ['المصدر', shown(i['source'])],
          ['الفرق', teams],
        ]),
        const SizedBox(height: 10),
        Text('مصدر الأقمار الصناعية غير متصل، فالبيانات المعروضة من البلاغات المسجّلة فقط.', style: const TextStyle(fontSize: 11, color: Tf.muted, height: 1.6)),
      ];
    },
    bottom: (c, d, r) => [
      primary('المتطلبات الفورية', () async {
        await openPage(c, AgencyRequirements(incident: inc));
        await r();
      }),
      AgencyGhost('تنسيق ودعم', () => openPage(c, AgencyCoordAgencies(incident: inc))),
      AgencyGhost('رجوع', () => Navigator.of(c).maybePop()),
    ],
  );
}

class AgencyRequirements extends StatefulWidget {
  final Map incident;
  const AgencyRequirements({super.key, required this.incident});
  @override
  State<AgencyRequirements> createState() => _AgencyRequirementsState();
}

class _AgencyRequirementsState extends State<AgencyRequirements> {
  final picked = <String>{};
  Future<Map<String, dynamic>> loadAll() async {
    final reqs = await Api.call('GET', '/agency/requests');
    Map<String, dynamic>? est;
    try {
      final e = await Api.call('GET', '/agency/incidents/${widget.incident['id']}/requirements-estimate');
      est = (e['estimate'] as Map?)?.cast<String, dynamic>();
    } catch (_) {}
    return {...reqs, 'estimate': est};
  }
  @override
  Widget build(BuildContext c) => AgencyScreen(
    title: 'المتطلبات الفورية',
    load: loadAll,
    content: (c, d, reload) {
      final list = (d['requests'] as List? ?? [])
          .where((x) => x['incidentId'] == widget.incident['id'] && x['status'] != 'declined' && x['status'] != 'fulfilled')
          .toList();
      final est = d['estimate'] as Map<String, dynamic>?;
      final estItems = (est?['items'] as List? ?? []);
      return [
        Text('حادث #${widget.incident['seq']} · ${shown(widget.incident['area'])}', style: const TextStyle(fontSize: 12, color: Tf.muted)),
        const SizedBox(height: 10),
        if (est != null && estItems.isNotEmpty) ...[
          agencyNote('تقدير مبدئي بقواعد ثابتة، بناءً على نوع الحادث وشدته ومستوى خطر الموقع.'),
          const SizedBox(height: 4),
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
            child: Column(children: [
              for (final it in estItems)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(children: [
                    Expanded(child: Text('${shown(it['type'])} (${it['quantity']})', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800))),
                    const Icon(Icons.radio_button_unchecked, size: 20, color: Color(0xFFCFC5B8)),
                  ]),
                ),
            ]),
          ),
        ] else if (est == null) ...[
          agencyNote('تقدير المتطلبات غير متاح حاليًا.'),
          const SizedBox(height: 4),
        ],
        agencyNote('الاحتياجات دي طلبات الفرق المسجّلة على الحادث، مش توقعات ذكاء اصطناعي.'),
        const SizedBox(height: 4),
        if (list.isEmpty) emptyState('لا توجد طلبات موارد مسجّلة على الحادث.'),
        for (final r in list)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
            child: Semantics(
              button: true,
              label: '${shown(r['type'])} ${reqStatus(r['status'])}',
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: r['status'] == 'accepted' || r['status'] == 'partial'
                  ? () => setState(() {
                        final k = r['id'].toString();
                        picked.contains(k) ? picked.remove(k) : picked.add(k);
                      })
                  : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  children: [
                    Text('${shown(r['type'])} (${r['quantity']})', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: _reqChipColor(r['status']), borderRadius: BorderRadius.circular(12)),
                      child: Text(reqStatus(r['status']), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      picked.contains(r['id'].toString()) ? Icons.check_circle : (r['status'] == 'accepted' || r['status'] == 'partial' ? Icons.radio_button_unchecked : Icons.lock_clock),
                      size: 20,
                      color: picked.contains(r['id'].toString()) ? const Color(0xFF3DBB8A) : const Color(0xFFCFC5B8),
                    ),
                  ],
                  ),
                ),
              ),
            ),
          ),
      ];
    },
    bottom: (c, d, r) => [
      primary('توفير الموارد', picked.isEmpty
          ? null
          : () async {
              final all = (d['requests'] as List).where((x) => picked.contains(x['id'].toString())).toList();
              await openPage(c, AgencyProvide(incident: widget.incident, items: all));
              await r();
            }),
      AgencyGhost('رجوع', () => Navigator.of(c).maybePop()),
    ],
  );
}

class AgencyProvide extends StatefulWidget {
  final Map incident;
  final List items;
  const AgencyProvide({super.key, required this.incident, required this.items});
  @override
  State<AgencyProvide> createState() => _AgencyProvideState();
}

class _AgencyProvideState extends State<AgencyProvide> {
  final notes = TextEditingController();
  final warehouse = TextEditingController();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    notes.dispose();
    warehouse.dispose();
    super.dispose();
  }

  Future<void> submit(BuildContext c) async {
    if (notes.text.trim().isEmpty) {
      setState(() => error = 'اكتب تفاصيل التوفير.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final wh = warehouse.text.trim();
      for (final r in widget.items) {
        await Api.call('POST', '/agency/resources/${r['id']}/fulfill', {'notes': (wh.isEmpty ? '' : 'من مخزن: $wh — ') + notes.text.trim()});
      }
      if (!c.mounted) return;
      await agencyResult(c, 'تم توفير الموارد', '${shown(widget.incident['area'])} · #${widget.incident['seq']} — الحالة: في الطريق.', 'الموارد');
      if (c.mounted) Navigator.of(c).maybePop();
    } on ApiError catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext c) => AgencyScreen(
    title: 'توفير الموارد',
    content: (c, d, r) => [
      agencyRows([
        ['الحادث', '${shown(widget.incident['area'])} · #${widget.incident['seq']}'],
      ]),
      const SizedBox(height: 12),
      const Text('نوع الدعم', style: TextStyle(fontSize: 12, color: Tf.muted)),
      const SizedBox(height: 8),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: Wrap(spacing: 8, children: const [
          Chip(label: Text('معدات')),
          Chip(label: Text('أفراد')),
          Chip(label: Text('إمدادات'), backgroundColor: Color(0xFFFBE3D3)),
          Chip(label: Text('دعم لوجستي'), avatar: Icon(Icons.check, size: 14)),
        ]),
      ),
      const SizedBox(height: 12),
      agencyRows([
        for (final r in widget.items) ['الكمية', '${r['approvedQuantity'] ?? r['quantity']} ${shown(r['type'])}'],
      ]),
      const SizedBox(height: 12),
      const Text('من مخزن', style: TextStyle(fontSize: 12, color: Tf.muted)),
      const SizedBox(height: 6),
      TextField(
        controller: warehouse,
        decoration: InputDecoration(hintText: 'مخزن القاهرة المركزي', filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none)),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: notes,
        maxLines: 3,
        textAlign: TextAlign.start,
        decoration: InputDecoration(hintText: 'تفاصيل التوفير (رقم العربية، وقت الوصول…)', filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none)),
      ),
      if (error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(error!, style: const TextStyle(color: Color(0xFFD64560), fontSize: 12))),
    ],
    bottom: (c, d, r) => [
      primary(busy ? 'جارٍ التسجيل…' : 'تأكيد التوفير', busy ? null : () => submit(c)),
      AgencyGhost('رجوع', () => Navigator.of(c).maybePop()),
    ],
  );
}

class AgencyRequests extends StatefulWidget {
  const AgencyRequests({super.key});
  @override
  State<AgencyRequests> createState() => _AgencyRequestsState();
}

class _AgencyRequestsState extends State<AgencyRequests> {
  int f = 0;
  static const labels = ['الكل', 'جديدة', 'معتمدة'];
  @override
  Widget build(BuildContext c) => AgencyScreen(
    title: 'طلبات المساعدة',
    load: () => Api.call('GET', '/agency/requests'),
    content: (c, d, reload) {
      var list = d['requests'] as List? ?? [];
      list = switch (f) {
        1 => list.where((r) => r['status'] == 'requested').toList(),
        2 => list.where((r) => ['accepted', 'partial', 'fulfilled'].contains(r['status'])).toList(),
        _ => list,
      };
      return [
        Align(alignment: AlignmentDirectional.centerStart, child: agencyChips(labels, f, (i) => setState(() => f = i))),
        const SizedBox(height: 10),
        if (list.isEmpty) emptyState('لا توجد طلبات في هذا التصنيف.'),
        for (final r in list)
          EdgeCard(
            '${shown(r['teamName'])} · #${r['incidentSeq'] ?? ''}',
            subtitle: '${shown(r['type'])} (${r['quantity']})',
            chip: reqStatus(r['status']),
            edge: _reqEdge(r['status']),
            chipColor: _reqChipColor(r['status']),
            onTap: () async {
              await openPage(c, AgencyRequestDetail(id: r['id'].toString(), seed: Map<String, dynamic>.from(r as Map)));
              await reload();
            },
          ),
      ];
    },
  );
}

class AgencyRequestDetail extends StatelessWidget {
  final String id;
  final Map<String, dynamic> seed;
  const AgencyRequestDetail({super.key, required this.id, required this.seed});
  @override
  Widget build(BuildContext c) => AgencyScreen(
    title: 'تفاصيل الطلب',
    load: () => Api.call('GET', '/agency/requests'),
    content: (c, d, reload) {
      final all = d['requests'] as List? ?? [];
      final r = all.firstWhere((x) => x['id'] == id, orElse: () => seed);
      final m = Map<String, dynamic>.from(r as Map);
      return [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: _reqChipColor(m['status']), borderRadius: BorderRadius.circular(12)),
            child: Text(reqStatus(m['status']), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
          ),
        ),
        const SizedBox(height: 10),
        agencyRows([
          ['مقدّم الطلب', shown(m['teamName'])],
          ['الحادث', '#${m['incidentSeq'] ?? ''} · ${shown(m['incidentArea'])}'],
          ['المطلوب', '${shown(m['type'])} (${m['quantity']})'],
          ['الأولوية', _sevLabel(m['incidentSeverity'])],
          ['وقت الطلب', stamp(m['at'])],
        ]),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: const Color(0xFFF5E6D6), borderRadius: BorderRadius.circular(16)),
          child: const Text('رصيد الجهة غير مسجّل في النظام، فالقرار بيتسجل من غير خصم من مخزون.', style: TextStyle(fontSize: 12, height: 1.6, color: Color(0xFF8A4B12))),
        ),
        if ((m['decisionNotes'] ?? '').toString().isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('ملاحظة القرار: ${m['decisionNotes']}', style: const TextStyle(fontSize: 12, color: Tf.muted)),
        ],
      ];
    },
    bottom: (c, d, r) {
      final all = d['requests'] as List? ?? [];
      final m = Map<String, dynamic>.from(all.firstWhere((x) => x['id'] == id, orElse: () => seed) as Map);
      if (m['status'] != 'requested') {
        return [AgencyGhost('رجوع', () => Navigator.of(c).maybePop())];
      }
      return [
        primary('اعتماد الطلب', () async {
          if (!await agencyConfirm(c, 'تأكيد اعتماد الطلب', ['حادث #${m['incidentSeq'] ?? ''} · ${shown(m['teamName'])}', 'اعتماد ${m['quantity']} ${shown(m['type'])}.', 'سيتم إخطار الفريق صاحب الطلب. رصيد الجهة غير مسجّل في النظام.'], 'تأكيد الاعتماد')) return;
          await Api.call('POST', '/resources/$id/decision', {'status': 'accepted'});
          if (!c.mounted) return;
          await agencyResult(c, 'تم اعتماد الطلب', 'تم إبلاغ الفريق صاحب الطلب.', 'رجوع للطلبات');
          if (c.mounted) Navigator.of(c).maybePop();
        }),
        if ((m['quantity'] as num? ?? 0) > 1) AgencyGhost('اعتماد جزئي', () async {
          final q = await _askQuantity(c, m);
          if (q == null || !c.mounted) return;
          if (!await agencyConfirm(c, 'تأكيد اعتماد جزئي', ['حادث #${m['incidentSeq'] ?? ''} · ${shown(m['teamName'])}', 'اعتماد $q من ${m['quantity']} ${shown(m['type'])}.', 'سيتم إخطار الفريق صاحب الطلب.'], 'تأكيد الاعتماد')) return;
          await Api.call('POST', '/resources/$id/decision', {'status': 'partial', 'approvedQuantity': q});
          if (!c.mounted) return;
          await agencyResult(c, 'تم الاعتماد الجزئي', 'اتعتمد $q من ${m['quantity']}.', 'رجوع للطلبات');
          if (c.mounted) Navigator.of(c).maybePop();
        }),
        primary('رفض الطلب', () async {
          await openPage(c, AgencyReject(id: id, request: m));
          await r();
        }),
      ];
    },
  );
}

Future<int?> _askQuantity(BuildContext c, Map m) => Navigator.of(c).push<int>(
  MaterialPageRoute<int>(builder: (ctx) => AgencyPartial(request: m)),
);

/// qPartial: full-screen partial approval with a quantity stepper.
class AgencyPartial extends StatefulWidget {
  final Map request;
  const AgencyPartial({super.key, required this.request});
  @override
  State<AgencyPartial> createState() => _AgencyPartialState();
}

class _AgencyPartialState extends State<AgencyPartial> {
  late final int total = (widget.request['quantity'] as num).toInt();
  late int qty = total - 1;
  @override
  Widget build(BuildContext c) => Scaffold(
    backgroundColor: Tf.cream,
    appBar: AppBar(
      backgroundColor: Colors.transparent,
      toolbarHeight: 72,
      title: const Text('اعتماد جزئي', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, fontVariations: _w800)),
      leading: IconButton(icon: const Icon(Icons.arrow_forward_ios_rounded, size: 18), onPressed: () => Navigator.of(c).maybePop()),
    ),
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 8, 22, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('حادث #${widget.request['incidentSeq'] ?? ''} · ${shown(widget.request['teamName'])}', style: const TextStyle(fontSize: 14, height: 1.7, color: Tf.ink)),
            Text('المطلوب: ${widget.request['quantity']} ${shown(widget.request['type'])}', style: const TextStyle(fontSize: 14, height: 1.7, color: Tf.ink)),
            const SizedBox(height: 18),
            const Text('الكمية المعتمدة', textAlign: TextAlign.center, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, fontVariations: _w800)),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _step(Icons.remove, () { if (qty > 1) setState(() => qty--); }),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 34),
                  child: Text('$qty', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900, fontVariations: _w800)),
                ),
                _step(Icons.add, () { if (qty < total) setState(() => qty++); }),
              ],
            ),
            const SizedBox(height: 14),
            Text('يمكن اعتماد 1 أو ${total - 1} فقط. لاعتماد ال$total، استخدم الاعتماد الكامل.', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: Tf.muted, height: 1.7)),
            const Spacer(),
            primary('تأكيد الاعتماد الجزئي', () => Navigator.of(c).pop(qty)),
            const SizedBox(height: 10),
            AgencyGhost('إلغاء', () => Navigator.of(c).pop()),
          ],
        ),
      ),
    ),
  );

  Widget _step(IconData icon, VoidCallback tap) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Color(0xFFEADFD2))),
    child: InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: tap,
      child: SizedBox(width: 46, height: 42, child: Icon(icon, size: 20, color: Tf.ink)),
    ),
  );
}

class AgencyReject extends StatefulWidget {
  final String id;
  final Map request;
  const AgencyReject({super.key, required this.id, required this.request});
  @override
  State<AgencyReject> createState() => _AgencyRejectState();
}

class _AgencyRejectState extends State<AgencyReject> {
  static const reasons = ['الموارد غير متاحة', 'خارج الاختصاص', 'بيانات ناقصة', 'أخرى'];
  int sel = 0;
  final note = TextEditingController();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  Future<void> submit(BuildContext c) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final text = note.text.trim();
      await Api.call('POST', '/resources/${widget.id}/decision', {'status': 'declined', 'notes': reasons[sel] + (text.isEmpty ? '' : ' — $text')});
      if (!c.mounted) return;
      await agencyResult(c, 'تم رفض الطلب', 'اتسجل سبب الرفض واتبلّغ الفريق.', 'رجوع للطلبات');
      if (c.mounted) Navigator.of(c).maybePop();
    } on ApiError catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext c) => AgencyScreen(
    title: 'رفض الطلب',
    content: (c, d, r) => [
      const Text('سبب الرفض', style: TextStyle(fontSize: 12, color: Tf.muted)),
      const SizedBox(height: 8),
      Align(alignment: AlignmentDirectional.centerStart, child: agencyChips(reasons, sel, (i) => setState(() => sel = i))),
      const SizedBox(height: 14),
      const Text('ملاحظة لمقدّم الطلب', style: TextStyle(fontSize: 12, color: Tf.muted)),
      const SizedBox(height: 8),
      TextField(
        controller: note,
        maxLines: 3,
        decoration: InputDecoration(hintText: 'اضغط لإضافة ملاحظة (اختياري)', filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none)),
      ),
      if (error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(error!, style: const TextStyle(color: Color(0xFFD64560), fontSize: 12))),
    ],
    bottom: (c, d, r) => [
      primary(busy ? 'جارٍ التسجيل…' : 'تأكيد الرفض', busy ? null : () => submit(c)),
      AgencyGhost('رجوع', () => Navigator.of(c).maybePop()),
    ],
  );
}

Widget _field(String label, TextEditingController ctl, String hint) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Text(label, style: const TextStyle(fontSize: 12, color: Tf.muted)),
    const SizedBox(height: 6),
    TextField(controller: ctl, decoration: InputDecoration(hintText: hint, filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none))),
  ],
);


class AgencyCoordinationList extends StatelessWidget {
  final List entries;
  const AgencyCoordinationList({super.key, required this.entries});
  @override
  Widget build(BuildContext c) => AgencyScreen(
    title: 'تنسيق مع جهات أخرى',
    content: (c, d, r) => [
      if (entries.isEmpty) emptyState('لا توجد خطط تنسيق مسجّلة.'),
      for (final x in entries)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(shown(x['department']), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, fontVariations: _w800)),
              const SizedBox(height: 4),
              Text(shown(x['plan']), style: const TextStyle(fontSize: 12, color: Tf.muted, height: 1.6)),
              const SizedBox(height: 4),
              Text(stamp(x['at']), style: const TextStyle(fontSize: 10, color: Tf.muted)),
            ],
          ),
        ),
    ],
    bottom: (c, d, r) => [AgencyGhost('رجوع', () => Navigator.of(c).maybePop())],
  );
}


const _coordAgencies = [
  ['الإسعاف', 'وحدات إسعاف ودعم طبي'],
  ['شركة المياه', 'خزانات وسيارات مياه'],
  ['الكهرباء', 'فصل التيار عن المنطقة'],
  ['المرور', 'إغلاق وتحويل الطرق'],
];

class AgencyCoordAgencies extends StatelessWidget {
  final Map incident;
  const AgencyCoordAgencies({super.key, required this.incident});
  @override
  Widget build(BuildContext c) => AgencyScreen(
    title: 'تنسيق مع الجهات',
    load: () => Api.call('GET', '/agency/report'),
    content: (c, d, reload) {
      final co = (d['coordination'] as List? ?? []).where((x) => x['incidentId'] == incident['id']).toList();
      return [
        const Text('اختار الجهة اللي محتاج تنسّق معاها', style: TextStyle(fontSize: 12, color: Tf.muted)),
        const SizedBox(height: 10),
        for (final a in _coordAgencies)
          Builder(builder: (ctx) {
            final pending = co.where((x) => x['department'] == a[0]).toList();
            return EdgeCard(
              a[0],
              subtitle: a[1],
              chip: pending.isEmpty ? 'متاح' : 'قيد التنسيق',
              edge: pending.isEmpty ? const Color(0xFF3DBB8A) : const Color(0xFFE8A020),
              chipColor: pending.isEmpty ? const Color(0xFFDDF5E8) : const Color(0xFFFCEBC8),
              onTap: () async {
                await openPage(c, AgencyCoordRequest(incident: incident, department: a[0]));
                await reload();
              },
            );
          }),
      ];
    },
    bottom: (c, d, r) => [AgencyGhost('رجوع', () => Navigator.of(c).maybePop())],
  );
}

class AgencyCoordRequest extends StatefulWidget {
  final Map incident;
  final String department;
  const AgencyCoordRequest({super.key, required this.incident, required this.department});
  @override
  State<AgencyCoordRequest> createState() => _AgencyCoordRequestState();
}

class _AgencyCoordRequestState extends State<AgencyCoordRequest> {
  static const prio = ['عاجل', 'متوسط', 'عادي'];
  static const prioKeys = ['urgent', 'medium', 'normal'];
  final item = TextEditingController();
  final note = TextEditingController();
  int p = 0;
  bool busy = false;
  String? error;
  @override
  void dispose() {
    item.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> submit(BuildContext c) async {
    if (item.text.trim().isEmpty) {
      setState(() => error = 'اكتب المطلوب من الجهة.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await Api.call('POST', '/agency/incidents/${widget.incident['id']}/coordination', {
        'department': widget.department,
        'item': item.text.trim(),
        'priority': prioKeys[p],
        'notes': note.text.trim(),
      });
      if (!c.mounted) return;
      await agencyResult(c, 'تم إرسال طلب التنسيق', 'اتسجل الطلب باسم ${widget.department} على الحادث.', 'رجوع للحادث');
      if (c.mounted) Navigator.of(c).maybePop();
    } on ApiError catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext c) => AgencyScreen(
    title: 'طلب دعم من ${widget.department}',
    content: (c, d, r) => [
      const Text('الحادث', style: TextStyle(fontSize: 12, color: Tf.muted)),
      const SizedBox(height: 6),
      _readOnly('#${widget.incident['seq']} · ${shown(widget.incident['area'])}'),
      const SizedBox(height: 12),
      _field('المطلوب', item, widget.department == 'المرور' ? 'تحويل حركة المرور' : 'اكتب المطلوب'),
      const SizedBox(height: 12),
      const Text('الأولوية', style: TextStyle(fontSize: 12, color: Tf.muted)),
      const SizedBox(height: 8),
      Align(alignment: AlignmentDirectional.centerStart, child: agencyChips(prio, p, (i) => setState(() => p = i))),
      const SizedBox(height: 12),
      _field('ملاحظات', note, 'اضغط لإضافة ملاحظة تجريبية'),
      if (error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(error!, style: const TextStyle(color: Color(0xFFD64560), fontSize: 12))),
    ],
    bottom: (c, d, r) => [
      primary(busy ? 'جارٍ الإرسال…' : 'إرسال طلب التنسيق', busy ? null : () => submit(c)),
      AgencyGhost('رجوع', () => Navigator.of(c).maybePop()),
    ],
  );
}

Widget _readOnly(String text) => Container(
  width: double.infinity,
  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
  child: Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
);


class AgencyForecastPage extends StatefulWidget {
  const AgencyForecastPage({super.key});
  @override
  State<AgencyForecastPage> createState() => _AgencyForecastPageState();
}

class _AgencyForecastPageState extends State<AgencyForecastPage> {
  String region = 'كل مصر';
  Future<Map<String, dynamic>> _load() async {
    Map<String, dynamic>? fc;
    try {
      fc = (await Api.call('GET', '/firms/forecast?region=${Uri.encodeQueryComponent(region)}')).cast<String, dynamic>();
    } catch (_) {
      fc = null;
    }
    return {'forecast': fc, 'risk': await riskModel()};
  }

  @override
  Widget build(BuildContext c) => AgencyScreen(
    title: 'توقعات الحرائق',
    load: _load,
    content: (c, d, reload) {
      final f = d['forecast'] as Map<String, dynamic>?;
      if (f == null) {
        return [emptyState('التوقعات غير متاحة حاليًا.')];
      }
      final tm = (f['thisMonth'] as Map).cast<String, dynamic>();
      final nm = (f['nextMonth'] as Map).cast<String, dynamic>();
      final basis = (f['basis'] as Map?)?.cast<String, dynamic>() ?? {};
      final conf = (f['confidence'] as Map?)?.cast<String, dynamic>() ?? {};
      final mdl = (f['model'] as Map?)?.cast<String, dynamic>() ?? {};
      final mtr = (mdl['metrics'] as Map?)?.cast<String, dynamic>() ?? {};
      final base = (mdl['baseline'] as Map?)?.cast<String, dynamic>() ?? {};
      final picker = ((f['pickerRegions'] as List?) ?? const []).cast<String>();
      if (picker.isNotEmpty && !picker.contains(region)) region = picker.first;
      final hist = ((f['history'] as List?) ?? const []).cast<Map>();
      final trendAr = const {'rising': 'تصاعدي', 'falling': 'تنازلي', 'stable': 'مستقر'}[f['trend']] ?? 'غير متاح';
      final confAr = const {'high': 'مرتفعة', 'medium': 'متوسطة', 'low': 'منخفضة'}[conf['level']] ?? 'غير متاح';
      String aboveAr(int? v) => v == null ? 'غير متاح' : (v >= 65 ? 'مرتفع' : (v >= 40 ? 'متوسط' : 'منخفض'));
      final delta = f['deltaPct'];
      final deltaTxt = delta == null
          ? ''
          : (f['trend'] == 'stable' ? ' · تغيّر أقل من 10%' : ' · ${delta > 0 ? '+' : ''}$delta%');
      const monthsShort = ['يناير', 'فبرا', 'مارس', 'أبري', 'مايو', 'يوني', 'يوليو', 'أغسط', 'سبتم', 'أكتو', 'نوفم', 'ديس'];
      String shortLabel(String ym) {
        final m = int.tryParse(ym.substring(5, 7)) ?? 1;
        return monthsShort[m - 1];
      }
      final bars = <(String, num, bool)>[
        for (final h in hist)
          if (h['count'] != null) (shortLabel('${h['ym']}'), h['count'] as num, false),
        (shortLabel('${tm['ym']}'), tm['predicted'] as num, true),
        (shortLabel('${nm['ym']}'), nm['predicted'] as num, true),
      ];
      final mae = mtr['mae'];
      final r2 = mtr['r2'];
      final bMae = base['mae'];
      final pr = ((mdl['perRegion'] as Map?)?[region] as Map?)?.cast<String, dynamic>();
      final prMae = pr?['model_mae'];
      final prBase = pr?['baseline_mae'];
      return [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              isExpanded: true,
              value: region,
              items: [
                for (final r in picker)
                  DropdownMenuItem(value: r, child: Text('المنطقة: $r', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Tf.ink))),
              ],
              onChanged: (v) {
                if (v == null || v == region) return;
                setState(() => region = v);
                reload();
              },
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: StatCard('${tm['predicted']}', 'رصد متوقع في ${tm['label']}')),
          const SizedBox(width: 10),
          Expanded(child: StatCard('${nm['predicted']}', 'رصد متوقع في ${nm['label']}')),
        ]),
        const SizedBox(height: 12),
        agencyRows([
          ['الاتجاه المتوقع', '$trendAr$deltaTxt'],
          ['حتى الآن في ${tm['label']}', '${tm['soFar'] ?? 0} رصد'],
          ['متوسط ${tm['label']} التاريخي', '${tm['histAvg']} رصد'],
          ['متوسط ${nm['label']} التاريخي', '${nm['histAvg']} رصد'],
          ['احتمال نشاط فوق الطبيعي في ${nm['label']}', aboveAr(nm['probAbove'] as int?)],
          ['مستوى الثقة', confAr],
        ]),
        const SizedBox(height: 14),
        if (bars.length > 2) ...[
          const Align(alignment: Alignment.centerRight, child: Text('آخر 6 شهور فعلية + توقع الشهرين الجاري والقادم', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, fontVariations: _w800))),
          const SizedBox(height: 8),
          ForecastBars(bars),
          const SizedBox(height: 6),
          Row(textDirection: TextDirection.rtl, children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(borderRadius: BorderRadius.circular(3), color: Tf.orangeA)),
            const SizedBox(width: 5),
            const Text('فعلي', style: TextStyle(fontSize: 11, color: Tf.muted)),
            const SizedBox(width: 14),
            Container(width: 10, height: 10, decoration: BoxDecoration(borderRadius: BorderRadius.circular(3), color: _fcGreen)),
            const SizedBox(width: 5),
            const Text('توقع النموذج', style: TextStyle(fontSize: 11, color: Tf.muted)),
          ]),
        ],
        const SizedBox(height: 10),
        agencyNote('الأساس: ${basis['method'] ?? 'غير متاح'} · بيانات ${basis['years'] ?? '—'} سنوات حتى ${basis['dataThrough'] ?? 'غير متاح'} (${basis['source'] ?? ''}).'),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('دقة النموذج على بيانات اختبار لم يرها أثناء التدريب', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Tf.ink, fontVariations: _w800)),
            const SizedBox(height: 6),
            Text('${mdl['testWindow'] ?? '—'} · ${(mdl['samples'] as Map?)?['test'] ?? '—'} عينة اختبار', style: const TextStyle(fontSize: 11, color: Tf.muted)),
            const SizedBox(height: 6),
            Text(
              prMae != null
                  ? 'متوسط الخطأ في $region: $prMae رصد للشهر، مقابل ${prBase ?? 'غير متاح'} للخط الأساسي (متوسط نفس الشهر تاريخيًا). معامل التحديد R² للنموذج كله ${r2 ?? 'غير متاح'} (متوسط الخطأ ${mae ?? 'غير متاح'} على كل المناطق).'
                  : 'متوسط الخطأ ${mae ?? 'غير متاح'} رصد للمنطقة/الشهر، معامل التحديد R² ${r2 ?? 'غير متاح'}. الخط الأساسي (متوسط نفس الشهر تاريخيًا) متوسط خطأه ${bMae ?? 'غير متاح'}.',
              style: const TextStyle(fontSize: 11.5, color: Tf.ink, height: 1.7),
            ),
          ]),
        ),
        const SizedBox(height: 8),
        const Text('التوقع من نموذج تعلّم آلي مدرّب على أرشيف FIRMS التاريخي، وليس رصدًا لحظيًا.', style: TextStyle(fontSize: 11, color: Tf.muted, height: 1.6)),
        if (d['risk'] != null) ...[
          const SizedBox(height: 12),
          const Align(alignment: Alignment.centerRight, child: Text('الأعلى نشاطًا المتوقع (30 يومًا)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, fontVariations: _w800))),
          const SizedBox(height: 6),
          for (final (i, e) in topRiskRegions((d['risk'] as Map).cast<String, dynamic>()).take(3).indexed)
            EdgeCard(
              e.key,
              subtitle: 'الترتيب النسبي بين المناطق: #${i + 1}',
              chip: shown(e.value['level']),
              edge: _sevColor(e.value['level'] == 'مرتفع' ? 'high' : (e.value['level'] == 'متوسط' ? 'medium' : 'low')),
              onTap: () => openPage(c, AgencyRegionRiskPage(name: e.key, data: e.value)),
            ),
        ],
      ];
    },
  );
}

const _fcGreen = Color(0xFF2F6B57);

/// Bars for recent actual months plus the model's next two monthly predictions.
class ForecastBars extends StatelessWidget {
  final List<(String, num, bool)> items;
  const ForecastBars(this.items, {super.key});
  @override
  Widget build(BuildContext context) {
    final mx = items.fold<num>(0, (a, b) => b.$2 > a ? b.$2 : a);
    return SizedBox(
      height: 130,
      child: Row(
        textDirection: TextDirection.ltr,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final it in items)
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text('${it.$2}', style: const TextStyle(fontSize: 10, color: Tf.muted)),
                  const SizedBox(height: 3),
                  Container(
                    height: mx == 0 ? 2 : 84 * (it.$2 / mx).clamp(0.04, 1.0),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                      color: it.$3 ? _fcGreen : null,
                      gradient: it.$3 ? null : const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Tf.orangeA, Tf.orangeB]),
                    ),
                  ),
                  const SizedBox(height: 3),
                  SizedBox(height: 14, child: FittedBox(fit: BoxFit.scaleDown, child: Text(it.$1, style: const TextStyle(fontSize: 9, color: Tf.muted), maxLines: 1))),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class AgencyForecastTab extends StatelessWidget {
  const AgencyForecastTab({super.key});
  @override
  Widget build(BuildContext c) => AgencyScreen(
    title: 'التوقعات والتحذيرات',
    root: true,
    load: () async {
      final a = await Api.call('GET', '/alerts');
      final i = await Api.call('GET', '/incidents');
      return {'alerts': a['alerts'] ?? [], 'incidents': i['incidents'] ?? [], 'risk': await riskModel()};
    },
    content: (c, d, reload) {
      final alerts = d['alerts'] as List? ?? [];
      final incidents = d['incidents'] as List? ?? [];
      final byArea = <String, List>{};
      for (final a in alerts) {
        final k = shown(a['area']).isEmpty ? 'غير محدد' : shown(a['area']);
        byArea.putIfAbsent(k, () => []).add(a);
      }
      final areas = byArea.keys.toList()..sort((x, y) => byArea[y]!.length.compareTo(byArea[x]!.length));
      return [
        SizedBox(
          height: 190,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Stack(
              children: [
                const Positioned.fill(child: RealMapTiles(zoom: 9)),
                for (var i = 0; i < areas.length && i < 4; i++)
                  Positioned(
                    left: 20.0 + (i % 2) * 150,
                    top: 18.0 + (i ~/ 2) * 84,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(color: const Color(0xDD110F0E), borderRadius: BorderRadius.circular(14), border: Border.all(color: _sevColor(byArea[areas[i]]!.first['severity']), width: 1.4)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(areas[i], style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                          Text('${byArea[areas[i]]!.length} تحذير', style: const TextStyle(color: Color(0xFFC9C0B6), fontSize: 10)),
                        ],
                      ),
                    ),
                  ),
                Positioned(
                  bottom: 10,
                  left: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: const Color(0xCC110F0E), borderRadius: BorderRadius.circular(12)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      for (final e in [['منخفض', const Color(0xFF3DBB8A)], ['متوسط', const Color(0xFFE8A020)], ['مرتفع', const Color(0xFFE5566D)]])
                        Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            CircleAvatar(radius: 4, backgroundColor: e[1] as Color),
                            const SizedBox(width: 4),
                            Text(e[0] as String, style: const TextStyle(color: Colors.white, fontSize: 9)),
                          ]),
                        ),
                    ]),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (d['risk'] != null) ...[
          const Align(alignment: Alignment.centerRight, child: Text('مستوى الخطر المتوقع (30 يومًا)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, fontVariations: _w800))),
          const SizedBox(height: 6),
          for (final (i, e) in topRiskRegions((d['risk'] as Map).cast<String, dynamic>()).take(3).indexed)
            EdgeCard(
              e.key,
              subtitle: 'الترتيب النسبي بين المناطق: #${i + 1}',
              chip: shown(e.value['level']),
              edge: _sevColor(e.value['level'] == 'مرتفع' ? 'high' : (e.value['level'] == 'متوسط' ? 'medium' : 'low')),
              onTap: () => openPage(c, AgencyRegionRiskPage(name: e.key, data: e.value)),
            ),
          const SizedBox(height: 4),
        ] else ...[
          const Text('التوقعات مبنية على التحذيرات المنشورة والحوادث المسجّلة. نموذج التنبؤ غير متاح حاليًا.', style: TextStyle(fontSize: 11, color: Tf.muted, height: 1.6)),
          const SizedBox(height: 8),
        ],
        if (areas.isEmpty) emptyState('لا توجد تحذيرات منشورة.'),
        for (final a in areas.take(2))
          EdgeCard(
            a,
            subtitle: '${byArea[a]!.length} تحذير منشور',
            chip: _sevLabel(byArea[a]!.first['severity']),
            edge: _sevColor(byArea[a]!.first['severity']),
            chipColor: _reqChipColor(byArea[a]!.first['severity'] == 'high' ? 'declined' : 'partial'),
            onTap: () => openPage(c, AgencyZonePage(area: a, alerts: byArea[a]!, incidents: incidents)),
          ),
      ];
    },
    bottom: (c, d, r) => [AgencyGhost('التحذيرات المبكرة', () => openPage(c, const AgencyEarlyWarnings()))],
  );
}

class AgencyZonePage extends StatelessWidget {
  final String area;
  final List alerts;
  final List incidents;
  const AgencyZonePage({super.key, required this.area, required this.alerts, required this.incidents});
  @override
  Widget build(BuildContext c) {
    final inArea = incidents.where((i) => shown(i['area']).contains(area)).toList();
    final sev = alerts.isEmpty ? null : alerts.first['severity'];
    return AgencyScreen(
      title: 'تفاصيل المنطقة',
      load: () async => {'risk': await riskModel()},
      content: (c, d, r) => [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 22),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
          child: Column(children: [
            Text('${alerts.length}', style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w900, fontVariations: _w800, color: Tf.orangeB)),
            const Text('تحذير منشور في المنطقة', style: TextStyle(fontSize: 12, color: Tf.muted)),
          ]),
        ),
        const SizedBox(height: 12),
        agencyRows([
          ['المنطقة', area],
          ['مستوى الخطر', sev == null ? 'غير محدد' : _sevLabel(sev)],
          ['أعلى نشاط', inArea.isEmpty ? 'لا يوجد حادث مسجّل' : shown(inArea.first['type'])],
          ['تقدير النموذج (30 يومًا)', d['risk'] == null ? 'النموذج غير متاح حاليًا' : riskRegionText(riskRegionFor((d['risk'] as Map).cast<String, dynamic>(), area), riskRankFor((d['risk'] as Map).cast<String, dynamic>(), area))],
          ['نوع البيانات', 'تحذيرات منشورة + تقدير نموذج'],
        ]),
        const SizedBox(height: 10),
      ],
      bottom: (c, d, r) => [
        primary('خطة توزيع الموارد', () => openPage(c, const AgencyPlan())),
        AgencyGhost('رجوع', () => Navigator.of(c).maybePop()),
      ],
    );
  }
}

class AgencyEarlyWarnings extends StatelessWidget {
  const AgencyEarlyWarnings({super.key});
  @override
  Widget build(BuildContext c) => AgencyScreen(
    title: 'التحذيرات المبكرة',
    load: () => Api.call('GET', '/alerts'),
    content: (c, d, reload) {
      final list = d['alerts'] as List? ?? [];
      return [
        if (list.isEmpty) emptyState('لا توجد تحذيرات منشورة.'),
        for (final a in list)
          EdgeCard(
            '${_sevLabel(a['severity'])} · ${shown(a['area'])}',
            subtitle: '${stamp(a['at'])} · ${shown(a['title'])}',
            chip: a['severity'] == 'high' || a['severity'] == 'critical' ? 'عاجل' : 'مرتفع',
            edge: _sevColor(a['severity']),
            chipColor: _reqChipColor(a['severity'] == 'high' || a['severity'] == 'critical' ? 'declined' : 'partial'),
            onTap: () => openPage(c, AgencyWarningDetail(alert: Map<String, dynamic>.from(a as Map))),
          ),
      ];
    },
    bottom: (c, d, r) => [AgencyGhost('رجوع', () => Navigator.of(c).maybePop())],
  );
}

class AgencyWarningDetail extends StatelessWidget {
  final Map<String, dynamic> alert;
  const AgencyWarningDetail({super.key, required this.alert});
  @override
  Widget build(BuildContext c) => AgencyScreen(
    title: 'تحذير مبكر',
    load: () async => {'risk': await riskModel()},
    content: (c, d, r) => [
      IncidentMapCard(severity: alert['severity']),
      const SizedBox(height: 12),
      SeverityBar(severity: alert['severity']),
      const SizedBox(height: 12),
      agencyRows([
        ['المنطقة', shown(alert['area'])],
        ['مستوى الخطر', _sevLabel(alert['severity'])],
        ['وقت النشر', stamp(alert['at'])],
        ['الترتيب النسبي بين المناطق', d['risk'] == null ? 'غير متاح' : riskRegionText(riskRegionFor((d['risk'] as Map).cast<String, dynamic>(), shown(alert['area'])), riskRankFor((d['risk'] as Map).cast<String, dynamic>(), shown(alert['area'])))],
        ['الثقة', 'غير متاح'],
      ]),
      const SizedBox(height: 10),
    ],
    bottom: (c, d, r) => [
      primary('خطة توزيع الموارد', () => openPage(c, const AgencyPlan())),
      AgencyGhost('رجوع', () => Navigator.of(c).maybePop()),
    ],
  );
}

/// Model-estimate detail for one named region (from the trained FIRMS model).
class AgencyRegionRiskPage extends StatelessWidget {
  final String name;
  final Map<String, dynamic> data;
  const AgencyRegionRiskPage({super.key, required this.name, required this.data});
  @override
  Widget build(BuildContext c) => AgencyScreen(
    title: 'تقدير النموذج',
    load: () async => {'risk': await riskModel()},
    content: (c, d, r) => [
      agencyRows([
        ['المنطقة', name],
        ['الترتيب النسبي بين المناطق', data['p30'] == null ? 'لا نشاط مسجل تاريخيًا' : (d['risk'] == null ? 'غير متاح' : '#${riskRank((d['risk'] as Map).cast<String, dynamic>(), name)}')],
        ['المستوى', shown(data['level'])],
        ['نقاط الرصد · 30 يومًا', '${data['n30'] ?? 0}'],
        ['نقاط الرصد · سنة', '${data['n1y'] ?? 0}'],
        ['خلايا النموذج النشطة', '${data['cells'] ?? 0}'],
      ]),
      const SizedBox(height: 10),
    ],
    bottom: (c, d, r) => [AgencyGhost('رجوع', () => Navigator.of(c).maybePop())],
  );
}

/// Full-screen confirmation (qConfirm / hConfirm / planConfirm in the PDF).
Future<bool> agencyConfirm(BuildContext c, String title, List<String> lines, String ok) async =>
    await Navigator.of(c).push<bool>(MaterialPageRoute<bool>(builder: (ctx) => Scaffold(
      backgroundColor: Tf.cream,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 28, 22, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, fontVariations: _w800, color: Tf.ink)),
              const SizedBox(height: 14),
              for (final l in lines) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(l, style: const TextStyle(fontSize: 14, height: 1.6, color: Tf.ink))),
              const Spacer(),
              primary(ok, () => Navigator.of(ctx).pop(true)),
              const SizedBox(height: 10),
              AgencyGhost('إلغاء', () => Navigator.of(ctx).pop(false)),
            ],
          ),
        ),
      ),
    ))) ??
    false;

// ---- Phase 3: results, ops report, evaluation, distribution plan ----

String _fmtDur(num? sec) {
  if (sec == null) return 'غير متاح';
  final s = sec.toInt();
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, ss = s % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(h)}:${two(m)}:${two(ss)}';
}

Widget _statCard(String v, String label) => Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
        child: Column(children: [
          Text(v, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Tf.orangeB, fontVariations: _w800)),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(fontSize: 11, color: Tf.muted)),
        ]),
      ),
    );

class AgencyResults extends StatelessWidget {
  const AgencyResults({super.key});
  @override
  Widget build(BuildContext c) => AgencyScreen(
        title: 'نتائج الاستجابة',
        load: () => Api.call('GET', '/agency/results'),
        content: (c, d, reload) {
          final items = (d['items'] as List? ?? []);
          final avg = d['avgResponseSec'] == null ? 'غير متاح' : '${((d['avgResponseSec'] as num) / 60).round()}';
          return [
            Row(children: [
              _statCard(d['controlPct'] == null ? 'غير متاح' : '${d['controlPct']}%', 'سيطرة'),
              _statCard(avg, 'متوسط الاستجابة (دقيقة)'),
              _statCard('${d['closed'] ?? 0}', 'مكتملة'),
            ]),
            const SizedBox(height: 14),
            if (items.isEmpty) emptyState('لا توجد حوادث مكتملة بعد.'),
            for (final m in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Semantics(
                  button: true,
                  label: '${shown(m['type'])} #${m['seq']}',
                  child: InkWell(
                    onTap: () => openPage(c, AgencyIncidentResult(incidentId: m['id'].toString())),
                    borderRadius: BorderRadius.circular(18),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: const Border(right: BorderSide(color: Color(0xFF3DBB8A), width: 4))),
                    child: Row(children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(color: const Color(0xFFE3F4EC), borderRadius: BorderRadius.circular(10)),
                        child: const Text('مكتمل', style: TextStyle(fontSize: 11, color: Color(0xFF1F7A54), fontWeight: FontWeight.w800)),
                      ),
                      const Spacer(),
                      Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Text('${shown(m['type'])} · #${m['seq']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, fontVariations: _w800)),
                        Text('${shown(m['area'])} · ${_fmtDur(m['durationSec'] as num?)}', style: const TextStyle(fontSize: 11, color: Tf.muted)),
                      ]),
                    ]),
                    ),
                  ),
                ),
              ),
          ];
        },
      );
}

class AgencyIncidentResult extends StatelessWidget {
  final String incidentId;
  const AgencyIncidentResult({super.key, required this.incidentId});
  @override
  Widget build(BuildContext c) => AgencyScreen(
        title: 'نتيجة الحادث',
        load: () => Api.call('GET', '/agency/results'),
        content: (c, d, reload) {
          final items = (d['items'] as List? ?? []);
          final m = items.firstWhere((x) => x['id'].toString() == incidentId, orElse: () => null);
          if (m == null) return [emptyState('الحادث غير موجود أو غير مكتمل.')];
          final disp = (m['dispatches'] as List? ?? []);
          final durs = disp.map((x) {
            final h = (x['history'] as List? ?? []);
            if (h.length < 2) return null;
            return (DateTime.parse(h.last['at'].toString()).difference(DateTime.parse(h.first['at'].toString())).inSeconds).clamp(60, 86400);
          }).whereType<num>().toList();
          final maxd = durs.isEmpty ? 1 : durs.reduce((a, b) => a > b ? a : b);
          return [
            agencyRows([
              ['الحادث', '${shown(m['type'])} · ${shown(m['area'])}'],
              ['مدة الاستجابة', _fmtDur(m['durationSec'] as num?)],
              ['الأفراد · المركبات', 'غير متاح'],
              ['النتيجة', 'تم الإخماد بالكامل'],
            ]),
            const SizedBox(height: 14),
            if (durs.isNotEmpty)
              Container(
                height: 150,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final v in durs)
                      Container(
                        width: 34,
                        height: 20 + 90 * (v / maxd),
                        margin: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(
                          color: Tf.orangeB.withValues(alpha: 0.45 + 0.55 * (v / maxd)),
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
                        ),
                      ),
                  ],
                ),
              )
            else
              const Text('لا يوجد توزيع زمني مسجل للمهام.', style: TextStyle(fontSize: 11, color: Tf.muted)),
          ];
        },
        bottom: (c, d, r) => [
          primary('تقييم ما بعد الحادث', () => openPage(c, AgencyEvaluation(incidentId: incidentId))),
          AgencyGhost('التقرير التفصيلي', () => openPage(c, AgencyIncidentReport(incidentId: incidentId))),
        ],
      );
}

class AgencyIncidentReport extends StatelessWidget {
  final String incidentId;
  const AgencyIncidentReport({super.key, required this.incidentId});
  static const _labels = {'requested': 'إرسال المهمة', 'accepted': 'قبول الفريق', 'enroute': 'في الطريق', 'arrived': 'وصول الفريق', 'controlled': 'السيطرة', 'closed': 'إغلاق الحادث', 'declined': 'اعتذار الفريق'};
  @override
  Widget build(BuildContext c) => AgencyScreen(
        title: 'تقرير العمليات',
        load: () => Api.call('GET', '/agency/results'),
        content: (c, d, reload) {
          final items = (d['items'] as List? ?? []);
          final m = items.firstWhere((x) => x['id'].toString() == incidentId, orElse: () => null);
          if (m == null) return [emptyState('الحادث غير موجود أو غير مكتمل.')];
          final hist = <Map>[];
          for (final x in (m['dispatches'] as List? ?? [])) {
            for (final h in (x['history'] as List? ?? [])) {
              hist.add({'at': h['at'], 'status': h['status']});
            }
          }
          hist.sort((a, b) => a['at'].toString().compareTo(b['at'].toString()));
          return [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 22),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
              child: Column(children: [
                Text(_fmtDur(m['durationSec'] as num?), style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w900, color: Tf.orangeB, fontVariations: _w800)),
                const Text('زمن الاستجابة الكلي', style: TextStyle(fontSize: 12, color: Tf.muted)),
              ]),
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
              child: hist.isEmpty
                  ? const Text('لا يوجد خط زمني مسجل.', style: TextStyle(fontSize: 12, color: Tf.muted))
                  : Column(children: [
                      for (var i = 0; i < hist.length; i++)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(children: [
                            Text(stamp(hist[i]['at']), style: const TextStyle(fontSize: 11, color: Tf.muted)),
                            const Spacer(),
                            Text(_labels[hist[i]['status']] ?? shown(hist[i]['status']), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                            const SizedBox(width: 10),
                            CircleAvatar(radius: 5, backgroundColor: i == hist.length - 1 ? Tf.orangeB : const Color(0xFF3DBB8A)),
                          ]),
                        ),
                    ]),
            ),
            const SizedBox(height: 12),
            agencyRows([
              ['الخسائر', 'غير متاح'],
              ['الإصابات', 'غير متاح'],
            ]),
          ];
        },
        bottom: (c, d, r) => [
          primary('تقييم ما بعد الحادث', () => openPage(c, AgencyEvaluation(incidentId: incidentId))),
          AgencyGhost('رجوع', () => Navigator.of(c).maybePop()),
        ],
      );
}

class AgencyEvaluation extends StatefulWidget {
  final String incidentId;
  const AgencyEvaluation({super.key, required this.incidentId});
  @override
  State<AgencyEvaluation> createState() => _AgencyEvaluationState();
}

class _AgencyEvaluationState extends State<AgencyEvaluation> {
  static const ratings = ['ممتاز', 'جيد', 'يحتاج تحسين'];
  static const needOptions = ['أفراد', 'مركبات', 'مياه', 'اتصالات'];
  int rating = 0;
  final needs = <int>{};
  final note = TextEditingController();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) => AgencyScreen(
        title: 'تقييم ما بعد الحادث',
        content: (c, d, r) => [
          const Text('تقييم أداء الاستجابة', style: TextStyle(fontSize: 12, color: Tf.muted)),
          const SizedBox(height: 8),
          Align(alignment: AlignmentDirectional.centerStart, child: agencyChips(ratings, rating, (i) => setState(() => rating = i))),
          const SizedBox(height: 14),
          const Text('الاحتياج', style: TextStyle(fontSize: 12, color: Tf.muted)),
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Wrap(
              spacing: 8,
              children: [
                for (var i = 0; i < needOptions.length; i++)
                  ChoiceChip(
                    label: Text(needOptions[i]),
                    selected: needs.contains(i),
                    onSelected: (v) => setState(() => v ? needs.add(i) : needs.remove(i)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const Text('ملاحظات الجهة', style: TextStyle(fontSize: 12, color: Tf.muted)),
          const SizedBox(height: 8),
          TextField(
            controller: note,
            maxLines: 3,
            decoration: InputDecoration(hintText: 'اضغط لإضافة ملاحظة (اختياري)', filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none)),
          ),
          if (error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(error!, style: const TextStyle(color: Color(0xFFD64560), fontSize: 12))),
        ],
        bottom: (c, d, r) => [
          primary(busy ? 'جارٍ الإرسال…' : 'إرسال التقييم', busy ? null : () async {
            setState(() { busy = true; error = null; });
            try {
              await Api.call('POST', '/incidents/${widget.incidentId}/evaluation', {'rating': ratings[rating], 'needs': [for (final i in needs) needOptions[i]], 'notes': note.text.trim()});
              if (!c.mounted) return;
              await agencyResult(c, 'تم إرسال التقييم النهائي', 'انحفظ في سجل الحادث.', 'نتائج الاستجابة');
              if (c.mounted) Navigator.of(c).maybePop();
            } on ApiError catch (e) {
              setState(() => error = e.message);
            } finally {
              if (mounted) setState(() => busy = false);
            }
          }),
          AgencyGhost('رجوع', () => Navigator.of(c).maybePop()),
        ],
      );
}

class AgencyPlan extends StatelessWidget {
  const AgencyPlan({super.key});
  static List<int> _units(String? sev) => sev == 'high' ? [3, 2] : sev == 'medium' ? [2, 1] : [1, 1];
  @override
  Widget build(BuildContext c) => AgencyScreen(
        title: 'خطة توزيع الموارد',
        load: () => Api.call('GET', '/alerts'),
        content: (c, d, reload) {
          final alerts = (d['alerts'] as List? ?? []);
          final byArea = <String, String?>{};
          for (final a in alerts) {
            final k = shown(a['area']).isEmpty ? 'غير محدد' : shown(a['area']);
            final sev = a['severity']?.toString();
            final cur = byArea[k];
            if (cur == null || sev == 'high' || (sev == 'medium' && cur != 'high')) byArea[k] = sev;
          }
          final areas = byArea.keys.toList();
          return [
            const Text('توصية مبنية على مستوى الخطر المسجل في كل منطقة.', style: TextStyle(fontSize: 12, color: Tf.muted)),
            const SizedBox(height: 12),
            if (areas.isEmpty) emptyState('لا توجد مناطق خطر مسجلة.'),
            for (final a in areas)
              Builder(builder: (ctx) {
                final u = _units(byArea[a]);
                final pct = byArea[a] == 'high' ? 0.85 : byArea[a] == 'medium' ? 0.55 : 0.3;
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Row(children: [
                      Text('مطافي ${u[0]} · إسعاف ${u[1]}', style: const TextStyle(fontSize: 12, color: Tf.muted)),
                      const Spacer(),
                      Text(a, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, fontVariations: _w800)),
                    ]),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(value: pct, minHeight: 6, backgroundColor: const Color(0xFFF0EAE1), valueColor: AlwaysStoppedAnimation(_sevColor(byArea[a]))),
                    ),
                  ]),
                );
              }),
            const SizedBox(height: 6),
            const Text('التوزيع الفعلي يتم بعد اعتمادك.', style: TextStyle(fontSize: 11, color: Tf.muted)),
          ];
        },
        bottom: (c, d, r) {
          final alerts = (d['alerts'] as List? ?? []);
          final byArea = <String, String?>{};
          for (final a in alerts) {
            final k = shown(a['area']).isEmpty ? 'غير محدد' : shown(a['area']);
            final sev = a['severity']?.toString();
            final cur = byArea[k];
            if (cur == null || sev == 'high' || (sev == 'medium' && cur != 'high')) byArea[k] = sev;
          }
          return [
            if (byArea.isNotEmpty)
              primary('اعتماد الخطة', () async {
                final lines = <String>[];
                for (final a in byArea.keys) {
                  final u = _units(byArea[a]);
                  lines.add('$a: مطافي ${u[0]}، إسعاف ${u[1]}');
                }
                lines.add('راجع الأعداد قبل إرسال الخطة للجهات.');
                if (!await agencyConfirm(c, 'مراجعة خطة التوزيع', lines, 'تأكيد الخطة')) return;
                await Api.call('POST', '/agency/plan', {'entries': [for (final a in byArea.keys) {'area': a, 'fire': _units(byArea[a])[0], 'ems': _units(byArea[a])[1]}]});
                if (!c.mounted) return;
                await agencyResult(c, 'تم اعتماد خطة التوزيع', 'هتبلّغ الجهات المعنية بالتجهيز.', 'الرئيسية', ghostLabel: 'التوقعات', onGhost: () { Navigator.of(c).pop(); Navigator.of(c).pop(); });
              }),
            AgencyGhost('رجوع', () => Navigator.of(c).maybePop()),
          ];
        },
      );
}

/// Estimated detection footprint around a point: slightly irregular octagon,
/// ~350 m across, derived only from the incident's own coordinates.
List<List<double>> _footprint(double la, double lo) {
  final pts = <List<double>>[];
  for (var k = 0; k < 8; k++) {
    final a = 0.4 + k * math.pi / 4;
    final rj = k.isEven ? 1.0 : 0.82;
    pts.add([la + 0.0016 * rj * math.sin(a), lo + 0.0021 * rj * math.cos(a)]);
  }
  return pts;
}

class _RoutePainter extends CustomPainter {
  final Offset from, to;
  _RoutePainter(this.from, this.to);
  @override
  void paint(Canvas canvas, Size size) {
    final line = Path()..moveTo(from.dx, from.dy)..lineTo(to.dx, to.dy);
    final dash = Paint()..color = const Color(0xFF4FA3FF)..style = PaintingStyle.stroke..strokeWidth = 2.4..strokeCap = StrokeCap.round;
    for (final m in line.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, math.min(d + 7, m.length)), dash);
        d += 12;
      }
    }
    canvas.drawCircle(from, 6, Paint()..color = const Color(0xFF4FA3FF));
    canvas.drawCircle(from, 3, Paint()..color = Colors.white);
    canvas.drawCircle(to, 11, Paint()..color = const Color(0x55F0763F));
    canvas.drawCircle(to, 6, Paint()..color = const Color(0xFFF0763F));
    canvas.drawCircle(to, 3, Paint()..color = Colors.white);
  }
  @override
  bool shouldRepaint(covariant _RoutePainter o) => o.from != from || o.to != to;
}

class _PolyPainter extends CustomPainter {
  final List<Offset> pts;
  _PolyPainter(this.pts);
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..addPolygon(pts, true);
    canvas.drawPath(path, Paint()..color = const Color(0x40E5566D));
    final dash = Paint()..color = const Color(0xFFE5566D)..style = PaintingStyle.stroke..strokeWidth = 1.6;
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, math.min(d + 6, m.length)), dash);
        d += 10;
      }
    }
    // Design: a white anchor dot on one polygon vertex.
    if (pts.isNotEmpty) {
      canvas.drawCircle(pts.first, 7, Paint()..color = const Color(0x59FFFFFF));
      canvas.drawCircle(pts.first, 4, Paint()..color = Colors.white);
    }
  }
  @override
  bool shouldRepaint(covariant _PolyPainter o) => o.pts != pts;
}
