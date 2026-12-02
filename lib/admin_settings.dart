import 'package:flutter/material.dart';
import 'admin_flow.dart' show adminBar;
import 'api.dart';
import 'design.dart';
import 'roles.dart';
import 'admin_regions.dart';
import 'admin_flow.dart' show ResultScreen;

/// Settings hub: grouped list card with chevrons, as in the admin design.
class SettingsHub extends StatelessWidget {
  final Widget Function() maintenance;
  const SettingsHub({super.key, required this.maintenance});
  @override
  Widget build(BuildContext c) => DataPage(
    title: 'الإعدادات',
    subtitle: 'القسم 3 · الإعدادات والبيانات',
    load: () async => {},
    content: (c, d, reload) => [
      const SizedBox(height: 4),
      Material(
        color: Colors.white,
        elevation: 4,
        shadowColor: const Color(0x26000000),
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          _row(c, 'عتبات التنبيه والخطر', 'حدود التنبيه والمستويات', () => openPage(c, const AlertThresholdsPage())),
          const Divider(height: 1),
          _row(c, 'البيانات الرئيسية', 'الحدود الجغرافية والمناطق', () => openPage(c, const RegionsPage())),
          const Divider(height: 1),
          _row(c, 'تكامل الأقمار', 'معاملات MODIS / VIIRS', () => openPage(c, const SatelliteSettingsPage())),
          const Divider(height: 1),
          _row(c, 'النسخ والصيانة', 'نسخ احتياطي وتنظيف', () => openPage(c, maintenance())),
        ]),
      ),
    ],
  );

  Widget _row(BuildContext c, String title, String sub, VoidCallback onTap) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', 800)])),
            Text(sub, style: const TextStyle(fontSize: 12, color: Tf.muted)),
          ]),
        ),
        const Icon(Icons.chevron_left, color: Tf.muted),
      ]),
    ),
  );
}

/// PDF a63: stored satellite-integration parameters. The connection test is real:
/// no MODIS / VIIRS connector exists in this build, so it reports a failed attempt.
class SatelliteSettingsPage extends StatefulWidget {
  const SatelliteSettingsPage({super.key});
  @override
  State<SatelliteSettingsPage> createState() => _SatelliteSettingsState();
}

class _SatelliteSettingsState extends State<SatelliteSettingsPage> {
  final t = TextEditingController(text: '30'), dd = TextEditingController(text: '7'), mc = TextEditingController(text: '75');
  bool loaded = false, busy = false;
  String? err;
  @override
  void initState() {
    super.initState();
    Api.call('GET', '/admin/settings').then((r) {
      final s = Map<String, dynamic>.from(r['settings'] as Map);
      if (!mounted) return;
      setState(() {
        if (s['satTimeoutSec'] != null) t.text = '${s['satTimeoutSec']}';
        if (s['satDefaultDays'] != null) dd.text = '${s['satDefaultDays']}';
        if (s['satMinConfidence'] != null) mc.text = '${(s['satMinConfidence'] as num).toInt()}';
        loaded = true;
      });
    }).catchError((Object e) {
      if (mounted) setState(() => err = 'تعذر تحميل الإعدادات.');
    });
  }

  Future<void> save() async {
    setState(() { busy = true; err = null; });
    try {
      await Api.call('PUT', '/admin/settings', {
        'satTimeoutSec': int.tryParse(t.text.trim()) ?? -1,
        'satDefaultDays': int.tryParse(dd.text.trim()) ?? -1,
        'satMinConfidence': double.tryParse(mc.text.trim()) ?? -1,
      });
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (rc) => ResultScreen(
        ok: true,
        topFlex: 1,
        title: 'تم حفظ الإعدادات',
        subtitle: 'القيم محفوظة. لا يوجد اتصال فعلي بالأقمار الصناعية.',
        actionLabel: 'العودة للإعدادات',
        onAction: () => Navigator.of(rc).pop(),
      )));
    } on ApiError catch (e) {
      if (mounted) setState(() => err = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> test() async {
    setState(() { busy = true; err = null; });
    try {
      final r = await Api.call('POST', '/admin/satellite/test', {});
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (rc) => ResultScreen(
        ok: r['ok'] == true,
        light: true,
        topFlex: 1,
        title: r['ok'] == true ? 'الاتصال ناجح' : 'تعذر الوصول للمصدر',
        subtitle: '${r['message'] ?? ''}',
        actionLabel: 'إعادة المحاولة',
        onAction: () => Navigator.of(rc).pop(),
        secondaryLabel: 'رجوع',
        onSecondary: () => Navigator.of(rc).pop(),
      )));
    } on ApiError catch (e) {
      if (mounted) setState(() => err = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: adminBar('تكامل الأقمار'),
    body: SafeArea(
      child: !loaded && err == null
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(
                  child: ListView(children: [
                    _input('المهلة', t, 'ث', bold: true),
                    _input('الفترة الافتراضية', dd, 'أيام', bold: true),
                    _input('الثقة الدنيا', mc, '%', bold: true),
                    const Text('هذه قيم محفوظة. لا يوجد موصل MODIS / VIIRS في هذه النسخة، واختبار الاتصال يعرض النتيجة الفعلية.', style: TextStyle(fontSize: 12, color: Tf.muted, height: 1.6)),
                    if (err != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(err!, style: const TextStyle(color: Color(0xFFC2304A), fontWeight: FontWeight.w800))),
                  ]),
                ),
                GradientButton('حفظ', busy ? null : save),
                const SizedBox(height: 10),
                QuietButton('اختبار الاتصال', busy ? null : test, light: true),
              ]),
            ),
    ),
  );
}

Widget _input(String label, TextEditingController c, String suffix, {bool bold = false}) => Padding(
  padding: const EdgeInsets.only(bottom: 14),
  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(label, style: bold ? const TextStyle(fontSize: 14, color: Tf.ink, fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', 800)]) : const TextStyle(fontSize: 12, color: Tf.muted)),
    ),
    DecoratedBox(
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 12, offset: Offset(0, 3))]),
      child: TextField(
        controller: c,
        keyboardType: TextInputType.number,
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.right,
        style: TextStyle(fontSize: bold ? 18 : 16),
        decoration: InputDecoration(prefixText: suffix,prefixStyle: const TextStyle(color: Tf.ink, fontSize: 16), filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none)),
      ),
    ),
  ]),
);

Widget _switchRow(String label, bool v, ValueChanged<bool> on) => Padding(
  padding: const EdgeInsets.only(bottom: 12),
  child: Material(
    color: Colors.white,
    elevation: 3,
    shadowColor: const Color(0x1F000000),
    borderRadius: BorderRadius.circular(16),
    child: SwitchListTile(
      value: v,
      onChanged: on,
      title: Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', 800)])),
      activeThumbColor: Colors.white,
      activeTrackColor: const Color(0xFFC2542A),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  ),
);

/// Shared state for both settings pages: values live here until saved.
class _SettingsDraft {
  final Map<String, dynamic> saved;
  final Map<String, TextEditingController> ctrl = {};
  bool autoAlert, manualApproval;
  _SettingsDraft(this.saved)
    : autoAlert = saved['autoAlert'] != false,
      manualApproval = saved['manualApproval'] == true {
    for (final k in ['riskThreshold', 'alertRadiusKm', 'confidenceLow', 'confidenceMedium', 'confidenceHigh']) {
      ctrl[k] = TextEditingController(text: _fmt(saved[k] ?? (k == 'riskThreshold' ? 82 : 0)));
    }
  }
  static String _fmt(dynamic v) => v is num && v == v.roundToDouble() ? v.toInt().toString() : v.toString();
  bool get dirty =>
      autoAlert != (saved['autoAlert'] != false) ||
      manualApproval != (saved['manualApproval'] == true) ||
      ctrl.entries.any((e) => e.value.text != _fmt(saved[e.key] ?? (e.key == 'riskThreshold' ? 82 : 0)));
  Map<String, dynamic> toBody() => {
    for (final e in ctrl.entries) e.key: double.tryParse(e.value.text.trim()) ?? e.value.text.trim(),
    'autoAlert': autoAlert,
    'manualApproval': manualApproval,
  };
}

Future<bool> _save(BuildContext context, _SettingsDraft d) async {
  final nav = Navigator.of(context);
  try {
    await Api.call('PUT', '/admin/settings', d.toBody());
  } on ApiError catch (e) {
    await nav.push(MaterialPageRoute<void>(builder: (_) => _SaveFailed(e.message)));
    return false;
  }
  await nav.push(MaterialPageRoute<void>(
    builder: (ctx) => ResultScreen(
      ok: true,
      topFlex: 1,
      title: 'تم حفظ الإعدادات',
      subtitle: 'تسري على التنبيهات الجديدة',
      actionLabel: 'العودة للإعدادات',
      onAction: () => Navigator.of(ctx).popUntil((r) => r.isFirst),
    ),
  ));
  return true;
}

class _SaveFailed extends StatelessWidget {
  final String message;
  const _SaveFailed(this.message);
  @override
  Widget build(BuildContext context) => ResultScreen(
    ok: false,
    light: true,
    topFlex: 1,
    title: 'لم يتم الحفظ',
    subtitle: message,
    actionLabel: 'تصحيح القيم',
    onAction: () => Navigator.of(context).pop(),
  );
}

class AlertThresholdsPage extends StatefulWidget {
  const AlertThresholdsPage({super.key});
  @override
  State<AlertThresholdsPage> createState() => _AlertThresholdsState();
}

class _AlertThresholdsState extends State<AlertThresholdsPage> {
  _SettingsDraft? d;
  String? loadError;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    Api.call('GET', '/admin/settings').then((r) {
      if (mounted) setState(() => d = _SettingsDraft(Map<String, dynamic>.from(r['settings'] as Map)));
    }).catchError((Object e) {
      if (mounted) setState(() => loadError = e is ApiError ? e.message : 'تعذر تحميل الإعدادات.');
    });
  }

  Future<bool> askExit() async {
    final r = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('حفظ قبل الخروج؟', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', 800)])),
          const SizedBox(height: 6),
          const Text('لديك تعديلات لم تُحفظ', style: TextStyle(color: Tf.muted)),
          const SizedBox(height: 16),
          GradientButton('حفظ والخروج', () => Navigator.pop(ctx, 'save')),
          const SizedBox(height: 10),
          OutlinedButton(
            style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFC2304A), backgroundColor: const Color(0xFFFCE9EA), side: const BorderSide(color: Color(0xFFF1B9C0)), minimumSize: const Size.fromHeight(52), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
            onPressed: () => Navigator.pop(ctx, 'discard'),
            child: const Text('تجاهل التغييرات', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ]),
      ),
    );
    if (r == 'discard') return true;
    if (r == 'save') {
      if (!mounted) return false;
      setState(() => busy = true);
      final ok = await _save(context, d!);
      if (mounted) setState(() => busy = false);
      return ok;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final draft = d;
    return PopScope(
      canPop: draft == null || !draft.dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await askExit() && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        appBar: adminBar('عتبات التنبيه'),
        body: SafeArea(
          child: draft == null
              ? Center(child: loadError == null ? const CircularProgressIndicator() : Text(loadError!))
              : Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Expanded(
                      child: ListView(children: [
                        _input('حد الخطورة', draft.ctrl['riskThreshold']!, '%'),
                        _input('نصف قطر التنبيه', draft.ctrl['alertRadiusKm']!, 'كم'),
                        _switchRow('تنبيه تلقائي', draft.autoAlert, (v) => setState(() => draft.autoAlert = v)),
                        _switchRow('اعتماد يدوي قبل الإرسال', draft.manualApproval, (v) => setState(() => draft.manualApproval = v)),
                        const Text('هذه قيم محفوظة. لا تعني أن GPS أو أقمار صناعية أو نموذج AI موصول.', style: TextStyle(fontSize: 12, color: Tf.muted, height: 1.6)),
                      ]),
                    ),
                    GradientButton('حفظ', busy ? null : () async {
                      setState(() => busy = true);
                      await _save(context, draft);
                      if (mounted) setState(() => busy = false);
                    }),
                    const SizedBox(height: 10),
                    QuietButton('مستويات الخطر', () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => RiskLevelsPage(draft))), light: true),
                  ]),
                ),
        ),
      ),
    );
  }
}

class RiskLevelsPage extends StatefulWidget {
  final dynamic draft;
  const RiskLevelsPage(this.draft, {super.key});
  @override
  State<RiskLevelsPage> createState() => _RiskLevelsState();
}

class _RiskLevelsState extends State<RiskLevelsPage> {
  bool busy = false;
  @override
  Widget build(BuildContext context) {
    final d = widget.draft as _SettingsDraft;
    return Scaffold(
      appBar: adminBar('مستويات الخطر'),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('عدّل حدود النسب المئوية بين المستويات', style: TextStyle(color: Tf.muted, fontSize: 13)),
            const SizedBox(height: 12),
            Expanded(
              child: ListView(children: [
                _input('منخفض ← متوسط عند', d.ctrl['confidenceLow']!, '%', bold: true),
                _input('متوسط ← مرتفع عند', d.ctrl['confidenceMedium']!, '%', bold: true),
                _input('مرتفع ← حرج عند', d.ctrl['confidenceHigh']!, '%', bold: true),
              ]),
            ),
            GradientButton('حفظ', busy ? null : () async {
              setState(() => busy = true);
              await _save(context, d);
              if (mounted) setState(() => busy = false);
            }),
          ]),
        ),
      ),
    );
  }
}
