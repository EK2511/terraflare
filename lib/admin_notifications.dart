import 'package:flutter/material.dart';
import 'api.dart';
import 'design.dart';
import 'roles.dart';

String _ago(dynamic v) {
  final d = DateTime.tryParse('$v');
  if (d == null) return '';
  final m = DateTime.now().difference(d).inMinutes;
  if (m < 1) return 'الآن';
  if (m < 60) return 'منذ $m د';
  if (m < 1440) return 'منذ ${m ~/ 60} س';
  return 'منذ ${m ~/ 1440} ي';
}

String _kind(Map a) {
  final x = '${a['action']}';
  if (x == 'auto-suspend' || '${a['level']}' == 'error') return 'security';
  if (x.startsWith('user.') || x == 'register') return 'accounts';
  return 'system';
}

const _title = {
  'auto-suspend': 'إيقاف تلقائي لحساب', 'backup.create': 'نسخة احتياطية ناجحة', 'backup.restore': 'تمت استعادة نسخة', 'audit.cleanup': 'تنظيف السجلات',
  'settings.update': 'تغيير الإعدادات', 'user.role': 'تغيير دور حساب', 'user.suspend': 'إيقاف حساب', 'user.approve': 'قبول حساب', 'user.reject': 'رفض حساب',
};

/// Notifications (a06). Items come from real pending registrations and the audit log.
class AdminNotifications extends StatefulWidget {
  const AdminNotifications({super.key});
  @override
  State<AdminNotifications> createState() => _AdminNotificationsState();
}

class _AdminNotificationsState extends State<AdminNotifications> {
  String f = 'all';
  Widget _chip(String k, String t) => ChoiceChip(
        label: Text(t),
        labelPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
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
        title: 'الإشعارات',
        load: () async {
          final a = await Api.call('GET', '/admin/audit');
          final u = await Api.call('GET', '/admin/users?status=pending');
          return {'audit': a['audit'], 'pending': u['users']};
        },
        content: (c, d, reload) {
          final items = <Map<String, dynamic>>[
            for (final u in ((d['pending'] as List?) ?? []).cast<Map>())
              {'k': 'accounts', 't': 'طلب تسجيل جديد', 's': '${u['name'] ?? u['email'] ?? ''}', 'at': u['createdAt'], 'chip': 'جديد', 'edge': const Color(0xFFE5602A), 'bg': const Color(0xFFFDE5D6)},
            for (final a in ((d['audit'] as List?) ?? []).cast<Map>().where((a) => '${a['action']}' != 'login' && '${a['action']}' != 'register').take(30))
              {
                'k': _kind(a),
                't': _title['${a['action']}'] ?? shown(a['action']),
                's': '${a['detail'] ?? ''}',
                'at': a['at'],
                'chip': _kind(a) == 'security' ? 'أمني' : null,
                'edge': _kind(a) == 'security' ? const Color(0xFFE5486A) : const Color(0xFF2FBF71),
                'bg': const Color(0xFFFCE0E4),
              },
          ].where((e) => f == 'all' || e['k'] == f).toList();
          return [
            Wrap(spacing: 8, runSpacing: 8, children: [_chip('security', 'أمني'), _chip('system', 'النظام'), _chip('accounts', 'الحسابات'), _chip('all', 'الكل')]),
            const SizedBox(height: 10),
            if (items.isEmpty)
              const Padding(padding: EdgeInsets.only(top: 56), child: Text('لا توجد عناصر تطابق هذا الفلتر', textAlign: TextAlign.center, style: TextStyle(color: Tf.muted, fontSize: 13)))
            else
              for (final e in items)
                EdgeCard(
                  e['t'] as String,
                  subtitle: _ago(e['at']),
                  edge: e['edge'] as Color,
                  chip: e['chip'] as String?,
                  chipColor: e['bg'] as Color,
                ),
          ];
        },
      );
}
