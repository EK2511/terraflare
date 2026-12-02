import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'api.dart';
import 'design.dart';
import 'roles.dart';
import 'admin_flow.dart' show FlowScaffold, ResultScreen;
import 'admin_maint.dart' show sizeText;
import 'management.dart' show OperationsReport;

TextStyle _b(double s) => TextStyle(fontSize: s, fontWeight: FontWeight.w800, fontVariations: const [FontVariation('wght', 800)]);

String _csv(Map r) {
  final rows = <List<String>>[
    ['metric', 'value'],
    ['period_days', '${r['days']}'],
    ['generated_at', '${r['generatedAt']}'],
    ['incidents', '${r['incidents']}'],
    ['closed_incidents', '${r['closedIncidents']}'],
    ['dispatches', '${r['dispatches']}'],
    ['closed_dispatches', '${r['closedDispatches']}'],
    ['arrivals_recorded', '${r['arrivals']}'],
    ['avg_arrival_minutes', r['avgArrivalMin'] == null ? 'unavailable' : (r['avgArrivalMin'] as num).toStringAsFixed(1)],
    ['new_users', '${r['newUsers']}'],
    ['logins', '${r['logins']}'],
    ['audit_errors', '${r['auditError']}'],
    ['audit_warnings', '${r['auditWarning']}'],
  ];
  return rows.map((x) => x.map((v) => '"${v.replaceAll('"', '""')}"').join(',')).join('\n');
}

Future<int> _exportCsv(int days) async {
  final r = await Api.call('GET', '/admin/report?days=$days');
  final text = _csv(r);
  try {
    await Clipboard.setData(ClipboardData(text: text));
  } catch (_) {}
  return utf8.encode(text).length;
}

Widget _hubRow(String t, String sub, VoidCallback tap) => InkWell(
      onTap: tap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t, style: _b(15)),
            Text(sub, style: const TextStyle(fontSize: 12, color: Tf.muted)),
          ]),
          const Spacer(),
          const Icon(Icons.chevron_left, color: Tf.muted),
        ]),
      ),
    );

/// Reports tab (a77): the three report entries from the PDF.
class AdminReportsHub extends StatelessWidget {
  const AdminReportsHub({super.key});
  @override
  Widget build(BuildContext c) => DataPage(
        title: 'التقارير',
        subtitle: 'للإدارة العليا',
        load: () async => {},
        content: (c, d, reload) => [
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Container(
              color: const Color(0xFFEFE8DD),
              child: Column(children: [
                _hubRow('استخدام النظام', 'شهري', () => openPage(c, const ReportBuilder())),
                const Divider(height: 1),
                _hubRow('كفاءة الاستجابة', 'زمن الوصول والإغلاق', () => openPage(c, const EfficiencyPage())),
                const Divider(height: 1),
                _hubRow('الأداء التشغيلي', 'ملخص من البيانات المسجلة', () => openPage(c, const OperationsReport(admin: true))),
              ]),
            ),
          ),
        ],
      );
}

class EfficiencyPage extends StatefulWidget {
  const EfficiencyPage({super.key});
  @override
  State<EfficiencyPage> createState() => _EfficiencyState();
}

class _EfficiencyState extends State<EfficiencyPage> {
  Map<String, dynamic>? r;
  String? err;
  @override
  void initState() {
    super.initState();
    Api.call('GET', '/admin/report?days=30').then((v) {
      if (mounted) setState(() => r = v);
    }).catchError((Object e) {
      if (mounted) setState(() => err = '$e');
    });
  }

  Widget _stat(String v, String l) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 18),
          decoration: BoxDecoration(color: const Color(0xFFEFE8DD), borderRadius: BorderRadius.circular(18)),
          child: Column(children: [
            Text(v, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Color(0xFFC2542A), fontVariations: [FontVariation('wght', 900)])),
            const SizedBox(height: 4),
            Text(l, style: const TextStyle(fontSize: 12, color: Tf.muted)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext c) {
    final avg = r?['avgArrivalMin'] as num?;
    final daily = ((r?['daily'] as List?) ?? []).cast<Map>().map((e) => (e['avgMin'] as num).toDouble()).toList();
    return FlowScaffold('كفاءة الاستجابة', 'آخر 30 يومًا', [
      const SizedBox(height: 6),
      if (err != null) Text(err!) else if (r == null) const Center(child: CircularProgressIndicator()) else ...[
        Container(
          height: 150,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 10, offset: Offset(0, 3))]),
          child: daily.length < 2
              ? const Center(child: Text('لا توجد قياسات كافية لرسم المنحنى. يظهر عند تسجيل وصول وحدات في يومين على الأقل.', textAlign: TextAlign.center, style: TextStyle(color: Tf.muted, fontSize: 12)))
              : CustomPaint(size: Size.infinite, painter: _Line(daily)),
        ),
        const SizedBox(height: 6),
        const Text('آخر 30 يومًا · زمن الوصول (دقيقة)', textAlign: TextAlign.center, style: TextStyle(color: Tf.muted, fontSize: 11)),
        const SizedBox(height: 14),
        Row(children: [
          _stat('${r!['closedIncidents']}', 'حوادث مقفلة'),
          const SizedBox(width: 12),
          _stat(avg == null ? 'غير متاح' : '${avg.toStringAsFixed(1)}د', 'متوسط الوصول'),
        ]),
      ],
    ], [
      GradientButton('تصدير CSV', r == null ? null : () async {
        final n = await _exportCsv(30);
        if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text('تم نسخ التقرير (${sizeText(n)}) بصيغة CSV')));
      }),
      const SizedBox(height: 10),
      QuietButton('رجوع', () => Navigator.pop(c), light: true),
    ]);
  }
}

class _Line extends CustomPainter {
  final List<double> v;
  _Line(this.v);
  @override
  void paint(Canvas canvas, Size s) {
    final mx = v.reduce((a, b) => a > b ? a : b), mn = v.reduce((a, b) => a < b ? a : b);
    final span = (mx - mn) == 0 ? 1 : (mx - mn);
    final path = Path();
    for (var i = 0; i < v.length; i++) {
      final p = Offset(s.width * i / (v.length - 1), s.height - 8 - (s.height - 16) * (v[i] - mn) / span);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path, Paint()..color = const Color(0xFFF7853E)..style = PaintingStyle.stroke..strokeWidth = 2.5);
  }

  @override
  bool shouldRepaint(_Line o) => o.v != v;
}

/// Report builder (a76). Only CSV exists; no e-mail delivery and no custom range.
class ReportBuilder extends StatefulWidget {
  const ReportBuilder({super.key});
  @override
  State<ReportBuilder> createState() => _ReportBuilderState();
}

class _ReportBuilderState extends State<ReportBuilder> {
  int days = 30;
  bool busy = false;
  Widget _chip(int d, String t) => ChoiceChip(
        label: Text(t),
        selected: days == d,
        showCheckmark: false,
        selectedColor: const Color(0xFFC2542A),
        backgroundColor: Colors.white,
        side: BorderSide.none,
        labelStyle: TextStyle(color: days == d ? Colors.white : const Color(0xFF1B1612), fontWeight: FontWeight.w800),
        onSelected: (_) => setState(() => days = d),
      );

  Future<void> go() async {
    setState(() => busy = true);
    final nav = Navigator.of(context);
    try {
      final n = await _exportCsv(days);
      if (!mounted) return;
      setState(() => busy = false);
      await nav.push(MaterialPageRoute<void>(builder: (rc) => ResultScreen(
            ok: true, glow: true,
            title: 'التقرير جاهز',
            subtitle: 'report.csv · ${sizeText(n)} · نُسخ إلى الحافظة',
            actionLabel: 'العودة للتقارير',
            onAction: () { Navigator.of(rc).pop(); },
          )));
    } catch (e) {
      if (!mounted) return;
      setState(() => busy = false);
      await nav.push(MaterialPageRoute<void>(builder: (rc) => ResultScreen(
            ok: false, light: true, glow: true,
            title: 'تعذّر إنشاء التقرير',
            subtitle: '$e',
            actionLabel: 'إعادة المحاولة',
            onAction: () { Navigator.of(rc).pop(); go(); },
            secondaryLabel: 'إلغاء',
            onSecondary: () => Navigator.of(rc).pop(),
          )));
    }
  }

  @override
  Widget build(BuildContext c) => FlowScaffold('إعداد التقرير', null, [
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [_chip(7, '7 أيام'), _chip(30, '30 يومًا'), _chip(90, '90 يومًا')]),
        const SizedBox(height: 20),
        Text('الصيغة', style: _b(13)),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: const Color(0xFFEFE8DD), borderRadius: BorderRadius.circular(14)),
          child: const Text('CSV', style: TextStyle(fontSize: 15)),
        ),
        const SizedBox(height: 14),
        const Text('الإرسال بالبريد وصيغة PDF والنطاق المخصص غير متاحة.', style: TextStyle(color: Tf.muted, fontSize: 12)),
      ], [
        GradientButton('إنشاء التقرير', busy ? null : go),
        const SizedBox(height: 10),
        QuietButton('رجوع', () => Navigator.pop(c), light: true),
      ]);
}

// ---- Security audit (a86-a90) derived from the real audit log ----
String _cat(Map a) {
  final x = '${a['action']}';
  if (x == 'auto-suspend' || x == 'system.error' || '${a['level']}' == 'error') return 'high';
  if (x.startsWith('backup') || x.startsWith('audit.') || x.contains('export') || x == 'user.suspend' || x == 'user.close' || x == 'user.reject') return 'review';
  if (x == 'login' || x == 'register') return '';
  return 'change';
}

const _catName = {'high': 'عالي', 'review': 'مراجعة', 'change': 'عادي'};
const _titles = {
  'auto-suspend': 'إيقاف تلقائي بعد محاولات فاشلة', 'user.role': 'تغيير صلاحيات', 'settings.update': 'تغيير الإعدادات',
  'backup.create': 'نسخة احتياطية', 'backup.restore': 'استعادة نسخة', 'audit.cleanup': 'تنظيف السجلات', 'user.suspend': 'إيقاف حساب',
  'user.close': 'إغلاق حساب', 'user.reject': 'رفض حساب', 'user.approve': 'قبول حساب', 'user.activate': 'تفعيل حساب',
};
Color _edge(String k) => k == 'high' ? const Color(0xFFE5486A) : k == 'review' ? const Color(0xFFF5A524) : const Color(0xFF2FBF71);
Color _bg(String k) => k == 'high' ? const Color(0xFFFCE0E4) : k == 'review' ? const Color(0xFFFDEBC8) : const Color(0xFFDDF5E8);
String _tm(dynamic v) {
  final d = DateTime.tryParse('$v')?.toLocal();
  String t(int n) => n.toString().padLeft(2, '0');
  return d == null ? '' : '${t(d.hour)}:${t(d.minute)}';
}

class SecurityAuditPage extends StatefulWidget {
  const SecurityAuditPage({super.key});
  @override
  State<SecurityAuditPage> createState() => _SecurityAuditState();
}

class _SecurityAuditState extends State<SecurityAuditPage> {
  String f = 'all';
  Widget _chip(String k, String t) => ChoiceChip(
        label: Text(t),
        selected: f == k,
        showCheckmark: false,
        selectedColor: const Color(0xFFC2542A),
        backgroundColor: Colors.white,
        side: BorderSide.none,
        labelStyle: TextStyle(color: f == k ? Colors.white : const Color(0xFF1B1612), fontWeight: FontWeight.w800),
        onSelected: (_) => setState(() => f = k),
      );

  @override
  Widget build(BuildContext c) => DataPage(
        title: 'التدقيق الأمني',
        subtitle: 'القسم 4 · التدقيق والتقارير',
        load: () => Api.call('GET', '/admin/audit'),
        content: (c, d, reload) {
          final all = ((d['audit'] as List?) ?? []).cast<Map>().where((a) => _cat(a).isNotEmpty).toList();
          final items = all.where((a) => f == 'all' || _cat(a) == (f == 'normal' ? 'change' : f)).toList();
          return [
            Wrap(spacing: 8, runSpacing: 8, children: [_chip('all', 'الكل'), _chip('high', 'عالي'), _chip('review', 'مراجعة'), _chip('normal', 'تغييرات')]),
            const SizedBox(height: 10),
            if (items.isEmpty)
              emptyState('لا توجد أحداث أمنية مسجلة.')
            else
              for (final a in items)
                EdgeCard(
                  _titles['${a['action']}'] ?? shown(a['action']),
                  subtitle: 'المسؤول: ${shown(a['actor'])} · ${_tm(a['at'])}',
                  edge: _edge(_cat(a)),
                  chip: _catName[_cat(a)],
                  chipColor: _bg(_cat(a)),
                  onTap: () => openPage(c, SecurityEventPage(a)),
                ),
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('الأحداث مشتقة من سجل التدقيق الفعلي. تتبع عناوين IP وحظرها غير متاح.', style: TextStyle(color: Tf.muted, fontSize: 11)),
            ),
          ];
        },
      );
}

class SecurityEventPage extends StatelessWidget {
  final Map a;
  const SecurityEventPage(this.a, {super.key});
  Widget _row(String k, Widget v, {bool shade = true}) => Container(
        color: shade ? const Color(0xFFEFE8DD) : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(children: [Text(k, style: const TextStyle(color: Tf.muted, fontSize: 13)), const Spacer(), v]),
      );
  @override
  Widget build(BuildContext c) {
    final k = _cat(a);
    return FlowScaffold('تفاصيل الحدث', _titles['${a['action']}'] ?? shown(a['action']), [
      const SizedBox(height: 8),
      ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(children: [
          _row('المنفّذ', Text(shown(a['actor']), style: _b(14))),
          _row('التفاصيل', Flexible(child: Text(shown(a['detail']), style: _b(13), textAlign: TextAlign.end)), shade: false),
          _row('الوقت', Text(_tm(a['at']), style: _b(14))),
          _row('التصنيف', Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3), decoration: BoxDecoration(color: _bg(k), borderRadius: BorderRadius.circular(10)), child: Text(_catName[k] ?? '', style: const TextStyle(fontSize: 12))), shade: false),
        ]),
      ),
    ], [GradientButton('رجوع', () => Navigator.pop(c))]);
  }
}
