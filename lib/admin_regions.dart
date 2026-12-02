import 'package:flutter/material.dart';
import 'api.dart';
import 'design.dart';
import 'agency.dart';
import 'roles.dart';
import 'dart:convert';
import 'admin_flow.dart' show adminBar, ResultScreen;
import 'admin_accounts.dart' show adminTypedConfirm;

const _rw = [FontVariation('wght', 800)];
InputDecoration _rDeco(String hint) => InputDecoration(
  hintText: hint,
  filled: true,
  fillColor: Colors.white,
  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
);

/// Master data: geographic regions the admin maintains. Starts empty, no invented entries.
class RegionsPage extends StatefulWidget {
  const RegionsPage({super.key});
  @override
  State<RegionsPage> createState() => _RegionsState();
}

class _RegionsState extends State<RegionsPage> {
  int gen = 0;
  @override
  Widget build(BuildContext context) => DataPage(
    key: ValueKey(gen),
    title: 'البيانات الرئيسية',
    load: () => Api.call('GET', '/admin/regions'),
    pinned: (d) => Builder(builder: (c) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: GradientButton('إضافة منطقة', () async { await openPage(c, const RegionEdit()); if (mounted) setState(() => gen++); }),
    )),
    content: (c, d, r) {
      final list = (d['regions'] as List).cast<Map>();
      return [
        if (list.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 40), child: Center(child: Text('لا توجد مناطق مضافة بعد', style: TextStyle(color: Tf.muted)))),
        for (final x in list)
          EdgeCard('${x['name']}', subtitle: x['geojson'] == null ? 'بلا حدود جغرافية' : '${((x['geojson'] as Map)['coordinates'] as List).first.length} نقطة حدود', chip: 'تعديل', edge: Tf.orangeB, onTap: () async { await openPage(c, RegionEdit(region: Map<String, dynamic>.from(x))); await r(); }),
      ];
    },
  );
}

class RegionEdit extends StatefulWidget {
  final Map<String, dynamic>? region;
  const RegionEdit({super.key, this.region});
  @override
  State<RegionEdit> createState() => _RegionEditState();
}

class _RegionEditState extends State<RegionEdit> {
  late final name = TextEditingController(text: '${widget.region?['name'] ?? ''}');
  Map<String, dynamic>? geo;
  String? err;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    final g = widget.region?['geojson'];
    if (g is Map) geo = Map<String, dynamic>.from(g);
  }

  List<List<double>>? get ring {
    final g = geo;
    if (g == null) return null;
    return [for (final p in (g['coordinates'] as List).first as List) [((p as List)[1] as num).toDouble(), (p[0] as num).toDouble()]];
  }

  Future<void> editGeo() async {
    final t = TextEditingController(text: geo == null ? '' : jsonEncode(geo));
    final res = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('الحد الجغرافي', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, fontVariations: _rw)),
          const SizedBox(height: 6),
          const Text('ألصق GeoJSON من نوع Polygon: [خط الطول، خط العرض]', style: TextStyle(color: Tf.muted, fontSize: 12)),
          const SizedBox(height: 10),
          TextField(controller: t, maxLines: 6, textDirection: TextDirection.ltr, decoration: _rDeco('{"type":"Polygon","coordinates":[[[31.2,30.0],...]]}')),
          const SizedBox(height: 12),
          GradientButton('تطبيق', () => Navigator.pop(ctx, t.text.trim())),
        ]),
      ),
    );
    if (res == null) return;
    if (res.isEmpty) return setState(() => geo = null);
    try {
      var g = jsonDecode(res);
      if (g is Map && g['type'] == 'Feature') g = g['geometry'];
      final ringRaw = (g as Map)['type'] == 'Polygon' ? (g['coordinates'] as List).first as List : throw const FormatException();
      if (ringRaw.length < 4) throw const FormatException();
      for (final p in ringRaw) { ((p as List)[0] as num).toDouble(); (p[1] as num).toDouble(); }
      setState(() { geo = Map<String, dynamic>.from(g as Map); err = null; });
    } catch (_) {
      setState(() => err = 'GeoJSON غير صالح: يلزم Polygon بأربع نقاط على الأقل');
    }
  }

  Future<void> save() async {
    setState(() { busy = true; err = null; });
    try {
      final body = {'name': name.text.trim(), 'geojson': geo};
      if (widget.region == null) {
        await Api.call('POST', '/admin/regions', body);
      } else {
        await Api.call('PUT', '/admin/regions/${widget.region!['id']}', body);
      }
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (rc) => ResultScreen(
        ok: true,
        topFlex: 1,
        title: 'تم حفظ المنطقة',
        subtitle: 'سُجّل التغيير في سجل التدقيق',
        actionLabel: 'العودة للمناطق',
        onAction: () => Navigator.of(rc).pop(),
      )));
      if (mounted) Navigator.of(context).pop();
    } on ApiError catch (e) {
      if (mounted) setState(() => err = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> remove() async {
    final nm = '${widget.region!['name']}';
    final typed = await adminTypedConfirm(context, title: 'حذف المنطقة نهائيًا؟', body: 'لا يمكن التراجع عن هذا الإجراء', label: 'اسم المنطقة للتأكيد', hint: nm, confirm: 'حذف نهائيًا', mustMatch: nm);
    if (typed == null || !mounted) return;
    try {
      await Api.call('DELETE', '/admin/regions/${widget.region!['id']}');
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (rc) => ResultScreen(
        ok: true,
        light: true,
        topFlex: 1,
        title: 'تم حذف المنطقة',
        subtitle: 'سُجّل الحذف في سجل التدقيق',
        actionLabel: 'رجوع',
        onAction: () => Navigator.of(rc).pop(),
      )));
      if (mounted) Navigator.of(context).pop();
    } on ApiError catch (e) {
      if (mounted) setState(() => err = e.message);
    }
  }

  Widget lab(String t) => Padding(padding: const EdgeInsets.only(top: 14, bottom: 6), child: Text(t, style: const TextStyle(fontSize: 13, color: Tf.ink, fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', 800)])));

  @override
  Widget build(BuildContext context) {
    final pts = ring;
    return Scaffold(
      appBar: adminBar('حدود المنطقة'),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: ListView(children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: SizedBox(
                    height: 190,
                    child: Stack(children: [
                      Positioned.fill(child: RealMapTiles(polygon: pts, zoom: 11)),
                      Positioned(top: 10, right: 10, child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(color: const Color(0xCC110F0E), borderRadius: BorderRadius.circular(12)),
                        child: Text(pts == null ? 'بلا حدود' : '${name.text.trim().isEmpty ? 'المنطقة' : name.text.trim()} · الحدود', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800)),
                      )),
                    ]),
                  ),
                ),
                lab('اسم المنطقة'),
                TextField(style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, fontVariations: [FontVariation('wght', 600)]), controller: name, onChanged: (_) => setState(() {}), decoration: _rDeco('مثال: المعادي')),
                lab('الحد الجغرافي'),
                InkWell(
                  onTap: editGeo,
                  child: InputDecorator(
                    decoration: _rDeco(''),
                    child: Text(geo == null ? 'GeoJSON · أضف الحد' : 'GeoJSON · ${pts!.length} نقطة', textDirection: TextDirection.rtl, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, fontVariations: [FontVariation('wght', 600)])),
                  ),
                ),
                if (err != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(err!, style: const TextStyle(color: Color(0xFFC2304A), fontWeight: FontWeight.w800))),
              ]),
            ),
            GradientButton(busy ? 'جاري الحفظ…' : 'حفظ', busy ? null : save),
            if (widget.region != null) ...[const SizedBox(height: 10), QuietButton('حذف المنطقة', remove, light: true)],
          ]),
        ),
      ),
    );
  }
}
