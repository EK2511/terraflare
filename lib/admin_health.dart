import 'package:flutter/material.dart';
import 'api.dart';
import 'admin_flow.dart' show ResultScreen;
import 'admin_reports.dart';
import 'design.dart';
import 'roles.dart';
import 'admin_logs.dart' show AuditPage;

Color _edge(String st) => switch (st) {
  'ok' => const Color(0xFF2FBF71),
  'slow' || 'warning' => const Color(0xFFF5A524),
  'error' => const Color(0xFFE5486A),
  _ => const Color(0xFF9A8F84),
};
String _chip(String st) => switch (st) {
  'ok' => 'سليم',
  'slow' => 'بطيء',
  'warning' => 'تحذير',
  'error' => 'خطأ',
  _ => 'غير موصول',
};
Color _chipBg(String st) => switch (st) {
  'ok' => const Color(0xFFDDF5E8),
  'slow' || 'warning' => const Color(0xFFFDEBC8),
  'error' => const Color(0xFFFCE0E4),
  _ => const Color(0xFFEFE8DF),
};
Map _comp(Map d, String key) => ((d['components'] as List? ?? []).cast<Map>()).firstWhere((m) => m['key'] == key, orElse: () => {'key': key, 'name': key, 'status': 'unavailable', 'detail': 'غير موصول'});

/// System health: real values from the server, unconnected services labeled so.
class SystemHealthPage extends StatelessWidget {
  const SystemHealthPage({super.key});
  @override
  Widget build(BuildContext c) => DataPage(
    title: 'صحة النظام',
    subtitle: 'القسم 2 · مراقبة الصحة والأداء',
    load: () => Api.call('GET', '/admin/health'),
    content: (c, d, reload) {
      final core = _comp(d, 'core'), db = _comp(d, 'db');
      final mods = _comp(d, 'modis'), ml = _comp(d, 'ml'), ai = _comp(d, 'ai');
      final pipeOk = mods['status'] == 'ok' && ml['status'] == 'ok' && ai['status'] == 'ok';
      final av = d['availability'];
      return [
        const SizedBox(height: 4),
        Row(children: [
          Expanded(child: StatCard('${d['errorsHour'] ?? 0}', 'أخطاء/ساعة')),
          const SizedBox(width: 10),
          Expanded(child: av == null ? StatCard('${d['uptimeSec'] ?? 0}s', 'Uptime') : StatCard('$av%', 'Uptime')),
        ]),
        const SizedBox(height: 10),
        EdgeCard('واجهات API', subtitle: '${core['detail']}', edge: _edge('${core['status']}'), chip: _chip('${core['status']}'), chipColor: _chipBg('${core['status']}'), onTap: () => openPage(c, const ApiComponentsPage())),
        EdgeCard('قاعدة البيانات', subtitle: '${db['detail']}', edge: _edge('${db['status']}'), chip: _chip('${db['status']}'), chipColor: _chipBg('${db['status']}'), onTap: () => openPage(c, const DatabasePage())),
        EdgeCard('خط البيانات', subtitle: pipeOk ? 'الأقمار ← التحليل ← ML ← AI يعمل' : 'مرحلة أو أكثر غير متصلة', edge: _edge(pipeOk ? 'ok' : 'error'), chip: _chip(pipeOk ? 'ok' : 'error'), chipColor: _chipBg(pipeOk ? 'ok' : 'error'), onTap: () => openPage(c, const PipelinePage())),
        EdgeCard('سجلات النظام', subtitle: '${d['auditCount'] ?? 0} سجل', edge: const Color(0xFF9A8F84), onTap: () => openPage(c, const AuditPage())),
        EdgeCard('التدقيق الأمني', subtitle: 'أحداث حساسة من سجل التدقيق', edge: const Color(0xFF9A8F84), onTap: () => openPage(c, const SecurityAuditPage())),
      ];
    },
  );
}

class ApiComponentsPage extends StatelessWidget {
  const ApiComponentsPage({super.key});
  @override
  Widget build(BuildContext c) => DataPage(
    title: 'واجهات API',
    load: () => Api.call('GET', '/admin/health'),
    content: (c, d, reload) => [
      LatencyChart(((d['latency'] as Map?)?['buckets'] as List? ?? []).cast<Map>()),
      const SizedBox(height: 6),
      for (final m in (d['components'] as List? ?? []).cast<Map>())
        EdgeCard('${m['name']}', subtitle: '${m['detail']}', edge: _edge('${m['status']}'), chip: _chip('${m['status']}'), chipColor: _chipBg('${m['status']}'), onTap: () => openPage(c, ComponentPage(m))),
    ],
  );
}

class ComponentPage extends StatelessWidget {
  final Map m;
  const ComponentPage(this.m, {super.key});
  @override
  Widget build(BuildContext c) {
    final ok = m['status'] != 'unavailable';
    // PDF a59: a component that reports an error gets the dark "stopped" result screen.
    if (m['status'] == 'error') {
      return ResultScreen(
        ok: false,
        glow: true,
        title: '${m['name']} متوقف',
        subtitle: '${m['detail'] ?? ''}',
        actionLabel: 'إعادة الفحص',
        onAction: () => Navigator.of(c).pop(),
        secondaryLabel: 'فتح السجلات',
        onSecondary: () => openPage(c, const AuditPage()),
      );
    }
    // PDF a68: a bare page with the component name, its state and latency.
    return DataPage(
      title: '${m['name']}',
      load: () => Api.call('GET', '/admin/health'),
      pinned: (d) => Builder(builder: (c) => Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 16), child: GradientButton('رجوع', () => Navigator.of(c).pop()))),
      content: (c, d, reload) => [
        const SizedBox(height: 56),
        Text('${m['name']}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, fontVariations: [FontVariation('wght', 900)])),
        const SizedBox(height: 40),
        Text('حالة الخدمة: ${_chip('${m['status']}')}', textAlign: TextAlign.center, style: const TextStyle(color: Tf.muted, fontSize: 14, height: 1.8)),
        Text('زمن الاستجابة: ${ok ? '${(d['latency'] as Map?)?['avgMs'] ?? '-'}ms' : 'غير متاح'}', textAlign: TextAlign.center, style: const TextStyle(color: Tf.muted, fontSize: 14, height: 1.8)),
        if (!ok) const Padding(padding: EdgeInsets.only(top: 12), child: Text('لا يوجد اتصال حي بهذه الخدمة.', textAlign: TextAlign.center, style: TextStyle(color: Tf.muted, fontSize: 12))),
      ],
    );
  }
}

class DatabasePage extends StatelessWidget {
  const DatabasePage({super.key});
  @override
  Widget build(BuildContext c) => DataPage(
    title: 'قاعدة البيانات',
    load: () => Api.call('GET', '/admin/health'),
    content: (c, d, reload) => [
      Row(children: [
        Expanded(child: StatCard('${d['sessions'] ?? 0}', 'الجلسات')),
        const SizedBox(width: 10),
        Expanded(child: StatCard('${((d['dbBytes'] ?? 0) / 1024).toStringAsFixed(0)}KB', 'الحجم')),
      ]),
      const SizedBox(height: 8),
      EdgeCard('النسخ المتماثل', subtitle: 'غير مفعّل (ملف JSON واحد)', edge: const Color(0xFF9A8F84), chip: 'غير موصول', chipColor: const Color(0xFFEFE8DF)),
    ],
  );
}

/// Rolling request-latency samples recorded by the server. No samples, no chart.
class LatencyChart extends StatelessWidget {
  final List<Map> buckets;
  const LatencyChart(this.buckets, {super.key});
  @override
  Widget build(BuildContext c) {
    if (buckets.isEmpty) {
      return block([const Text('لا توجد قياسات بعد. يُسجّل السيرفر زمن استجابة كل طلب، ويظهر الرسم بعد أول الطلبات.', style: TextStyle(color: Tf.muted, fontSize: 12))]);
    }
    final vals = buckets.map((b) => (b['ms'] as num).toDouble()).toList();
    final last = vals.isEmpty ? 0.0 : vals.last;
    return Column(children: [
      Container(
        height: 120,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 14, offset: Offset(0, 4))]),
        child: CustomPaint(size: Size.infinite, painter: _SparkPainter(vals)),
      ),
      const SizedBox(height: 6),
      Text('آخر ساعة · زمن الاستجابة (ms) — ${last.toStringAsFixed(0)}ms متوسط آخر دقيقة', style: const TextStyle(color: Tf.muted, fontSize: 11)),
      const Text('قياسات حقيقية من هذا التشغيل فقط', style: TextStyle(color: Tf.muted, fontSize: 10)),
    ]);
  }
}

class _SparkPainter extends CustomPainter {
  final List<double> v;
  _SparkPainter(this.v);
  @override
  void paint(Canvas canvas, Size s) {
    if (v.isEmpty) return;
    final mx = v.reduce((a, b) => a > b ? a : b).clamp(1.0, double.infinity);
    final dx = v.length == 1 ? 0.0 : s.width / (v.length - 1);
    Offset at(int i) => Offset(i * dx, s.height - (v[i] / mx) * (s.height - 8));
    final path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < v.length; i++) { path.lineTo(at(i).dx, at(i).dy); }
    final fill = Path.from(path)..lineTo(s.width, s.height)..lineTo(0, s.height)..close();
    canvas.drawPath(fill, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x55F2681F), Color(0x00F2681F)]).createShader(Rect.fromLTWH(0, 0, s.width, s.height)));
    canvas.drawPath(path, Paint()..color = const Color(0xFFF2681F)..style = PaintingStyle.stroke..strokeWidth = 2.5);
    canvas.drawCircle(at(v.length - 1), 4, Paint()..color = Colors.white);
    canvas.drawCircle(at(v.length - 1), 4, Paint()..color = const Color(0xFFF2681F)..style = PaintingStyle.stroke..strokeWidth = 2.5);
  }
  @override
  bool shouldRepaint(covariant _SparkPainter old) => true;
}

/// Data pipeline (a54): the stage list from the PDF. No stage is connected here,
/// so every row says so instead of showing invented progress.
class PipelinePage extends StatelessWidget {
  const PipelinePage({super.key});
  static const stages = [
    ('الأقمار ← TerraFlare', 'MODIS / VIIRS', 'modis'),
    ('TerraFlare ← ML', 'نموذج التعلم الآلي', 'ml'),
    ('التحليل ← ML', 'تحليل النتائج', 'ml'),
    ('التحليل ← AI', 'مكوّن الذكاء الاصطناعي', 'ai'),
  ];
  @override
  Widget build(BuildContext c) => DataPage(
          title: 'خط البيانات',
          subtitle: 'الأقمار ← التحليل ← ML ← AI',
          load: () => Api.call('GET', '/admin/health'),
          content: (c, d, reload) => [Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 12, offset: Offset(0, 3))]),
            child: Column(children: [
              for (var i = 0; i < stages.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(children: [
                    Container(width: 12, height: 12, decoration: BoxDecoration(shape: BoxShape.circle, color: _comp(d, stages[i].$3)['status'] == 'ok' ? const Color(0xFF2FBF71) : const Color(0xFFB9AFA3))),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(stages[i].$1, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, fontVariations: [FontVariation('wght', 900)])),
                      Text('${_comp(d, stages[i].$3)['detail']}', style: const TextStyle(fontSize: 11, color: Tf.muted)),
                    ])),
                    const SizedBox(width: 8),
                    Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: _chipBg('${_comp(d, stages[i].$3)['status']}'), borderRadius: BorderRadius.circular(10)), child: Text(_chip('${_comp(d, stages[i].$3)['status']}'), style: const TextStyle(fontSize: 11, color: Tf.muted))),
                  ]),
                ),
            ]),
          ),
          const SizedBox(height: 12),
          const Text('حالة كل مرحلة من فحص الخادم الحقيقي: أرشيف FIRMS المحلي، ملف النموذج المدرّب، ومخرجات التوقع.', style: TextStyle(color: Tf.muted, fontSize: 12)),
          const SizedBox(height: 12),
          QuietButton('السجلات', () => openPage(c, const AuditPage())),
        ])],
  );
}
