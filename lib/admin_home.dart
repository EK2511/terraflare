import 'package:flutter/material.dart';
import 'api.dart';
import 'design.dart';
import 'agency.dart';
import 'admin_flow.dart';
import 'roles.dart';
import 'admin_notifications.dart';
import 'admin_accounts.dart' show roleLabel;

const _aw = [FontVariation('wght', 800)];

/// Admin home, laid out like the Figma frame: greeting, system map card,
/// 2x2 summary grid, then items that need attention. All numbers are live.
class AdminHomeTab extends StatelessWidget {
  final VoidCallback onAccount;
  final VoidCallback goAccounts, goSystem, goSettings, goLogs;
  const AdminHomeTab({super.key, required this.onAccount, required this.goAccounts, required this.goSystem, required this.goSettings, required this.goLogs});

  Widget _cell(String big, String label, VoidCallback on, {Color color = const Color(0xFFE5602A)}) => Expanded(
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        elevation: 3,
        shadowColor: const Color(0x22000000),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: on,
          child: Semantics(
            button: true,
            label: '$big $label',
            excludeSemantics: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Column(children: [
                Text(big, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, fontVariations: _aw, color: color)),
                const SizedBox(height: 2),
                Text(label, style: const TextStyle(fontSize: 11.5, color: Tf.muted)),
              ]),
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final u = Api.user ?? {};
    final name = '${u['name'] ?? ''}'.trim();
    final ini = name.isEmpty ? 'م' : name.split(RegExp(r'\s+')).take(2).map((e) => e[0]).join('.');
    return AgencyScreen(
      title: '',
      root: true,
      failTitle: 'تعذّر تحميل لوحة النظام',
      load: () async {
        final h = await Api.call('GET', '/admin/health');
        final us = await Api.call('GET', '/admin/users?status=pending');
        // Live NASA FIRMS thermal detections (24h) inside the Greater Cairo view.
        // The map stays centered on Cairo (the design's frame); with no detections
        // in view it falls back to the plain system-state map.
        const cLat = 30.0444, cLon = 31.2357;
        List<MapBlob> blobs = const [];
        try {
          final f = await Api.call('GET', '/firms/egypt?window=24h');
          final pts = ((f['points'] as List?) ?? []).cast<Map<String, dynamic>>()
              .where((p) => ((p['lat'] as num?) ?? 0).abs() > 0 && ((p['lat'] as num) - cLat).abs() <= 0.9 && ((p['lon'] as num) - cLon).abs() <= 0.9)
              .toList();
          pts.sort((a, b) => ((b['frp'] as num?) ?? 0).compareTo((a['frp'] as num?) ?? 0));
          blobs = [for (final p in pts.take(3)) MapBlob((p['lat'] as num).toDouble(), (p['lon'] as num).toDouble(), const Color(0xFFF0763F), '')];
        } catch (_) {}
        return {...h, 'pendingUsers': (us['users'] as List? ?? []), 'firmsBlobs': blobs};
      },
      lead: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(DateTime.now().hour < 12 ? 'صباح الخير' : DateTime.now().hour < 18 ? 'نهارك سعيد' : 'مساء الخير', style: const TextStyle(color: Tf.muted, fontSize: 12.5)),
          Text('القاهرة، مصر', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, fontVariations: _aw, color: Tf.ink)),
        ])),
        const SizedBox(width: 12),
        GestureDetector(
          onTap: () => openPage(context, const AdminNotifications()),
          child: Semantics(
            button: true,
            label: 'الإشعارات',
            excludeSemantics: true,
            child: Stack(clipBehavior: Clip.none, children: [
              const CircleAvatar(radius: 22, backgroundColor: Colors.white, child: Icon(Icons.notifications_none, color: Color(0xFF1B1612))),
              PositionedDirectional(
                top: 2,
                end: 2,
                child: FutureBuilder<Map>(
                  future: Api.call('GET', '/admin/users?status=pending'),
                  builder: (_, snap) => ((snap.data?['users'] as List?)?.isNotEmpty ?? false)
                      ? Container(width: 10, height: 10, decoration: BoxDecoration(color: const Color(0xFFD64560), shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 1.5)))
                      : const SizedBox.shrink(),
                ),
              ),
            ]),
          ),
        ),
        const SizedBox(width: 10),
        CircleAvatar(radius: 22, backgroundColor: const Color(0xFF2E5B4A), child: Text(ini, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13))),
      ]),
      content: (c, d, r) {
        final pend = (d['pendingUsers'] as List).cast<Map>();
        final comps = (d['components'] as List? ?? []).cast<Map>();
        final core = comps.where((x) => x['key'] == 'core' || x['key'] == 'db').toList();
        final bad = core.any((x) => x['status'] == 'error');
        final warn = core.any((x) => x['status'] == 'slow' || x['status'] == 'warning');
        final health = bad ? 'خطأ' : warn ? 'تحذير' : 'سليم';
        final healthColor = bad ? const Color(0xFFC2304A) : warn ? const Color(0xFFE08A12) : const Color(0xFF1F8A63);
        return [
          const SizedBox(height: 4),
          IncidentMapCard(
            label: ((d['firmsBlobs'] as List?)?.isNotEmpty ?? false) ? 'رصد حراري FIRMS · 24 ساعة' : 'حالة النظام · الآن',
            blobs: ((d['firmsBlobs'] as List?) ?? const []).cast<MapBlob>(),
            zoom: ((d['firmsBlobs'] as List?)?.isNotEmpty ?? false) ? 9 : 15,
          ),
          const SizedBox(height: 8),
          Row(textDirection: TextDirection.rtl, children: [
            _cell('${pend.length} طلبات', 'الحسابات', goAccounts),
            _cell(health, 'صحة النظام', goSystem, color: healthColor),
          ]),
          Row(textDirection: TextDirection.rtl, children: [
            _cell('3 مجالات', 'الإعدادات والبيانات', goSettings),
            _cell('${d['auditCount'] ?? 0} أحداث', 'التدقيق والتقارير', goLogs),
          ]),
          const SizedBox(height: 6),
          // Alerts feed (design a07): critical service alerts first (chip عاجل),
          // then pending registration requests (chip جديد). All rows are live:
          // components the backend reports as unavailable/error and real pending users.
          for (final x in comps.where((x) => x['status'] == 'unavailable' || x['status'] == 'error'))
            EdgeCard('${x['name']} غير متاح', subtitle: '${x['detail'] ?? 'غير موصول'}', chip: 'عاجل', chipColor: const Color(0xFFFCE0E4), edge: const Color(0xFFD64560), onTap: goSystem),
          for (final p in pend.take(3))
            EdgeCard('طلب تسجيل جديد', subtitle: '${p['name'] ?? ''} · ${roleLabel(p['role'])}', chip: 'جديد', edge: const Color(0xFFD64560), onTap: () => openPage(c, const RegistrationRequests())),
        ];
      },
    );
  }
}
