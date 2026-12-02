import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terraflare/api.dart';
import 'package:terraflare/auth.dart';
import 'package:terraflare/flow.dart';
import 'package:terraflare/main.dart';
import 'package:terraflare/design.dart' show GradientButton;
import 'package:terraflare/roles.dart';

void main() {
  setUp(() { SharedPreferences.setMockInitialValues({}); Api.token = null; Api.user = null; });
  tearDown(() { Api.client.close(); Api.client = http.Client(); });
  test('login persists JSON session, restores it, and logout clears it', () async {
    Api.client = MockClient((r) async => http.Response(jsonEncode(r.url.path.endsWith('login') ? {'token': 'test-token', 'user': {'role': 'citizen', 'name': 'Test'}} : {'ok': true}), 200));
    await Api.login('test', 'password');
    Api.token = null; Api.user = null;
    await Api.restoreSession();
    expect(Api.token, 'test-token'); expect(Api.user!['role'], 'citizen');
    await Api.logout(); await Api.restoreSession();
    expect(Api.token, isNull); expect(Api.user, isNull);
  });
  test('all HTTP verbs preserve method and body', () async {
    for (final verb in ['GET', 'POST', 'PUT', 'DELETE']) {
      Api.client = MockClient((r) async { expect(r.method, verb); if (verb != 'GET') expect(jsonDecode(r.body)['value'], 1); return http.Response('{}', 200); });
      await Api.call(verb, '/test', {'value': 1});
    }
  });
  test('invalid JSON and server errors become Arabic ApiError', () async {
    Api.client = MockClient((r) async => http.Response('not json', 200));
    await expectLater(Api.call('GET', '/test'), throwsA(isA<ApiError>().having((e) => e.message, 'message', contains('غير صالح'))));
    Api.client = MockClient((r) async => http.Response(jsonEncode({'error': 'مرفوض'}), 403, headers: {'content-type': 'application/json; charset=utf-8'}));
    await expectLater(Api.call('POST', '/test'), throwsA(isA<ApiError>().having((e) => e.code, 'code', 403)));
  });
  test('network, socket and timeout errors are handled', () async {
    for (final err in [http.ClientException('offline'), const SocketException('offline'), TimeoutException('slow')]) {
      Api.client = MockClient((r) async => throw err);
      await expectLater(Api.call('DELETE', '/test'), throwsA(isA<ApiError>().having((e) => e.code, 'code', 0)));
    }
  });
  testWidgets('a hanging request reaches the real 15 second deadline', (tester) async {
    Api.client = MockClient((r) => Completer<http.Response>().future);
    final result = expectLater(Api.call('GET', '/slow'), throwsA(isA<ApiError>().having((e) => e.message, 'message', contains('اتأخر'))));
    await tester.pump(const Duration(seconds: 15));
    await result;
  });
  test('corrupt saved session is discarded', () async {
    SharedPreferences.setMockInitialValues({'terraflare.session.v1': 'broken'});
    await Api.restoreSession(); expect(Api.token, isNull);
  });
  test('expired restored session clears storage but offline keeps it', () async {
    Api.token = 'old'; Api.user = {'role': 'citizen'};
    await Api.persistSession();
    Api.client = MockClient((r) async => http.Response('{}', 401));
    await Api.validateRestoredSession();
    expect(Api.token, isNull);
    Api.token = 'offline'; Api.user = {'role': 'citizen'};
    Api.client = MockClient((r) async => throw http.ClientException('offline'));
    await Api.validateRestoredSession();
    expect(Api.token, 'offline');
  });
  test('native entry history returns to the previous location', () {
    final f=AppFlow();f.go(const Loc('shared',11));f.go(const Loc('citizen',0));f.back();expect(f.loc,const Loc('shared',11));f.back();expect(f.loc,const Loc('shared',0));
  });
  testWidgets('responsive auth, field direction and password toggle at 320px', (tester) async {
    tester.view.physicalSize = const Size(320, 640); tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize); addTearDown(tester.view.resetDevicePixelRatio);
    final f = AppFlow()..loc = const Loc('shared', 11);
    await tester.pumpWidget(TerraFlareApp(f)); await tester.pumpAndSettle();
    await tester.tap(find.text('المواطن')); await tester.pumpAndSettle();
    expect(find.byType(AuthScreen), findsOneWidget);
    final inputs = tester.widgetList<TextField>(find.byType(TextField)).toList();
    expect(inputs.length, 2); expect(inputs.every((e) => e.textDirection == TextDirection.ltr && e.textAlign == TextAlign.left), isTrue);
    expect(inputs[1].obscureText, isTrue);
    await tester.ensureVisible(find.byTooltip('إظهار كلمة المرور')); await tester.tap(find.byTooltip('إظهار كلمة المرور')); await tester.pump();
    expect(tester.widgetList<TextField>(find.byType(TextField)).last.obscureText, isFalse);
    expect(tester.takeException(), isNull);
    await tester.binding.handlePopRoute(); await tester.pumpAndSettle();
    expect(find.text('تحديد الصلاحية'), findsOneWidget);
    await tester.tap(find.text('المواطن')); await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('إنشاء حساب جديد')); await tester.tap(find.text('إنشاء حساب جديد')); await tester.pumpAndSettle();
    expect(tester.widgetList<TextField>(find.byType(TextField)).first.textDirection, TextDirection.rtl);
    await tester.ensureVisible(find.text('إرسال الكود')); await tester.pump(); expect(tester.takeException(), isNull);
  });
  testWidgets('after logout, Back from the role picker returns to the welcome screen (create account / login)', (tester) async {
    tester.view.physicalSize = const Size(390, 844); tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize); addTearDown(tester.view.resetDevicePixelRatio);
    final f = AppFlow()..go(const Loc('citizen', 0));
    f.toRolePicker();
    await tester.pumpWidget(TerraFlareApp(f)); await tester.pumpAndSettle();
    expect(find.text('تحديد الصلاحية'), findsOneWidget);
    await tester.tap(find.text('المواطن')); await tester.pumpAndSettle();
    await tester.binding.handlePopRoute(); await tester.pumpAndSettle();
    expect(find.text('تحديد الصلاحية'), findsOneWidget);
    await tester.binding.handlePopRoute(); await tester.pumpAndSettle();
    expect('${f.loc.sec}/${f.loc.i} ${f.history.length}', 'shared/4 0');
    expect(find.text('إنشاء حساب'), findsWidgets);
    expect(find.descendant(of: find.byType(GradientButton), matching: find.text('إنشاء حساب')), findsOneWidget);
  });
  testWidgets('finder-based login opens the native authenticated role', (tester) async {
    Api.client = MockClient((r) async => http.Response(jsonEncode({'token': 't', 'user': {'role': 'citizen', 'name': 'Test'}}), 200));
    final f = AppFlow()..loc = const Loc('shared', 11);
    await tester.pumpWidget(TerraFlareApp(f)); await tester.pumpAndSettle();
    await tester.tap(find.text('المواطن')); await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), '01012344821'); await tester.enterText(find.byType(TextFormField).at(1), 'Citizen#1234');
    await tester.ensureVisible(find.descendant(of: find.byType(GradientButton), matching: find.text('تسجيل الدخول'))); await tester.runAsync(() async { await tester.tap(find.descendant(of: find.byType(GradientButton), matching: find.text('تسجيل الدخول'))); await Future<void>.delayed(const Duration(milliseconds: 250)); }); await tester.pumpAndSettle();
    expect(find.text('تم تسجيل الدخول'), findsOneWidget);
    await tester.runAsync(() async { await tester.tap(find.text('ابدأ')); await Future<void>.delayed(const Duration(milliseconds: 250)); }); await tester.pumpAndSettle();
    expect(f.loc, const Loc('citizen', 0));
    expect(find.byType(RoleHome, skipOffstage: false), findsOneWidget);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100))); await tester.pumpAndSettle();
    expect(find.text('الموقع بيسرّع الإنقاذ'), findsOneWidget);
    await tester.tap(find.text('مش دلوقتي')); await tester.pumpAndSettle();
    expect(find.text('فعّل الإشعارات'), findsOneWidget);
    await tester.tap(find.text('لاحقًا')); await tester.pumpAndSettle();
    expect(find.text('فعّل الإشعارات'), findsNothing);
    expect(find.byType(RoleHome), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('saved-session validation shows loading UI instead of blocking runApp', (tester) async {
    Api.token = 'saved'; Api.user = {'role': 'citizen'};
    final pending = Completer<http.Response>();
    Api.client = MockClient((r) => pending.future);
    final f = AppFlow();
    await tester.pumpWidget(TerraFlareApp(f, restoreSession: true)); await tester.pump();
    expect(find.text('جاري استعادة الجلسة...'), findsOneWidget);
    pending.complete(http.Response('{}', 401));
    await tester.pump(); await tester.pumpAndSettle();
    expect(find.text('جاري استعادة الجلسة...'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('splash alone advances on timer', (tester) async {
    final f = AppFlow();
    await tester.pumpWidget(TerraFlareApp(f)); await tester.pump(const Duration(milliseconds: 2300));
    expect(f.loc, const Loc('shared', 1)); await tester.pump(const Duration(seconds: 5)); expect(f.loc, const Loc('shared', 1));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
