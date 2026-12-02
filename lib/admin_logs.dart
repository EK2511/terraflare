import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'api.dart';
import 'admin_flow.dart' show adminBar;
import 'design.dart';
import 'roles.dart';

const _names = {
  'login': 'تسجيل دخول', 'register': 'طلب تسجيل', 'user.approve': 'قبول حساب', 'user.reject': 'رفض حساب', 'user.suspend': 'إيقاف حساب', 'user.activate': 'تفعيل حساب', 'user.close': 'إغلاق حساب', 'user.role': 'تغيير دور حساب',
  'settings.update': 'تحديث الإعدادات', 'backup.create': 'نسخة احتياطية', 'alert.create': 'إنشاء تنبيه', 'incident.create': 'بلاغ جديد', 'dispatch.create': 'توجيه وحدات', 'resource.fulfill': 'توفير موارد', 'agency.coordinate': 'تنسيق جهة', 'system.error': 'خطأ في الخادم',
};
String _name(dynamic a) => _names['$a'] ?? shown(a);
String _level(Map a) => '${a['level'] ?? 'info'}';
String _levelName(String l) => switch (l) { 'error' => 'خطأ', 'warning' => 'تحذير', _ => 'معلومة' };
Color _levelEdge(String l) => switch (l) { 'error' => const Color(0xFFE5486A), 'warning' => const Color(0xFFF5A524), _ => const Color(0xFF2FBF71) };
Color _levelBg(String l) => switch (l) { 'error' => const Color(0xFFFCE0E4), 'warning' => const Color(0xFFFDEBC8), _ => const Color(0xFFDDF5E8) };
String _time(dynamic v) {
  final d = DateTime.tryParse('$v')?.toLocal();
  return d == null ? '' : '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

/// System logs: level filters, real server audit entries, export to clipboard as CSV.
class AuditPage extends StatefulWidget {
  const AuditPage({super.key});
  @override
  State<AuditPage> createState() => _AuditPageState();
}

class _AuditPageState extends State<AuditPage> {
  String filter = 'all';
  String query = '';
  bool searching = false;

  Widget _chip(String key, String label) => ChoiceChip(
    label: Text(label),
    labelPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    selected: filter == key,
    showCheckmark: false,
    selectedColor: const Color(0xFFC2542A),
    backgroundColor: Colors.white,
    side: BorderSide.none,
    labelStyle: TextStyle(color: filter == key ? Colors.white : const Color(0xFF1B1612), fontWeight: FontWeight.w800, fontVariations: const [FontVariation('wght', 800)]),
    onSelected: (_) => setState(() => filter = key),
  );

  Future<void> _export(List items) async {
    final b = StringBuffer('time,level,action,actor,detail\n');
    String q(dynamic v) => '"${'$v'.replaceAll('"', '""')}"';
    for (final a in items.cast<Map>()) {
      b.writeln([q(a['at']), q(_level(a)), q(a['action']), q(a['actor']), q(a['detail'])].join(','));
    }
    await Clipboard.setData(ClipboardData(text: b.toString()));
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم نسخ ${items.length} سجل بصيغة CSV')));
  }

  @override
  Widget build(BuildContext c) => DataPage(
    title: 'السجلات',
    bottomPad: 16,
    pinned: (d) {
      final all = (d['audit'] as List? ?? []).cast<Map>();
      final items = all.where((a) => (filter == 'all' || _level(a) == filter) && '${a['action']} ${a['detail']} ${a['actor']}'.toLowerCase().contains(query.toLowerCase())).toList();
      return GradientButton('تصدير السجلات', items.isEmpty ? null : () => _export(items));
    },
    load: () => Api.call('GET', '/admin/audit'),
    content: (c, d, reload) {
      final all = (d['audit'] as List? ?? []).cast<Map>();
      final items = all.where((a) => (filter == 'all' || _level(a) == filter) && '${a['action']} ${a['detail']} ${a['actor']}'.toLowerCase().contains(query.toLowerCase())).toList();
      return [
        Wrap(spacing: 8, runSpacing: 8, children: [_chip('error', 'خطأ'), _chip('warning', 'تحذير'), _chip('info', 'معلومة'), _chip('all', 'الكل')]),
        const SizedBox(height: 10),
        if (items.isEmpty)
          emptyState('لا توجد سجلات مطابقة.')
        else
          for (final a in items)
            EdgeCard(
              _name(a['action']),
              subtitle: _time(a['at']),
              edge: _levelEdge(_level(a)),
              chip: _levelName(_level(a)),
              chipColor: _levelBg(_level(a)),
              onTap: () => openPage(c, LogDetailPage(a)),
            ),
      ];
    },
  );
}

class LogDetailPage extends StatelessWidget {
  final Map a;
  const LogDetailPage(this.a, {super.key});
  Widget _row(String k, Widget v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
    child: Row(children: [Text(k, style: const TextStyle(color: Tf.muted, fontSize: 13)), const SizedBox(width: 12), Expanded(child: Align(alignment: AlignmentDirectional.centerEnd, child: v))]),
  );
  @override
  Widget build(BuildContext c) {
    final l = _level(a);
    TextStyle bold = const TextStyle(fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', 800)]);
    return Scaffold(
      appBar: adminBar(_name(a['action']), '${_levelName(l)} · ${_time(a['at'])}'),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Material(
              color: Colors.white,
              elevation: 2,
              shadowColor: const Color(0x1F000000),
              borderRadius: BorderRadius.circular(18),
              child: Column(children: [
                _row('الفاعل', Text(shown(a['actor']), style: bold)),
                const Divider(height: 1),
                _row('الوقت', Text(stamp(a['at']), style: bold)),
                const Divider(height: 1),
                _row('المستوى', Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3), decoration: BoxDecoration(color: _levelBg(l), borderRadius: BorderRadius.circular(12)), child: Text(_levelName(l), style: bold.copyWith(fontSize: 11)))),
                const Divider(height: 1),
                _row('التفاصيل', Text(shown(a['detail']), style: bold, textAlign: TextAlign.end)),
              ]),
            ),
            const Spacer(),
            GradientButton('رجوع', () => Navigator.of(c).pop()),
          ]),
        ),
      ),
    );
  }
}
