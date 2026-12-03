import 'package:flutter/material.dart';
import 'api.dart';

/// Design tokens taken from the Figma export (Drive PDFs).
class Tf {
  static const ink = Color(0xFF110F0E);
  static const card = Color(0xFF1F1B18);
  static const line = Color(0xFF3A2A20);
  static const cream = Color(0xFFF7F3EC);
  static const orangeA = Color(0xFFF7853E);
  static const orangeB = Color(0xFFC84A12);
  static const muted = Color(0xFFA89F95);
}

/// Dark screen base with the warm radial glow at the top.
class DarkBase extends StatelessWidget {
  final Widget child;
  final Alignment glowCenter;
  final List<Color>? glowColors;
  final Color? bg;
  const DarkBase({super.key, required this.child, this.glowCenter = const Alignment(0, -1), this.glowColors, this.bg});
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: bg ?? const Color(0xFF12100E),
      gradient: RadialGradient(
        center: glowCenter,
        radius: bg != null ? 0.9 : 1.3,
        colors: glowColors ?? const [Color(0xFF4D200C), Color(0x004D200C)],
      ),
    ),
    child: child,
  );
}

class GradientButton extends StatelessWidget {
  final String text;
  final VoidCallback? onPressed;
  const GradientButton(this.text, this.onPressed, {super.key});
  /// Role of the auth screen being shown before login (per-role PDF palette).
  static String? authRole;
  static const _deepRoles = {'admin', 'firefighter', 'firefighters', 'ems'};
  /// True for roles whose PDFs use the deep palette (admin, firefighter, EMS).
  static bool get deepRole => _deep;
  /// Result screens in every role's PDF use the glow palette and the 126px icon.
  static bool get resultPalette => true;
  static bool get _deep => _deepRoles.contains(Api.user?['role'] ?? authRole);
  @override
  Widget build(BuildContext context) => Opacity(
    opacity: onPressed == null ? .5 : 1,
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: _deep ? const [Color(0xFFCE470E), Color(0xFFC7440D)] : const [Tf.orangeA, Tf.orangeB],
        ),
        boxShadow: [
          BoxShadow(color: _deep ? const Color(0x55C84A12) : const Color(0x55F7853E), blurRadius: 18, offset: Offset(0, 6)),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onPressed,
          child: Container(
            height: 60,
            alignment: Alignment.center,
            child: Text(
              text,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', 800)],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class QuietButton extends StatelessWidget {
  final String text;
  final VoidCallback? onPressed;
  final bool light;
  final bool outlined;
  const QuietButton(this.text, this.onPressed, {super.key, this.light = false, this.outlined = false});
  @override
  Widget build(BuildContext context) => Material(
    color: light ? Colors.white : Tf.card,
    borderRadius: BorderRadius.circular(18),
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onPressed,
      child: Container(
        height: 60,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: light ? null : Border.all(color: outlined ? const Color(0xFF8A4318) : const Color(0xFF2E2621)),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: light ? const Color(0xFF1B1612) : Colors.white,
            fontSize: 15,
            fontWeight: FontWeight.w600, fontVariations: const [FontVariation('wght', 600)],
          ),
        ),
      ),
    ),
  );
}

/// Dark floating pill navigation from the Figma export: icons only, with the
/// selected destination shown as an orange pill holding icon and label.
/// Label shown wherever the trained FIRMS risk model's numbers appear, so a
/// model estimate is never read as an official warning.
const String kRiskModelLabel = 'تقدير نموذج مدرّب على نشاط الحرائق التاريخي (VIIRS/MODIS) — ليس تحذيرًا رسميًا';

/// Fetches the trained risk model output; null when the model is unavailable.
Future<Map<String, dynamic>?> riskModel() async {
  try {
    return await Api.call('GET', '/risk/egypt');
  } catch (_) {
    return null;
  }
}

/// Regions with recorded historical activity, highest estimated risk first.
List<MapEntry<String, Map<String, dynamic>>> topRiskRegions(Map<String, dynamic> risk) {
  final regions = (risk['regions'] as Map?)?.cast<String, dynamic>() ?? {};
  final act = regions.entries
      .where((e) => e.value is Map && (e.value as Map)['p30'] != null)
      .map((e) => MapEntry(e.key, (e.value as Map).cast<String, dynamic>()))
      .toList()
    ..sort((a, b) => (b.value['p30'] as num).compareTo(a.value['p30'] as num));
  return act;
}

/// Display percentage for a model probability; never shows a misleading 100%.
int riskPct(num p) => p >= 0.995 ? 99 : (p * 100).round();

/// One-line summary of the highest-risk named regions, e.g. home / stats cards.
/// Relative ranking only (user decision, Dec 2): never raw probabilities.
String topRiskText(Map<String, dynamic> risk, [int n = 2]) {
  final act = topRiskRegions(risk);
  if (act.isEmpty) return 'لا نشاط مسجل تاريخيًا في مناطق النموذج.';
  return 'الأعلى نشاطًا بين المناطق (ترتيب نسبي): ${act.take(n).map((e) => e.key).join(' · ')}';
}

/// 1-based rank of a named region among regions with recorded activity,
/// highest estimated risk first; 0 when the region has no recorded activity.
int riskRank(Map<String, dynamic> risk, String name) {
  final act = topRiskRegions(risk);
  for (var i = 0; i < act.length; i++) {
    if (act[i].key == name) return i + 1;
  }
  return 0;
}

/// 1-based rank for a free-text area, via the named region covering it.
int riskRankFor(Map<String, dynamic>? risk, String area) {
  if (risk == null) return 0;
  final act = topRiskRegions(risk);
  for (var i = 0; i < act.length; i++) {
    if (area.contains(act[i].key)) return i + 1;
  }
  return 0;
}

/// Finds the named model region covering a free-text area, if any.
Map<String, dynamic>? riskRegionFor(Map<String, dynamic>? risk, String area) {
  final regions = (risk?['regions'] as Map?)?.cast<String, dynamic>();
  if (regions == null) return null;
  for (final e in regions.entries) {
    if (area.contains(e.key)) return (e.value as Map).cast<String, dynamic>();
  }
  return null;
}

/// Human text for one region's 30-day estimate.
String riskRegionText(Map<String, dynamic>? reg, [int rank = 0]) {
  if (reg == null) return 'خارج مناطق النموذج المسمّاة';
  final p = reg['p30'];
  if (p == null) return 'لا نشاط مسجل تاريخيًا';
  return rank > 0 ? '#$rank · ${reg['level']}' : '${reg['level']}';
}

class PillNav extends StatelessWidget {
  final int selected;
  final List<IconData> icons;
  final List<String> labels;
  final ValueChanged<int> onSelected;
  final double height;
  final double hMargin;
  const PillNav({
    super.key,
    required this.selected,
    required this.icons,
    required this.labels,
    required this.onSelected,
    this.height = 60,
    this.hMargin = 14,
  });
  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: EdgeInsets.fromLTRB(hMargin, 0, hMargin, 12),
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: const Color(0xFF1A1614),
          borderRadius: BorderRadius.circular(height / 2),
          boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 18, offset: Offset(0, 6))],
        ),
        child: Row(
          children: [
            for (var i = 0; i < icons.length; i++)
              Expanded(
                // Active slot is twice an inactive slot: matches the design's
                // near-even icon centers while the orange pill stays inside
                // its own slot and never crowds its neighbors.
                flex: i == selected ? 2 : 1,
                child: Semantics(
                  button: true,
                  selected: i == selected,
                  label: labels[i],
                  excludeSemantics: true,
                  onTap: () => onSelected(i),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onSelected(i),
                    child: Center(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        height: height - 16,
                        padding: EdgeInsets.symmetric(horizontal: i == selected ? 10 : 0),
                        decoration: BoxDecoration(
                          color: i == selected ? null : Colors.transparent,
                          gradient: i == selected ? const LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, colors: [Color(0xFFF0813F), Color(0xFFD1531A)]) : null,
                          borderRadius: BorderRadius.circular((height - 16) / 2),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(icons[i], size: height > 60 ? 25 : 23, color: i == selected ? Colors.white : Tf.muted),
                            if (i == selected) ...[
                              const SizedBox(width: 6),
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    labels[i],
                                    maxLines: 1,
                                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', 800)]),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class StatCard extends StatelessWidget {
  final String value, label;
  final Color color;
  const StatCard(this.value, this.label, {super.key, this.color = Tf.orangeB});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 14, offset: Offset(0, 4))],
    ),
    child: Column(
      children: [
        Text(value, style: TextStyle(color: color, fontSize: 30, fontWeight: FontWeight.w900, fontVariations: const [FontVariation('wght', 900)], height: 1.1)),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(color: Tf.muted, fontSize: 12)),
      ],
    ),
  );
}

/// White row card with a coloured edge on the start side, as in the Figma lists.
class EdgeCard extends StatelessWidget {
  final String title;
  final String? subtitle, detail, chip;
  final Color edge, chipColor;
  final VoidCallback? onTap;
  const EdgeCard(
    this.title, {
    super.key,
    this.subtitle,
    this.detail,
    this.chip,
    this.edge = Tf.orangeB,
    this.chipColor = const Color(0xFFFBE4D6),
    this.onTap,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Material(
      color: Colors.white,
      elevation: 2,
      shadowColor: const Color(0x14000000),
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(border: BorderDirectional(start: BorderSide(color: edge, width: 4))),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, fontVariations: [FontVariation('wght', 900)], color: Color(0xFF1B1612))),
                    if (subtitle != null) Text(subtitle!, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, fontVariations: [FontVariation('wght', 700)], color: Tf.muted)),
                    if (detail != null) Text(detail!, style: const TextStyle(fontSize: 11, color: Tf.muted)),
                  ],
                ),
              ),
              if (chip != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(color: chipColor, borderRadius: BorderRadius.circular(12)),
                  child: Text(chip!, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, fontVariations: const [FontVariation('wght', 800)], color: chipColor == const Color(0xFFDDF5E8) ? const Color(0xFF1F8A63) : chipColor == const Color(0xFFFCE0E4) ? const Color(0xFFC2304A) : chipColor == const Color(0xFFEFE8DF) ? const Color(0xFF6B5F55) : Tf.orangeB)),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Vertical rounded bar chart (orange, PDF style). Pure CustomPaint, no deps.
class MiniBarChart extends StatelessWidget {
  final List<(String, num)> items;
  final double height;
  const MiniBarChart(this.items, {super.key, this.height = 120});
  @override
  Widget build(BuildContext context) {
    final mx = items.fold<num>(0, (a, b) => b.$2 > a ? b.$2 : a);
    // With many bars the labels collide on one line, so stagger them on two.
    final stag = items.length > 8;
    return SizedBox(
      height: height,
      child: Row(
        textDirection: TextDirection.ltr,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final (i, it) in items.indexed)
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text('${it.$2}', style: const TextStyle(fontSize: 10, color: Tf.muted)),
                  const SizedBox(height: 3),
                  Container(
                    height: mx == 0 ? 2 : (height - (stag ? 46 : 34)) * (it.$2 / mx).clamp(0.04, 1.0),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                      gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Tf.orangeA, Tf.orangeB]),
                    ),
                  ),
                  const SizedBox(height: 3),
                  SizedBox(
                    height: stag ? 24 : 12,
                    child: Padding(
                      padding: EdgeInsets.only(top: stag && i.isOdd ? 12 : 0),
                      child: FittedBox(fit: BoxFit.scaleDown, child: Text(it.$1, style: const TextStyle(fontSize: 9, color: Tf.muted), maxLines: 1)),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Line chart with soft orange area fill (PDF style). Values are real counts.
class MiniLineChart extends StatelessWidget {
  final List<num> values;
  final double height;
  const MiniLineChart(this.values, {super.key, this.height = 120});
  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: CustomPaint(painter: _LinePainter(values.map((v) => v.toDouble()).toList())),
    ),
  );
}

class _LinePainter extends CustomPainter {
  final List<double> v;
  _LinePainter(this.v);
  @override
  void paint(Canvas p, Size s) {
    if (v.isEmpty) return;
    final mx = v.fold<double>(0, (a, b) => b > a ? b : a);
    double yOf(double x) => s.height - 6 - (mx == 0 ? 0 : (x / mx) * (s.height - 16));
    Offset pt(int i) => Offset(v.length == 1 ? s.width / 2 : i * s.width / (v.length - 1), yOf(v[i]));
    final line = Path()..moveTo(pt(0).dx, pt(0).dy);
    for (var i = 1; i < v.length; i++) { line.lineTo(pt(i).dx, pt(i).dy); }
    final area = Path.from(line)
      ..lineTo(s.width, s.height)
      ..lineTo(0, s.height)
      ..close();
    p.drawPath(area, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Tf.orangeA.withValues(alpha: .38), Tf.orangeA.withValues(alpha: 0)]).createShader(Offset.zero & s));
    p.drawPath(line, Paint()..color = const Color(0xFFF0813F)..strokeWidth = 2.6..style = PaintingStyle.stroke..strokeJoin = StrokeJoin.round);
    p.drawCircle(pt(v.length - 1), 5.5, Paint()..color = const Color(0xFFF0813F));
    p.drawCircle(pt(v.length - 1), 3.0, Paint()..color = Colors.white);
  }
  @override
  bool shouldRepaint(covariant _LinePainter old) => old.v != v;
}
