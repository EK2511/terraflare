import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terraflare/admin_health.dart';

void main() {
  testWidgets('a component in error shows the stopped result screen with a way to the logs', (t) async {
    await t.pumpWidget(MaterialApp(home: ComponentPage({'key': 'db', 'name': 'قاعدة البيانات', 'status': 'error', 'detail': 'تعذّر الكتابة'})));
    expect(find.text('قاعدة البيانات متوقف'), findsOneWidget);
    expect(find.text('تعذّر الكتابة'), findsOneWidget);
    expect(find.text('فتح السجلات'), findsOneWidget);
    expect(find.text('إعادة الفحص'), findsOneWidget);
  });
}
