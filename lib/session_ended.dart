import 'package:flutter/material.dart';
import 'design.dart';

/// Cream "session ended" screen from the shared PDF (amber warning, rings,
/// "دخول" button). Shown only when a saved session was rejected by the server.
class SessionEndedScreen extends StatelessWidget {
  final VoidCallback onLogin;
  const SessionEndedScreen({super.key, required this.onLogin});
  @override
  Widget build(BuildContext context) {
    const a = Color(0xFFF5B31B), b = Color(0xFFE08A0A);
    return Scaffold(
      backgroundColor: Tf.cream,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, c) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 28),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: c.maxHeight - 48),
              child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Spacer(flex: 2),
                    Center(
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          for (final r in const [(170.0, .10), (138.0, .18)])
                            Container(
                              width: r.$1,
                              height: r.$1,
                              decoration: BoxDecoration(shape: BoxShape.circle, color: a.withValues(alpha: r.$2)),
                            ),
                          Container(
                            width: 100,
                            height: 100,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(colors: [a, b], begin: Alignment.topRight, end: Alignment.bottomLeft),
                              boxShadow: [BoxShadow(color: Color(0x66F5B31B), blurRadius: 30)],
                            ),
                            child: const Icon(Icons.warning_amber_rounded, color: Colors.white, size: 52),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 26),
                    const Text('انتهت الجلسة', textAlign: TextAlign.center, style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, fontVariations: [FontVariation('wght', 900)], color: Color(0xFF1B1612))),
                    const SizedBox(height: 10),
                    const Text('سجّل دخول تاني للمتابعة', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: Tf.muted)),
                    const Spacer(flex: 5),
                    GradientButton('تسجيل الدخول', onLogin),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
