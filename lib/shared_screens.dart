import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'design.dart';
import 'platform/perm_stub.dart' if (dart.library.js_interop) 'platform/perm_web.dart' as perm;

/// Dark full-screen status page used by the permission and preview frames.
class DarkStatusScreen extends StatelessWidget {
  final IconData icon;
  final String title, subtitle, primary;
  final String? secondary, note;
  final bool green, red;
  final VoidCallback? onPrimary;
  final VoidCallback? onSecondary;
  const DarkStatusScreen({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.primary,
    required this.onPrimary,
    this.secondary,
    this.onSecondary,
    this.note,
    this.green = false,
    this.red = false,
  });
  @override
  Widget build(BuildContext context) {
    final a = green ? const Color(0xFF2FCB8F) : red ? const Color(0xFFE5486A) : Tf.orangeA;
    final b = green ? const Color(0xFF1A966B) : red ? const Color(0xFFC2304A) : Tf.orangeB;
    // PDF dark frames, sampled: green body #0E1B16 with a #1C5C43 top glow
    // (fades out by ~1/3 height); warm body #12100E with a #4D200C top glow.
    final glow = green ? const Color(0xFF1E6B4D) : red ? const Color(0xFF4D1226) : const Color(0xFF55230E);
    return Scaffold(
      backgroundColor: green ? const Color(0xFF0E1B16) : const Color(0xFF12100E),
      body: Container(
        decoration: BoxDecoration(
          gradient: RadialGradient(center: const Alignment(0, -1), radius: 1.3, colors: [glow, glow.withValues(alpha: 0)]),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, c) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: c.maxHeight - 42),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(height: c.maxHeight * .08),
                      Center(
                        child: Stack(alignment: Alignment.center, children: [
                          for (final r in const [(190.0, .13), (152.0, .20)])
                            Container(width: r.$1, height: r.$1, decoration: BoxDecoration(shape: BoxShape.circle, color: a.withValues(alpha: r.$2))),
                          Container(
                            width: 104,
                            height: 104,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(colors: [a, b], begin: Alignment.topRight, end: Alignment.bottomLeft),
                              boxShadow: [BoxShadow(color: a.withValues(alpha: .35), blurRadius: 32)],
                            ),
                            child: Icon(icon, color: Colors.white, size: 48),
                          ),
                        ]),
                      ),
                      const SizedBox(height: 28),
                      Text(title, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900, fontVariations: [FontVariation('wght', 900)])),
                      const SizedBox(height: 10),
                      Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(color: Tf.muted, fontSize: 13.5, height: 1.6)),
                      if (note != null) ...[
                        const SizedBox(height: 12),
                        Text(note!, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFF2B36B), fontSize: 12.5, height: 1.6)),
                      ],
                      const Spacer(),
                      const SizedBox(height: 24),
                      GradientButton(primary, onPrimary),
                      if (secondary != null) ...[
                        const SizedBox(height: 10),
                        QuietButton(secondary!, onSecondary, outlined: true),
                      ],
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

/// Location permission page. Asks the platform for real permission when the
/// platform supports it, and says plainly when it does not.
class LocationPermissionScreen extends StatefulWidget {
  const LocationPermissionScreen({super.key});
  @override
  State<LocationPermissionScreen> createState() => _LocationPermissionState();
}

class _LocationPermissionState extends State<LocationPermissionScreen> {
  String state = 'ask';
  bool busy = false;
  Future<void> allow() async {
    setState(() => busy = true);
    final r = await perm.requestLocationPermission();
    if (!mounted) return;
    if (r == 'granted') {
      (await SharedPreferences.getInstance()).setBool('tf.loc.granted', true);
      if (!mounted) return;
      Navigator.of(context).pop('granted');
    } else {
      setState(() {
        state = r == 'denied' ? 'blocked' : 'unsupported';
        busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (state == 'ask') {
      return DarkStatusScreen(
        icon: Icons.location_on_outlined,
        title: 'الموقع بيسرّع الإنقاذ',
        subtitle: 'بنستخدمه لتحديد الحريق وإرسال تنبيهات قريبة منك.',
        primary: busy ? 'جارٍ الطلب...' : 'السماح بالموقع',
        onPrimary: busy ? null : allow,
        secondary: 'مش دلوقتي',
        onSecondary: () => Navigator.of(context).pop('skipped'),
      );
    }
    final blocked = state == 'blocked';
    return DarkStatusScreen(
      icon: Icons.wrong_location_outlined,
      title: 'الموقع مقفول',
      subtitle: 'هتدخل الموقع يدوي ومش هتوصلك تنبيهات تلقائية.',
      note: blocked
          ? 'غيّر إذن الموقع من إعدادات المتصفح أو الجهاز لو حابب تفعّله.'
          : 'الجهاز أو المتصفح ده مش بيدعم طلب إذن الموقع من التطبيق.',
      primary: 'فتح الإعدادات',
      onPrimary: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('افتح إعدادات الجهاز أو المتصفح يدويًا. التطبيق مش قادر يفتحها من هنا.'),
      )),
      secondary: 'كمّل بدون',
      onSecondary: () => Navigator.of(context).pop('skipped'),
    );
  }
}

class NotificationPermissionScreen extends StatefulWidget {
  const NotificationPermissionScreen({super.key});
  @override
  State<NotificationPermissionScreen> createState() => _NotificationPermissionState();
}

class _NotificationPermissionState extends State<NotificationPermissionScreen> {
  String? result;
  bool busy = false;
  Future<void> enable() async {
    setState(() => busy = true);
    final r = await perm.requestNotificationPermission();
    if (!mounted) return;
    if (r == 'granted') {
      Navigator.of(context).pop('granted');
    } else {
      setState(() {
        result = r;
        busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => DarkStatusScreen(
    icon: Icons.notifications_none,
    title: 'فعّل الإشعارات',
    subtitle: 'التنبيهات الحرجة لازم توصلك فورًا.',
    note: result == null
        ? 'الإشعارات هنا جوه التطبيق بس. الإشعارات الفورية على الجهاز مش متاحة في النسخة دي.'
        : (result == 'denied' ? 'الإذن مرفوض. تقدر تغيّره من إعدادات المتصفح.' : 'الجهاز ده مش بيدعم إشعارات النظام من التطبيق.'),
    primary: busy ? 'جارٍ الطلب...' : 'تفعيل',
    onPrimary: busy ? null : enable,
    secondary: 'لاحقًا',
    onSecondary: () => Navigator.of(context).pop('skipped'),
  );
}

/// Green interactive previews from the supplied design. Nothing is sent or dialed.
/// First-run permission sequence for citizens (location, then notifications).
Future<void> runFirstRunPermissions(BuildContext context) async {
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getBool('tf.perm.seen') ?? false) return;
  await prefs.setBool('tf.perm.seen', true);
  if (!context.mounted) return;
  final nav = Navigator.of(context);
  await nav.push(MaterialPageRoute<String>(builder: (_) => const LocationPermissionScreen()));
  if (!context.mounted) return;
  await nav.push(MaterialPageRoute<String>(builder: (_) => const NotificationPermissionScreen()));
}
