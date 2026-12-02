import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:terraflare/api.dart';
import 'package:terraflare/roles.dart';

Widget _page() => MaterialApp(
      theme: ThemeData(appBarTheme: const AppBarTheme(titleTextStyle: TextStyle(fontSize: 24))),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: DataPage(title: 'عنوان', load: () async => {}, content: (c, d, r) => [const Text('x')]),
      ),
    );

void main() {
  setUp(() => Api.client = MockClient((r) async => http.Response(jsonEncode({}), 200, headers: {'content-type': 'application/json; charset=utf-8'})));
  for (final role in ['citizen', 'officer', 'agency', 'admin', 'firefighter', 'ems']) {
    testWidgets('DataPage uses the PDF app bar (28px, no refresh) for $role', (t) async {
      Api.user = {'role': role};
      await t.pumpWidget(_page());
      await t.pumpAndSettle();
      expect(find.byTooltip('تحديث'), findsNothing);
      expect(t.widget<Text>(find.text('عنوان')).style?.fontSize, 28);
    });
  }
}
