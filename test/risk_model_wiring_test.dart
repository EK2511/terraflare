import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terraflare/design.dart';

Map<String, dynamic> fakeRisk() => {
  'model': 'logistic-0.25deg-grid-30d-5y',
  'regions': {
    'القاهرة الكبرى': {'p30': 0.9, 'level': 'مرتفع', 'n30': 5, 'n1y': 100, 'cells': 3},
    'المعادي': {'p30': null, 'level': 'منخفض', 'n30': 0, 'n1y': 0},
    'المنيا': {'p30': 0.4, 'level': 'متوسط', 'n30': 2, 'n1y': 50, 'cells': 2},
  },
};

void main() {
  testWidgets('risk model estimate always carries the not-official label', (t) async {
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: Text(kRiskModelLabel))));
    expect(find.text(kRiskModelLabel), findsOneWidget);
    expect(kRiskModelLabel, contains('ليس تحذيرًا رسميًا'));
  });

  test('topRiskRegions sorts by p30 and drops null-activity regions', () {
    final top = topRiskRegions(fakeRisk());
    expect(top.map((e) => e.key).toList(), ['القاهرة الكبرى', 'المنيا']);
    expect(topRiskText(fakeRisk()), contains('القاهرة الكبرى · المنيا'));
    expect(topRiskText(fakeRisk()), contains('ترتيب نسبي'));
    expect(topRiskText(fakeRisk()), isNot(contains('%')), reason: 'relative ranking, never raw probabilities');
    expect(riskRank(fakeRisk(), 'القاهرة الكبرى'), 1);
    expect(riskRank(fakeRisk(), 'المنيا'), 2);
    expect(riskRank(fakeRisk(), 'المعادي'), 0);
    expect(riskRankFor(fakeRisk(), 'مدينة نصر، القاهرة الكبرى'), 1);
    expect(topRiskText(fakeRisk()), isNot(contains('المعادي')));
  });

  test('riskRegionFor matches free-text areas, null stays honest', () {
    final risk = fakeRisk();
    expect(riskRegionFor(risk, 'مدينة نصر، القاهرة الكبرى')?['level'], 'مرتفع');
    expect(riskRegionText(riskRegionFor(risk, 'المعادي، شارع 9')), 'لا نشاط مسجل تاريخيًا');
    expect(riskRegionText(riskRegionFor(risk, 'أسوان الجديدة')), 'خارج مناطق النموذج المسمّاة');
    expect(riskRegionFor(null, 'أي مكان'), isNull);
  });
}
