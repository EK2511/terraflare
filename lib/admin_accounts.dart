import 'package:flutter/material.dart';
import 'admin_flow.dart' show adminBar;
import 'api.dart';
import 'design.dart';
import 'roles.dart';
import 'admin_flow.dart' show ResultScreen;

const _roleNames = {
  'citizen': 'مواطن',
  'officer': 'ضابط سلطة',
  'firefighter': 'فريق إطفاء',
  'ems': 'الإسعاف',
  'agency': 'ممثل حكومي',
  'admin': 'مدير النظام',
};

String roleLabel(dynamic r) => _roleNames[r] ?? statusName(r);

const _rolePerms = {
  'citizen': 'الإبلاغ ومتابعة البلاغات',
  'officer': 'مراجعة وتأكيد وإرسال',
  'firefighter': 'استلام المهام وتحديث الحالة',
  'ems': 'استلام المهام وتحديث الحالة',
  'agency': 'متابعة الحوادث وطلب الموارد',
  'admin': 'إدارة النظام',
};

Color statusEdge(dynamic s) => s == 'active'
    ? const Color(0xFF2E9E6B)
    : s == 'pending'
    ? Tf.orangeB
    : s == 'suspended'
    ? const Color(0xFFE5566D)
    : const Color(0xFF9A8F84);

Widget _chip(String text, Color bg, Color fg) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
  decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
  child: Text(text, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w800, fontVariations: const [FontVariation('wght', 800)])),
);

Widget statusChip(dynamic s) => s == 'active'
    ? _chip('نشط', const Color(0xFFDDF5E8), const Color(0xFF1F8A63))
    : s == 'suspended'
    ? _chip('موقوف', const Color(0xFFFCE0E4), const Color(0xFFC2304A))
    : _chip(statusName(s), const Color(0xFFEFE8DF), const Color(0xFF6B5F55));

/// Account details page: last login, role, status, suspend/activate and close.
class AccountDetailPage extends StatefulWidget {
  final Map<String, dynamic> user;
  const AccountDetailPage(this.user, {super.key});
  @override
  State<AccountDetailPage> createState() => _AccountDetailState();
}

class _AccountDetailState extends State<AccountDetailPage> {
  late Map<String, dynamic> u = widget.user;
  String? error;
  bool busy = false;
  bool get self => u['id'] == Api.user?['id'];

  Future<bool> decide(String decision, {String reason = ''}) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final r = await Api.call('POST', '/admin/users/${u['id']}/decision', {'decision': decision, if (reason.isNotEmpty) 'reason': reason});
      if (mounted) setState(() => u = Map<String, dynamic>.from(r['user'] as Map));
      return true;
    } on ApiError catch (e) {
      if (mounted) setState(() => error = e.message);
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// Bottom sheet with a text field. Returns the typed text, or null on cancel.
  Future<String?> _sheet({required String title, required String body, required String label, required String hint, required String confirm, String? mustMatch}) =>
      showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        builder: (sc) => _ConfirmSheet(title: title, body: body, label: label, hint: hint, confirm: confirm, mustMatch: mustMatch),
      );

  Future<void> _suspend() async {
    final reason = await _sheet(title: 'إيقاف الحساب؟', body: 'سيفقد المستخدم الوصول فورًا', label: 'السبب', hint: 'اكتب السبب هنا', confirm: 'تأكيد الإيقاف');
    if (reason == null || !mounted) return;
    if (!await decide('suspend', reason: reason) || !mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (rc) => ResultScreen(
      ok: true,
      title: 'تم إيقاف الحساب',
      subtitle: 'أُنهيت جلسات الحساب وسُجّل القرار في سجل التدقيق',
      actionLabel: 'العودة للحسابات',
      onAction: () {
        Navigator.of(rc).pop();
        Navigator.of(context).pop(u);
      },
      secondaryLabel: 'تراجع (إعادة تفعيل)',
      onSecondary: () async {
        if (await decide('activate')) {
          if (rc.mounted) Navigator.of(rc).pop();
        }
      },
    )));
  }

  Future<void> _close() async {
    final local = (u['email'] ?? u['name'] ?? '').toString().split('@').first;
    final typed = await _sheet(title: 'إغلاق الحساب؟', body: 'يُغلق الحساب ويبقى سجله في التدقيق. لا يمكن إعادة فتحه من هذه الشاشة', label: 'اكتب اسم المستخدم للتأكيد', hint: local, confirm: 'تأكيد الإغلاق', mustMatch: local);
    if (typed == null || !mounted) return;
    if (!await decide('close', reason: 'تأكيد بكتابة اسم المستخدم') || !mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (rc) => ResultScreen(
      ok: true,
      title: 'تم إغلاق الحساب',
      subtitle: 'سُجّل القرار في سجل التدقيق',
      actionLabel: 'العودة للحسابات',
      onAction: () {
        Navigator.of(rc).pop();
        Navigator.of(context).pop(u);
      },
    )));
  }

  Future<void> editRole() async {
    final r = await Navigator.of(context).push<Map<String, dynamic>>(MaterialPageRoute(builder: (_) => RoleEditPage(u)));
    if (r != null && mounted) setState(() => u = r);
  }

  Future<void> editPerms() async {
    final r = await Navigator.of(context).push<Map<String, dynamic>>(MaterialPageRoute(builder: (_) => PermissionsPage(u)));
    if (r != null && mounted) setState(() => u = r);
  }

  Widget row(String label, Widget value, {VoidCallback? onEdit}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
    child: Row(children: [
      Text(label, style: const TextStyle(color: Tf.muted, fontSize: 13)),
      const SizedBox(width: 12),
      Expanded(child: Align(alignment: AlignmentDirectional.centerEnd, child: value)),
      if (onEdit != null) ...[
        const SizedBox(width: 8),
        InkWell(onTap: onEdit, child: _chip('تعديل', const Color(0xFFFBE4D6), const Color(0xFFC2542A))),
      ],
    ]),
  );

  @override
  Widget build(BuildContext context) {
    final last = stamp(u['lastLoginAt']);
    return Scaffold(
      appBar: adminBar(shown(u['name']), _roleNames[u['role']]),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, c) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: c.maxHeight - 20),
              child: IntrinsicHeight(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(_roleNames[u['role']] ?? statusName(u['role']), style: const TextStyle(color: Tf.muted)),
                  const SizedBox(height: 12),
                  Material(
                    color: Colors.white,
                    elevation: 2,
                    shadowColor: const Color(0x1F000000),
                    borderRadius: BorderRadius.circular(18),
                    child: Column(children: [
                      row('آخر دخول', Text(last.isEmpty ? 'لم يسجّل دخول' : last, style: const TextStyle(fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', 800)]))),
                      const Divider(height: 1),
                      row('الدور', Text(_roleNames[u['role']] ?? '', style: const TextStyle(fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', 800)])), onEdit: self ? null : editRole),
                      const Divider(height: 1),
                      row('الصلاحيات', Text(_rolePerms[u['role']] ?? '', textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', 800)])), onEdit: self || u['role'] != 'officer' ? null : editPerms),
                      const Divider(height: 1),
                      row('الحالة', statusChip(u['status'])),
                      const Divider(height: 1),
                      row('البريد', Text(shown(u['email']), textDirection: TextDirection.ltr, style: const TextStyle(fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', 800)]))),
                      if ((u['organization'] ?? '').toString().isNotEmpty) ...[
                        const Divider(height: 1),
                        row('الجهة', Text(u['organization'].toString(), style: const TextStyle(fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', 800)]))),
                      ],
                    ]),
                  ),
                  if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(error!, style: const TextStyle(color: Color(0xFFC2304A)))),
                  const Spacer(),
                  const SizedBox(height: 16),
                  if (self)
                    const Text('لا يمكنك تعديل حسابك من هذه الشاشة.', textAlign: TextAlign.center, style: TextStyle(color: Tf.muted))
                  else ...[
                    if (u['status'] == 'active' || u['status'] == 'suspended')
                      QuietButton(u['status'] == 'suspended' ? 'تفعيل الحساب' : 'إيقاف الحساب', busy ? null : () => u['status'] == 'suspended' ? decide('activate') : _suspend(), light: true),
                    if (u['status'] != 'closed') ...[
                      const SizedBox(height: 10),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFC2304A),
                          backgroundColor: const Color(0xFFFCE9EA),
                          side: const BorderSide(color: Color(0xFFF1B9C0)),
                          minimumSize: const Size.fromHeight(52),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        onPressed: busy ? null : _close,
                        child: const Text('حذف الحساب', style: TextStyle(fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', 800)])),
                      ),
                    ],
                  ],
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class RoleEditPage extends StatefulWidget {
  final Map<String, dynamic> user;
  const RoleEditPage(this.user, {super.key});
  @override
  State<RoleEditPage> createState() => _RoleEditState();
}

class _RoleEditState extends State<RoleEditPage> {
  late String role = widget.user['role'].toString();
  String? error;
  bool busy = false;
  Future<void> save() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final r = await Api.call('PUT', '/admin/users/${widget.user['id']}/role', {'role': role});
      final nu = Map<String, dynamic>.from(r['user'] as Map);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (rc) => ResultScreen(
        ok: true,
        title: 'تم تحديث الحساب',
        subtitle: 'سُجّل التغيير في سجل التدقيق',
        actionLabel: 'العودة للحساب',
        onAction: () => Navigator.of(rc).pop(),
      )));
      if (mounted) Navigator.of(context).pop(nu);
    } on ApiError catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: adminBar('تعديل الدور'),
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            // PDF frame a27: four roles only, no citizen and no admin.
            for (final e in _roleNames.entries.where((e) => e.key != 'admin' && e.key != 'citizen'))
              ChoiceChip(
                label: Text(e.value),
                selected: role == e.key,
                showCheckmark: false,
                selectedColor: const Color(0xFFC2542A),
                labelStyle: TextStyle(color: role == e.key ? Colors.white : const Color(0xFF1B1612), fontWeight: FontWeight.w800, fontVariations: const [FontVariation('wght', 800)]),
                onSelected: (_) => setState(() => role = e.key),
              ),
          ]),
          if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(error!, style: const TextStyle(color: Color(0xFFC2304A)))),
          const Spacer(),
          GradientButton('حفظ', busy ? null : save),
          const SizedBox(height: 10),
          QuietButton('إلغاء', busy ? null : () => Navigator.of(context).pop(), light: true),
        ]),
      ),
    ),
  );
}

class _ConfirmSheet extends StatefulWidget {
  final String title, body, label, hint, confirm;
  final String? mustMatch;
  const _ConfirmSheet({required this.title, required this.body, required this.label, required this.hint, required this.confirm, this.mustMatch});
  @override
  State<_ConfirmSheet> createState() => _ConfirmSheetState();
}

class _ConfirmSheetState extends State<_ConfirmSheet> {
  final ctl = TextEditingController();
  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  bool get ok => widget.mustMatch != null ? ctl.text.trim() == widget.mustMatch : ctl.text.trim().length >= 3;
  @override
  Widget build(BuildContext c) => Padding(
    padding: EdgeInsets.fromLTRB(20, 10, 20, 20 + MediaQuery.viewInsetsOf(c).bottom),
    child: SingleChildScrollView(
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(child: Container(width: 44, height: 5, decoration: BoxDecoration(color: const Color(0xFFE0D8CE), borderRadius: BorderRadius.circular(3)))),
        const SizedBox(height: 16),
        Text(widget.title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', 800)])),
        const SizedBox(height: 10),
        Text(widget.body, style: const TextStyle(color: Tf.muted, fontSize: 13)),
        const SizedBox(height: 14),
        Text(widget.label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', 800)])),
        const SizedBox(height: 6),
        TextField(controller: ctl, textDirection: widget.mustMatch != null ? TextDirection.ltr : null, decoration: InputDecoration(hintText: widget.hint, filled: true, fillColor: const Color(0xFFEFE8DD), border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none), focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none)), onChanged: (_) => setState(() {})),
        const SizedBox(height: 16),
        GradientButton('إلغاء', () => Navigator.of(c).pop()),
        const SizedBox(height: 10),
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFFC2304A),
            backgroundColor: const Color(0xFFFCE9EA),
            side: const BorderSide(color: Color(0xFFF1B9C0)),
            minimumSize: const Size.fromHeight(52),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
          onPressed: ok ? () => Navigator.of(c).pop(ctl.text.trim()) : null,
          child: Text(widget.confirm, style: const TextStyle(fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', 800)])),
        ),
      ]),
    ),
  );
}


/// PDF a34: real per-account permission switches (officer accounts). The server
/// enforces them on verify / closure / priority / dispatch.
class PermissionsPage extends StatefulWidget {
  final Map<String, dynamic> user;
  const PermissionsPage(this.user, {super.key});
  @override
  State<PermissionsPage> createState() => _PermissionsState();
}

class _PermissionsState extends State<PermissionsPage> {
  late final Map<String, bool> p = {
    for (final k in ['reviewReports', 'confirmIncidents', 'manageDispatch']) k: (widget.user['perms'] is Map ? (widget.user['perms'] as Map)[k] != false : true),
  };
  String? error;
  bool busy = false;
  Future<void> save() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final r = await Api.call('PUT', '/admin/users/${widget.user['id']}/permissions', p);
      final nu = Map<String, dynamic>.from(r['user'] as Map);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (rc) => ResultScreen(
        ok: true,
        topFlex: 1,
        title: 'تم تحديث الحساب',
        subtitle: 'سُجّل التغيير في سجل التدقيق',
        actionLabel: 'العودة للحساب',
        onAction: () => Navigator.of(rc).pop(),
      )));
      if (mounted) Navigator.of(context).pop(nu);
    } on ApiError catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget sw(String label, bool v, ValueChanged<bool>? on) => Padding(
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

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: adminBar('الصلاحيات', 'التغيير يسري فورًا'),
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: ListView(children: [
              sw('مراجعة البلاغات', p['reviewReports']!, (v) => setState(() => p['reviewReports'] = v)),
              sw('تأكيد الحوادث', p['confirmIncidents']!, (v) => setState(() => p['confirmIncidents'] = v)),
              sw('إدارة الإرسال', p['manageDispatch']!, (v) => setState(() => p['manageDispatch'] = v)),
              sw('إعدادات النظام', false, null),
              if (error != null) Text(error!, style: const TextStyle(color: Color(0xFFC2304A))),
            ]),
          ),
          GradientButton('حفظ', busy ? null : save),
          const SizedBox(height: 10),
          QuietButton('إلغاء', busy ? null : () => Navigator.of(context).pop(), light: true),
        ]),
      ),
    ),
  );
}

/// Typed-name confirmation sheet shared by destructive admin actions (PDF a60 / a50).
Future<String?> adminTypedConfirm(BuildContext context, {required String title, required String body, required String label, required String hint, required String confirm, required String mustMatch}) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sc) => _ConfirmSheet(title: title, body: body, label: label, hint: hint, confirm: confirm, mustMatch: mustMatch),
    );
