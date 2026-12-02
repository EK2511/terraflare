import 'package:flutter/material.dart';
import 'api.dart';
import 'design.dart';
import 'admin_flow.dart' show ResultScreen;

String sizeText(num b) {
  if (b >= 1048576) return '${(b / 1048576).toStringAsFixed(1)}MB';
  if (b >= 1024) return '${(b / 1024).toStringAsFixed(1)}KB';
  return '${b.round()}B';
}

String _clock(dynamic v) {
  final d = DateTime.tryParse('$v')?.toLocal();
  if (d == null) return 'غير متاح';
  String t(int n) => n.toString().padLeft(2, '0');
  final now = DateTime.now();
  final same = d.year == now.year && d.month == now.month && d.day == now.day;
  return same ? '${t(d.hour)}:${t(d.minute)}' : '${d.day}/${d.month} ${t(d.hour)}:${t(d.minute)}';
}

TextStyle _h(double s, [int w = 800]) => TextStyle(fontSize: s, fontWeight: FontWeight.values[(w ~/ 100) - 1], fontVariations: [FontVariation('wght', w.toDouble())]);

/// Backup & maintenance, built from the admin PDF (النسخ والصيانة).
class MaintenancePage extends StatefulWidget {
  const MaintenancePage({super.key});
  @override
  State<MaintenancePage> createState() => _MaintenanceState();
}

class _MaintenanceState extends State<MaintenancePage> {
  Map<String, dynamic>? d;
  String? err;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final r = await Api.call('GET', '/admin/maintenance');
      if (mounted) setState(() { d = r; err = null; });
    } catch (e) {
      if (mounted) setState(() => err = '$e');
    }
  }

  Future<void> _result(Widget Function(BuildContext) b) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: b));
    if (mounted) load();
  }

  Future<void> backup() async {
    setState(() => busy = true);
    try {
      final r = await Api.call('POST', '/admin/backups');
      if (!mounted) return;
      setState(() => busy = false);
      await _result((rc) => ResultScreen(
            ok: true, glow: true,
            title: 'اكتمل النسخ الاحتياطي',
            subtitle: '${sizeText((r['size'] as num?) ?? 0)} · ${(r['ms'] ?? 0)}ms',
            actionLabel: 'العودة للصيانة',
            onAction: () => Navigator.of(rc).pop(),
          ));
    } catch (e) {
      if (!mounted) return;
      setState(() => busy = false);
      await _result((rc) => ResultScreen(
            ok: false, light: true, glow: true,
            title: 'تعذّر إنشاء النسخة',
            subtitle: '$e',
            actionLabel: 'إعادة المحاولة',
            onAction: () { Navigator.of(rc).pop(); backup(); },
            secondaryLabel: 'رجوع',
            onSecondary: () => Navigator.of(rc).pop(),
          ));
    }
  }

  Future<bool> _sheet(String title, String sub, String ok, String cancel, {bool danger = true}) async {
    final r = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (c) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(child: Container(width: 44, height: 5, decoration: BoxDecoration(color: const Color(0xFFE0D8CE), borderRadius: BorderRadius.circular(3)))),
          const SizedBox(height: 16),
          Text(title, style: _h(22)),
          const SizedBox(height: 8),
          Text(sub, style: const TextStyle(color: Tf.muted, fontSize: 13)),
          const SizedBox(height: 16),
          if (danger) ...[
            GradientButton(cancel, () => Navigator.pop(c, false)),
            const SizedBox(height: 10),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFC2304A),
                backgroundColor: const Color(0xFFFCE9EA),
                side: const BorderSide(color: Color(0xFFF1B9C0)),
                minimumSize: const Size.fromHeight(56),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              ),
              onPressed: () => Navigator.pop(c, true),
              child: Text(ok, style: _h(16)),
            ),
          ] else ...[
            GradientButton(ok, () => Navigator.pop(c, true)),
            const SizedBox(height: 10),
            QuietButton(cancel, () => Navigator.pop(c, false), light: true),
          ],
        ]),
      ),
    );
    return r == true;
  }

  Future<void> cleanup() async {
    final n = (d?['oldAudit'] as num?)?.toInt() ?? 0;
    if (!await _sheet('حذف سجلات أقدم من 90 يومًا؟', n == 0 ? 'لا توجد سجلات أقدم من 90 يومًا حاليًا' : '$n سجل سيُحذف نهائيًا', 'تأكيد التنظيف', 'إلغاء')) return;
    try {
      final r = await Api.call('POST', '/admin/audit/cleanup', {'days': 90});
      if (!mounted) return;
      final removed = (r['removed'] as num?)?.toInt() ?? 0;
      await _result((rc) => ResultScreen(
            ok: true, glow: true,
            title: removed == 0 ? 'لا توجد سجلات للتنظيف' : 'تم تحرير ${sizeText((r['freed'] as num?) ?? 0)}',
            subtitle: removed == 0 ? 'لم يُحذف شيء' : 'حُذف $removed سجل · سُجل في التدقيق',
            actionLabel: 'العودة للصيانة',
            onAction: () => Navigator.of(rc).pop(),
          ));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> restore() async {
    final last = d?['last'] as Map?;
    if (last == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('لا توجد نسخة للاستعادة')));
      return;
    }
    if (!await _sheet('استعادة نسخة ${_clock(last['at'])}؟', 'ستُستبدل البيانات الحالية بمحتوى هذه النسخة', 'استعادة', 'إلغاء', danger: false)) return;
    try {
      await Api.call('POST', '/admin/backups/restore', {'name': last['name']});
      if (!mounted) return;
      await _result((rc) => ResultScreen(
            ok: true, glow: true,
            title: 'تمت الاستعادة',
            subtitle: 'سُجلت العملية في التدقيق',
            actionLabel: 'العودة للصيانة',
            onAction: () => Navigator.of(rc).pop(),
          ));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> toggleAuto(bool v) async {
    try {
      await Api.call('PUT', '/admin/settings', {'autoBackup': v});
      await load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Widget _stat(String v, String l) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 18),
          decoration: BoxDecoration(color: const Color(0xFFEFE8DD), borderRadius: BorderRadius.circular(18)),
          child: Column(children: [
            FittedBox(fit: BoxFit.scaleDown, child: Text(v, textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Color(0xFFC2542A), fontVariations: [FontVariation('wght', 900)]))),
            const SizedBox(height: 4),
            Text(l, style: const TextStyle(fontSize: 12, color: Tf.muted)),
          ]),
        ),
      );

  Widget _row(String t, String s, VoidCallback tap) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 10, offset: Offset(0, 3))]),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: tap,
          child: Row(children: [
            Container(width: 4, height: 64, color: const Color(0xFFE5486A)),
            Flexible(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(t, style: _h(15)),
                  Text(s, style: const TextStyle(fontSize: 12, color: Tf.muted), maxLines: 2, overflow: TextOverflow.ellipsis),
                ]),
              ),
            ),
            const Spacer(),
            const Icon(Icons.chevron_left, color: Tf.muted),
            const SizedBox(width: 8),
          ]),
        ),
      );

  @override
  Widget build(BuildContext c) {
    final last = d?['last'] as Map?;
    final n = (d?['oldAudit'] as num?)?.toInt() ?? 0;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 84,
        title: Text('النسخ والصيانة', style: _h(28)),
      ),
      body: SafeArea(
        child: err != null && d == null
            ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(err!, textAlign: TextAlign.center)))
            : d == null
                ? const Center(child: CircularProgressIndicator())
                : Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Row(children: [
                        _stat(last == null ? 'غير متاح' : _clock(last['at']), 'آخر نسخة'),
                        const SizedBox(width: 12),
                        _stat(sizeText((d!['totalSize'] as num?) ?? 0), 'حجم النسخ'),
                      ]),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 10, offset: Offset(0, 3))]),
                        child: Row(children: [
                          Flexible(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('النسخ التلقائي', style: _h(15)),
                            const Text('نسخة كل 24 ساعة', style: TextStyle(fontSize: 12, color: Tf.muted)),
                          ])),
                          const Spacer(),
                          Switch(value: d!['autoBackup'] == true, activeThumbColor: Colors.white, activeTrackColor: const Color(0xFFC2542A), onChanged: toggleAuto),
                        ]),
                      ),
                      const SizedBox(height: 10),
                      _row('تنظيف السجلات', 'أقدم من 90 يوم · $n سجل', cleanup),
                      _row('استعادة نسخة', last == null ? 'لا توجد نسخ' : 'آخر نسخة ${_clock(last['at'])}', restore),
                      const Spacer(),
                      GradientButton('نسخ احتياطي الآن', busy ? null : backup),
                    ]),
                  ),
      ),
    );
  }
}
