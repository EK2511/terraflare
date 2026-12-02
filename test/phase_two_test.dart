import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:terraflare/api.dart';
import 'package:terraflare/officer.dart' as officer_lib;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terraflare/roles.dart';

Widget app(Widget child)=>MaterialApp(theme:ThemeData(fontFamily:'Cairo'),home:Directionality(textDirection:TextDirection.rtl,child:child));
void main(){
 duplicateUiTests();
 setUp((){Api.token='t';Api.user={'id':'u','role':'citizen'};});
 tearDown((){Api.client.close();Api.client=http.Client();});
 testWidgets('dynamic list uses loading error retry empty and populated states',(tester)async{
 final pending=Completer<http.Response>();Api.client=MockClient((r)=>pending.future);
 await tester.pumpWidget(app(const IncidentList(role:'citizen',own:true)));await tester.pump();expect(find.byType(CircularProgressIndicator),findsOneWidget);
 pending.complete(http.Response('{}',500));await tester.pumpAndSettle();expect(find.text('إعادة المحاولة'),findsOneWidget);
 Api.client=MockClient((r)async=>http.Response('{"incidents":[]}',200));await tester.tap(find.text('إعادة المحاولة'));await tester.pumpAndSettle();expect(find.text('مفيش بلاغات لسه'),findsOneWidget);
 Api.client=MockClient((r)async=>http.Response(jsonEncode({'incidents':[{'id':'i','seq':1042,'area':'القاهرة','status':'new'}]}),200,headers:{'content-type':'application/json; charset=utf-8'}));await tester.drag(find.byType(Scrollable).first,const Offset(0,500));await tester.pumpAndSettle();expect(find.textContaining('#1042'),findsOneWidget);await tester.pumpWidget(const SizedBox.shrink());
 });
 testWidgets('report fields survive keyboard-sized viewport without overflow',(tester)async{
 tester.view.physicalSize=const Size(320,480);tester.view.devicePixelRatio=1;addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
 await tester.pumpWidget(app(const ReportForm()));await tester.pumpAndSettle();await tester.enterText(find.byType(TextFormField).first,'عنوان طويل لاختبار التخطيط');await tester.ensureVisible(find.text('مراجعة وتأكيد'));await tester.pump();expect(tester.takeException(),isNull);await tester.pumpWidget(const SizedBox.shrink());
 });
 testWidgets('report text draft round trip',(tester)async{
 SharedPreferences.setMockInitialValues({});await tester.pumpWidget(app(const ReportForm()));await tester.pumpAndSettle();await tester.enterText(find.byType(TextFormField).first,'saved area');await tester.ensureVisible(find.text('حفظ مسودة'));await tester.tap(find.text('حفظ مسودة'));await tester.pumpAndSettle();await tester.enterText(find.byType(TextFormField).first,'changed');await tester.ensureVisible(find.text('استعادة المسودة'));await tester.tap(find.text('استعادة المسودة'));await tester.pumpAndSettle();expect(tester.widget<TextFormField>(find.byType(TextFormField).first).controller!.text,'saved area');await tester.pumpWidget(const SizedBox.shrink());
 });
 testWidgets('task history and next action derive from API status',(tester)async{
 Api.user={'id':'u','role':'ems'};Api.client=MockClient((r)async=>http.Response(jsonEncode({'dispatch':{'id':'d','status':'requested','incident':{'seq':1042,'area':'المنطقة'},'history':[]}}),200,headers:{'content-type':'application/json; charset=utf-8'}));
 await tester.pumpWidget(app(const TaskDetail(id:'d',role:'ems')));await tester.pumpAndSettle();expect(find.text('قبول المهمة'),findsOneWidget);expect(find.text('رفض المهمة مع السبب'),findsOneWidget);await tester.pumpWidget(const SizedBox.shrink());
 });
}

void duplicateUiTests() {
  for (final size in [const Size(360, 800), const Size(390, 844), const Size(800, 1280)]) {
    testWidgets('officer verify shows similar-report candidates ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
      tester.view.physicalSize = size; tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize); addTearDown(tester.view.resetDevicePixelRatio);
      final d = {
        'incident': {'id': 'i2', 'seq': 1055, 'lat': 29.9605, 'lon': 31.2572, 'area': 'المعادي شارع 9', 'type': 'حريق', 'notes': 'دخان', 'status': 'new', 'severity': 'medium', 'confidence': null, 'createdAt': '2026-12-02T06:20:00Z'},
        'nearby': 1,
        'duplicates': [
          {'id': 'i1', 'seq': 1054, 'score': 80, 'distanceM': 44, 'ageMin': 20, 'textPct': 33},
        ],
      };
      await tester.pumpWidget(MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: officer_lib.OfficerVerify(d: d))));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('بلاغات مشابهة محتملة'), findsOneWidget);
      await tester.scrollUntilVisible(find.textContaining('#1054 · تشابه 80%'), 200);
      expect(find.textContaining('#1054 · تشابه 80%'), findsOneWidget);
      expect(find.text('دمج'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
  testWidgets('officer verify without candidates shows no similar-report card', (tester) async {
    tester.view.physicalSize = const Size(390, 844); tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize); addTearDown(tester.view.resetDevicePixelRatio);
    final d = {
      'incident': {'id': 'i3', 'seq': 1060, 'lat': 30.1, 'lon': 31.6, 'area': 'التجمع', 'type': 'حريق', 'notes': '', 'status': 'new', 'severity': 'low', 'confidence': null, 'createdAt': '2026-12-02T07:00:00Z'},
      'nearby': 0, 'duplicates': <dynamic>[],
    };
    await tester.pumpWidget(MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: officer_lib.OfficerVerify(d: d))));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('بلاغات مشابهة محتملة'), findsNothing);
  });
}
