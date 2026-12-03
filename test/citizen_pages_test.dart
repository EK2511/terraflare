import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terraflare/api.dart';
import 'package:terraflare/citizen_report.dart';


final _pngBytes = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5EQlJggg==');
class _FakeRes extends Fake implements HttpClientResponse {
  @override int get statusCode => 200;
  @override int get contentLength => -1;
  @override HttpClientResponseCompressionState get compressionState => HttpClientResponseCompressionState.notCompressed;
  @override StreamSubscription<List<int>> listen(void Function(List<int>)? onData, {Function? onError, void Function()? onDone, bool? cancelOnError}) => Stream<List<int>>.value(_pngBytes).listen(onData, onError: onError, onDone: onDone, cancelOnError: cancelOnError);
}
class _FakeHeaders extends Fake implements HttpHeaders {
  @override void add(String name, Object value, {bool preserveHeaderCase = false}) {}
}
class _FakeReq extends Fake implements HttpClientRequest {
  @override HttpHeaders get headers => _FakeHeaders();
  @override Future<HttpClientResponse> close() async => _FakeRes();
  @override void add(List<int> d) {}
}
class _FakeHttp extends Fake implements HttpClient {
  @override set autoUncompress(bool v) {}
  @override Future<HttpClientRequest> getUrl(Uri url) async => _FakeReq();
  @override Future<void> close({bool force = false}) async {}
}
class _TilesOverrides extends HttpOverrides {
  @override HttpClient createHttpClient(SecurityContext? context) => _FakeHttp();
}

void main() {
  setUpAll(() => HttpOverrides.global = _TilesOverrides());
  for (final size in [const Size(360, 800), const Size(390, 844), const Size(800, 1280)]) {
    testWidgets('citizen pages ${size.width.toInt()}x${size.height.toInt()}: no overflow with long data', (tester) async {
      SharedPreferences.setMockInitialValues({});
      Api.token = 't';
      Api.user = {'id': 'c', 'role': 'citizen', 'name': 'اسم مواطن طويل جدا لاختبار العرض في الشاشة الصغيرة'};
      const long = 'منطقة تجريبية طويلة جدا لاختبار التفاف النص في بطاقات المواطن على الشاشات الصغيرة';
      final inc = {'id': 'i', 'seq': 1042, 'area': long, 'status': 'dispatched', 'type': 'حريق مبنى', 'severity': 'high', 'createdAt': '2026-12-01T10:00:00Z', 'reporterId': 'c', 'history': [{'at': '2026-12-01T10:00:00Z', 'status': 'new'}, {'at': '2026-12-01T10:05:00Z', 'status': 'dispatched'}]};
      Api.client = MockClient((r) async {
        final p = r.url.path;
        Map body = {};
        if (p == '/api/incidents') body = {'incidents': [inc]};
        if (p == '/api/incidents/i') body = {'incident': inc, 'dispatches': [{'kind': 'ems', 'status': 'enroute', 'teamName': long}]};
        if (p == '/api/alerts') body = {'alerts': [{'id': 'a', 'title': long, 'area': long, 'severity': 'high', 'body': long}]};
        if (p == '/api/stats') body = {'total': 3, 'closed': 0, 'daily': [for (var k = 0; k < 30; k++) {'day': '2026-11-${(k + 1).toString().padLeft(2, '0')}', 'count': k % 5 == 0 ? 1 : 0}]};
        if (p == '/api/analysis/mine') body = {'analyses': []};
        if (p == '/api/firms/series') body = {'regions': ['المعادي'], 'bounds': {'المعادي': [29.93, 29.99, 31.24, 31.30], 'القاهرة': [29.94, 30.36, 31.20, 31.47]}, 'groups': {'القاهرة': ['المعادي']}};
        if (p == '/api/me') body = {'user': {'id': 'c', 'name': 'م', 'prefs': {}}};
        if (p == '/api/risk/egypt') body = {'regions': {'المعادي': {'p30': .999, 'score': 84, 'level': 'مرتفع'}, 'حلوان': {'p30': 1.0, 'score': 82, 'level': 'مرتفع'}, 'مدينة نصر': {'p30': 1.0, 'score': 37, 'level': 'مرتفع'}, 'القاهرة': {'p30': .98, 'score': 66, 'level': 'مرتفع'}}};
        return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
      });
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final pages = <Widget>[const CitizenHome(), const CitizenMyReports(), const CitizenTrack(id: 'i'), const CitizenAlerts(), const CitizenSafety(), const CitizenAlertSettings(), CitizenAccount(onLogout: () async {}), const CitizenStats(), const CitizenAiRegions(), const CitizenAiHow(), const CitizenAiMap()];
      await tester.pumpWidget(const MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: CitizenStats())));
      await tester.pumpAndSettle();
      expect(find.text('طلب تحليل جديد'), findsOneWidget);
      await tester.tap(find.text('طلب تحليل جديد'));
      await tester.pumpAndSettle();
      expect(find.text('المحافظة'), findsOneWidget);
      expect(find.text('المنطقة'), findsWidgets);
      await tester.tap(find.text('التالي'));
      await tester.pumpAndSettle();
      expect(find.text('مكان بعينه'), findsOneWidget, reason: 'design r9c6 exact-place step');
      await tester.tap(find.text('التالي'));
      await tester.pumpAndSettle();
      expect(find.text('7 أيام'), findsOneWidget, reason: 'design r9c7 duration and data step');
      for (final w in pages) {
        await tester.pumpWidget(MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: w)));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '${w.runtimeType}');
      }
    });
  }
}
