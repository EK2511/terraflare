import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terraflare/design.dart';
import 'package:terraflare/admin_flow.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terraflare/api.dart';
import 'package:terraflare/admin_maint.dart';
import 'package:terraflare/main.dart';
import 'package:terraflare/flow.dart';
import 'package:terraflare/roles.dart';
import 'package:terraflare/management.dart';
import 'package:terraflare/agency.dart';
import 'package:terraflare/admin_logs.dart';
import 'package:terraflare/admin_health.dart';
import 'package:terraflare/admin_settings.dart';

Map<String,dynamic> payload(String path){
 final user={'id':'target','name':'اسم حساب طويل لاختبار العرض','email':'person@example.com','role':'agency','status':'pending','phone':'01012345678'};
 final incident={'id':'i','seq':1042,'area':'منطقة تجريبية طويلة للاختبار','notes':'وصف حادث طويل يلتف على أكثر من سطر','status':'verified','severity':'high','history':[]};
 if(path=='/api/admin/users')return {'users':[user]};
 if(path=='/api/admin/settings')return {'settings':{'alertRadiusKm':5,'confidenceHigh':80,'confidenceMedium':50,'confidenceLow':30}};
 if(path=='/api/admin/audit')return {'audit':[{'id':'a','action':'user.approve','detail':'account decision','at':'2026-12-01T00:00:00Z','actor':'u'}]};
 if(path=='/api/admin/backups')return {'backups':[]};
 if(path=='/api/agency/report')return {'incidents':1,'dispatches':1,'closedDispatches':0,'resources':1,'coordination':[]};
 if(path=='/api/resources')return {'resources':[{'id':'r','type':'معدات إطفاء','quantity':2,'notes':'طلب تجريبي','status':'accepted'}]};
 if(path=='/api/alerts')return {'alerts':[{'id':'a','title':'تنبيه تجريبي','body':'تفاصيل طويلة لاختبار التخطيط','area':'القاهرة','severity':'high'}]};
 if(path=='/api/notifications')return {'notifications':[]};
 if(path=='/api/agency/summary')return {'incidents':1,'closed':0,'pendingResources':1};
 if(path=='/api/dispatches')return {'dispatches':[]};
 if(path.startsWith('/api/incidents/'))return {'incident':incident,'dispatches':[]};
 if(path=='/api/incidents')return {'incidents':[incident]};
 if(path=='/api/me')return {'user':user};
 return {'uptimeSec':60,'users':2,'incidents':1,'open':1,'ok':true};
}
void main(){
 setUp((){SharedPreferences.setMockInitialValues({});Api.token='token';Api.user={'id':'self','role':'admin','name':'المسؤول'};Api.client=MockClient((r)async=>http.Response(jsonEncode(payload(r.url.path)),200,headers:{'content-type':'application/json; charset=utf-8'}));});
 tearDown((){Api.client.close();Api.client=http.Client();});
 for(final size in [const Size(360,800),const Size(390,844),const Size(800,1280)]){
 testWidgets('responsive native pages ${size.width.toInt()}x${size.height.toInt()}',(tester)async{
  tester.view.physicalSize=size;tester.view.devicePixelRatio=1;addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
  final pages=<Widget>[const HealthPage(),const AccountsOverview(),const RegistrationRequests(),const UsersPage(),const AuditPage(),const SettingsPage(),const AgencyDashboard(),const SearchIncidents(),const AgencyResources(),const AgencyAlerts(),const OperationsReport(),const MaintenancePage(),const SystemHealthPage(),const ApiComponentsPage(),const DatabasePage(),SettingsHub(maintenance:()=>const MaintenancePage()),const AlertThresholdsPage(),const ReportForm(),const AlertForm(),const IncidentList(role:'citizen',own:true,dashboard:true),const TaskList(role:'ems')];
  for(final page in pages){
   await tester.pumpWidget(MaterialApp(home:Directionality(textDirection:TextDirection.rtl,child:page)));await tester.pumpAndSettle();expect(tester.takeException(),isNull,reason:page.runtimeType.toString());
   final scroll=find.byType(SingleChildScrollView);if(scroll.evaluate().isNotEmpty){await tester.drag(scroll.first,const Offset(0,-500));await tester.pumpAndSettle();expect(tester.takeException(),isNull,reason:'scrolled ${page.runtimeType}');}
   await tester.pumpWidget(const SizedBox.shrink());
  }
 });
 }
 testWidgets('account search filter and bottom sheet use native finders',(tester)async{
 await tester.pumpWidget(const MaterialApp(home:Directionality(textDirection:TextDirection.rtl,child:UsersPage())));await tester.pumpAndSettle();
 await tester.tap(find.byIcon(Icons.search));await tester.pumpAndSettle();await tester.enterText(find.byType(TextField),'not-found');await tester.pumpAndSettle();expect(find.text('لا نتائج'),findsOneWidget);expect(find.text('مسح البحث'),findsOneWidget);
 await tester.enterText(find.byType(TextField),'');await tester.pumpAndSettle();await tester.tap(find.widgetWithText(ChoiceChip,'الكل'));await tester.pumpAndSettle();
 await tester.tap(find.text('اسم حساب طويل لاختبار العرض'));await tester.pumpAndSettle();expect(find.text('آخر دخول'),findsOneWidget);expect(find.text('حذف الحساب'),findsOneWidget);
 await tester.binding.handlePopRoute();await tester.pumpAndSettle();expect(find.text('آخر دخول'),findsNothing);
 });

 for(final size in [const Size(360,800),const Size(390,844),const Size(800,1280)]){
 testWidgets('agency requirements estimate card ${size.width.toInt()}x${size.height.toInt()}: rules estimate plus real requests, no overflow',(tester)async{
  tester.view.physicalSize=size;tester.view.devicePixelRatio=1;addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
  Api.client=MockClient((r)async{
   final p=r.url.path;
   if(p=='/api/agency/requests')return http.Response(jsonEncode({'requests':[{'id':'rq1','incidentId':'i','type':'خزانات مياه','quantity':3,'status':'accepted','notes':''}]}),200,headers:{'content-type':'application/json; charset=utf-8'});
   if(p=='/api/agency/incidents/i/requirements-estimate')return http.Response(jsonEncode({'estimate':{'items':[{'type':'مركبات إطفاء إضافية','quantity':2},{'type':'وحدة إسعاف','quantity':2},{'type':'خزانات مياه','quantity':1}],'basis':{'severity':'high','riskLevel':'high'},'rules':'v1-fixed-rules'}}),200,headers:{'content-type':'application/json; charset=utf-8'});
   return http.Response(jsonEncode(payload(p)),200,headers:{'content-type':'application/json; charset=utf-8'});
  });
  await tester.pumpWidget(const MaterialApp(home:Directionality(textDirection:TextDirection.rtl,child:AgencyRequirements(incident:{'id':'i','seq':1042,'area':'المعادي، شارع 9'}))));
  await tester.pumpAndSettle();expect(tester.takeException(),isNull);
  expect(find.text('تقدير مبدئي بقواعد ثابتة، بناءً على نوع الحادث وشدته ومستوى خطر الموقع.'),findsOneWidget);
  expect(find.text('مركبات إطفاء إضافية (2)'),findsOneWidget);
  expect(find.textContaining('خزانات مياه'),findsWidgets);
  expect(find.text('الاحتياجات دي طلبات الفرق المسجّلة على الحادث، مش توقعات ذكاء اصطناعي.'),findsOneWidget);
  await tester.pumpWidget(const SizedBox.shrink());
 });
 }
 testWidgets('agency requirements estimate unavailable stays honest',(tester)async{
  tester.view.physicalSize=const Size(390,844);tester.view.devicePixelRatio=1;addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
  Api.client=MockClient((r)async{
   if(r.url.path=='/api/agency/requests')return http.Response(jsonEncode({'requests':[]}),200,headers:{'content-type':'application/json; charset=utf-8'});
   if(r.url.path.contains('requirements-estimate'))return http.Response(jsonEncode({'error':'x'}),503,headers:{'content-type':'application/json; charset=utf-8'});
   return http.Response(jsonEncode(payload(r.url.path)),200,headers:{'content-type':'application/json; charset=utf-8'});
  });
  await tester.pumpWidget(const MaterialApp(home:Directionality(textDirection:TextDirection.rtl,child:AgencyRequirements(incident:{'id':'i','seq':1,'area':'منطقة'}))));
  await tester.pumpAndSettle();expect(tester.takeException(),isNull);
  expect(find.text('تقدير المتطلبات غير متاح حاليًا.'),findsOneWidget);
  expect(find.text('لا توجد طلبات موارد مسجّلة على الحادث.'),findsOneWidget);
 });
 for(final size in [const Size(360,800),const Size(390,844),const Size(800,1280)]){
 testWidgets('agency forecast page ${size.width.toInt()}x${size.height.toInt()}: monthly predictions, trend, no overflow',(tester)async{
  tester.view.physicalSize=size;tester.view.devicePixelRatio=1;addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
  Api.user={'id':'self','role':'agency','name':'اختبار'};
  Api.client=MockClient((r)async{
   if(r.url.path=='/api/firms/forecast')return http.Response(jsonEncode({'generatedAt':'2026-12-03T00:00:00Z','basis':{'years':6,'dataThrough':'2026-12-01','source':'أرشيف FIRMS المحلي (VIIRS/MODIS)','method':'متوسط نفس الشهر عبر السنوات معدّلًا بوتيرة آخر 3 شهور'},'thisMonth':{'ym':'2026-12','label':'ديسمبر','predicted':4015,'histAvg':4524,'soFar':60},'nextMonth':{'ym':'2027-01','label':'يناير','predicted':4903,'histAvg':5524},'trend':'rising','deltaPct':22,'confidence':{'level':'high','note':'مبني على تباين 5 سنوات من بيانات نفس الشهر'}}),200,headers:{'content-type':'application/json; charset=utf-8'});
   return http.Response(jsonEncode(payload(r.url.path)),200,headers:{'content-type':'application/json; charset=utf-8'});
  });
  await tester.pumpWidget(const MaterialApp(home:Directionality(textDirection:TextDirection.rtl,child:AgencyForecastPage())));
  await tester.pumpAndSettle();expect(tester.takeException(),isNull);
  expect(find.text('توقعات الحرائق'),findsOneWidget);
  expect(find.text('4015'),findsOneWidget);
  expect(find.text('4903'),findsOneWidget);
  expect(find.textContaining('تصاعدي'),findsWidgets);
  expect(find.text('مرتفعة'),findsOneWidget);
  final scroll=find.byType(ListView);if(scroll.evaluate().isNotEmpty){await tester.drag(scroll.first,const Offset(0,-500));await tester.pumpAndSettle();expect(tester.takeException(),isNull);}
  expect(find.text('التوقع تقدير إحصائي من البيانات التاريخية، وليس رصدًا لحظيًا.'),findsOneWidget);
  await tester.pumpWidget(const SizedBox.shrink());
 });
 }
 testWidgets('agency forecast unavailable stays honest',(tester)async{
  tester.view.physicalSize=const Size(390,844);tester.view.devicePixelRatio=1;addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
  Api.user={'id':'self','role':'agency','name':'اختبار'};
  Api.client=MockClient((r)async{
   if(r.url.path=='/api/firms/forecast')return http.Response(jsonEncode({'error':'x'}),503,headers:{'content-type':'application/json; charset=utf-8'});
   return http.Response(jsonEncode(payload(r.url.path)),200,headers:{'content-type':'application/json; charset=utf-8'});
  });
  await tester.pumpWidget(const MaterialApp(home:Directionality(textDirection:TextDirection.rtl,child:AgencyForecastPage())));
  await tester.pumpAndSettle();expect(tester.takeException(),isNull);
  expect(find.text('التوقعات غير متاحة حاليًا.'),findsOneWidget);
 });
 testWidgets('agency resource form persists via API and returns safely',(tester)async{
 String? submitted;Api.client=MockClient((r)async{if(r.method=='POST')submitted=r.url.path;return http.Response(jsonEncode(payload(r.url.path)),200,headers:{'content-type':'application/json; charset=utf-8'});});
 await tester.pumpWidget(const MaterialApp(home:Directionality(textDirection:TextDirection.rtl,child:AgencyResources())));await tester.pumpAndSettle();await tester.tap(find.text('تسجيل توفير الموارد'));await tester.pumpAndSettle();await tester.enterText(find.byType(TextFormField),'تم توفير المعدات');await tester.tap(find.text('مراجعة وتأكيد'));await tester.pumpAndSettle();await tester.tap(find.text('تأكيد'));await tester.pumpAndSettle();expect(submitted,'/api/agency/resources/r/fulfill');expect(find.byType(SubmitPage),findsNothing);
 });
 testWidgets('admin and agency authenticate into native management shell',(tester)async{
 for(final section in ['admin','agency']){Api.user={'id':'self','role':section,'name':'اختبار'};final f=AppFlow()..loc=Loc(section,0);await tester.pumpWidget(TerraFlareApp(f));await tester.pumpAndSettle();expect(find.byType(ManagementHome),findsOneWidget);expect(find.byType(PillNav),findsOneWidget);await tester.pumpWidget(const SizedBox.shrink());}
 });

 for(final approve in [true,false]){
 testWidgets('registration request ${approve?'approval':'rejection'} flow calls the API and shows the result screen',(tester)async{
  tester.view.physicalSize=const Size(360,800);tester.view.devicePixelRatio=1;addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
  final calls=<String>[];
  Api.client=MockClient((r)async{if(r.method!='GET')calls.add('${r.method} ${r.url.path} ${r.body}');return http.Response(jsonEncode(payload(r.url.path)),200,headers:{'content-type':'application/json; charset=utf-8'});});
  await tester.pumpWidget(const MaterialApp(home:Directionality(textDirection:TextDirection.rtl,child:RegistrationRequests())));await tester.pumpAndSettle();
  await tester.tap(find.text('اسم حساب طويل لاختبار العرض'));await tester.pumpAndSettle();expect(find.text('تفاصيل الطلب'),findsOneWidget);
  if(approve){
   await tester.tap(find.text('الموافقة وتعيين الدور'));await tester.pumpAndSettle();await tester.tap(find.text('فريق إطفاء'));await tester.pumpAndSettle();await tester.tap(find.text('تأكيد الموافقة'));await tester.pumpAndSettle();
   expect(find.text('تمت الموافقة'),findsOneWidget);expect(calls.any((c)=>c.startsWith('PUT /api/admin/users/target/role')&&c.contains('firefighter')),isTrue);expect(calls.any((c)=>c.startsWith('POST /api/admin/users/target/decision')&&c.contains('approve')),isTrue);
  }else{
   await tester.tap(find.text('رفض الطلب'));await tester.pumpAndSettle();await tester.tap(find.text('مستند غير صالح'));await tester.pumpAndSettle();await tester.tap(find.text('تأكيد الرفض'));await tester.pumpAndSettle();
   expect(find.text('تم رفض الطلب'),findsOneWidget);expect(calls.any((c)=>c.contains('/decision')&&c.contains('reject')&&c.contains('مستند غير صالح')),isTrue);
  }
  expect(tester.takeException(),isNull);
 });
 }

 testWidgets('rejected saved session shows the session ended screen and continues to login',(tester)async{
  tester.view.physicalSize=const Size(360,800);tester.view.devicePixelRatio=1;addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
  Api.client=MockClient((r)async=>http.Response(jsonEncode({'error':'expired'}),401,headers:{'content-type':'application/json; charset=utf-8'}));
  Api.token='old';Api.user={'id':'u','role':'citizen','name':'x'};Api.sessionEnded=false;
  await tester.pumpWidget(TerraFlareApp(AppFlow(),restoreSession:true));await tester.pumpAndSettle();
  expect(find.text('انتهت الجلسة'),findsOneWidget);expect(Api.user,isNull);
  await tester.tap(find.text('تسجيل الدخول'));await tester.pumpAndSettle();expect(find.text('تحديد الصلاحية'),findsOneWidget);expect(tester.takeException(),isNull);
 });
}
