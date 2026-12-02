import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'flow.dart';
import 'push.dart';
import 'api.dart';
import 'session_ended.dart';
import 'officer.dart';
import 'firefighter.dart';
import 'ems.dart';
import 'auth.dart';
import 'roles.dart';
import 'design.dart' show GradientButton;
import 'management.dart';
import 'admin_flow.dart' show ResultScreen;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Push.init();
  Api.onSession = Push.register;
  await Api.restoreSession();
  runApp(TerraFlareApp(AppFlow(), restoreSession: true));
}

class SessionBootstrap extends StatefulWidget {
  final AppFlow flow;
  const SessionBootstrap(this.flow, {super.key});
  @override
  State<SessionBootstrap> createState() => _SessionBootstrapState();
}

class _SessionBootstrapState extends State<SessionBootstrap> {
  late final Future<void> ready = restore();
  bool abandoned = false;
  bool endedAck = false;
  // Admin PDF a16: an admin session ends after 15 idle minutes (client timer, the server token is revoked too).
  static const _idleSeconds = int.fromEnvironment('ADMIN_IDLE_SECONDS', defaultValue: 900);
  DateTime _lastTouch = DateTime.now();
  Timer? _idleTimer;
  bool idleOut = false;
  @override
  void initState() {
    super.initState();
    _idleTimer = Timer.periodic(const Duration(seconds: 5), (_) async {
      if (Api.user?['role'] != 'admin' || idleOut) return;
      if (DateTime.now().difference(_lastTouch).inSeconds >= _idleSeconds) {
        GradientButton.authRole = 'admin';
        await Api.logout();
        if (mounted) setState(() => idleOut = true);
      }
    });
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    super.dispose();
  }

  Future<void> restore() async {
    await Api.validateRestoredSession();
    if (Api.user == null) return;
    final section = sectionRole.entries
        .where((e) => e.value == Api.user!['role'])
        .firstOrNull
        ?.key;
    if (section == null) {
      await Api.logout();
      return;
    }
    widget.flow.loc = widget.flow.home(section);
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (_) => _lastTouch = DateTime.now(),
    onPointerMove: (_) => _lastTouch = DateTime.now(),
    child: FutureBuilder<void>(
    future: ready,
    builder: (context, state) {
      if (idleOut) {
        return ResultScreen(
          ok: false,
          warn: true,
          light: true,
          topFlex: 1,
          title: 'تم تسجيل الخروج',
          subtitle: 'لأمانك بعد 15 دقيقة خمول',
          actionLabel: 'تسجيل الدخول',
          onAction: () => setState(() {
            idleOut = false;
            _lastTouch = DateTime.now();
            widget.flow.toRolePicker();
          }),
        );
      }
      if (state.connectionState != ConnectionState.done) {
        return const Scaffold(
          body: SafeArea(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 20),
                  Text('جاري استعادة الجلسة...'),
                ],
              ),
            ),
          ),
        );
      }
      if (state.hasError && !abandoned) {
        return Scaffold(
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('تعذر تحميل الجلسة. حاول إعادة تشغيل التطبيق.'),
                    TextButton(
                      onPressed: () async {
                        await Api.logout();
                        if (mounted) {
                          widget.flow.toRolePicker();
                          setState(() {
                            abandoned = true;
                          });
                        }
                      },
                      child: const Text('تسجيل الخروج'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }
      if (Api.sessionEnded && Api.user == null && !endedAck) {
        return SessionEndedScreen(
          onLogin: () => setState(() {
            endedAck = true;
            Api.sessionEnded = false;
            widget.flow.toRolePicker();
          }),
        );
      }
      return FlowScreen(widget.flow);
    },
  ));
}

class TerraFlareApp extends StatelessWidget {
  final AppFlow flow;
  final bool restoreSession;
  const TerraFlareApp(this.flow, {super.key, this.restoreSession = false});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'TerraFlare',
    debugShowCheckedModeBanner: false,
    locale: const Locale('ar', 'EG'),
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: const [Locale('ar', 'EG')],
    builder: (c, w) {
      // Design frames draw a 47px status bar. Native apps have a real status bar there,
      // so keep at least 47. A browser has no status bar inside the page (the browser
      // chrome sits above it), so a phone browser only gets a small inset; the desktop
      // phone-frame preview (index.html adds ?frame=1) keeps the 47px band.
      final mq = MediaQuery.of(c);
      final inFrame = kIsWeb && Uri.base.queryParameters['frame'] == '1';
      final floor = !kIsWeb || inFrame ? 47.0 : 16.0;
      final top = mq.padding.top < floor ? floor : mq.padding.top;
      return MediaQuery(
        data: mq.copyWith(padding: mq.padding.copyWith(top: top), viewPadding: mq.viewPadding.copyWith(top: top < mq.viewPadding.top ? mq.viewPadding.top : top)),
        child: Directionality(textDirection: TextDirection.rtl, child: w!),
      );
    },
    theme: ThemeData(
      fontFamily: 'Cairo',
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme:
          ColorScheme.fromSeed(
            seedColor: const Color(0xFFC2410C),
            brightness: Brightness.light,
          ).copyWith(
            primary: const Color(0xFFC2410C),
            onPrimary: Colors.white,
            surface: const Color(0xFFFFFBF7),
            onSurface: const Color(0xFF1B1612),
          ),
      scaffoldBackgroundColor: const Color(0xFFF7F3EC),
      actionIconTheme: ActionIconThemeData(
        backButtonIconBuilder: (context) => Container(
          width: 32,
          height: 32,
          decoration: const BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: Color(0x1F000000), blurRadius: 8, offset: Offset(0, 2))],
          ),
          child: const Icon(Icons.chevron_left, size: 22, color: Color(0xFF1B1612)),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFFF7F3EC),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 28,
          fontWeight: FontWeight.w800,
          fontVariations: [FontVariation('wght', 800)],
          color: Color(0xFF1B1612),
        ),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 2,
        shadowColor: const Color(0x1F000000),
        margin: const EdgeInsets.symmetric(vertical: 6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: Colors.white,
        selectedColor: const Color(0xFFC84A12),
        labelStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 13),
        secondaryLabelStyle: const TextStyle(color: Colors.white),
        checkmarkColor: Colors.white,
        side: BorderSide.none,
        shape: const StadiumBorder(),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xFFC84A12),
          minimumSize: const Size(0, 54),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', 800)]),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF1B1612),
          side: BorderSide.none,
          minimumSize: const Size(0, 54),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: const Color(0xFF1A1614),
        surfaceTintColor: Colors.transparent,
        indicatorColor: const Color(0xFFE2661F),
        indicatorShape: const StadiumBorder(),
        height: 64,
        iconTheme: WidgetStateProperty.resolveWith((st) => IconThemeData(
          color: st.contains(WidgetState.selected) ? Colors.white : const Color(0xFFA89F95),
        )),
        labelTextStyle: WidgetStateProperty.all(const TextStyle(
          fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', 800)], color: Colors.white)),
      ),
      textTheme: ThemeData.light().textTheme.apply(
        fontFamily: 'Cairo',
        bodyColor: const Color(0xFF1B1612),
        displayColor: const Color(0xFF1B1612),
      ),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(14)),
          borderSide: BorderSide(color: Color(0xFFE6DDD0)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(14)),
          borderSide: BorderSide(color: Color(0xFFE6DDD0)),
        ),
        filled: true,
        fillColor: Colors.white,
      ),
    ),
    home: restoreSession ? SessionBootstrap(flow) : FlowScreen(flow),
  );
}

class FlowScreen extends StatefulWidget {
  final AppFlow flow;
  const FlowScreen(this.flow, {super.key});
  @override
  State<FlowScreen> createState() => _FlowScreenState();
}

class _FlowScreenState extends State<FlowScreen> {
  Timer? _t;
  AppFlow get f => widget.flow;
  @override
  void initState() {
    super.initState();
    f.addListener(_changed);
    _arm();
  }

  void _changed() {
    if (mounted) setState(_arm);
  }

  void _arm() {
    _t?.cancel();
    if (f.loc == const Loc('shared', 0)) {
      _t = Timer(const Duration(milliseconds: 2200), () {
        if (f.loc == const Loc('shared', 0)) f.go(const Loc('shared', 1));
      });
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    f.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (f.loc.sec == 'shared' || Api.user == null) return AuthScreen(f);
    if (f.loc.sec == 'agency' || f.loc.sec == 'admin') return ManagementHome(f);
    if (Api.user?['role'] == 'officer') return OfficerHome(f);
    if (Api.user?['role'] == 'firefighter') return FirefighterHome(f);
    if (Api.user?['role'] == 'ems') return EmsHome(f);
    return RoleHome(f);
  }
}
