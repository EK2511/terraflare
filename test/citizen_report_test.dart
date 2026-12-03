import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terraflare/api.dart';
import 'package:terraflare/citizen_report.dart';

void main() {
  for (final size in [const Size(360, 800), const Size(390, 844), const Size(800, 1280)]) {
    testWidgets('citizen report wizard ${size.width.toInt()}x${size.height.toInt()}: steps, no overflow, real POST', (tester) async {
      SharedPreferences.setMockInitialValues({});
      Api.token = 't';
      Api.user = {'id': 'c', 'role': 'citizen', 'name': 'م'};
      Map? sent;
      Api.client = MockClient((r) async {
        if (r.method == 'POST' && r.url.path == '/api/incidents') {
          sent = jsonDecode(r.body) as Map;
          return http.Response(jsonEncode({'incident': {'id': 'INC-1'}}), 201, headers: {'content-type': 'application/json'});
        }
        return http.Response('{}', 200, headers: {'content-type': 'application/json'});
      });
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: CitizenReportWizard())));
      await tester.pumpAndSettle();
      expect(find.text('تحديد الموقع'), findsWidgets);
      // Manual path: only the area field is shown; coordinate fields stay hidden.
      expect(find.byType(TextField), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'المعادي');
      await tester.pumpAndSettle();
      await tester.tap(find.text('التالي'));
      await tester.pumpAndSettle();
      expect(find.text('تفاصيل الحريق'), findsWidgets);
      await tester.tap(find.text('التالي'));
      await tester.pumpAndSettle();
      expect(find.text('صور وفيديو'), findsWidgets);
      await tester.tap(find.text('كمّل بدون وسائط'));
      await tester.pumpAndSettle();
      expect(find.text('مراجعة وإرسال'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('إرسال البلاغ'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(sent?['area'], 'المعادي');
      expect(sent?['lat'], isNull, reason: 'manual report carries no coordinates');
      expect(find.text('تم إرسال البلاغ'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('citizen report wizard with map/GPS coordinates: auto-filled read-only, POST carries them', (tester) async {
    SharedPreferences.setMockInitialValues({});
    Api.token = 't';
    Api.user = {'id': 'c', 'role': 'citizen', 'name': 'م'};
    Map? sent;
    Api.client = MockClient((r) async {
      if (r.method == 'POST' && r.url.path == '/api/incidents') {
        sent = jsonDecode(r.body) as Map;
        return http.Response(jsonEncode({'incident': {'id': 'INC-1'}}), 201, headers: {'content-type': 'application/json'});
      }
      return http.Response('{}', 200, headers: {'content-type': 'application/json'});
    });
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: CitizenReportWizard(prefillLat: 29.96, prefillLon: 31.25))));
    await tester.pumpAndSettle();
    expect(find.text('29.96000'), findsOneWidget);
    expect(find.text('31.25000'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'المعادي');
    await tester.pumpAndSettle();
    await tester.tap(find.text('التالي'));
    await tester.pumpAndSettle();
    expect(find.text('تفاصيل الحريق'), findsWidgets);
    await tester.tap(find.text('التالي'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('كمّل بدون وسائط'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إرسال البلاغ'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(sent?['lat'], 29.96);
    expect(sent?['lon'], 31.25);
    expect(find.text('تم إرسال البلاغ'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  analysisResultViews();
}

/// Regression: /api/firms/series returns weekly as [{from,count}] objects.
/// View 1 used to cast them to num and die on a gray screen in release.
void analysisResultViews() {
  for (final size in [const Size(360, 800), const Size(390, 844), const Size(800, 1280)]) {
    for (final view in [0, 1, 2]) {
      testWidgets('citizen analysis result view $view ${size.width.toInt()}x${size.height.toInt()} renders, no overflow', (tester) async {
        SharedPreferences.setMockInitialValues({});
        Api.token = 't';
        Api.user = {'id': 'c', 'role': 'citizen', 'name': 'م'};
        Api.client = MockClient((r) async {
          if (r.url.path == '/api/firms/series') {
            return http.Response(jsonEncode({
              'region': 'المعادي', 'days': 30, 'total': 12,
              'daily': [for (var i = 0; i < 30; i++) {'date': '2026-11-${(i + 1).toString().padLeft(2, '0')}', 'count': i % 3}],
              'weekly': [for (var i = 0; i < 5; i++) {'from': '2026-11-0${i + 1}', 'count': i + 1}],
              'peakDay': {'date': '2026-11-16', 'count': 4},
              'avgPerDay': 0.4,
              'thisMonth': {'count': 12, 'deltaPct': 20},
              'lastMonth': {'count': 10, 'deltaPct': -10},
              'forecast': {'p30': 0.4, 'level': 'متوسط'},
              'source': 'أرشيف FIRMS المحلي (VIIRS/MODIS)',
            }), 200, headers: {'content-type': 'application/json'});
          }
          return http.Response('{}', 200, headers: {'content-type': 'application/json'});
        });
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: CitizenAnalysisResult(region: 'المعادي', view: view))));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text(view == 0 ? 'المعادي · 30 يوم' : (view == 1 ? 'أعداد الحرائق' : 'التغير عبر الزمن')), findsWidgets);
      });
    }
  }

  for (final size in [const Size(360, 800), const Size(390, 844), const Size(800, 1280)]) {
    testWidgets('citizen patterns + key results ${size.width.toInt()}x${size.height.toInt()}: heatmap, findings, no overflow', (tester) async {
      SharedPreferences.setMockInitialValues({});
      Api.token = 't';
      Api.user = {'id': 'c', 'role': 'citizen', 'name': 'م'};
      Api.client = MockClient((r) async => http.Response(jsonEncode({
        'total': 12,
        'daily': [{'date': '2026-12-01', 'count': 12}],
        'weekly': [{'from': '2026-12-01', 'count': 12}],
        'peakDay': {'date': '2026-12-01', 'count': 12},
        'avgPerDay': 0.4,
        'thisMonth': {'count': 12, 'deltaPct': 12},
        'lastMonth': {'count': 9, 'deltaPct': -8},
        'forecast': {'p30': 0.4, 'level': 'متوسط', 'n1y': 100},
        'pattern': [[1, 0, 2, 0, 0], [0, 1, 0, 0, 1], [1, 0, 0, 1, 0], [0, 0, 1, 0, 1], [1, 1, 0, 0, 0], [0, 0, 2, 1, 0], [1, 0, 0, 0, 1]],
      }), 200, headers: {'content-type': 'application/json'}));
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: CitizenPatterns(region: 'المعادي', days: 30))));
      await tester.pumpAndSettle();
      expect(find.text('أكثر نشاط'), findsOneWidget);
      expect(find.textContaining('كل مربع يجمع'), findsNothing, reason: 'no explanatory prose on the heatmap');
      expect(find.text('الفجر'), findsOneWidget);
      expect(find.text('الليل'), findsOneWidget);
      expect(find.text('اثنين'), findsOneWidget);
      expect(find.text('أقل نشاط'), findsOneWidget);
      expect(find.text('أكثر نشاط'), findsOneWidget);
      await tester.tap(find.text('أهم النتائج'));
      await tester.pumpAndSettle();
      expect(find.text('مؤكد'), findsOneWidget);
      expect(find.text('نمط'), findsOneWidget);
    });
  }

  for (final size in [const Size(360, 800), const Size(390, 844), const Size(800, 1280)]) {
    testWidgets('citizen risk forecast, forecast map and empty result ${size.width.toInt()}x${size.height.toInt()}: finders, no overflow', (tester) async {
      SharedPreferences.setMockInitialValues({});
      Api.token = 't';
      Api.user = {'id': 'c', 'role': 'citizen', 'name': 'م'};
      Map<String, dynamic> series(int total) => {'total': total, 'daily': [], 'weekly': [], 'avgPerDay': 0, 'thisMonth': {'count': 0, 'deltaPct': null}, 'lastMonth': {'count': 0, 'deltaPct': null}, 'pattern': []};
      Api.client = MockClient((r) async {
        final body = r.url.path == '/api/risk/egypt'
            ? {'regions': {'المعادي': {'p30': 1.0, 'level': 'مرتفع'}, 'شبرا': {'p30': null, 'level': 'منخفض'}, 'الهرم': {'p30': 0.4, 'level': 'متوسط'}}}
            : r.url.path == '/api/firms/series' && r.url.queryParameters['region'] == null
                ? {'regions': ['المعادي'], 'bounds': {'المعادي': [29.93, 30.03, 31.22, 31.32], 'شبرا': [30.05, 30.15, 31.2, 31.3], 'الهرم': [29.95, 30.05, 31.08, 31.2]}}
                : r.url.path == '/api/analysis/mine' ? {'analyses': []} : series(0);
        return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
      });
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Future<void> show(Widget w) async {
        await tester.pumpWidget(MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: w)));
        await tester.pumpAndSettle();
      }
      await show(const CitizenRiskForecast(region: 'المعادي'));
      expect(find.text('خطورة متوقعة عالية'), findsOneWidget);
      expect(find.text('المرتبة #1 بين المناطق في تقدير النشاط خلال 30 يوم (ترتيب نسبي).'), findsOneWidget, reason: 'relative ranking, never raw probabilities');
      expect(find.textContaining('%'), findsNothing, reason: 'no raw percentages on the forecast screen');
      expect(find.text('تفعيل تنبيهات المنطقة'), findsOneWidget);
      await show(const CitizenRiskForecast(region: 'شبرا'));
      expect(find.text('التوقع غير متاح'), findsOneWidget);
      await show(const CitizenAiMap());
      expect(find.text('رجوع ›'), findsOneWidget);
      expect(find.text('توقعاتي السابقة'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('كيف بيشتغل التوقع؟'), findsOneWidget, reason: 'design r9c4 third button');
      await show(const CitizenAnalysisResult(region: 'المعادي', days: 7));
      expect(find.text('مفيش حرائق مرصودة'), findsOneWidget);
      expect(find.text('نتائج التحليل'), findsOneWidget);
      expect(find.text('تحليل جديد'), findsOneWidget);
    });
  }

  testWidgets('citizen analyzing interstitial reaches the ready screen with real calls', (tester) async {
    SharedPreferences.setMockInitialValues({});
    Api.token = 't';
    Api.user = {'id': 'c', 'role': 'citizen', 'name': 'م'};
    var posted = false;
    Api.client = MockClient((r) async {
      if (r.method == 'POST' && r.url.path == '/api/analysis') posted = true;
      if (r.url.path == '/api/risk/egypt') {
        return http.Response(jsonEncode({'regions': {'المعادي': {'p30': .999, 'score': 84, 'level': 'مرتفع'}}}), 200, headers: {'content-type': 'application/json'});
      }
      if (r.url.path == '/api/firms/series') {
        return http.Response(jsonEncode({'bounds': {'المعادي': [29.93, 29.99, 31.24, 31.30]}}), 200, headers: {'content-type': 'application/json'});
      }
      return http.Response(jsonEncode({'analysis': {'id': 'AN-1'}, 'total': 0, 'daily': [], 'weekly': []}), r.method == 'POST' ? 201 : 200, headers: {'content-type': 'application/json'});
    });
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: CitizenAnalyzing(kind: 'forecast', region: 'المعادي', days: 30))));
    await tester.pump();
    expect(find.text('جاري حساب التوقع'), findsOneWidget);
    expect(find.text('جلب بيانات الأقمار'), findsOneWidget);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(posted, isTrue);
    expect(find.textContaining('توقع الحرائق'), findsWidgets, reason: 'submit lands on the prediction results, not the old analysis');
  });

  testWidgets('analysis request lands on the analysis result, not the prediction', (tester) async {
    SharedPreferences.setMockInitialValues({});
    Api.token = 't';
    Api.user = {'id': 'c', 'role': 'citizen', 'name': 'م'};
    var posted = false;
    Api.client = MockClient((r) async {
      if (r.method == 'POST' && r.url.path == '/api/analysis') posted = true;
      if (r.url.path == '/api/risk/egypt') {
        return http.Response(jsonEncode({'regions': {'المعادي': {'p30': .999, 'score': 84, 'level': 'مرتفع'}}}), 200, headers: {'content-type': 'application/json'});
      }
      if (r.url.path == '/api/firms/series') {
        return http.Response(jsonEncode({'bounds': {'المعادي': [29.93, 29.99, 31.24, 31.30]}}), 200, headers: {'content-type': 'application/json'});
      }
      return http.Response(jsonEncode({'analysis': {'id': 'AN-1'}, 'total': 0, 'daily': [], 'weekly': []}), r.method == 'POST' ? 201 : 200, headers: {'content-type': 'application/json'});
    });
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: CitizenAnalyzing(region: 'المعادي', days: 30))));
    await tester.pump();
    expect(find.text('جاري التحليل'), findsOneWidget);
    expect(find.text('جلب بيانات الأقمار'), findsOneWidget);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(posted, isTrue);
    expect(find.text('مفيش حرائق مرصودة'), findsOneWidget, reason: 'analysis kind lands on the analysis result');
    expect(find.textContaining('أعلى المناطق'), findsNothing);
  });
}
