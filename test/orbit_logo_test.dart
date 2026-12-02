import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terraflare/logo.dart';

Widget _wrap(double w) => MaterialApp(
      home: Scaffold(
        backgroundColor: const Color(0xFF12100E),
        body: Center(child: TfOrbitLogo(width: w)),
      ),
    );

void main() {
  testWidgets('orbit dot stays beneath the flame on the front arc', (tester) async {
    await tester.pumpWidget(_wrap(140));
    await tester.pump(const Duration(milliseconds: 1175)); // t=0.25: bottom arc, still under the flame (user review Dec 2)
    await expectLater(find.byType(TfOrbitLogo), matchesGoldenFile('goldens/orbit_front.png'));
  });

  testWidgets('orbit dot back half is hidden behind flame', (tester) async {
    await tester.pumpWidget(_wrap(140));
    await tester.pump(const Duration(milliseconds: 3450)); // t~0.734: top arc, dot fully hidden behind flame (verified 0 white px)
    await expectLater(find.byType(TfOrbitLogo), matchesGoldenFile('goldens/orbit_back.png'));
  });

  testWidgets('orbit dot emerging at right end', (tester) async {
    await tester.pumpWidget(_wrap(140));
    await tester.pump(const Duration(milliseconds: 2350)); // t=0.50: right end
    await expectLater(find.byType(TfOrbitLogo), matchesGoldenFile('goldens/orbit_edge.png'));
  });
}
