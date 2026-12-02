import 'package:flutter/material.dart';
import 'api.dart';
import 'design.dart';
import 'admin_flow.dart' show adminBar;

TextStyle _w(double s, [int w = 800]) => TextStyle(fontSize: s, fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', w.toDouble())]);

/// Admin "حسابي" (a05): name, role, e-mail, language, notifications, logout.
/// 2FA is not offered because the backend has no second factor.
class AdminAccountPage extends StatefulWidget {
  final Future<void> Function() onLogout;
  const AdminAccountPage({super.key, required this.onLogout});
  @override
  State<AdminAccountPage> createState() => _AdminAccountState();
}

class _AdminAccountState extends State<AdminAccountPage> {
  Map<String, dynamic>? u;
  String? err;
  String tfa = 'unavailable';
  @override
  void initState() {
    super.initState();
    Api.call('GET', '/me').then((d) {
      if (mounted) setState(() { u = Map<String, dynamic>.from(d['user'] as Map); tfa = '${d['twoFactorMode'] ?? 'unavailable'}'; });
    }).catchError((Object e) {
      if (mounted) setState(() => err = '$e');
    });
  }

  Widget _row(String k, Widget v) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(children: [Text(k, style: const TextStyle(color: Tf.muted, fontSize: 13)), const Spacer(), v]),
      );

  @override
  Widget build(BuildContext c) {
    final prefs = (u?['prefs'] as Map?) ?? {};
    return Scaffold(
      appBar: adminBar('حسابي'),
      body: SafeArea(
        child: err != null
            ? Center(child: Text(err!))
            : u == null
                ? const Center(child: CircularProgressIndicator())
                : Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Container(
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 10, offset: Offset(0, 3))]),
                        child: Column(children: [
                          _row('الاسم', Text('${u!['name'] ?? ''}', style: _w(14))),
                          const Divider(height: 1),
                          _row('البريد', Text('${u!['email'] ?? ''}', textDirection: TextDirection.ltr, style: _w(13, 700))),
                          const Divider(height: 1),
                          _row('الأمان', tfa == 'enabled' ? Row(mainAxisSize: MainAxisSize.min, children: [Container(width: 22, height: 22, decoration: const BoxDecoration(color: Color(0xFFDDF5E8), shape: BoxShape.circle), child: const Icon(Icons.check, size: 14, color: Color(0xFF1F8A63))), const SizedBox(width: 8), Text('مفعّل 2FA', style: _w(14))]) : Text(tfa == 'demo' ? '2FA تجريبي · بدون إرسال فعلي' : 'غير متاح · قناة الإرسال غير مُعدّة', style: const TextStyle(fontSize: 12, color: Tf.muted))),
                          const Divider(height: 1),
                          InkWell(onTap: () => Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => const AdminLanguagePage())), child: _row('اللغة', Text('العربية', style: _w(14)))),
                        ]),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 10, offset: Offset(0, 3))]),
                        child: Row(children: [
                          Text('الإشعارات', style: _w(14)),
                          const Spacer(),
                          Switch(
                            value: prefs['alerts'] != false,
                            activeThumbColor: Colors.white,
                            activeTrackColor: const Color(0xFFC2542A),
                            onChanged: (v) async {
                              try {
                                await Api.call('PUT', '/me/prefs', {'prefs': {'alerts': v}});
                                setState(() => u = {...u!, 'prefs': {...prefs, 'alerts': v}});
                              } catch (e) {
                                if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text('$e')));
                              }
                            },
                          ),
                        ]),
                      ),
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text('تُحفظ على الحساب. الإشعارات خارج التطبيق غير موصولة.', style: TextStyle(color: Tf.muted, fontSize: 11)),
                      ),
                      const Spacer(),
                      QuietButton('تسجيل الخروج', widget.onLogout, light: true),
                    ]),
                  ),
      ),
    );
  }
}


/// PDF a20: the interface ships in Arabic only.
class AdminLanguagePage extends StatelessWidget {
  const AdminLanguagePage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: adminBar('لغة الواجهة'),
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Spacer(flex: 2),
          const Text('لغة الواجهة', textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, fontVariations: [FontVariation('wght', 900)])),
          const SizedBox(height: 16),
          const Text('العربية', textAlign: TextAlign.center, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          const Text('هذه النسخة مخصصة للواجهة العربية واتجاه القراءة من اليمين لليسار.', textAlign: TextAlign.center, style: TextStyle(color: Tf.muted, fontSize: 13, height: 1.6)),
          const Spacer(flex: 5),
          GradientButton('رجوع', () => Navigator.of(context).pop()),
        ]),
      ),
    ),
  );
}
