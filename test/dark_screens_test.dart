import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:terraflare/shared_screens.dart';

Future<void> _loadFonts() async {
  final cairo = FontLoader('Cairo')..addFont(rootBundle.load('assets/fonts/Cairo.ttf'));
  final inter = FontLoader('Inter')..addFont(rootBundle.load('assets/fonts/Inter.ttf'));
  await cairo.load();
  await inter.load();
  // Best-effort: real icon glyphs in goldens when the SDK font is findable.
  for (final root in [Platform.environment['FLUTTER_ROOT'], '${Platform.environment['HOME'] ?? ''}/sdk/flutter335']) {
    if (root == null || root.isEmpty) continue;
    final f = File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (f.existsSync()) {
      final icons = FontLoader('MaterialIcons')..addFont(f.readAsBytes().then((b) => b.buffer.asByteData()));
      await icons.load();
      break;
    }
  }
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('dark status green (success) matches PDF glow', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(theme: ThemeData(fontFamily: 'Cairo'), home: DarkStatusScreen(icon: Icons.check, title: 'التقرير جاهز', subtitle: 'هنبعتلك إشعار بالنتيجة', primary: 'عرض النتائج', secondary: 'تحليلاتي', green: true, onPrimary: () {})));
    await tester.pumpAndSettle();
    await expectLater(find.byType(DarkStatusScreen), matchesGoldenFile('goldens/dark_status_green.png'));
  });

  testWidgets('dark status warm (permission/preview) matches PDF glow', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(theme: ThemeData(fontFamily: 'Cairo'), home: DarkStatusScreen(icon: Icons.notifications_outlined, title: 'فعّل الإشعارات', subtitle: 'عشان توصلك التنبيهات', primary: 'سماح', secondary: 'لاحقًا', onPrimary: () {})));
    await tester.pumpAndSettle();
    await expectLater(find.byType(DarkStatusScreen), matchesGoldenFile('goldens/dark_status_warm.png'));
  });
}
