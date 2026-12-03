import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'api.dart';
import 'flow.dart';
import 'design.dart';
import 'logo.dart';
import 'admin_flow.dart' show ResultScreen;

const roleNames = {
  'citizen': 'المواطن',
  'firefighters': 'رجل الإطفاء',
  'ems': 'رجل الإسعاف',
  'officer': 'ضابط السلطة',
  'agency': 'ممثل الجهة الحكومية',
  'admin': 'الأدمن',
};

class AuthScreen extends StatefulWidget {
  final AppFlow flow;
  const AuthScreen(this.flow, {super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _key = GlobalKey<FormState>();
  final fields = <String, TextEditingController>{};
  final _pages = <String>[];
  String page = '', role = 'citizen';
  bool busy = false, hidden = true, verified = false;
  String? error, devCode, otpError, otpFrom;
  String? tfaChallenge;
  int? tfaLeft;
  Timer? _timer;
  int left = 0;
  final _otpFocus = FocusNode();
  AppFlow get f => widget.flow;
  TextEditingController ctrl(String id) =>
      fields.putIfAbsent(id, () => TextEditingController());
  String value(String id) => ctrl(id).text.trim();
  @override
  void dispose() {
    _timer?.cancel();
    _otpFocus.dispose();
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  void open(String next) => setState(() {
    _pages.add(page);
    page = next;
    error = null;
  });
  void back() {
    if (_pages.isNotEmpty) {
      setState(() {
        page = _pages.removeLast();
        error = null;
      });
    } else {
      f.back();
    }
  }

  Future<void> run(Future<void> Function() task) async {
    if (busy || !(_key.currentState?.validate() ?? true)) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await task();
    } on ApiError catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => error = 'حصلت مشكلة أثناء تحميل البيانات. حاول تاني.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  bool get coded => role == 'officer' || role == 'firefighters' || role == 'ems';
  bool get teamy => role == 'firefighters' || role == 'ems';

  Future<void> login({bool announce = false, bool successScreen = true}) async {
    final Map<String, dynamic> u;
    try {
      u = await Api.login(value('identifier'), value('password'));
      if (u['twoFactor'] == true) {
        tfaChallenge = u['challenge']?.toString();
        devCode = u['devCode']?.toString();
        tfaLeft = null;
        ctrl('otp').clear();
        if (mounted) setState(() => page = 'adminOtp');
        return;
      }
    } on ApiError catch (e) {
      if (role == 'admin' && e.code == 423 && mounted) {
        setState(() { page = 'adminLocked'; error = null; });
        return;
      }
      if ((role == 'citizen' || coded || role == 'admin') && !announce && e.code == 401) {
        if (mounted) setState(() { failMsg = e.message; failLeft = (e.data?['remaining'] as num?)?.toInt(); page = 'loginFail'; });
        return;
      }
      if (coded && e.code == 403 && e.message.contains('موقوف') && mounted) {
        _showSuspended();
        return;
      }
      if (coded && e.code == 403 && e.message.contains('رفض') && mounted) {
        _showGov(false, e.message.contains('|') ? e.message.split('|').last : '');
        return;
      }
      if (coded && e.code == 403 && e.message.contains('قيد') && mounted) {
        setState(() { page = 'pending'; error = null; });
        return;
      }
      rethrow;
    }
    if (u['role'] != sectionRole[role]) {
      await Api.logout();
      throw ApiError(
        'الحساب ده مش للدور المختار. ارجع واختار الدور الصحيح.',
        403,
      );
    }
    void enter() {
      f.history.clear();
      f.go(f.home(role), push: false);
    }
    if (announce && mounted) {
      final org = value('organization');
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (ctx) => ResultScreen(
          ok: true,
          glow: coded,
          title: role == 'officer' ? 'تمت الموافقة على حسابك' : role == 'firefighters' ? 'تم تفعيل حساب الفريق' : role == 'ems' ? 'تمت الموافقة على فريقك' : 'تم تفعيل حساب ${roleNames[role]!}',
          subtitle: role == 'officer' ? 'تقدر تدخل بصلاحيات مسؤول الحوادث' : role == 'firefighters' ? '${u['name']} جاهز لاستلام المهام' : role == 'ems' ? 'تقدر تسجل دخول دلوقتي' : (org.isEmpty ? 'الحساب جاهز' : '$org جاهزة'),
          actionLabel: 'تسجيل الدخول',
          onAction: () {
            Navigator.of(ctx).pop();
            enter();
          },
        ),
      ));
      return;
    }
    if (role == 'citizen' && successScreen && mounted) {
      final first = (u['name'] ?? '').toString().split(' ').first;
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (ctx) => ResultScreen(
          ok: true,
          light: true,
          title: 'تم تسجيل الدخول',
          subtitle: 'أهلًا بيك يا $first',
          actionLabel: 'ابدأ',
          onAction: () {
            Navigator.of(ctx).pop();
            enter();
          },
        ),
      ));
      return;
    }
    enter();
  }

  final Set<String> docs = {'id_card'};
  final List<Map<String, dynamic>> docFiles = [];
  final List<Uint8List> docBytes = [];

  Future<void> _pickDoc() async {
    if (docFiles.length >= 3) return;
    try {
      final r = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
      if (r == null || r.files.isEmpty) return;
      final f = r.files.first;
      if (f.bytes == null) return;
      if (f.size > 2 * 1024 * 1024) {
        setState(() => error = 'الحد الأقصى 2 ميجابايت للصورة');
        return;
      }
      setState(() {
        error = null;
        docFiles.add({'name': f.name, 'data': base64Encode(f.bytes!)});
        docBytes.add(f.bytes!);
      });
    } catch (_) {
      if (mounted) setState(() => error = 'تعذّر اختيار الملف على هذا الجهاز');
    }
  }

  Widget _docTiles() {
    Widget tile(Widget child, {VoidCallback? onTap}) => Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5),
        child: Semantics(
          button: onTap != null,
          onTap: onTap,
          label: onTap != null ? 'إضافة صورة' : null,
          child: GestureDetector(
            onTap: onTap,
            child: AspectRatio(aspectRatio: 1, child: child),
          ),
        ),
      ),
    );
    Widget img(int i) => tile(ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Stack(fit: StackFit.expand, children: [
        Image.memory(docBytes[i], fit: BoxFit.cover),
        Positioned(
          right: 8, bottom: 6,
          child: Text('صورة ${i + 1}', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
        ),
      ]),
    ));
    final add = tile(
      Container(
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: Tf.orangeB, width: 1.4)),
        child: const Icon(Icons.add, color: Tf.orangeB, size: 30),
      ),
      onTap: _pickDoc,
    );
    final items = <Widget>[for (var i = 0; i < docBytes.length; i++) img(i), if (docBytes.length < 3) add];
    while (items.length < 3) { items.add(const Expanded(child: SizedBox())); }
    return Row(textDirection: TextDirection.rtl, children: items);
  }

  Widget _docCheck(String label, bool ok) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(textDirection: TextDirection.rtl, children: [
      Container(width: 12, height: 12, decoration: BoxDecoration(shape: BoxShape.circle, color: ok ? const Color(0xFF2FBF71) : Colors.transparent, border: ok ? null : Border.all(color: const Color(0xFFC9BFB4), width: 1.4))),
      const SizedBox(width: 8),
      Text(label, style: TextStyle(fontSize: 12.5, color: ok ? const Color(0xFF2FBF71) : Tf.muted, fontWeight: FontWeight.w800)),
    ]),
  );
  String failMsg = '';
  int? failLeft;

  void _showSuspended() {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (ctx) => ResultScreen(
        ok: false,
        title: 'الحساب موقوف',
        subtitle: 'تم إيقاف حسابك من إدارة النظام',
        glow: true,
        rows: const [('الجهة', 'إدارة النظام'), ('الدعم', 'ekhalaf978@gmail.com')],
        actionLabel: 'رجوع',
        onAction: () {
          Navigator.of(ctx).pop();
          setState(() { page = 'login'; error = null; });
        },
      ),
    ));
  }

  Future<void> submitRequest() async {
    final payload = <String, dynamic>{
      'role': sectionRole[role],
      'name': value('name'),
      'email': value('email'),
      'organization': value('organization'),
      'position': value('position'),
      'password': value('password'),
    };
    if (role == 'firefighters') {
      payload['organization'] = value('name');
      payload['teamCode'] = value('teamCode');
      payload['phone'] = value('phone');
    }
    if (role == 'ems') {
      payload['organization'] = value('name');
      payload['license'] = value('license');
      payload['phone'] = value('phone');
      payload['contactName'] = value('contactName');
    }
    if (role == 'officer') {
      payload['teamCode'] = value('teamCode');
      payload['phone'] = value('phone');
      payload['docs'] = docs.toList();
      payload['docFiles'] = docFiles;
    }
    await Api.register(payload);
    ctrl('identifier').text = coded ? (value('teamCode').isEmpty ? value('email') : value('teamCode')) : value('email');
    open('pending');
  }

  Future<void> checkStatus() async {
    try {
      await login(announce: true);
    } on ApiError catch (e) {
      if (e.code == 403 && e.message.contains('رفض')) {
        if (mounted) _showGov(false);
      } else if (e.code == 403 && e.message.contains('قيد')) {
        if (mounted) setState(() => error = 'لسه تحت المراجعة.');
      } else {
        rethrow;
      }
    }
  }

  void _showGov(bool ok, [String reason = '']) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (ctx) => ResultScreen(
        ok: ok,
        light: coded,
        title: 'تم رفض الطلب',
        subtitle: coded ? (reason.isEmpty ? (teamy ? 'تقدر تعدّل الطلب وتعيد التقديم.' : 'تقدر تعدّل بياناتك وتعيد التقديم، أو تتواصل مع الإدارة.') : (role == 'ems' ? reason : 'السبب: $reason')) : 'تواصل مع إدارة النظام لمعرفة السبب.',
        actionLabel: coded ? (role == 'firefighters' ? 'تعديل الطلب' : role == 'ems' ? 'تعديل وإعادة الإرسال' : 'تعديل وإعادة التقديم') : 'رجوع',
        onAction: () {
          Navigator.of(ctx).pop();
          open(coded ? 'register' : 'login');
        },
        secondaryLabel: role == 'officer' ? 'تواصل مع الإدارة' : teamy ? 'رجوع' : null,
        onSecondary: coded ? () { Navigator.of(ctx).pop(); open('login'); } : null,
      ),
    ));
  }

  Widget _stepper() => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Row(textDirection: TextDirection.rtl, children: [
      for (final on in const [true, false])
        Expanded(
          child: Container(
            height: 4,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              color: on ? Tf.orangeB : const Color(0xFFE3DAD0),
            ),
          ),
        ),
    ]),
  );

  Widget _govPending() => Scaffold(
    backgroundColor: Tf.cream,
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, c) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: c.maxHeight - 44),
            child: IntrinsicHeight(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Spacer(flex: 2),
                Center(
                  child: Stack(alignment: Alignment.center, children: [
                    for (final r in const [(176.0, .10), (144.0, .18)])
                      Container(width: r.$1, height: r.$1, decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFFF5A623).withValues(alpha: r.$2))),
                    Container(
                      width: 104,
                      height: 104,
                      decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [Color(0xFFF7B731), Color(0xFFE08A00)], begin: Alignment.topRight, end: Alignment.bottomLeft)),
                      child: const Icon(Icons.warning_amber_rounded, color: Colors.white, size: 52),
                    ),
                  ]),
                ),
                const SizedBox(height: 26),
                Text('طلبك قيد المراجعة', textAlign: TextAlign.center, style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, fontVariations: [FontVariation('wght', 900)])),
                const SizedBox(height: 10),
                Text(teamy ? 'إدارة النظام بتراجع بيانات الفريق وهنبلغك بالنتيجة' : 'إدارة النظام بتراجع بيانات الجهة وهنبلغك بالنتيجة', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, height: 1.6, color: Color(0xFF6B5F55))),
                const Spacer(flex: 4),
                if (error != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(error!, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF8A5A00)))),
                GradientButton('تحديث الحالة', () => run(checkStatus)),
                const SizedBox(height: 10),
                QuietButton('تسجيل الدخول', () => setState(() { page = 'login'; error = null; }), light: true, outlined: true),
              ]),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _officerPending() => Scaffold(
    backgroundColor: const Color(0xFF1A130C),
    body: Container(
     decoration: const BoxDecoration(gradient: RadialGradient(center: Alignment(0, -.45), radius: .8, colors: [Color(0x40E08A00), Color(0xFF1A130C)])),
     child: SafeArea(
      child: LayoutBuilder(
        builder: (context, c) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: c.maxHeight - 44),
            child: IntrinsicHeight(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Spacer(flex: 2),
                Center(
                  child: Stack(alignment: Alignment.center, children: [
                    for (final r in const [(176.0, .08), (144.0, .14)])
                      Container(width: r.$1, height: r.$1, decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFFF5A623).withValues(alpha: r.$2))),
                    const ExcludeSemantics(child: SizedBox(width: 72, height: 72, child: CircularProgressIndicator(value: .28, strokeWidth: 5, color: Color(0xFFF58A2F), backgroundColor: Color(0x22FFFFFF)))),

                  ]),
                ),
                const SizedBox(height: 26),
                const Text('طلبك اتبعت للإدارة', textAlign: TextAlign.center, style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, fontVariations: [FontVariation('wght', 900)], color: Colors.white)),
                const SizedBox(height: 10),
                const Text('الإدارة بتراجع بياناتك ومستنداتك وهنبلغك بالنتيجة', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, height: 1.6, color: Colors.white70)),
                const Spacer(flex: 4),
                if (error != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(error!, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFF5A623)))),
                GradientButton('تحديث الحالة', () => run(checkStatus)),
                const SizedBox(height: 10),
                TextButton(
                  onPressed: () => setState(() { page = 'login'; error = null; }),
                  child: const Text('تسجيل الدخول', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', 800)])),
                ),
              ]),
            ),
          ),
        ),
      ),
    ),
   ),
  );

  void _startTimer() {
    _timer?.cancel();
    left = 60;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => left = left > 0 ? left - 1 : 0);
      if (left == 0) t.cancel();
    });
  }

  String get _maskedPhone {
    final p = value('phone');
    final d = p.replaceAll(RegExp(r'[^0-9]'), '');
    if (d.length < 4) return p;
    return '010 **** ${d.substring(d.length - 4)}';
  }

  Widget _stepper3(int step) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Row(
      textDirection: TextDirection.rtl,
      children: [
        for (var i = 0; i < 3; i++)
          Expanded(
            child: Container(
              height: 4,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                color: i <= step ? Tf.orangeB : const Color(0xFFE3DAD0),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _otpBoxes({bool wrong = false, bool editable = true, int digits = 4}) {
    final code = ctrl('otp').text;
    return SizedBox(
      height: 66,
      child: Stack(
        children: [
          Row(
            textDirection: TextDirection.ltr,
            children: [
              for (var i = 0; i < digits; i++)
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 5),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: wrong ? const Color(0xFFE5486A) : Colors.white, width: 1.6),
                      boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 10, offset: Offset(0, 3))],
                    ),
                    child: Text(
                      i < code.length ? code[i] : '•',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        fontVariations: const [FontVariation('wght', 800)],
                        color: wrong ? const Color(0xFFC2304A) : (i < code.length || role == 'officer' ? const Color(0xFF1B1612) : const Color(0xFF9C8F84)),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (editable)
            Positioned.fill(
              child: GestureDetector(
                onTap: () => _otpFocus.requestFocus(),
                child: TextField(
                  key: ValueKey('otp-input-$page'),
                  controller: ctrl('otp'),
                  focusNode: _otpFocus,
                  autofocus: true,
                  showCursor: false,
                  keyboardType: TextInputType.number,
                  maxLength: digits,
                  enableSuggestions: false,
                  style: const TextStyle(color: Colors.transparent, fontSize: 1),
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(counterText: '', border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _providerRow() => Padding(
    padding: const EdgeInsets.only(top: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('أو سجّل باستخدام', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: Tf.muted)),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: _provider('Apple', Icons.apple)),
            const SizedBox(width: 10),
            Expanded(child: _provider('Google', null)),
          ],
        ),
        const SizedBox(height: 6),
        const Text('الدخول بـ Apple وGoogle غير متاح حاليًا، استخدم رقم الموبايل.', textAlign: TextAlign.center, style: TextStyle(fontSize: 10.5, color: Tf.muted)),
      ],
    ),
  );

  Widget _provider(String name, IconData? icon) => Opacity(
    opacity: .55,
    child: Container(
      height: 50,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE3DAD0))),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          if (icon != null) Icon(icon, size: 18, color: const Color(0xFF1B1612)),
          if (icon != null) const SizedBox(width: 6),
          Text(name, style: const TextStyle(fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', 800)], fontSize: 13)),
          const SizedBox(width: 6),
          const Text('غير متاح', style: TextStyle(fontSize: 9.5, color: Tf.muted)),
        ]),
      ),
    ),
  );

  Widget _rules() {
    final p = value('password');
    Widget r(String t, bool ok) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        Text(t, style: TextStyle(fontSize: 12, color: ok ? const Color(0xFF1B1612) : Tf.muted)),
        const SizedBox(width: 8),
        Container(width: 10, height: 10, decoration: BoxDecoration(shape: BoxShape.circle, color: ok ? const Color(0xFF2FBF71) : Colors.transparent, border: ok ? null : Border.all(color: const Color(0xFFC9BFB4), width: 1.4))),
      ]),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        r('8 أحرف على الأقل', p.length >= 8),
        r('رقم واحد على الأقل', RegExp(r'[0-9]').hasMatch(p)),
        r('حرف كبير واحد على الأقل', RegExp(r'[A-Z]').hasMatch(p)),
      ],
    );
  }

  Future<void> sendOtp() async {
    final data = await Api.call('POST', '/auth/otp', {
      'identifier': page == 'register' ? value('phone') : value('identifier'),
    });
    devCode = data['devCode']?.toString();
    ctrl('otp').clear();
    open(page == 'register' ? 'registerOtp' : (role == 'agency' ? 'resetDone' : 'resetOtp'));
    _startTimer();
  }

  Future<void> verifyOtp() async {
    final registration = page == 'registerOtp';
    final code = value('otp');
    if (code.length != 4) {
      setState(() => otpError = 'اكتب الكود المكوّن من 4 أرقام');
      return;
    }
    setState(() => busy = true);
    try {
      await Api.call('POST', '/auth/otp/verify', {
        'identifier': registration ? value('phone') : value('identifier'),
        'code': code,
      });
      verified = true;
      otpError = null;
      _timer?.cancel();
      open(registration ? 'registerPassword' : 'newPassword');
    } on ApiError catch (e) {
      if (mounted) {
        setState(() {
          otpError = e.message;
          otpFrom = registration ? 'registerOtp' : 'resetOtp';
          page = 'otpWrong';
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> verifyAdminOtp() async {
    final code = value('otp');
    if (code.length != 6) {
      setState(() => otpError = 'اكتب الكود المكوّن من 6 أرقام');
      return;
    }
    setState(() => busy = true);
    try {
      final data = await Api.call('POST', '/auth/login/2fa', {'challenge': tfaChallenge, 'code': code});
      await Api.acceptSession(data);
      if (!mounted) return;
      f.history.clear();
      f.go(f.home(role), push: false);
    } on ApiError catch (e) {
      if (mounted) {
        final left = (e.data?['remaining'] as num?)?.toInt();
        if (left != null) {
          setState(() => tfaLeft = left);
          open('adminOtpWrong');
        } else {
          setState(() { error = e.message; page = 'login'; });
        }
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> saveReset() async {
    final code = value('otp');
    if (code.length != 4) {
      setState(() => error = 'اكتب الكود المكوّن من 4 أرقام');
      return;
    }
    await Api.call('POST', '/auth/otp/verify', {'identifier': value('identifier'), 'code': code});
    await Api.call('POST', '/auth/reset', {'identifier': value('identifier'), 'password': value('password')});
    _timer?.cancel();
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (ctx) => ResultScreen(
        ok: true,
        glow: role == 'officer',
        title: 'تم تغيير كلمة السر',
        subtitle: role == 'agency' ? 'سجل دخول حساب جهتك بكلمة السر الجديدة' : 'سجّل دخول بالكلمة الجديدة',
        actionLabel: 'تسجيل الدخول',
        onAction: () {
          Navigator.of(ctx).pop();
          open('login');
        },
      ),
    ));
  }

  Future<void> createAccount() async {
    await Api.register({
      'role': 'citizen',
      'name': value('name'),
      'phone': value('phone'),
      'email': value('email'),
      'password': value('password'),
    });
    ctrl('identifier').text = value('phone');
    if (!mounted) return;
    final first = value('name').split(' ').first;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (ctx) => ResultScreen(
        ok: true,
        title: 'تم إنشاء حسابك',
        subtitle: 'أهلًا بيك يا $first',
        actionLabel: 'ابدأ',
        onAction: () async {
          Navigator.of(ctx).pop();
          await login(successScreen: false);
        },
      ),
    ));
  }

  Widget field(
    String id,
    String label, {
    bool ltr = false,
    bool password = false,
    bool optional = false,
    TextInputType? keyboard,
    bool last = false,
    String? hint,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', 800)], color: Color(0xFF1B1612))),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 12, offset: Offset(0, 3))],
            ),
            child: TextFormField(
        key: ValueKey('$page:$id'),
        controller: ctrl(id),
        textDirection: ltr ? TextDirection.ltr : TextDirection.rtl,
        textAlign: ltr ? TextAlign.left : TextAlign.right,
        keyboardType: keyboard,
        obscureText: password && hidden,
        textInputAction: last ? TextInputAction.done : TextInputAction.next,
        onFieldSubmitted: (_) {
          if (!last) FocusScope.of(context).nextFocus();
        },
        autofillHints: password ? const [AutofillHints.password] : null,
        decoration: InputDecoration(
          hintText: hint ?? label,
          hintStyle: const TextStyle(color: Tf.muted, fontSize: 13),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: const BorderSide(color: Tf.orangeA, width: 1.5),
          ),
          suffixIcon: password
              ? IconButton(
                  tooltip: hidden ? 'إظهار كلمة المرور' : 'إخفاء كلمة المرور',
                  onPressed: () => setState(() => hidden = !hidden),
                  icon: Icon(
                    hidden
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                )
              : null,
        ),
        validator: (v) {
          if (!optional && (v == null || v.trim().isEmpty)) {
            return 'اكتب $label';
          }
          if (password &&
              id != 'passwordLogin' &&
              page != 'login' &&
              (v?.length ?? 0) < 8) {
            return 'كلمة المرور لازم 8 أحرف على الأقل';
          }
          if (id == 'confirm' && v != ctrl('password').text) {
            return 'كلمتين المرور مش متطابقتين';
          }
          if (id == 'otp' && (v?.length != 4 || int.tryParse(v!) == null)) {
            return 'اكتب الكود المكوّن من 4 أرقام';
          }
          if (id == 'password' && page == 'registerPassword') {
            final x = v ?? '';
            if (!RegExp(r'[0-9]').hasMatch(x) || !RegExp(r'[A-Z]').hasMatch(x)) {
              return 'لازم رقم وحرف كبير على الأقل';
            }
          }
          if (id == 'email' &&
              v != null &&
              v.isNotEmpty &&
              (!v.contains('@') || !v.contains('.'))) {
            return 'اكتب بريد إلكتروني صحيح';
          }
          return null;
        },
      ),
          ),
        ],
      ),
    );
  }

  Widget action(String text, VoidCallback onTap) =>
      GradientButton(text, busy ? null : onTap);
  String _barTitle = '';
  Widget heading(String title, String subtitle) {
    _barTitle = title;
    if (role == 'officer' && subtitle.isNotEmpty && !subtitle.startsWith('الخطوة')) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(subtitle, style: const TextStyle(fontSize: 12.5, color: Tf.muted, height: 1.6)),
      );
    }
    return const SizedBox(height: 2);
  }

  Widget _logo(double size) =>
      TfLogo(width: size);

  Widget _iconCircle(IconData icon) => Stack(
    alignment: Alignment.center,
    children: [
      for (final r in const [(210.0, .10), (172.0, .16)])
        Container(
          width: r.$1,
          height: r.$1,
          decoration: BoxDecoration(shape: BoxShape.circle, color: Tf.orangeB.withValues(alpha: r.$2)),
        ),
      Container(
        width: 132,
        height: 132,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Tf.orangeA, Tf.orangeB],
          ),
        ),
        child: Icon(icon, color: Colors.white, size: 56),
      ),
    ],
  );

  Widget _darkScreen(int index) {
    const white = TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', 800)]);
    const sub = TextStyle(color: Tf.muted, fontSize: 15, height: 1.6);
    Widget top;
    List<Widget> bottom = [];
    if (index == 0) {
      top = Column(mainAxisSize: MainAxisSize.min, children: [
        const TfOrbitLogo(width: 140),
        const SizedBox(height: 18),
        // Design frame 1: Inter wordmark, 36pt w600, cream #F6EFE6.
        const Text('TerraFlare', style: TextStyle(fontFamily: 'Inter', color: Color(0xFFF6EFE6), fontSize: 36, fontWeight: FontWeight.w900)),
        const SizedBox(height: 12),
        const Text('Eyes On The Sky,\nSafety On The Ground', textAlign: TextAlign.center, textDirection: TextDirection.ltr, style: TextStyle(fontFamily: 'Inter', color: Color(0xFFA89F95), fontSize: 15, height: 1.6)),
      ]);
    } else if (index >= 1 && index <= 3) {
      const titles = ['شوفت حريق؟ بلّغ في 30 ثانية', 'تنبيهات بتحميك', 'حلّل نشاط الحرائق'];
      const subs = [
        'حدد الموقع وصوّر وابعت. الفرق بتوصل أسرع.',
        'اعرف الحرائق القريبة منك والمناطق المتأثرة.',
        'اطلب تحليل لأي منطقة وشوف الأنماط والتوقعات.',
      ];
      top = Column(mainAxisSize: MainAxisSize.min, children: [
        index == 1 ? _logo(150) : _iconCircle(index == 2 ? Icons.notifications_none : Icons.align_vertical_bottom_outlined),
        const SizedBox(height: 22),
        Text(titles[index - 1], textAlign: TextAlign.center, style: white.copyWith(fontSize: 28)),
        const SizedBox(height: 10),
        Text(subs[index - 1], textAlign: TextAlign.center, style: sub.copyWith(fontSize: 13)),
        const SizedBox(height: 22),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: List.generate(3, (i) => Container(
          margin: const EdgeInsets.all(3),
          width: i == index - 1 ? 22 : 6,
          height: 6,
          decoration: BoxDecoration(
            color: i == index - 1 ? Tf.orangeA : const Color(0xFF4A3B30),
            borderRadius: BorderRadius.circular(6),
          ),
        ))),
      ]);
      bottom = [
        GradientButton(index == 3 ? 'ابدأ' : 'التالي', () => f.go(Loc('shared', index == 3 ? 4 : index + 1))),
        if (index != 3) ...[
          const SizedBox(height: 12),
          QuietButton('تخطي', () => f.go(const Loc('shared', 4))),
        ],
      ];
    } else if (index == 11 || index == 12) {
      top = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: GestureDetector(
            onLongPress: index == 11
                ? () {
                    role = 'admin';
                    open('login');
                  }
                : null,
            child: const Text('TerraFlare', style: TextStyle(color: Tf.orangeA, fontSize: 14, fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', 800)])),
          ),
        ),
        const SizedBox(height: 30),
        Text('تحديد الصلاحية', style: white.copyWith(fontSize: 30, color: const Color(0xFFF6EFE6))),
        const SizedBox(height: 6),
        Text(index == 12 ? 'اختار دورك لإنشاء حساب جديد' : 'اختار دورك لتسجيل الدخول', style: sub.copyWith(fontSize: 15, color: const Color(0xFFD9D0C6))),
        const SizedBox(height: 22),
        for (final entry in roleNames.entries)
          if (entry.key != 'admin')
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Material(
                color: const Color(0xFF191513),
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () {
                    role = entry.key;
                    open(index == 12 ? 'register' : 'login');
                  },
                  child: Container(
                    height: 74,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFF6B3A1E), width: 1.2),
                    ),
                    child: Text(entry.value, style: const TextStyle(color: Color(0xFFF6EFE6), fontSize: 17, fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', 800)])),
                  ),
                ),
              ),
            ),
      ]);
      bottom = [QuietButton('رجوع', f.back, outlined: true)];
    } else {
      top = Column(mainAxisSize: MainAxisSize.min, children: [
        _logo(150),
        const SizedBox(height: 22),
        Text('أهلاً بيك', style: white.copyWith(fontSize: 38, color: const Color(0xFFF6EFE6))),
        const SizedBox(height: 8),
        const Text('حساب واحد لكل خدمات TerraFlare', style: sub),
      ]);
      bottom = [
        GradientButton('إنشاء حساب', () => f.go(const Loc('shared', 12))),
        const SizedBox(height: 12),
        QuietButton('تسجيل الدخول', () => f.go(const Loc('shared', 11))),
      ];
    }
    final listTop = index == 11 || index == 12;
    return PopScope(
      canPop: f.history.isEmpty,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) back();
      },
      child: Scaffold(
        backgroundColor: Tf.ink,
        // Splash (design shared frame 1): glow centers behind the logo block,
        // warmer and stronger than the top glow of the other dark screens.
        body: index == 0
            ? Stack(children: [
                // Design frame 1: soft warm glow at the top edge plus a
                // brighter saturated halo right behind the logo.
                const Positioned.fill(child: DarkBase(glowCenter: Alignment(0, -1.2), bg: Color(0xFF12100E), glowColors: [Color(0x4DA8240C), Color(0x00A8240C)], child: SizedBox.expand())),
                // Prototype recording: the halo behind the logo pulses gently,
                // brightness about +/-30 percent over ~2.6s.
                const Positioned.fill(child: _PulsingHalo()),
                DarkBase(bg: const Color(0x00000000), glowColors: const [Color(0x00000000), Color(0x00000000)], child: SafeArea(
                  child: LayoutBuilder(
                    builder: (context, c) => SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: c.maxHeight),
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: 460, minHeight: c.maxHeight),
                            child: IntrinsicHeight(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(22, 20, 22, 28),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Padding(padding: EdgeInsets.only(top: c.maxHeight * .30), child: top),
                                    Column(children: bottom),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                )),
              ])
            : DarkBase(
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, c) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: c.maxHeight),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: 460, minHeight: c.maxHeight),
                      child: IntrinsicHeight(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(22, 20, 22, 28),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Padding(
                                padding: EdgeInsets.only(
                                  top: listTop ? 0 : c.maxHeight * (index == 0 ? .30 : (index == 2 || index == 3 ? .04 : .13)),
                                ),
                                child: top,
                              ),
                              Column(children: bottom),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    GradientButton.authRole = role;
    final index = f.loc.i;
    if (page.isEmpty) return _darkScreen(f.loc.i);
    if (page == 'pending' && role == 'officer') return _officerPending();
    if (page == 'pending' && role != 'citizen') return _govPending();
    final contents = <Widget>[];
    var bottomW = <Widget>[];
    if (page.isEmpty) {
      if (index == 0) {
        contents.add(
          heading('TerraFlare', 'Eyes On The Sky, Safety On The Ground'),
        );
      } else if (index >= 1 && index <= 3) {
        const titles = [
          'شوفت حريق؟ بلّغ في 30 ثانية',
          'تنبيهات بتحميك',
          'حلّل نشاط الحرائق',
        ];
        const subtitles = [
          'حدد الموقع وصوّر وابعت. الفرق بتوصل أسرع.',
          'اعرف الحرائق القريبة منك والمناطق المتأثرة.',
          'اطلب تحليل لأي منطقة وشوف الأنماط والتوقعات.',
        ];
        contents.addAll([
          Icon(
            [
              Icons.local_fire_department_outlined,
              Icons.notifications_active_outlined,
              Icons.analytics_outlined,
            ][index - 1],
            size: 90,
            color: const Color(0xFFC2410C),
          ),
          const SizedBox(height: 28),
          heading(titles[index - 1], subtitles[index - 1]),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              3,
              (i) => Container(
                margin: const EdgeInsets.all(4),
                width: i == index - 1 ? 24 : 8,
                height: 8,
                decoration: BoxDecoration(
                  color: i == index - 1
                      ? const Color(0xFFC2410C)
                      : const Color(0xFFE6D8CD),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
          action(
            index == 3 ? 'ابدأ' : 'التالي',
            () => f.go(Loc('shared', index == 3 ? 4 : index + 1)),
          ),
          TextButton(
            onPressed: () => f.go(const Loc('shared', 4)),
            child: const Text('تخطي'),
          ),
        ]);
      } else if (index == 11 || index == 12) {
        contents.add(
          heading(
            'تحديد الصلاحية',
            index == 12
                ? 'اختر دورك لإنشاء حساب جديد'
                : 'اختر دورك لتسجيل الدخول',
          ),
        );
        for (final entry in roleNames.entries) {
          if (index == 12 && entry.key == 'admin') continue;
          contents.add(
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: OutlinedButton(
                onPressed: () {
                  role = entry.key;
                  open(index == 12 ? 'register' : 'login');
                },
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 54),
                ),
                child: Text(entry.value),
              ),
            ),
          );
        }
      } else {
        contents.addAll([
          heading('أهلاً بيك', 'حساب واحد لكل خدمات TerraFlare'),
          action('تسجيل الدخول', () => f.go(const Loc('shared', 11))),
          const SizedBox(height: 14),
          OutlinedButton(
            onPressed: () => f.go(const Loc('shared', 12)),
            child: const Text('إنشاء حساب'),
          ),
        ]);
      }
    } else if (page == 'login' && role == 'citizen') {
      contents.addAll([
        Center(child: _logo(84)),
        heading('تسجيل الدخول', ''),
        field('identifier', 'رقم الموبايل', ltr: true, keyboard: TextInputType.phone, hint: '010 **** *****'),
        field('password', 'كلمة السر', ltr: true, password: true, last: true),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: busy ? null : () => open('reset'),
            child: const Text('هل نسيت كلمة السر؟', style: TextStyle(color: Color(0xFFC2304A), fontSize: 12.5, fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', 800)])),
          ),
        ),
      ]);
      bottomW = [
        action('تسجيل الدخول', () => run(login)),
        _providerRow(),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: busy ? null : () => open('register'),
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: Colors.white, side: BorderSide.none, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
          child: const Text('إنشاء حساب جديد', style: TextStyle(fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', 800)])),
        ),
      ];
    } else if (page == 'login') {
      contents.addAll([
        if (coded || role == 'admin') Center(child: _logo(84)),
        heading('تسجيل الدخول', role == 'officer' ? 'دخول خاص بالمسؤولين المعتمدين فقط' : ''),
        if (role == 'agency') Center(child: _logo(84)),
        field(
          'identifier',
          role == 'citizen'
              ? 'رقم الهاتف أو البريد الإلكتروني'
              : role == 'agency'
                  ? 'البريد الرسمي'
                  : role == 'officer'
                      ? 'الرقم الوظيفي أو الموبايل'
                      : teamy
                          ? 'كود الفريق'
                          : 'الرقم التعريفي أو البريد الإلكتروني',
          ltr: true,
          hint: role == 'agency' ? 'rep@civildef.gov.eg' : role == 'officer' ? 'AO-2291' : role == 'firefighters' ? 'FD-MAADI-017' : role == 'ems' ? 'EMS-CAI-03' : null,
        ),
        field('password', role == 'agency' || coded ? 'كلمة السر' : 'كلمة المرور', ltr: true, password: true, last: true),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: busy ? null : () => open('reset'),
            child: Text(role == 'officer' ? 'نسيت كلمة السر؟' : teamy ? 'هل نسيت كلمة السر؟' : 'نسيت كلمة المرور؟', style: TextStyle(color: const Color(0xFFC2304A), fontSize: coded ? 15 : 12, fontWeight: FontWeight.w800, fontVariations: const [FontVariation('wght', 800)])),
          ),
        ),
        if (role != 'citizen' && role != 'officer')
          Container(
            margin: const EdgeInsets.only(top: 4),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: const Color(0xFFF6E8D3), borderRadius: BorderRadius.circular(16)),
            child: Text(
              teamy ? 'حسابات الفرق بتتفعّل من إدارة النظام فقط.' : 'حسابات الجهات والفرق بتتفعّل بعد موافقة إدارة النظام فقط.',
              style: TextStyle(fontSize: 12, color: Color(0xFFB4491C), height: 1.6),
            ),
          ),
      ]);
      bottomW = [
        action('تسجيل الدخول', () => run(login)),
        if (role != 'admin')
          TextButton(
            onPressed: busy ? null : () => open('register'),
            child: const Text('طلب حساب جديد', style: TextStyle(fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', 800)])),
          ),
      ];
    } else if (page == 'register' && role == 'officer') {
      contents.addAll([
        _stepper3(0),
        heading('طلب حساب رسمي', 'الخطوة 1 من 3: البيانات الأساسية'),
        field('name', 'الاسم بالكامل', hint: 'م. أحمد حسن'),
        field('organization', 'الجهة', hint: 'الدفاع المدني — القاهرة'),
        field('teamCode', 'الرقم الوظيفي', ltr: true, hint: 'AO-2291'),
        field('phone', 'رقم الموبايل', ltr: true, keyboard: TextInputType.phone, hint: '010 **** 4821', last: true),
      ]);
      bottomW = [action('التالي', () { if (_key.currentState?.validate() ?? false) open('regDocs'); })];
    } else if (page == 'regDocs' && role == 'officer') {
      contents.addAll([
        _stepper3(1),
        heading('مستندات التوثيق', 'ارفع بطاقة العمل وخطاب التكليف.'),
        const SizedBox(height: 12),
        _docTiles(),
        const SizedBox(height: 14),
        _docCheck('بطاقة العمل', docFiles.isNotEmpty),
        _docCheck('خطاب التكليف', docFiles.length > 1),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(error!, style: const TextStyle(color: Color(0xFFC2304A), fontSize: 12.5))),
      ]);
      bottomW = [action('التالي', () {
        if (docFiles.isEmpty) {
          setState(() => error = 'ارفع صورة بطاقة العمل لإكمال الطلب');
          return;
        }
        open('regPass');
      })];
    } else if (page == 'regPass' && role == 'officer') {
      contents.addAll([
        _stepper3(2),
        heading('كلمة السر', ''),
        field('password', 'كلمة السر', ltr: true, password: true),
        field('confirm', 'تأكيد كلمة السر', ltr: true, password: true, last: true),
        _rules(),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(error!, style: const TextStyle(color: Color(0xFFC2304A), fontSize: 12.5))),
      ]);
      bottomW = [action('إرسال الطلب', () {
        if (value('password') != value('confirm')) {
          setState(() => error = 'كلمتا السر غير متطابقتين');
          return;
        }
        run(submitRequest);
      })];
    } else if (page == 'register' && role == 'firefighters') {
      contents.addAll([
        _stepper(),
        heading('طلب حساب فريق', ''),
        Center(child: _logo(84)),
        field('name', 'اسم الفريق', hint: 'مطافي المعادي'),
        field('teamCode', 'كود الوحدة', ltr: true, hint: 'FD-MAADI-017'),
        field('phone', 'رقم مسؤول الفريق', ltr: true, keyboard: TextInputType.phone, hint: '+20 10 **** 4821'),
        field('email', 'البريد الرسمي', ltr: true, keyboard: TextInputType.emailAddress, hint: 'unit@civildef.gov.eg'),
        field('password', 'كلمة السر', ltr: true, password: true, last: true),
      ]);
      bottomW = [action('إرسال الطلب', () => run(submitRequest))];
    } else if (page == 'register' && role == 'ems') {
      contents.addAll([
        heading('طلب تسجيل فريق', ''),
        Center(child: _logo(84)),
        field('name', 'اسم فريق الإسعاف', hint: 'إسعاف القاهرة 03'),
        field('license', 'رقم ترخيص الجهة', ltr: true, hint: 'ASC-1043'),
        field('phone', 'رقم الموبايل', ltr: true, keyboard: TextInputType.phone, hint: '+20 10 **** 4821', last: true),
      ]);
      bottomW = [action('التالي', () { if (_key.currentState?.validate() ?? false) open('regEmsLead'); })];
    } else if (page == 'regEmsLead' && role == 'ems') {
      contents.addAll([
        heading('بيانات المسؤول', ''),
        field('contactName', 'الاسم', hint: 'أحمد سمير'),
        field('email', 'البريد', ltr: true, keyboard: TextInputType.emailAddress, hint: 'lead@ems.gov.eg'),
        field('password', 'كلمة السر', ltr: true, password: true, last: true),
        Container(
          margin: const EdgeInsets.only(top: 4),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: const Color(0xFFF6E8D3), borderRadius: BorderRadius.circular(16)),
          child: const Text('التسجيل يتطلب موافقة الأدمن قبل التفعيل.', style: TextStyle(fontSize: 12, color: Color(0xFFB4491C), height: 1.6)),
        ),
      ]);
      bottomW = [action('إرسال الطلب', () => run(submitRequest))];
    } else if (page == 'register' && role != 'citizen') {
      contents.addAll([
        _stepper(),
        heading('طلب حساب ${roleNames[role]!}', ''),
        if (role == 'agency') Center(child: _logo(84)),
        if (role == 'agency') field('organization', 'اسم الجهة', hint: 'الحماية المدنية — القاهرة'),
        field('name', 'الاسم بالكامل', hint: 'م. نادر حسن'),
        field('position', 'المنصب', hint: 'ممثل الجهة الحكومية'),
        field('email', 'البريد الرسمي', ltr: true, keyboard: TextInputType.emailAddress, hint: 'rep@civildef.gov.eg'),
        field('password', 'كلمة المرور', ltr: true, password: true, last: true),
      ]);
      bottomW = [action('إرسال الطلب', () => run(submitRequest))];
    } else if (page == 'register' && role == 'citizen') {
      contents.addAll([
        _stepper3(0),
        heading('إنشاء حساب', ''),
        field('name', 'الاسم بالكامل', hint: 'محمد أحمد'),
        field('phone', 'رقم الموبايل', ltr: true, keyboard: TextInputType.phone, hint: '+20 10 **** 4821'),
        field('email', 'البريد (اختياري)', ltr: true, keyboard: TextInputType.emailAddress, optional: true, hint: 'name@mail.com', last: true),
      ]);
      bottomW = [_providerRow(), const SizedBox(height: 10), action('إرسال الكود', () => run(sendOtp))];
    } else if (page == 'register') {
      contents.addAll([
        heading('إنشاء حساب', roleNames[role]!),
        field('name', 'الاسم'),
        field(
          'email',
          'البريد الإلكتروني',
          ltr: true,
          keyboard: TextInputType.emailAddress,
          optional: true,
        ),
        field('phone', 'رقم الهاتف', ltr: true, keyboard: TextInputType.phone),
        if (role != 'citizen') field('teamCode', 'الرقم التعريفي', ltr: true),
        field('password', 'كلمة المرور', ltr: true, password: true),
        field(
          'confirm',
          'تأكيد كلمة المرور',
          ltr: true,
          password: true,
          last: true,
        ),
      ]);
      bottomW = [action('إرسال كود التأكيد', () => run(sendOtp))];
    } else if (page == 'registerOtp' || page == 'resetOtp') {
      final reg = page == 'registerOtp';
      final who = reg ? _maskedPhone : value('identifier');
      contents.addAll([
        heading(role == 'officer' && !reg ? 'كلمة سر جديدة' : 'تأكيد الرقم', role == 'officer' && !reg ? 'اكتب كود التحقق المرسل لرقمك المسجل.' : ''),
        if (!(role == 'officer' && !reg)) Text('بعتنالك كود من 4 أرقام على $who', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, color: Tf.muted)),
        const SizedBox(height: 18),
        _otpBoxes(),
        const SizedBox(height: 10),
        Center(
          child: left > 0
              ? Text('إعادة الإرسال بعد 0:${left.toString().padLeft(2, '0')}', style: const TextStyle(fontSize: 12, color: Tf.muted))
              : TextButton(
                  onPressed: busy ? null : () => run(() async {
                    final d = await Api.call('POST', '/auth/otp', {'identifier': reg ? value('phone') : value('identifier')});
                    if (mounted) setState(() => devCode = d['devCode']?.toString());
                    _startTimer();
                  }),
                  child: const Text('إعادة إرسال الكود', style: TextStyle(fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', 800)])),
                ),
        ),
        if (otpError != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(otpError!, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFC2304A), fontSize: 12.5)),
          ),
        if (devCode != null)
          Padding(padding: const EdgeInsets.only(top: 8), child: Text('وضع التطوير: الرمز $devCode', textAlign: TextAlign.center, style: const TextStyle(fontSize: 10.5, color: Tf.muted))),
        if (!reg && role == 'agency') ...[
          const SizedBox(height: 12),
          const Text('الكود صالح لمدة 5 دقائق.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Tf.muted)),
        ],
        if (!reg && role != 'agency') ...[
          const SizedBox(height: 14),
          field('password', 'كلمة السر الجديدة', ltr: true, password: true),
          field('confirm', 'تأكيد السر الجديدة', ltr: true, password: true, last: true),
          _rules(),
          const SizedBox(height: 6),
          const Text('8 أحرف على الأقل، تشمل حروف وأرقام', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: Tf.muted)),
        ],
      ]);
      bottomW = reg || role == 'agency'
          ? [action('تأكيد', () => run(verifyOtp)), if (reg) ...[const SizedBox(height: 10), QuietButton('تغيير الرقم', () => open('register'), light: true, outlined: true)]]
          : [action('حفظ', () => run(saveReset))];
    } else if (page == 'registerPassword') {
      contents.addAll([
        _stepper3(1),
        heading('كلمة السر', ''),
        field('password', 'كلمة السر', ltr: true, password: true),
        field('confirm', 'تأكيد كلمة السر', ltr: true, password: true, last: true),
        _rules(),
      ]);
      bottomW = [action('التالي', () => run(createAccount))];
    } else if (page == 'otpWrong') {
      contents.addAll([
        heading('تأكيد الرقم', ''),
        _otpBoxes(wrong: true, editable: false),
        const SizedBox(height: 20),
        Center(
          child: Stack(alignment: Alignment.center, children: [
            for (final r in const [(150.0, .10), (118.0, .18)])
              Container(width: r.$1, height: r.$1, decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFFE5486A).withValues(alpha: r.$2))),
            Container(
              width: 86,
              height: 86,
              decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [Color(0xFFE5566D), Color(0xFFC2304A)], begin: Alignment.topRight, end: Alignment.bottomLeft)),
              child: const Icon(Icons.close, color: Colors.white, size: 42),
            ),
          ]),
        ),
        const SizedBox(height: 16),
        const Text('الكود غير صحيح', textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, fontVariations: [FontVariation('wght', 900)])),
        const SizedBox(height: 8),
        Text(
          otpError ?? 'حاول تاني',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13, color: Tf.muted, height: 1.6),
        ),
      ]);
      bottomW = [
        action('حاول تاني', () {
          ctrl('otp').clear();
          setState(() {
            otpError = null;
            page = otpFrom ?? 'registerOtp';
          });
        }),
        const SizedBox(height: 10),
        QuietButton('تغيير الرقم', () => open('register'), light: true, outlined: true),
      ];
    } else if (page == 'adminOtp') {
      // PDF a02: admin two-factor, 6-digit code.
      _barTitle = 'التحقق بخطوتين';
      contents.addAll([
        const SizedBox(height: 8),
        const Center(child: TfLogo(width: 84)),
        const SizedBox(height: 14),
        const Align(alignment: AlignmentDirectional.centerStart, child: Text('أدخل الرمز المرسل لجهازك', style: TextStyle(fontSize: 13, color: Tf.muted))),
        const SizedBox(height: 22),
        _otpBoxes(digits: 6),
        if (otpError != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(otpError!, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFC2304A), fontSize: 12.5))),
      ]);
      bottomW = [
        action('تحقق', verifyAdminOtp),
        if (devCode != null)
          Padding(padding: const EdgeInsets.only(top: 8), child: Text('وضع التطوير: الرمز $devCode', textAlign: TextAlign.center, style: const TextStyle(fontSize: 10.5, color: Tf.muted))),
      ];
    } else if (page == 'adminOtpWrong') {
      // PDF a01: wrong code, red boxes + glowing X + remaining tries.
      _barTitle = 'رمز غير صحيح';
      contents.addAll([
        const SizedBox(height: 30),
        _otpBoxes(wrong: true, editable: false, digits: 6),
        const SizedBox(height: 20),
        Center(
          child: Stack(alignment: Alignment.center, children: [
            for (final r in const [(192.0, .07), (156.0, .18)])
              Container(width: r.$1, height: r.$1, decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFFEF5D73).withValues(alpha: r.$2))),
            Container(
              width: 126,
              height: 126,
              decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [Color(0xFFEF5D73), Color(0xFFD6354F)], begin: Alignment.topCenter, end: Alignment.bottomCenter), boxShadow: [BoxShadow(color: Color(0x66EF5D73), blurRadius: 36, spreadRadius: 2)]),
              child: const Icon(Icons.close, color: Colors.white, size: 62),
            ),
          ]),
        ),
        const SizedBox(height: 16),
        const Text('الرمز غير صحيح', textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, fontVariations: [FontVariation('wght', 900)])),
        const SizedBox(height: 8),
        Text(tfaLeft == 1 ? 'متبقي محاولة واحدة قبل القفل' : tfaLeft == 2 ? 'متبقي محاولتان قبل القفل' : 'حاول تاني', textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: Tf.muted, height: 1.6)),
      ]);
      bottomW = [
        action('إعادة المحاولة', () { ctrl('otp').clear(); otpError = null; open('adminOtp'); }),
      ];
    } else if (page == 'adminLocked') {
      // PDF a17: temporary lock after five failed attempts.
      _barTitle = '';
      contents.addAll([
        const SizedBox(height: 30),
        Center(
          child: Stack(alignment: Alignment.center, children: [
            for (final r in const [(192.0, .08), (156.0, .2)])
              Container(width: r.$1, height: r.$1, decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFFF4B01F).withValues(alpha: r.$2))),
            Container(
              width: 126,
              height: 126,
              decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [Color(0xFFF4B01F), Color(0xFFE18910)], begin: Alignment.topCenter, end: Alignment.bottomCenter), boxShadow: [BoxShadow(color: Color(0x66F4B01F), blurRadius: 36, spreadRadius: 2)]),
              child: const Icon(Icons.warning_amber_rounded, color: Colors.white, size: 62),
            ),
          ]),
        ),
        const SizedBox(height: 18),
        const Text('مقفل مؤقتًا 15 دقيقة', textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, fontVariations: [FontVariation('wght', 900)])),
        const SizedBox(height: 8),
        const Text('بعد 5 محاولات فاشلة، وتم تسجيل الحدث في التدقيق', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: Tf.muted, height: 1.6)),
      ]);
      bottomW = [
        action('رجوع لتسجيل الدخول', () => setState(() { page = 'login'; error = null; failLeft = null; })),
      ];
    } else if (page == 'loginFail') {
      _barTitle = role == 'officer' ? 'تسجيل الدخول' : '';
      contents.addAll([
        const SizedBox(height: 30),
        Center(
          child: Builder(builder: (bc) {
            final pdf = GradientButton.resultPalette;
            final a = pdf ? const Color(0xFFEF5D73) : const Color(0xFFE5486A);
            final rings = pdf ? const [(192.0, .07), (156.0, .18)] : const [(160.0, .10), (126.0, .18)];
            return Stack(alignment: Alignment.center, children: [
              for (final r in rings)
                Container(width: r.$1, height: r.$1, decoration: BoxDecoration(shape: BoxShape.circle, color: a.withValues(alpha: r.$2))),
              Container(
                width: pdf ? 126 : 92,
                height: pdf ? 126 : 92,
                decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: pdf ? const [Color(0xFFEF5D73), Color(0xFFD6354F)] : const [Color(0xFFE5566D), Color(0xFFC2304A)], begin: pdf ? Alignment.topCenter : Alignment.topRight, end: pdf ? Alignment.bottomCenter : Alignment.bottomLeft), boxShadow: pdf ? [BoxShadow(color: a.withValues(alpha: .4), blurRadius: 36, spreadRadius: 2)] : null),
                child: Icon(Icons.close, color: Colors.white, size: pdf ? 62 : 44),
              ),
            ]);
          }),
        ),
        const SizedBox(height: 18),
        Text(role == 'officer' || role == 'firefighters' ? 'بيانات الدخول غير صحيحة' : role == 'admin' ? 'بيانات غير صحيحة' : 'تعذّر تسجيل الدخول', textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, fontVariations: [FontVariation('wght', 900)])),
        const SizedBox(height: 8),
        Text(role == 'admin' ? (failLeft != null ? 'المحاولات المتبقية: $failLeft من 5' : 'تأكد من البيانات وجرّب تاني') : coded ? (failMsg.contains('باقي') ? 'باقي ${failMsg.split('باقي ').last} قبل قفل الحساب مؤقتًا' : 'جرّب تاني') : 'رقم الموبايل أو كلمة السر غلط. جرّب تاني.', textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: Tf.muted, height: 1.6)),
      ]);
      bottomW = [
        action(role == 'admin' ? 'إعادة المحاولة' : 'حاول تاني', () => setState(() { page = 'login'; error = null; failLeft = null; })),
        if (role != 'admin') const SizedBox(height: 10),
        if (role == 'admin') const SizedBox.shrink() else coded ? TextButton(onPressed: () => open('reset'), child: const Text('هل نسيت كلمة السر؟', style: TextStyle(color: Color(0xFFC2304A), fontWeight: FontWeight.w800))) : QuietButton('استخدام رقم الموبايل', () => setState(() { page = 'login'; error = null; }), light: true, outlined: true),
      ];
    } else if (page == 'reset') {
      contents.addAll([
        heading(
          role == 'agency' ? 'استعادة كلمة السر' : 'استرجاع الحساب',
          role == 'agency' ? 'هنبعت كود على البريد الرسمي المسجل للجهة.' : 'هنبعتلك كود على رقمك المسجل',
        ),
        if (role != 'officer')
          Text(
            role == 'agency' ? 'هنبعت كود على البريد الرسمي المسجل للجهة.' : 'هنبعتلك كود على رقمك المسجل',
            style: const TextStyle(fontSize: 12.5, color: Tf.muted, height: 1.6),
          ),
        const SizedBox(height: 12),
        field(
          'identifier',
          role == 'citizen'
              ? 'رقم الموبايل'
              : role == 'agency'
                  ? 'البريد الرسمي المسجل للجهة'
                  : role == 'officer'
                      ? 'الرقم الوظيفي'
                      : 'رقم الهاتف أو البريد الإلكتروني',
          ltr: true,
          keyboard: role == 'citizen' ? TextInputType.phone : null,
          hint: role == 'citizen' ? '010 **** *****' : role == 'agency' ? 'rep@civildef.gov.eg' : role == 'officer' ? 'AO-2291' : null,
          last: true,
        ),
      ]);
      bottomW = [
        action(role == 'agency' ? 'إرسال رابط الاستعادة' : 'إرسال الكود', () => run(sendOtp)),
        if (role == 'agency') ...[
          const SizedBox(height: 10),
          QuietButton('رجوع لتسجيل الدخول', () => open('login'), light: true, outlined: true),
        ],
      ];
    } else if (page == 'resetDone') {
      contents.addAll([
        heading('راجع بريدك الرسمي', ''),
        const Text(
          'لو البريد مسجل، هيصلك كود إعادة التعيين خلال دقائق. لا يتم إرسال بريد فعلي في النسخة الحالية؛ الكود يصدر من النظام مباشرة.',
          style: TextStyle(fontSize: 12.5, color: Tf.muted, height: 1.6),
        ),
      ]);
      bottomW = [
        action('إدخال الكود', () => open('resetOtp')),
        const SizedBox(height: 10),
        QuietButton('رجوع لتسجيل الدخول', () => open('login'), light: true, outlined: true),
      ];
    } else if (page == 'newPassword') {
      contents.addAll([
        heading(
          role == 'agency' ? 'كلمة سر جديدة' : 'كلمة مرور جديدة',
          role == 'agency' ? 'استخدم 8 أحرف على الأقل، مع أرقام ورموز.' : 'اختار كلمة مرور من 8 أحرف على الأقل',
        ),
        Text(
          role == 'agency' ? 'استخدم 8 أحرف على الأقل، مع أرقام ورموز.' : 'اختار كلمة مرور من 8 أحرف على الأقل',
          style: const TextStyle(fontSize: 12.5, color: Tf.muted, height: 1.6),
        ),
        const SizedBox(height: 12),
        field('password', 'كلمة المرور', ltr: true, password: true),
        field(
          'confirm',
          'تأكيد كلمة المرور',
          ltr: true,
          password: true,
          last: true,
        ),
        action(
          'حفظ',
          () => run(() async {
            if (!verified) throw ApiError('أكد الكود الأول', 403);
            if (value('confirm') != value('password')) throw ApiError('تأكيد كلمة السر لا يطابقها', 400);
            await Api.call('POST', '/auth/reset', {
              'identifier': value('identifier'),
              'password': value('password'),
            });
            _timer?.cancel();
            if (!context.mounted) return;
            await Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (ctx) => ResultScreen(
                ok: true,
                title: 'تم تغيير كلمة السر',
                subtitle: role == 'agency' ? 'سجل دخول حساب جهتك بكلمة السر الجديدة' : 'سجّل دخول بالكلمة الجديدة',
                actionLabel: 'تسجيل الدخول',
                onAction: () {
                  Navigator.of(ctx).pop();
                  open('login');
                },
              ),
            ));
          }),
        ),
      ]);
    } else if (page == 'pending') {
      contents.addAll([
        heading('طلبك قيد المراجعة', 'تقدر تسجّل دخول بعد موافقة الأدمن.'),
        action('تسجيل الدخول', () => open('login')),
      ]);
    }
    return PopScope(
      canPop: _pages.isEmpty && f.history.isEmpty,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) back();
      },
      child: Scaffold(
        backgroundColor: Tf.cream,
        appBar: index == 0 && page.isEmpty
            ? null
            : AppBar(
                backgroundColor: Colors.transparent,
                toolbarHeight: 72,
                title: Text(_barTitle, maxLines: 2, style: TextStyle(fontSize: (role == 'officer' || role == 'admin') && page != 'login' ? 26 : 20, fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', 800)], height: 1.25)),
                leading: IconButton(
                  tooltip: 'رجوع',
                  icon: Container(
                    width: 32,
                    height: 32,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [BoxShadow(color: Color(0x1F000000), blurRadius: 8, offset: Offset(0, 2))],
                    ),
                    child: const Icon(Icons.chevron_left, size: 22, color: Color(0xFF1B1612)),
                  ),
                  onPressed: busy ? null : back,
                ),
              ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: 460, minHeight: constraints.maxHeight - 40),
                  child: IntrinsicHeight(child: AutofillGroup(
                    child: Form(
                      key: _key,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ...contents,
                          const Spacer(),
                          const SizedBox(height: 12),
                          ...bottomW,
                          if (busy)
                            const Padding(
                              padding: EdgeInsets.all(16),
                              child: Center(child: CircularProgressIndicator()),
                            ),
                          if (error != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 16),
                              child: Semantics(
                                liveRegion: true,
                                child: Text(
                                  error!,
                                  style: TextStyle(
                                    color: Theme.of(context).colorScheme.error,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  )),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Splash halo: reddish-orange radial glow behind the logo whose brightness
/// breathes (prototype recording: ~+/-30 percent, ~2.6s cycle).
class _PulsingHalo extends StatefulWidget {
  const _PulsingHalo();
  @override
  State<_PulsingHalo> createState() => _PulsingHaloState();
}

class _PulsingHaloState extends State<_PulsingHalo> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, __) {
      final tri = 1 - (1 - 2 * _c.value).abs();
      final pulse = 0.55 * (0.75 + 0.5 * tri);
      return DecoratedBox(decoration: BoxDecoration(gradient: RadialGradient(center: const Alignment(0, -0.22), radius: 0.55, colors: [const Color(0xFFE8570F).withValues(alpha: pulse), const Color(0x00E8570F)])));
    },
  );
}
