import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terraflare/api.dart';
import 'package:terraflare/flow.dart';
import 'package:terraflare/roles.dart';
import 'package:terraflare/main.dart';
import 'package:terraflare/design.dart' show GradientButton;

const _json = {'content-type': 'application/json; charset=utf-8'};

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Api.token = null;
    Api.user = null;
    Api.client = MockClient((r) async {
      final p = r.url.path;
      Map<String, dynamic> b = {};
      if (r.body.isNotEmpty) { try { b = jsonDecode(r.body) as Map<String, dynamic>; } catch (_) {} }
      if (p.endsWith('/auth/otp')) return http.Response(jsonEncode({'ok': true, 'devCode': '4321'}), 200, headers: _json);
      if (p.endsWith('/auth/otp/verify')) {
        if (b['code'] == '4321') return http.Response(jsonEncode({'ok': true}), 200, headers: _json);
        return http.Response(jsonEncode({'error': 'الكود غير صحيح\nباقي محاولتين'}), 400, headers: _json);
      }
      if (p.endsWith('/auth/register')) return http.Response(jsonEncode({'user': {'role': 'citizen', 'name': 'محمد'}, 'pending': false}), 201, headers: _json);
      if (p.endsWith('/auth/login')) {
        if (b['password'] == 'Wrong#123') return http.Response(jsonEncode({'error': 'بيانات الدخول غلط'}), 401, headers: _json);
        return http.Response(jsonEncode({'token': 't', 'user': {'role': 'citizen', 'name': 'محمد'}}), 200, headers: _json);
      }
      if (p.endsWith('/auth/reset')) return http.Response(jsonEncode({'ok': true}), 200, headers: _json);
      return http.Response(jsonEncode({}), 200, headers: _json);
    });
  });

  Future<void> toCitizen(WidgetTester tester) async {
    final f = AppFlow()..loc = const Loc('shared', 11);
    await tester.pumpWidget(TerraFlareApp(f));
    await tester.pumpAndSettle();
    await tester.tap(find.text('المواطن'));
    await tester.pumpAndSettle();
  }

  testWidgets('citizen register: stepper, otp boxes, wrong code counter, rules, success', (tester) async {
    await toCitizen(tester);
    await tester.ensureVisible(find.text('إنشاء حساب جديد'));
    await tester.tap(find.text('إنشاء حساب جديد'));
    await tester.pumpAndSettle();
    expect(find.text('الاسم بالكامل'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).at(0), 'محمد أحمد');
    await tester.enterText(find.byType(TextFormField).at(1), '01012344821');
    await tester.ensureVisible(find.text('إرسال الكود'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async { await tester.tap(find.text('إرسال الكود')); await Future<void>.delayed(const Duration(milliseconds: 200)); });
    await tester.pump();
    expect(find.text('تأكيد الرقم'), findsOneWidget);
    expect(find.textContaining('وضع التطوير: الرمز 4321'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('otp-input-registerOtp')), '0000');
    await tester.pump();
    await tester.ensureVisible(find.text('تأكيد'));
    await tester.runAsync(() async { await tester.tap(find.text('تأكيد')); await Future<void>.delayed(const Duration(milliseconds: 200)); });
    await tester.pump();
    expect(find.text('الكود غير صحيح'), findsWidgets);
    expect(find.textContaining('باقي محاولتين'), findsOneWidget);
    await tester.tap(find.text('حاول تاني'));
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('otp-input-registerOtp')), '4321');
    await tester.pump();
    await tester.ensureVisible(find.text('تأكيد'));
    await tester.runAsync(() async { await tester.tap(find.text('تأكيد')); await Future<void>.delayed(const Duration(milliseconds: 200)); });
    await tester.pump();
    expect(find.text('كلمة السر'), findsWidgets);
    expect(find.text('8 أحرف على الأقل'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).at(0), 'Passw0rd1');
    await tester.pump();
    await tester.enterText(find.byType(TextFormField).at(1), 'Passw0rd1');
    await tester.pump();
    await tester.ensureVisible(find.text('التالي'));
    await tester.runAsync(() async { await tester.tap(find.text('التالي')); await Future<void>.delayed(const Duration(milliseconds: 300)); });
    await tester.pumpAndSettle();
    expect(find.text('تم إنشاء حسابك'), findsOneWidget);
    expect(find.textContaining('أهلًا بيك يا محمد'), findsOneWidget);
    await tester.runAsync(() async { await tester.tap(find.text('ابدأ')); await Future<void>.delayed(const Duration(milliseconds: 300)); });
    await tester.pumpAndSettle();
    expect(find.byType(RoleHome, skipOffstage: false), findsOneWidget);
  });

  testWidgets('citizen login failure and success screens come from the real server response', (tester) async {
    await toCitizen(tester);
    await tester.enterText(find.byType(TextFormField).at(0), '01012344821');
    await tester.enterText(find.byType(TextFormField).at(1), 'Wrong#123');
    await tester.ensureVisible(find.descendant(of: find.byType(GradientButton), matching: find.text('تسجيل الدخول')));
    await tester.runAsync(() async { await tester.tap(find.descendant(of: find.byType(GradientButton), matching: find.text('تسجيل الدخول'))); await Future<void>.delayed(const Duration(milliseconds: 200)); });
    await tester.pump();
    expect(find.text('تعذّر تسجيل الدخول'), findsWidgets);
    await tester.tap(find.text('حاول تاني'));
    await tester.pump();
    await tester.enterText(find.byType(TextFormField).at(1), 'Citizen#1234');
    await tester.ensureVisible(find.descendant(of: find.byType(GradientButton), matching: find.text('تسجيل الدخول')));
    await tester.runAsync(() async { await tester.tap(find.descendant(of: find.byType(GradientButton), matching: find.text('تسجيل الدخول'))); await Future<void>.delayed(const Duration(milliseconds: 200)); });
    await tester.pumpAndSettle();
    expect(find.text('تم تسجيل الدخول'), findsOneWidget);
    await tester.runAsync(() async { await tester.tap(find.text('ابدأ')); await Future<void>.delayed(const Duration(milliseconds: 200)); });
    await tester.pumpAndSettle();
    expect(find.byType(RoleHome, skipOffstage: false), findsOneWidget);
  });

  testWidgets('citizen recovery: otp plus new password then changed screen', (tester) async {
    await toCitizen(tester);
    await tester.tap(find.text('هل نسيت كلمة السر؟'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '01012344821');
    await tester.runAsync(() async { await tester.tap(find.text('إرسال الكود')); await Future<void>.delayed(const Duration(milliseconds: 200)); });
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('otp-input-resetOtp')), '4321');
    await tester.pump();
    await tester.enterText(find.byType(TextFormField).at(0), 'Newpass1');
    await tester.pump();
    await tester.enterText(find.byType(TextFormField).at(1), 'Newpass1');
    await tester.pump();
    await tester.ensureVisible(find.text('حفظ'));
    await tester.runAsync(() async { await tester.tap(find.text('حفظ')); await Future<void>.delayed(const Duration(milliseconds: 300)); });
    await tester.pumpAndSettle();
    expect(find.text('تم تغيير كلمة السر'), findsOneWidget);
    await tester.runAsync(() async { await tester.tap(find.descendant(of: find.byType(GradientButton), matching: find.text('تسجيل الدخول'))); await Future<void>.delayed(const Duration(milliseconds: 200)); });
    await tester.pumpAndSettle();
    expect(find.text('تسجيل الدخول'), findsWidgets);
  });
}
