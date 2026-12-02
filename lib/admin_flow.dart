import 'dart:convert';
import 'package:flutter/material.dart';
import 'api.dart';
import 'design.dart';
import 'flow.dart' show sectionRole;
import 'roles.dart';

/// Registration requests flow from the admin PDF: list, details, role
/// confirmation or rejection reason, then a dark result screen. Every number
/// and name comes from the live /admin/users API.
class RegistrationRequests extends StatefulWidget {
  const RegistrationRequests({super.key});
  @override
  State<RegistrationRequests> createState() => _RegistrationRequestsState();
}

class _RegistrationRequestsState extends State<RegistrationRequests> {
  String filter = 'pending';
  // Chip order per PDF frames a10/a23-a25 (first chip is rightmost): مقبول، مرفوض، الكل، معلق.
  static const filters = {
    'active': 'مقبول',
    'rejected': 'مرفوض',
    'all': 'الكل',
    'pending': 'معلق',
  };
  // Short role labels on the request cards per PDF frame a10.
  static const cardRoles = {
    'officer': 'ضابط سلطة',
    'firefighter': 'إطفاء',
    'ems': 'الإسعاف',
    'agency': 'ممثل حكومي',
    'citizen': 'مواطن',
  };
  static String relTime(dynamic at) {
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
  @override
  Widget build(BuildContext c) => DataPage(
    title: 'طلبات التسجيل',
    bottomPad: 56,
    load: () => Api.call('GET', '/admin/users'),
    content: (c, d, reload) {
      final users = (d['users'] as List? ?? [])
          .where((u) => u['id'] != Api.user?['id'])
          .where((u) => filter == 'all' || u['status'] == filter)
          .toList();
      // PDF frame a12: with no pending requests the page is a glowing check,
      // a title, a subtitle and a pinned back button, and the chips are gone.
      if (users.isEmpty && filter == 'pending') return [const _RequestsEmpty()];
      return [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final e in filters.entries)
              ChoiceChip(
                label: Text(e.value),
                labelPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                selected: filter == e.key,
                showCheckmark: false,
                labelStyle: TextStyle(
                  color: filter == e.key ? Colors.white : const Color(0xFF1B1612),
                  fontWeight: FontWeight.w800, fontVariations: const [FontVariation('wght', 800)],
                ),
                onSelected: (_) => setState(() => filter = e.key),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (users.isEmpty)
          const Padding(padding: EdgeInsets.only(top: 56), child: Text('لا توجد عناصر تطابق هذا الفلتر', textAlign: TextAlign.center, style: TextStyle(color: Tf.muted, fontSize: 13)))
        else
          for (final u in users)
            EdgeCard(
              shown(u['name']),
              subtitle: '${cardRoles[u['role']] ?? statusName(u['role'])} · ${relTime(u['createdAt'])}',
              chip: u['status'] == 'pending' ? 'جديد' : statusName(u['status']),
              edge: u['status'] == 'pending'
                  ? Tf.orangeB
                  : u['status'] == 'active'
                  ? const Color(0xFF2E9E6B)
                  : const Color(0xFF9A8F84),
              onTap: () async {
                await openPage(c, RequestDetail(Map<String, dynamic>.from(u as Map)));
                await reload();
              },
            ),
      ];
    },
  );
}

/// Empty registration-requests state matching PDF frame a12: a glowing green
/// check, "لا توجد طلبات معلقة", and a pinned رجوع button.
class _RequestsEmpty extends StatelessWidget {
  const _RequestsEmpty();
  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final h = (mq.size.height - mq.padding.top - 64 - 12 - 56).clamp(360.0, double.infinity);
    const a = Color(0xFF2BC28B), b = Color(0xFF199E6F);
    return SizedBox(
      height: h,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: 52),
        Center(
          child: Stack(alignment: Alignment.center, children: [
            Container(width: 192, height: 192, decoration: BoxDecoration(shape: BoxShape.circle, color: a.withValues(alpha: .07))),
            Container(width: 156, height: 156, decoration: BoxDecoration(shape: BoxShape.circle, color: a.withValues(alpha: .18))),
            Container(
              width: 126,
              height: 126,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(colors: [a, b], begin: Alignment.topCenter, end: Alignment.bottomCenter),
                boxShadow: [BoxShadow(color: a.withValues(alpha: .4), blurRadius: 36, spreadRadius: 2)],
              ),
              child: const Icon(Icons.check, color: Colors.white, size: 62),
            ),
          ]),
        ),
        const SizedBox(height: 26),
        const Text('لا توجد طلبات معلقة', textAlign: TextAlign.center, style: TextStyle(color: Tf.ink, fontSize: 28, fontWeight: FontWeight.w900, fontVariations: [FontVariation('wght', 900)])),
        const SizedBox(height: 10),
        const Text('كل الطلبات تمت مراجعتها', textAlign: TextAlign.center, style: TextStyle(color: Tf.muted, fontSize: 14, height: 1.6)),
        const Spacer(),
        GradientButton('رجوع', () => Navigator.of(context).pop()),
      ]),
    );
  }
}

class FlowScaffold extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> body;
  final List<Widget> bottom;
  const FlowScaffold(this.title, this.subtitle, this.body, this.bottom, {super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      toolbarHeight: 84,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, fontVariations: [FontVariation('wght', 900)])),
          if (subtitle != null)
            Text(subtitle!, style: const TextStyle(fontSize: 12, color: Color(0xFF8A8178), fontWeight: FontWeight.w500, fontVariations: [FontVariation('wght', 500)])),
        ],
      ),
    ),
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, c) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: c.maxHeight - 20),
            child: IntrinsicHeight(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ...body,
                  const Spacer(),
                  const SizedBox(height: 16),
                  ...bottom,
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class RequestDetail extends StatelessWidget {
  final Map<String, dynamic> user;
  const RequestDetail(this.user, {super.key});
  @override
  Widget build(BuildContext context) {
    Widget row(String k, dynamic v) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFF0E9DF))),
      ),
      child: Row(
        children: [
          Expanded(child: Text(k, style: const TextStyle(color: Tf.muted, fontSize: 12))),
          Flexible(
            child: Text(
              shown(v),
              textDirection: TextDirection.ltr,
              style: const TextStyle(fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', 800)], fontSize: 13),
            ),
          ),
        ],
      ),
    );
    final decided = user['status'] != 'pending';
    return FlowScaffold(
      'تفاصيل الطلب',
      '${shown(user['name'])} · ${statusName(user['role'])}',
      [
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 14, offset: Offset(0, 4))],
          ),
          child: Column(
            children: [
              row('البريد', user['email']),
              row('الهاتف', user['phone']),
              row('الدور المطلوب', statusName(user['role'])),
              if ((user['docNames'] as List? ?? []).isEmpty)
                row('المستند', 'غير متاح · لا توجد مستندات مرفقة')
              else
                for (var i = 0; i < (user['docNames'] as List).length; i++)
                  InkWell(
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AdminDocPage(userId: '${user['id']}', index: i, name: '${(user['docNames'] as List)[i]}'))),
                    child: row('المستند', '${(user['docNames'] as List)[i]}  ·  عرض'),
                  ),
              row('الحالة', statusName(user['status'])),
            ],
          ),
        ),
        if (user['decisionReason'] != null && '${user['decisionReason']}'.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text('سبب القرار: ${user['decisionReason']}', style: const TextStyle(color: Tf.muted, fontSize: 12)),
          ),
      ],
      [
        if (!decided) ...[
          GradientButton('الموافقة وتعيين الدور', () => openPage(context, RoleConfirm(user))),
          const SizedBox(height: 10),
          QuietButton('رفض الطلب', () => openPage(context, RejectReason(user)), light: true),
        ] else
          const Text(
            'تم اتخاذ قرار في هذا الطلب. يمكن تغيير الحالة من شاشة الحسابات.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Tf.muted, fontSize: 12),
          ),
      ],
    );
  }
}

Widget _chip(String label, bool on, VoidCallback tap) => ChoiceChip(
  label: Text(label),
  selected: on,
  showCheckmark: false,
  labelStyle: TextStyle(color: on ? Colors.white : const Color(0xFF1B1612), fontWeight: FontWeight.w800, fontVariations: const [FontVariation('wght', 800)]),
  onSelected: (_) => tap(),
);

class RoleConfirm extends StatefulWidget {
  final Map<String, dynamic> user;
  const RoleConfirm(this.user, {super.key});
  @override
  State<RoleConfirm> createState() => _RoleConfirmState();
}

class _RoleConfirmState extends State<RoleConfirm> {
  late String role = widget.user['role'] as String;
  bool busy = false;
  Future<void> go() async {
    setState(() => busy = true);
    try {
      final id = widget.user['id'];
      if (role != widget.user['role']) {
        await Api.call('PUT', '/admin/users/$id/role', {'role': role});
      }
      await Api.call('POST', '/admin/users/$id/decision', {'decision': 'approve', 'reason': ''});
      if (!mounted) return;
      final nav = Navigator.of(context);
      nav.popUntil((r) => r.isFirst);
      await nav.push(MaterialPageRoute<void>(builder: (rc) => ResultScreen(
          ok: true,
          glow: true,
          title: 'تمت الموافقة',
          subtitle: 'تم تفعيل الحساب وإرسال إشعار للمستخدم',
          actionLabel: 'العودة للطلبات',
          onAction: () { Navigator.of(rc).pop(); nav.push(MaterialPageRoute<void>(builder: (_) => const RegistrationRequests())); },
        )));
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) => FlowScaffold(
    'تعيين الدور',
    'الصلاحيات الافتراضية للدور ستُطبّق',
    [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final e in const {'officer': 'ضابط سلطة', 'firefighters': 'فريق إطفاء', 'ems': 'الإسعاف', 'agency': 'ممثل حكومي'}.entries)
            _chip(e.value, role == sectionRole[e.key], () => setState(() => role = sectionRole[e.key]!)),
        ],
      ),
    ],
    [
      GradientButton('تأكيد الموافقة', busy ? null : go),
      const SizedBox(height: 10),
      QuietButton('رجوع', () => Navigator.pop(context), light: true),
    ],
  );
}

class RejectReason extends StatefulWidget {
  final Map<String, dynamic> user;
  const RejectReason(this.user, {super.key});
  @override
  State<RejectReason> createState() => _RejectReasonState();
}

class _RejectReasonState extends State<RejectReason> {
  static const reasons = ['بيانات ناقصة', 'مستند غير صالح', 'جهة غير معتمدة', 'سبب آخر'];
  String reason = reasons.first;
  bool busy = false;
  Future<void> go() async {
    setState(() => busy = true);
    try {
      await Api.call('POST', '/admin/users/${widget.user['id']}/decision', {'decision': 'reject', 'reason': reason});
      if (!mounted) return;
      final nav = Navigator.of(context);
      nav.popUntil((r) => r.isFirst);
      await nav.push(MaterialPageRoute<void>(builder: (rc) => ResultScreen(
          ok: false,
          light: true,
          glow: true,
          title: 'تم رفض الطلب',
          subtitle: 'أُرسل السبب وسُجل في التدقيق',
          actionLabel: 'العودة للطلبات',
          onAction: () { Navigator.of(rc).pop(); nav.push(MaterialPageRoute<void>(builder: (_) => const RegistrationRequests())); },
        )));
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) => FlowScaffold(
    'سبب الرفض',
    'يُرسل السبب للمتقدم',
    [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [for (final r in reasons) _chip(r, reason == r, () => setState(() => reason = r))],
      ),
    ],
    [
      GradientButton('تأكيد الرفض', busy ? null : go),
      const SizedBox(height: 10),
      QuietButton('رجوع', () => Navigator.pop(context), light: true),
    ],
  );
}

/// Dark result screen (green check or red cross) used after a decision.
class ResultScreen extends StatelessWidget {
  final bool ok;
  final String title, subtitle;
  final String? actionLabel, badge, secondaryLabel;
  final VoidCallback? onAction, onSecondary;
  final bool light;
  final List<(String, String)> rows;
  final bool glow;
  final bool warn;
  final int? topFlex;
  const ResultScreen({super.key, this.topFlex, required this.ok, required this.title, required this.subtitle, this.actionLabel, this.onAction, this.badge, this.secondaryLabel, this.onSecondary, this.light = false, this.rows = const [], this.glow = false, this.warn = false});
  @override
  Widget build(BuildContext context) {
    // Measured from the admin/EMS/firefighter PDF result frames (a13, a14, a16, a59).
    final pdf = GradientButton.resultPalette;
    final a = warn ? (pdf ? const Color(0xFFF4B01F) : const Color(0xFFF2B233)) : ok ? (pdf ? const Color(0xFF2BC28B) : const Color(0xFF3DBB8A)) : (pdf ? const Color(0xFFEF5D73) : const Color(0xFFE5566D));
    final b = warn ? (pdf ? const Color(0xFFE18910) : const Color(0xFFE08A12)) : ok ? (pdf ? const Color(0xFF199E6F) : const Color(0xFF1F8A63)) : (pdf ? const Color(0xFFD6354F) : const Color(0xFFC2304A));
    final base = ok ? (pdf ? const Color(0xFF0E1B16) : const Color(0xFF0E2A22)) : (pdf ? const Color(0xFF150F0E) : const Color(0xFF1A0F10));
    final glowTop = ok ? const Color(0xFF1C5D44) : const Color(0xFF761515);
    final circle = pdf ? 126.0 : 104.0;
    final rings = pdf ? const [(192.0, .07), (156.0, .18)] : const [(176.0, .07), (144.0, .13)];
    return Scaffold(
      backgroundColor: light ? Tf.cream : base,
      body: Container(
        decoration: !light && (glow || pdf) ? BoxDecoration(gradient: pdf ? RadialGradient(center: const Alignment(0, -1), radius: .72, colors: [glowTop, base]) : RadialGradient(center: const Alignment(0, -.4), radius: .85, colors: [a.withValues(alpha: .30), base])) : null,
        child: SafeArea(
        child: LayoutBuilder(
          builder: (context, c) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 24),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: c.maxHeight - 44),
              child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (topFlex != null) Spacer(flex: topFlex!) else if (pdf) const Spacer(flex: 3) else const Spacer(flex: 2),
                    Center(
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          for (final r in rings)
                            Container(
                              width: r.$1,
                              height: r.$1,
                              decoration: BoxDecoration(shape: BoxShape.circle, color: a.withValues(alpha: r.$2)),
                            ),
                          Container(
                            width: circle,
                            height: circle,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(colors: [a, b], begin: pdf ? Alignment.topCenter : Alignment.topRight, end: pdf ? Alignment.bottomCenter : Alignment.bottomLeft),
                              boxShadow: [BoxShadow(color: a.withValues(alpha: .4), blurRadius: 36, spreadRadius: 2)],
                            ),
                            child: Icon(warn ? Icons.warning_amber_rounded : ok ? Icons.check : Icons.close, color: Colors.white, size: pdf ? 62 : 52),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 26),
                    Text(title, textAlign: TextAlign.center, style: TextStyle(color: light ? Tf.ink : Colors.white, fontSize: 28, fontWeight: FontWeight.w900, fontVariations: const [FontVariation('wght', 900)])),
                    const SizedBox(height: 10),
                    Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(color: Tf.muted, fontSize: 14, height: 1.6)),
                    if (rows.isNotEmpty) ...[
                      const SizedBox(height: 22),
                      Container(
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: .07), borderRadius: BorderRadius.circular(14)),
                        child: Column(children: [
                          for (var i = 0; i < rows.length; i++)
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              child: Row(textDirection: TextDirection.rtl, children: [
                                Text(rows[i].$1, style: const TextStyle(color: Tf.muted, fontSize: 12)),
                                const Spacer(),
                                Text(rows[i].$2, textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', 800)])),
                              ]),
                            ),
                        ]),
                      ),
                    ],
                    const Spacer(flex: 5),
                    if (badge != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(badge!, textAlign: TextAlign.center, style: const TextStyle(color: Tf.muted, fontSize: 12)),
                      ),
                    GradientButton(actionLabel ?? 'العودة للرئيسية', onAction ?? () => Navigator.of(context).popUntil((r) => r.isFirst)),
                    if (secondaryLabel != null) ...[const SizedBox(height: 10), QuietButton(secondaryLabel!, onSecondary, light: light)],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
     ),
    );
  }
}

/// Admin page title per the PDF: 28px w800 with optional muted subtitle.
PreferredSizeWidget adminBar(String title, [String? sub]) => AppBar(
      toolbarHeight: 84,
      title: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(title, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, fontVariations: [FontVariation('wght', 900)])),
        if (sub != null) Text(sub, style: const TextStyle(fontSize: 12, color: Color(0xFF8A8178), fontWeight: FontWeight.w500, fontVariations: [FontVariation('wght', 500)])),
      ]),
    );


/// PDF a26: the document attached to a registration request, loaded from the server.
class AdminDocPage extends StatelessWidget {
  final String userId, name;
  final int index;
  const AdminDocPage({super.key, required this.userId, required this.index, required this.name});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: adminBar('مستند الطلب'),
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: FutureBuilder<Map<String, dynamic>>(
              future: Api.call('GET', '/admin/users/$userId/docs/$index'),
              builder: (c, s) {
                if (s.hasError) return Center(child: Text('${s.error}', textAlign: TextAlign.center, style: const TextStyle(color: Tf.muted)));
                if (!s.hasData) return const Center(child: CircularProgressIndicator());
                return Column(children: [
                  Text(name, textDirection: TextDirection.ltr, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                  const SizedBox(height: 10),
                  Expanded(child: InteractiveViewer(child: Image.memory(base64Decode('${s.data!['data']}'), fit: BoxFit.contain))),
                ]);
              },
            ),
          ),
          GradientButton('رجوع', () => Navigator.of(context).pop()),
        ]),
      ),
    ),
  );
}
