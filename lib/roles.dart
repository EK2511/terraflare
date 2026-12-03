import 'citizen_report.dart';
import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'api.dart';
import 'design.dart';
import 'shared_screens.dart';
import 'flow.dart';
import 'agency.dart' show AgencyScreen, agencyChips;

const nativeRoles = {'citizen', 'officer', 'firefighters', 'ems'};
const statusNames = {
  'pending': 'قيد المراجعة',
  'active': 'نشط',
  'suspended': 'موقوف',
  'fulfilled': 'تم التوفير',
  'low': 'منخفضة',
  'medium': 'متوسطة',
  'high': 'عالية',
  'critical': 'حرجة',
  'citizen': 'المواطن',
  'officer': 'الضابط',
  'firefighter': 'الإطفاء',
  'ems': 'الإسعاف',
  'agency': 'الجهة الحكومية',
  'admin': 'الأدمن',
  'new': 'جديد',
  'verified': 'مؤكد',
  'dispatched': 'تم توجيه الوحدات',
  'requested': 'بانتظار القبول',
  'accepted': 'مقبول',
  'declined': 'مرفوض',
  'enroute': 'في الطريق',
  'arrived': 'وصل الموقع',
  'controlled': 'تحت السيطرة',
  'closed': 'مغلق',
  'rejected': 'مرفوض',
  'info-requested': 'مطلوب معلومات',
  'merged': 'مدمج',
};
String statusName(dynamic value) =>
    statusNames[value] ?? value?.toString() ?? 'غير محدد';
String shown(dynamic value) =>
    value == null || value.toString().isEmpty ? 'غير متاح' : value.toString();
String stamp(dynamic value) {
  final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
  if (date == null) return '';
  return '${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
}

class DataPage extends StatefulWidget {
  final String title;
  final Future<Map<String, dynamic>> Function() load;
  final List<Widget> Function(
    BuildContext,
    Map<String, dynamic>,
    Future<void> Function(),
  )
  content;
  final List<Widget>? actions;
  final Widget? floatingActionButton;
  final String? subtitle;
  final double? bottomPad;
  /// Optional button area pinned under the scroll area (PDF frames with a bottom action).
  final Widget Function(Map<String, dynamic> data)? pinned;
  const DataPage({
    super.key,
    this.subtitle,
    required this.title,
    required this.load,
    required this.content,
    this.actions,
    this.floatingActionButton,
    this.bottomPad,
    this.pinned,
  });
  @override
  State<DataPage> createState() => _DataPageState();
}

class _DataPageState extends State<DataPage> with WidgetsBindingObserver {
  Map<String, dynamic>? data;
  String? error;
  bool loading = false, suspended = false;
  StreamSubscription<String>? events;
  final eventClient = http.Client();
  Future<void> connectEvents() async {
    try {
      final request = http.Request('GET', Uri.parse('${Api.base}/api/events'));
      request.headers['Authorization'] = 'Bearer ${Api.token}';
      final response = await eventClient
          .send(request)
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) return;
      events = response.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
            (line) {
              if (line == 'data: changed' && !suspended && mounted) {
                refresh(quiet: true);
              }
            },
            onError: (_) {},
            cancelOnError: true,
          );
    } catch (_) {
      /* Pull-to-refresh remains available if the live stream drops. */
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
    connectEvents();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    suspended = state != AppLifecycleState.resumed;
    if (!suspended) refresh(quiet: true);
  }

  @override
  void didUpdateWidget(covariant DataPage old) {
    super.didUpdateWidget(old);
    if (old.title != widget.title) {
      data = null;
      refresh();
    }
  }

  @override
  void dispose() {
    events?.cancel();
    eventClient.close();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> refresh({bool quiet = false}) async {
    if (loading) return;
    if (mounted) setState(() => loading = true);
    try {
      final result = await widget.load();
      if (mounted) {
        setState(() {
          data = result;
          error = null;
        });
      }
    } on ApiError catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = 'تعذر تحميل البيانات. حاول تاني.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  /// Roles whose PDFs use the 28px title and no refresh button (admin, firefighter, EMS).
  bool get _pdfRole => true;

  @override
  Widget build(BuildContext context) => Scaffold(
    resizeToAvoidBottomInset: true,
    appBar: _pdfRole
        ? AppBar(
            toolbarHeight: widget.subtitle == null ? 64 : 84,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(widget.title, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, fontVariations: [FontVariation('wght', 900)])),
                if (widget.subtitle != null)
                  Text(
                    widget.subtitle!,
                    style: const TextStyle(fontSize: 12, color: Color(0xFF8A8178), fontWeight: FontWeight.w500, fontVariations: [FontVariation('wght', 500)]),
                  ),
              ],
            ),
            actions: [...?widget.actions],
          )
        : AppBar(
            title: Text(widget.title),
            actions: [
              IconButton(
                tooltip: 'تحديث',
                onPressed: loading ? null : refresh,
                icon: const Icon(Icons.refresh),
              ),
              ...?widget.actions,
            ],
          ),
    floatingActionButton: widget.floatingActionButton,
    bottomNavigationBar: widget.pinned != null && data != null
        ? SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 16), child: widget.pinned!(data!)))
        : null,
    body: SafeArea(
      child: RefreshIndicator(
        onRefresh: refresh,
        child: LayoutBuilder(
          builder: (context, c) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(16, 12, 16, widget.bottomPad ?? 100),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 760,
                  minHeight: (c.maxHeight - 12 - (widget.bottomPad ?? 100)).clamp(0, double.infinity),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (loading)
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    if (error != null)
                      Card(
                        color: Theme.of(context).colorScheme.errorContainer,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            children: [
                              Text(error!, textAlign: TextAlign.center),
                              TextButton(
                                onPressed: refresh,
                                child: const Text('إعادة المحاولة'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (data != null)
                      ...widget.content(context, data!, () => refresh()),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

Widget emptyState(String message) => Padding(
  padding: const EdgeInsets.all(28),
  child: Column(
    children: [
      const Icon(Icons.inbox_outlined, size: 48, color: Colors.brown),
      const SizedBox(height: 12),
      Text(message, textAlign: TextAlign.center),
    ],
  ),
);
Widget sectionTitle(String s) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 12),
  child: Text(
    s,
    style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold, fontVariations: [FontVariation('wght', 800)]),
  ),
);
Widget fact(String title, dynamic value) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 5),
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        flex: 2,
        child: Text(title, style: const TextStyle(color: Colors.brown)),
      ),
      const SizedBox(width: 12),
      Expanded(flex: 3, child: Text(shown(value), softWrap: true)),
    ],
  ),
);
Widget block(List<Widget> children) => Card(
  margin: const EdgeInsets.only(bottom: 14),
  child: Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  ),
);
Widget primary(String text, VoidCallback? action) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 6),
  child: GradientButton(text, action),
);
Future<void> openPage(BuildContext c, Widget page) =>
    Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => page));
Future<bool> confirm(BuildContext c, String title, String body) async =>
    await showDialog<bool>(
      context: c,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Text(body)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('تأكيد'),
          ),
        ],
      ),
    ) ??
    false;

class RoleHome extends StatefulWidget {
  final AppFlow flow;
  const RoleHome(this.flow, {super.key});
  @override
  State<RoleHome> createState() => _RoleHomeState();
}

class _RoleHomeState extends State<RoleHome> {
  int selected = 0;
  String get role => Api.user?['role']?.toString() ?? 'citizen';
  bool get team => role == 'firefighter' || role == 'ems';
  @override
  void initState() {
    super.initState();
    if (role == 'citizen') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) runFirstRunPermissions(context);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      IncidentList(role: role, own: role == 'citizen', dashboard: true, onAccount: () => setState(() => selected = 4)),
      team
          ? TaskList(role: role)
          : IncidentList(role: role, own: role == 'citizen'),
      AlertList(role: role),
      role == 'citizen' ? const CitizenStats() : NotificationList(),
      AccountPage(
        onLogout: () async {
          if (!await confirm(
            context,
            'تسجيل الخروج',
            'هل تريد إنهاء الجلسة على هذا الجهاز؟',
          )) {
            return;
          }
          await Api.logout();
          widget.flow.toRolePicker();
        },
      ),
    ];
    return PopScope(
      canPop: selected == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) setState(() => selected = 0);
      },
      child: Scaffold(
        body: KeyedSubtree(
          key: ValueKey('$role:$selected'),
          child: pages[selected],
        ),
        bottomNavigationBar: PillNav(
          selected: selected,
          onSelected: (v) => setState(() => selected = v),
          labels: [
            'الرئيسية',
            team ? 'المهام' : 'البلاغات',
            'التنبيهات',
            role == 'citizen' ? 'التحليل' : 'الإشعارات',
            'حسابي',
          ],
          icons: role == 'citizen'
              ? const [
                  Icons.home_outlined,
                  Icons.description_outlined,
                  Icons.notifications_outlined,
                  Icons.bar_chart,
                  Icons.person_outline,
                ]
              : const [
                  Icons.home_outlined,
                  Icons.assignment_outlined,
                  Icons.warning_amber,
                  Icons.notifications_outlined,
                  Icons.person_outline,
                ],
        ),
      ),
    );
  }
}

class IncidentList extends StatelessWidget {
  final String role;
  final bool own, dashboard;
  final VoidCallback? onAccount;
  const IncidentList({
    super.key,
    required this.role,
    this.own = false,
    this.dashboard = false,
    this.onAccount,
  });
  @override
  Widget build(BuildContext context) => dashboard && role == 'citizen' ? CitizenHome(onAccount: onAccount) : own && role == 'citizen' ? const CitizenMyReports() : DataPage(
    title: dashboard
        ? 'TerraFlare | ${Api.user?['name'] ?? ''}'
        : own
        ? 'بلاغاتي'
        : 'الحوادث والبلاغات',
    load: () => Api.call('GET', own ? '/incidents?mine=1' : '/incidents'),
    content: (c, d, reload) {
      final items = (d['incidents'] as List? ?? [])
          .cast<Map<String, dynamic>>();
      return [
        if (dashboard)
          block([
            const Text(
              'بيانات فعلية من البلاغات المسجلة، ليست رصد أقمار صناعية.',
              style: TextStyle(color: Colors.brown),
            ),
            Wrap(
              spacing: 20,
              runSpacing: 8,
              children: [
                Text('الإجمالي: ${items.length}'),
                Text(
                  'نشط: ${items.where((i) => !['closed', 'rejected', 'merged'].contains(i['status'])).length}',
                ),
              ],
            ),
            if (role == 'citizen')
              primary('إرسال بلاغ جديد', () async {
                await Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => const CitizenReportWizard()));
                await reload();
              }),
            if (role == 'firefighter' || role == 'ems')
              primary('مهام الفريق', () => openPage(c, TaskList(role: role))),
            if (role == 'citizen')
              TextButton(
                onPressed: () => openPage(c, IncidentList(role: role)),
                child: const Text('الحوادث المشتركة'),
              ),
            TextButton(
              onPressed: () => openPage(c, NotificationList()),
              child: const Text('الإشعارات'),
            ),
          ]),
        if (items.isEmpty)
          emptyState(
            own ? 'لا توجد بلاغات لك حتى الآن.' : 'لا توجد حوادث مسجلة.',
          )
        else
          ...items.map(
            (i) => Card(
              child: ListTile(
                isThreeLine: true,
                title: Text('#${i['seq']} · ${shown(i['area'])}'),
                subtitle: Text(
                  '${statusName(i['status'])}\n${stamp(i['createdAt'])}',
                  softWrap: true,
                ),
                trailing: const Icon(Icons.chevron_left),
                onTap: () async {
                  await openPage(c, IncidentDetail(id: i['id'], role: role));
                  await reload();
                },
              ),
            ),
          ),
      ];
    },
  );
}

class IncidentDetail extends StatelessWidget {
  final String id, role;
  const IncidentDetail({super.key, required this.id, required this.role});
  @override
  Widget build(BuildContext context) => role == 'citizen' ? CitizenTrack(id: id) : DataPage(
    title: 'تفاصيل الحادث',
    load: () => Api.call('GET', '/incidents/$id'),
    content: (c, d, reload) {
      final i = d['incident'] as Map<String, dynamic>;
      final dispatches = d['dispatches'] as List? ?? [];
      final updates = i['updates'] as List? ?? [];
      return [
        block([
          sectionTitle('بلاغ #${i['seq']}'),
          fact('الحالة', statusName(i['status'])),
          fact('المنطقة', i['area']),
          fact('الوصف', i['notes']),
          fact('نوع الحريق', i['type']),
          fact('الموقع', i['lat'] == null ? 'غير متاح' : '${i['lat']}, ${i['lon']}'),
          fact('الخطورة', statusName(i['severity'])),
          if (i['reason'] != null) fact('سبب القرار', i['reason']),
          if ((i['attachments'] as List? ?? []).isNotEmpty)
            ...(i['attachments'] as List).map(
              (a) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Image.memory(
                  base64Decode(a['data']),
                  height: 180,
                  fit: BoxFit.contain,
                ),
              ),
            ),
        ]),
        if (role == 'officer') ...[
          if (['new', 'info-requested'].contains(i['status']))
            block([
              sectionTitle('التحقق من البلاغ'),
              primary('تأكيد الحادث', () async {
                await openPage(c, DecisionForm(id: id, decision: 'confirm'));
                await reload();
              }),
              OutlinedButton(
                onPressed: () async {
                  await openPage(
                    c,
                    DecisionForm(id: id, decision: 'request-info'),
                  );
                  await reload();
                },
                child: const Text('طلب معلومات إضافية'),
              ),
              OutlinedButton(
                onPressed: () async {
                  await openPage(c, DecisionForm(id: id, decision: 'reject'));
                  await reload();
                },
                child: const Text('رفض البلاغ'),
              ),
            ]),
          if (['verified', 'dispatched'].contains(i['status']))
            block([
              sectionTitle('توجيه الوحدات'),
              primary('توجيه فريق إطفاء', () async {
                await openPage(c, DispatchForm(id: id, kind: 'firefighter'));
                await reload();
              }),
              primary('توجيه الإسعاف', () async {
                await openPage(c, DispatchForm(id: id, kind: 'ems'));
                await reload();
              }),
            ]),
        ],
        if (role == 'citizen' &&
            i['reporterId'] == Api.user?['id'] &&
            i['status'] == 'info-requested')
          primary('إضافة المعلومات المطلوبة', () async {
            await openPage(c, UpdateForm(id: id, incident: true));
            await reload();
          }),
        sectionTitle('الوحدات والاستجابة'),
        if (dispatches.isEmpty)
          emptyState('لم يتم توجيه وحدات بعد.')
        else
          ...dispatches.map(
            (x) => block([
              Text(x['kind'] == 'ems' ? 'الإسعاف' : 'الإطفاء'),
              fact('الحالة', statusName(x['status'])),
              fact('الوحدة', x['teamName'] ?? x['teamId']),
            ]),
          ),
        sectionTitle('سجل الحالة'),
        ...((i['history'] as List? ?? []).reversed.map(
          (h) => ListTile(
            leading: const Icon(Icons.history),
            title: Text(statusName(h['status'])),
            subtitle: Text(stamp(h['at'])),
          ),
        )),
        sectionTitle('التحديثات الميدانية'),
        if (updates.isEmpty)
          emptyState('لا توجد تحديثات ميدانية.')
        else
          ...updates.reversed.map(
            (u) => block([
              Text(shown(u['notes'])),
              Text(stamp(u['at']), style: const TextStyle(fontSize: 12)),
            ]),
          ),
      ];
    },
  );
}

class TaskList extends StatelessWidget {
  final String role;
  const TaskList({super.key, required this.role});
  @override
  Widget build(BuildContext context) => DataPage(
    title: 'مهام ${role == 'ems' ? 'الإسعاف' : 'الإطفاء'}',
    load: () => Api.call('GET', '/dispatches'),
    content: (c, d, reload) {
      final items = d['dispatches'] as List? ?? [];
      return [
        if (items.isEmpty)
          emptyState('لا توجد مهام للفريق حاليًا.')
        else
          ...items.map(
            (t) => Card(
              child: ListTile(
                title: Text(
                  '#${t['incident']?['seq'] ?? t['id']} · ${shown(t['incident']?['area'])}',
                ),
                subtitle: Text(statusName(t['status'])),
                trailing: const Icon(Icons.chevron_left),
                onTap: () async {
                  await openPage(c, TaskDetail(id: t['id'], role: role));
                  await reload();
                },
              ),
            ),
          ),
      ];
    },
  );
}

class TaskDetail extends StatelessWidget {
  final String id, role;
  const TaskDetail({super.key, required this.id, required this.role});
  @override
  Widget build(BuildContext context) => DataPage(
    title: 'تفاصيل المهمة',
    load: () => Api.call('GET', '/dispatches/$id'),
    content: (c, d, reload) {
      final t = d['dispatch'] as Map<String, dynamic>;
      final i = t['incident'] as Map<String, dynamic>? ?? {};
      final state = t['status'];
      const next = {
        'requested': 'accepted',
        'accepted': 'enroute',
        'enroute': 'arrived',
        'arrived': 'controlled',
        'controlled': 'closed',
      };
      const labels = {
        'accepted': 'قبول المهمة',
        'enroute': 'في الطريق',
        'arrived': 'وصلنا الموقع',
        'controlled': 'الحالة تحت السيطرة',
        'closed': 'إنهاء الاستجابة',
      };
      return [
        block([
          sectionTitle('#${i['seq'] ?? id}'),
          fact('المنطقة', i['area']),
          fact('الحالة', statusName(state)),
          fact('وصف الحادث', i['notes']),
          fact('الإحداثيات', i['lat'] == null ? 'غير متاح' : '${i['lat']}, ${i['lon']}'),
        ]),
        if (next.containsKey(state))
          primary(labels[next[state]]!, () async {
            await openPage(c, TaskStatusForm(id: id, status: next[state]!));
            await reload();
          }),
        if (state == 'requested')
          OutlinedButton(
            onPressed: () async {
              await openPage(c, TaskStatusForm(id: id, status: 'declined'));
              await reload();
            },
            child: const Text('رفض المهمة مع السبب'),
          ),
        if ([
          'accepted',
          'enroute',
          'arrived',
          'controlled',
        ].contains(state)) ...[
          primary('تحديث ميداني', () async {
            await openPage(c, UpdateForm(id: id));
            await reload();
          }),
          OutlinedButton(
            onPressed: () async {
              await openPage(c, ResourceForm(id: id));
              await reload();
            },
            child: const Text('طلب موارد إضافية'),
          ),
        ],
        if (role == 'ems' &&
            ['accepted', 'enroute', 'arrived', 'controlled'].contains(state))
          primary('الاحتياج الطبي والمستشفى', () async {
            await openPage(c, MedicalForm(id: id));
            await reload();
          }),
        sectionTitle('تحديثات المهمة'),
        if ((t['updates'] as List? ?? []).isEmpty)
          emptyState('لا توجد تحديثات.')
        else
          ...(t['updates'] as List).reversed.map(
            (u) => block([
              Text(shown(u['notes'])),
              if (u['injured'] != null) fact('عدد المصابين', u['injured']),
              if (u['hospital'] != null && u['hospital'] != '')
                fact('المستشفى', u['hospital']),
              if (u['medicalNeeds'] != null && u['medicalNeeds'] != '')
                fact('الاحتياج الطبي', u['medicalNeeds']),
              Text(stamp(u['at'])),
            ]),
          ),
        sectionTitle('طلبات الموارد'),
        if ((t['resources'] as List? ?? []).isEmpty)
          emptyState('لا توجد طلبات موارد.')
        else
          ...(t['resources'] as List).map(
            (r) => block([
              Text('${shown(r['type'])} × ${r['quantity']}'),
              fact('الحالة', statusName(r['status'])),
              fact('ملاحظات', r['notes']),
            ]),
          ),
        sectionTitle('سجل الحالة'),
        ...(t['history'] as List? ?? []).reversed.map(
          (h) => ListTile(
            title: Text(statusName(h['status'])),
            subtitle: Text('${stamp(h['at'])}\n${h['notes'] ?? ''}'),
          ),
        ),
      ];
    },
  );
}

class AlertList extends StatelessWidget {
  final String role;
  const AlertList({super.key, required this.role});
  @override
  Widget build(BuildContext context) => role == 'citizen' ? const CitizenAlerts() : DataPage(
    title: 'التنبيهات',
    load: () => Api.call('GET', '/alerts'),
    content: (c, d, reload) {
      final items = d['alerts'] as List? ?? [];
      return [
        if (role == 'officer')
          primary('نشر تنبيه', () async {
            await openPage(c, const AlertForm());
            await reload();
          }),
        if (items.isEmpty)
          emptyState('لا توجد تنبيهات منشورة.')
        else
          ...items.map(
            (a) => block([
              sectionTitle(
                a['id'] == 'AL-demo'
                    ? 'تنبيه تجريبي: حريق في منطقة نموذجية'
                    : shown(a['title']),
              ),
              if (a['id'] == 'AL-demo')
                const Text(
                  'بيانات تجريبية ثابتة. لا يوجد تحديد موقع حي أو حساب مسافة.',
                ),
              Text(shown(a['body'])),
              fact('المنطقة', a['area']),
              fact('الوقت', stamp(a['at'])),
              fact('الخطورة', statusName(a['severity'])),
            ]),
          ),
        if (role == 'officer')
          primary('طلبات الموارد', () => openPage(c, const ResourceRequests())),
        TextButton(
          onPressed: () => openPage(c, const SafetyPage()),
          child: const Text('إرشادات السلامة'),
        ),
      ];
    },
  );
}

class NotificationList extends StatelessWidget {
  const NotificationList({super.key});
  @override
  Widget build(BuildContext context) => DataPage(
    title: 'الإشعارات',
    load: () => Api.call('GET', '/notifications'),
    content: (c, d, reload) {
      final items = d['notifications'] as List? ?? [];
      return [
        if (items.isEmpty)
          emptyState('لا توجد إشعارات.')
        else
          ...items.map(
            (n) => Card(
              child: ListTile(
                leading: Icon(
                  n['read'] == true
                      ? Icons.notifications_none
                      : Icons.notifications_active,
                  color: const Color(0xFFC2410C),
                ),
                title: Text(shown(n['title'])),
                subtitle: Text('${shown(n['body'])}\n${stamp(n['at'])}'),
              ),
            ),
          ),
        if (items.isNotEmpty)
          primary(
            'تحديد الكل كمقروء',
            () => openPage(
              c,
              SubmitPage(
                title: 'تحديد الإشعارات كمقروءة',
                fields: const [],
                submit: (_) => Api.call('POST', '/notifications/read'),
              ),
            ),
          ),
      ];
    },
  );
}

class AnalysisPage extends StatelessWidget {
  const AnalysisPage({super.key});
  @override
  Widget build(BuildContext context) => DataPage(
    title: 'تحليل البلاغات',
    load: () => Api.call('GET', '/stats'),
    content: (c, d, reload) {
      final total = d['total'] ?? 0;
      final closed = d['closed'] ?? 0;
      final daily = (d['daily'] as List? ?? []).cast<Map>();
      final byType = (d['byType'] as Map? ?? {});
      final byStatus = (d['byStatus'] as Map? ?? {});
      final typeItems = byType.entries.map((e) => ('${e.key}', (e.value as num?) ?? 0)).toList()
        ..sort((a, b) => b.$2.compareTo(a.$2));
      return [
        block([
          sectionTitle('البلاغات خلال 30 يوم'),
          Text('الإجمالي: $total · مغلق: $closed'),
          const SizedBox(height: 8),
          if (total == 0)
            emptyState('لا توجد بيانات للتحليل.')
          else
            MiniLineChart([for (final x in daily) (x['count'] as num?) ?? 0]),
        ]),
        if (typeItems.isNotEmpty)
          block([
            sectionTitle('البلاغات حسب النوع'),
            MiniBarChart(typeItems.take(6).toList()),
          ]),
        block([
          sectionTitle('حسب الحالة'),
          if (byStatus.isEmpty)
            emptyState('لا توجد بلاغات بعد.')
          else
            ...byStatus.entries.map((e) => fact(statusName(e.key), e.value)),
        ]),
        block([
          sectionTitle('توقعات الذكاء الاصطناعي'),
          const Text(
            'غير متاحة: لم يتم توصيل نموذج توقعات أو بيانات أقمار صناعية. لا يتم عرض نسب تقديرية وهمية.',
          ),
        ]),
      ];
    },
  );
}

class SafetyPage extends StatefulWidget {
  const SafetyPage({super.key});
  @override
  State<SafetyPage> createState() => _SafetyPageState();
}

class _SafetyPageState extends State<SafetyPage> {
  int tab = 0;
  static const _tips = [
    [
      ('استعد لحقيبة طوارئ', 'مستندات + مياه + أدوية', Color(0xFFE5484D)),
      ('اقفل الغاز والكهرباء', 'قبل ما تخرج', Color(0xFFF59E0B)),
      ('حدّد مسار الإخلاء', 'وعرّفه لأسرتك', Color(0xFF22C55E)),
    ],
    [
      ('تجنب الدخان', 'ابقَ قريب من الأرض', Color(0xFFF59E0B)),
      ('اخرج من أقرب مخرج', 'ولا تستخدم الأسانسير', Color(0xFFE5484D)),
      ('اتصل بالمطافئ 180', 'وأنت في مكان آمن', Color(0xFFE5484D)),
    ],
    [
      ('لا ترجع قبل الإذن', 'استنى تعليمات الجهات', Color(0xFFE5484D)),
      ('اطمّن على أسرتك وجيرانك', 'وأبلغ عن أي مفقود', Color(0xFFF59E0B)),
      ('افحص الغاز والكهرباء', 'قبل ما تستخدمهم', Color(0xFF22C55E)),
    ],
  ];
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'إرشادات السلامة',
    content: (c, d, r) => [
      agencyChips(const ['قبل', 'أثناء', 'بعد'], tab, (v) => setState(() => tab = v)),
      const SizedBox(height: 8),
      for (final t in _tips[tab]) EdgeCard(t.$1, subtitle: t.$2, edge: t.$3),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('تواصل مع الدعم', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, fontVariations: [FontVariation('wght', 900)])),
          const SizedBox(height: 6),
          const SelectableText('ekhalaf978@gmail.com', style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          const Text('لأي مشكلة في الحساب أو البلاغات ابعت إيميل وفريق الدعم هيرد عليك.', style: TextStyle(color: Tf.muted, fontSize: 12.5)),
          const SizedBox(height: 4),
          const Text('التطبيق نموذج تجريبي ولا يحل محل الاتصال بخدمات الطوارئ.', style: TextStyle(color: Tf.muted, fontSize: 12.5)),
        ]),
      ),
    ],
    bottom: (c, d, r) => [primary('أرقام الطوارئ', () => openPage(c, const EmergencyNumbers()))],
  );
}

class EmergencyNumbers extends StatelessWidget {
  const EmergencyNumbers({super.key});
  @override
  Widget build(BuildContext context) => AgencyScreen(
    title: 'أرقام الطوارئ',
    content: (c, d, r) => [
      for (final e in const [('المطافئ', '180', Color(0xFFE5484D)), ('الإسعاف', '123', Color(0xFF22C55E)), ('الشرطة', '122', Color(0xFF3B82F6))])
        EdgeCard(e.$1, chip: e.$2, chipColor: const Color(0xFFFBE4D6), edge: e.$3),
    ],
  );
}

class AccountPage extends StatelessWidget {
  final Future<void> Function() onLogout;
  const AccountPage({super.key, required this.onLogout});
  @override
  Widget build(BuildContext context) => Api.user?['role'] == 'citizen' ? CitizenAccount(onLogout: onLogout) : DataPage(
    title: 'حسابي',
    load: () => Api.call('GET', '/me'),
    content: (c, d, reload) {
      final u = d['user'] as Map<String, dynamic>;
      return [
        block([
          sectionTitle(shown(u['name'])),
          fact('البريد', u['email']),
          fact('الهاتف', u['phone']),
          fact('الدور', statusName(u['role'])),
        ]),
        primary('تعديل البيانات', () async {
          await openPage(c, ProfileForm(user: u));
          await reload();
        }),
        OutlinedButton(
          onPressed: () => openPage(c, const PasswordForm()),
          child: const Text('تغيير كلمة المرور'),
        ),
        OutlinedButton(
          onPressed: () => openPage(c, u['role'] == 'citizen' ? const CitizenAlertSettings() : const PreferencesPage()),
          child: const Text('إعدادات التنبيهات'),
        ),
        OutlinedButton(
          onPressed: () => openPage(c, const SafetyPage()),
          child: const Text('المساعدة والخصوصية'),
        ),
        OutlinedButton(
          onPressed: () => openPage(c, const SavedAreas()),
          child: const Text('المناطق المحفوظة'),
        ),
        OutlinedButton(
          onPressed: () => openPage(c, const LinkedAccountsPage()),
          child: const Text('الحسابات المربوطة'),
        ),
        primary('تسجيل الخروج', onLogout),
      ];
    },
  );
}

class LinkedAccountsPage extends StatelessWidget {
  const LinkedAccountsPage({super.key});
  @override
  Widget build(BuildContext context) => DataPage(
    title: 'الحسابات المربوطة',
    load: () => Api.call('GET', '/me'),
    content: (c, d, reload) {
      final u = d['user'] as Map<String, dynamic>;
      final phone = (u['phone'] ?? '').toString().trim();
      final email = (u['email'] ?? '').toString().trim();
      return [
        block([
          sectionTitle('طرق تسجيل الدخول'),
          fact('رقم الموبايل', phone.isEmpty ? 'غير مسجّل' : '$phone · مفعّل'),
          if (email.isNotEmpty) fact('البريد الإلكتروني', '$email · مفعّل'),
          fact('Google', 'غير متاح'),
          fact('Apple', 'غير متاح'),
        ]),
        block([
          const Text(
            'الدخول بـ Google وApple غير متاح حاليًا. الحساب مربوط برقم الموبايل، وتقدر تغيّر كلمة السر من حسابي.',
            style: TextStyle(fontSize: 12, color: Tf.muted, height: 1.7),
          ),
        ]),
      ];
    },
  );
}

class FieldSpec {
  final String keyName, label, initial;
  final bool required, ltr, secret;
  final int lines;
  final TextInputType? keyboard;
  final List<String>? options;
  const FieldSpec(
    this.keyName,
    this.label, {
    this.initial = '',
    this.required = true,
    this.ltr = false,
    this.secret = false,
    this.lines = 1,
    this.keyboard,
    this.options,
  });
}

class SubmitPage extends StatefulWidget {
  final String title;
  final List<FieldSpec> fields;
  final Future<Map<String, dynamic>> Function(Map<String, String>) submit;
  final String button, success;
  final bool media, draft;
  const SubmitPage({
    super.key,
    required this.title,
    required this.fields,
    required this.submit,
    this.media = false,
    this.draft = false,
    this.button = 'مراجعة وتأكيد',
    this.success = 'تم الحفظ بنجاح',
  });
  @override
  State<SubmitPage> createState() => _SubmitPageState();
}

class _SubmitPageState extends State<SubmitPage> {
  final key = GlobalKey<FormState>();
  final attachments = <Map<String, dynamic>>[];
  Future<void> chooseMedia() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      allowMultiple: true,
      withData: true,
    );
    if (result == null) return;
    for (final f in result.files) {
      if (f.size > 2 * 1024 * 1024 || attachments.length >= 3) {
        setState(() => error = 'الحد الأقصى 3 صور، كل صورة 2 ميجابايت.');
        continue;
      }
      if (f.bytes != null) {
        attachments.add({'name': f.name, 'data': base64Encode(f.bytes!)});
      }
    }
    if (mounted) setState(() {});
  }

  String get draftKey => 'report.draft.${Api.user?['id']}';
  Future<void> saveDraft() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(
      draftKey,
      jsonEncode({for (final e in ctrls.entries) e.key: e.value.text}),
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تم حفظ النصوص كمسودة على هذا الجهاز، الصور لا تحفظ في المسودة.',
          ),
        ),
      );
    }
  }

  Future<void> restoreDraft() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(draftKey);
    if (raw == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('لا توجد مسودة محفوظة لهذا الحساب.')),
        );
      }
      return;
    }
    try {
      final d = jsonDecode(raw) as Map;
      for (final e in ctrls.entries) {
        if (d[e.key] is String) e.value.text = d[e.key];
      }
      if (mounted) setState(() {});
    } catch (_) {
      await p.remove(draftKey);
    }
  }

  final ctrls = <String, TextEditingController>{};
  bool busy = false, hidden = true;
  String? error;
  @override
  void initState() {
    super.initState();
    for (final f in widget.fields) {
      ctrls[f.keyName] = TextEditingController(
        text: f.initial.isNotEmpty ? f.initial : f.options?.first ?? '',
      );
    }
  }

  @override
  void dispose() {
    for (final c in ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> send() async {
    if (busy || !key.currentState!.validate()) return;
    final values = {for (final e in ctrls.entries) e.key: e.value.text.trim()};
    if (!await confirm(
      context,
      'تأكيد العملية',
      '${widget.title}\n${widget.fields.where((f) => !f.secret).map((f) => '${f.label}: ${values[f.keyName]}').join('\n')}',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (widget.media) values['_attachments'] = jsonEncode(attachments);
      await widget.submit(values);
      if (widget.draft) {
        final p = await SharedPreferences.getInstance();
        await p.remove(draftKey);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(widget.success)));
      setState(() => busy = false);
      await WidgetsBinding.instance.endOfFrame;
      if (mounted) Navigator.pop(context);
    } on ApiError catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => error = 'تعذر إتمام العملية. راجع البيانات وحاول تاني.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Scaffold(
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Form(
                key: key,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 18),
                      child: Row(children: [
                        Material(color: Colors.white, shape: const CircleBorder(), elevation: 2, child: InkWell(customBorder: const CircleBorder(), onTap: () => Navigator.of(context).maybePop(), child: const SizedBox(width: 44, height: 44, child: Icon(Icons.chevron_right, size: 22, color: Tf.ink, semanticLabel: 'رجوع')))),
                        const SizedBox(width: 12),
                        Expanded(child: Text(widget.title, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, fontVariations: [FontVariation('wght', 900)], color: Tf.ink))),
                      ]),
                    ),
                    for (var n = 0; n < widget.fields.length; n++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 18),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(widget.fields[n].label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Tf.ink))),
                          widget.fields[n].options != null
                            ? DropdownButtonFormField<String>(
                                initialValue:
                                    ctrls[widget.fields[n].keyName]!.text,
                                isExpanded: true,
                                decoration: InputDecoration(
                                ),
                                items: widget.fields[n].options!
                                    .map(
                                      (o) => DropdownMenuItem(
                                        value: o,
                                        child: Text(statusNames[o] ?? o),
                                      ),
                                    )
                                    .toList(),
                                onChanged: busy
                                    ? null
                                    : (v) =>
                                          ctrls[widget.fields[n].keyName]!
                                                  .text =
                                              v ?? '',
                              )
                            : TextFormField(
                                controller: ctrls[widget.fields[n].keyName],
                                enabled: !busy,
                                maxLines: widget.fields[n].secret
                                    ? 1
                                    : widget.fields[n].lines,
                                obscureText: widget.fields[n].secret && hidden,
                                textDirection: widget.fields[n].ltr
                                    ? TextDirection.ltr
                                    : TextDirection.rtl,
                                textAlign: widget.fields[n].ltr
                                    ? TextAlign.left
                                    : TextAlign.right,
                                keyboardType: widget.fields[n].keyboard,
                                textInputAction: n == widget.fields.length - 1
                                    ? TextInputAction.done
                                    : TextInputAction.next,
                                decoration: InputDecoration(
                                  suffixIcon: widget.fields[n].secret
                                      ? IconButton(
                                          onPressed: () =>
                                              setState(() => hidden = !hidden),
                                          icon: Icon(
                                            hidden
                                                ? Icons.visibility_outlined
                                                : Icons.visibility_off_outlined,
                                          ),
                                        )
                                      : null,
                                ),
                                validator: (v) {
                                  final f = widget.fields[n];
                                  if (f.required &&
                                      (v?.trim().isEmpty ?? true)) {
                                    return 'الحقل مطلوب';
                                  }
                                  if ([
                                    'lat',
                                    'lon',
                                    'quantity',
                                    'confidence',
                                    'injured',
                                  ].contains(f.keyName)) {
                                    final x = double.tryParse(v ?? '');
                                    if (x == null || !x.isFinite) {
                                      return 'اكتب رقم صحيح';
                                    }
                                    if (f.keyName == 'injured' &&
                                        (x < 0 || x != x.roundToDouble())) {
                                      return 'اكتب عدد غير سالب';
                                    }
                                    if (f.keyName == 'confidence' &&
                                        x != x.roundToDouble()) {
                                      return 'اكتب عدد صحيح';
                                    }
                                    if (f.keyName == 'lat' &&
                                            (x < -90 || x > 90) ||
                                        f.keyName == 'lon' &&
                                            (x < -180 || x > 180) ||
                                        f.keyName == 'quantity' &&
                                            (x < 1 || x != x.roundToDouble()) ||
                                        f.keyName == 'confidence' &&
                                            (x < 0 || x > 100)) {
                                      return 'القيمة خارج النطاق';
                                    }
                                  }
                                  return null;
                                },
                              ),
                        ]),
                      ),
                    if (widget.media) ...[
                      OutlinedButton.icon(
                        onPressed: busy ? null : chooseMedia,
                        icon: const Icon(Icons.add_photo_alternate_outlined),
                        label: const Text('إضافة صور، حتى 3 صور'),
                      ),
                      ...attachments.asMap().entries.map(
                        (e) => ListTile(
                          title: Text(e.value['name']),
                          trailing: IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () =>
                                setState(() => attachments.removeAt(e.key)),
                          ),
                        ),
                      ),
                    ],
                    if (widget.draft)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          OutlinedButton(
                            onPressed: busy ? null : saveDraft,
                            child: const Text('حفظ مسودة'),
                          ),
                          OutlinedButton(
                            onPressed: busy ? null : restoreDraft,
                            child: const Text('استعادة المسودة'),
                          ),
                        ],
                      ),
                    if (error != null)
                      Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    if (busy) const Center(child: CircularProgressIndicator()),
                    primary(widget.button, busy ? null : send),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class ReportForm extends StatelessWidget {
  const ReportForm({super.key});
  @override
  Widget build(BuildContext c) => SubmitPage(
    title: 'بلاغ حريق جديد',
    media: true,
    draft: true,
    fields: const [
      FieldSpec('area', 'المنطقة والعنوان'),
      FieldSpec(
        'lat',
        'خط العرض',
        ltr: true,
        keyboard: TextInputType.numberWithOptions(decimal: true, signed: true),
      ),
      FieldSpec(
        'lon',
        'خط الطول',
        ltr: true,
        keyboard: TextInputType.numberWithOptions(decimal: true, signed: true),
      ),
      FieldSpec(
        'type',
        'نوع الحريق',
        options: [
          'حريق مبنى',
          'حريق نباتات',
          'حريق مركبة',
          'دخان أو غير معروف',
        ],
      ),
      FieldSpec('notes', 'وصف الحريق', lines: 4),
    ],
    submit: (v) => Api.call('POST', '/incidents', {
      'area': v['area'],
      'lat': double.parse(v['lat']!),
      'lon': double.parse(v['lon']!),
      'type': v['type'],
      'notes': v['notes'],
      'attachments': jsonDecode(v['_attachments'] ?? '[]'),
    }),
    success: 'تم إرسال البلاغ. يظهر الآن في بلاغاتي.',
  );
}

class DecisionForm extends StatelessWidget {
  final String id, decision;
  const DecisionForm({super.key, required this.id, required this.decision});
  @override
  Widget build(BuildContext c) => SubmitPage(
    title: decision == 'confirm'
        ? 'تأكيد الحادث'
        : decision == 'reject'
        ? 'رفض البلاغ'
        : 'طلب معلومات',
    fields: [
      const FieldSpec('reason', 'سبب القرار أو المعلومات المطلوبة', lines: 3),
      if (decision == 'confirm') ...const [
        FieldSpec(
          'severity',
          'الخطورة',
          options: ['low', 'medium', 'high', 'critical'],
        ),
        FieldSpec(
          'confidence',
          'درجة الثقة من 0 إلى 100',
          initial: '80',
          keyboard: TextInputType.number,
        ),
      ],
    ],
    submit: (v) => Api.call('POST', '/incidents/$id/verify', {
      'decision': decision,
      'reason': v['reason'],
      if (v['severity'] != null) 'severity': v['severity'],
      if (v['confidence'] != null) 'confidence': int.parse(v['confidence']!),
    }),
  );
}

class DispatchForm extends StatelessWidget {
  final String id, kind;
  const DispatchForm({super.key, required this.id, required this.kind});
  @override
  Widget build(BuildContext c) => DataPage(
    title: 'اختيار الوحدة',
    load: () => Api.call('GET', '/teams?kind=$kind'),
    content: (c, d, reload) {
      final teams = d['teams'] as List? ?? [];
      return [
        primary('العودة إلى تفاصيل الحادث', () => Navigator.of(c).pop()),
        if (teams.isEmpty)
          emptyState('لا توجد وحدات نشطة لهذا النوع.')
        else
          ...teams.map(
            (t) => ListTile(
              title: Text(shown(t['name'])),
              subtitle: Text(shown(t['teamCode'])),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => openPage(
                c,
                SubmitPage(
                  title: 'توجيه ${shown(t['name'])}',
                  fields: const [],
                  submit: (_) => Api.call('POST', '/incidents/$id/dispatch', {
                    'kind': kind,
                    'teamId': t['id'],
                  }),
                ),
              ),
            ),
          ),
      ];
    },
  );
}

class TaskStatusForm extends StatelessWidget {
  final String id, status;
  const TaskStatusForm({super.key, required this.id, required this.status});
  @override
  Widget build(BuildContext c) => SubmitPage(
    title: statusName(status),
    fields: [
      FieldSpec(
        'notes',
        status == 'closed'
            ? 'التقرير النهائي'
            : status == 'declined'
            ? 'سبب الرفض'
            : 'ملاحظات الحالة',
        lines: 4,
        required: ['closed', 'declined'].contains(status),
      ),
    ],
    submit: (v) => Api.call('POST', '/dispatches/$id/status', {
      'status': status,
      'notes': v['notes'],
    }),
  );
}

class UpdateForm extends StatelessWidget {
  final String id;
  final bool incident;
  const UpdateForm({super.key, required this.id, this.incident = false});
  @override
  Widget build(BuildContext c) => SubmitPage(
    title: incident ? 'معلومات إضافية عن البلاغ' : 'تحديث ميداني',
    fields: const [FieldSpec('notes', 'تفاصيل التحديث', lines: 5)],
    submit: (v) => Api.call(
      'POST',
      incident ? '/incidents/$id/updates' : '/dispatches/$id/updates',
      {'notes': v['notes']},
    ),
  );
}

class ResourceForm extends StatelessWidget {
  final String id;
  const ResourceForm({super.key, required this.id});
  @override
  Widget build(BuildContext c) => SubmitPage(
    title: 'طلب موارد إضافية',
    fields: const [
      FieldSpec(
        'type',
        'نوع الموارد',
        options: ['وحدة إطفاء', 'سيارة إسعاف', 'مياه', 'معدات', 'طاقم إضافي'],
      ),
      FieldSpec(
        'quantity',
        'العدد',
        initial: '1',
        keyboard: TextInputType.number,
      ),
      FieldSpec('notes', 'سبب الطلب', lines: 3),
    ],
    submit: (v) => Api.call('POST', '/dispatches/$id/resources', {
      'type': v['type'],
      'quantity': int.parse(v['quantity']!),
      'notes': v['notes'],
    }),
  );
}

class ResourceRequests extends StatelessWidget {
  const ResourceRequests({super.key});
  @override
  Widget build(BuildContext c) => DataPage(
    title: 'طلبات الموارد',
    load: () => Api.call('GET', '/resources'),
    content: (c, d, reload) {
      final items = d['resources'] as List? ?? [];
      return [
        if (items.isEmpty)
          emptyState('لا توجد طلبات.')
        else
          ...items.map(
            (r) => block([
              sectionTitle('${r['type']} × ${r['quantity']}'),
              fact('السبب', r['notes']),
              fact('الحالة', statusName(r['status'])),
              if (r['status'] == 'requested')
                Wrap(
                  spacing: 12,
                  children: [
                    for (final s in ['accepted', 'declined'])
                      TextButton(
                        onPressed: () async {
                          await openPage(
                            c,
                            SubmitPage(
                              title: s == 'accepted'
                                  ? 'الموافقة على الطلب'
                                  : 'رفض الطلب',
                              fields: const [
                                FieldSpec('notes', 'ملاحظات القرار', lines: 2),
                              ],
                              submit: (v) => Api.call(
                                'POST',
                                '/resources/${r['id']}/decision',
                                {'status': s, 'notes': v['notes']},
                              ),
                            ),
                          );
                          await reload();
                        },
                        child: Text(s == 'accepted' ? 'موافقة' : 'رفض'),
                      ),
                  ],
                ),
            ]),
          ),
      ];
    },
  );
}

class AlertForm extends StatelessWidget {
  const AlertForm({super.key});
  @override
  Widget build(BuildContext c) => SubmitPage(
    title: 'نشر تنبيه',
    fields: const [
      FieldSpec('title', 'العنوان'),
      FieldSpec('area', 'المنطقة'),
      FieldSpec('body', 'محتوى التنبيه', lines: 4),
      FieldSpec(
        'severity',
        'الخطورة',
        options: ['low', 'medium', 'high', 'critical'],
      ),
    ],
    submit: (v) => Api.call('POST', '/alerts', v),
  );
}

class ProfileForm extends StatelessWidget {
  final Map<String, dynamic> user;
  const ProfileForm({super.key, required this.user});
  @override
  Widget build(BuildContext c) => SubmitPage(
    title: 'المعلومات الشخصية',
    fields: [
      FieldSpec('name', 'الاسم', initial: user['name'] ?? ''),
      FieldSpec(
        'email',
        'البريد الإلكتروني',
        initial: user['email'] ?? '',
        ltr: true,
        required: false,
      ),
      FieldSpec(
        'phone',
        'رقم الهاتف',
        initial: user['phone'] ?? '',
        ltr: true,
        keyboard: TextInputType.phone,
      ),
    ],
    submit: (v) async {
      final r = await Api.call('PUT', '/me', v);
      Api.user = Map<String, dynamic>.from(r['user']);
      await Api.persistSession();
      return r;
    },
  );
}

class PasswordForm extends StatelessWidget {
  const PasswordForm({super.key});
  @override
  Widget build(BuildContext c) => SubmitPage(
    title: 'كلمة السر',
    fields: const [
      FieldSpec('current', 'كلمة المرور الحالية', ltr: true, secret: true),
      FieldSpec('password', 'كلمة المرور الجديدة', ltr: true, secret: true),
      FieldSpec(
        'confirm',
        'تأكيد كلمة المرور الجديدة',
        ltr: true,
        secret: true,
      ),
    ],
    submit: (v) {
      if (v['password'] != v['confirm']) {
        throw ApiError('كلمتين المرور مش متطابقتين', 400);
      }
      return Api.call('POST', '/me/password', {
        'current': v['current'],
        'password': v['password'],
      });
    },
  );
}

class PreferencesPage extends StatelessWidget {
  const PreferencesPage({super.key});
  @override
  Widget build(BuildContext c) => DataPage(
    title: 'إعدادات التنبيهات',
    load: () => Api.call('GET', '/me'),
    content: (c, d, reload) {
      final p = d['user']['prefs'] as Map? ?? {};
      return [
        const Text(
          'تحفظ هذه الإعدادات على الحساب. إشعارات النظام خارج التطبيق غير موصولة بخدمة Push.',
        ),
        for (final e in {
          'alerts': 'تنبيهات الحرائق',
          'updates': 'تحديثات البلاغات',
        }.entries)
          SwitchListTile(
            title: Text(e.value),
            value: p[e.key] != false,
            onChanged: (v) async {
              await openPage(
                c,
                SubmitPage(
                  title: 'حفظ ${e.value}',
                  fields: const [],
                  submit: (_) => Api.call('PUT', '/me/prefs', {
                    'prefs': {e.key: v},
                  }),
                ),
              );
              await reload();
            },
          ),
      ];
    },
  );
}

class MedicalForm extends StatelessWidget {
  final String id;
  const MedicalForm({super.key, required this.id});
  @override
  Widget build(BuildContext c) => SubmitPage(
    title: 'الاحتياج الطبي والمستشفى',
    fields: const [
      FieldSpec('injured', 'عدد المصابين', keyboard: TextInputType.number),
      FieldSpec('medicalNeeds', 'الاحتياج الطبي', lines: 3),
      FieldSpec('hospital', 'المستشفى المقصود'),
      FieldSpec('notes', 'تفاصيل التحديث', lines: 3),
    ],
    submit: (v) => Api.call('POST', '/dispatches/$id/updates', {
      'injured': int.parse(v['injured']!),
      'medicalNeeds': v['medicalNeeds'],
      'hospital': v['hospital'],
      'notes': v['notes'],
    }),
  );
}

class PlaceSearchPage extends StatefulWidget {
  const PlaceSearchPage({super.key});
  @override
  State<PlaceSearchPage> createState() => _PlaceSearchPageState();
}

class _PlaceSearchPageState extends State<PlaceSearchPage> {
  final ctl = TextEditingController();
  List places = [];
  String? error;
  bool searched = false;
  int seq = 0;
  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  Future<void> search(String q) async {
    final mine = ++seq;
    if (q.trim().isEmpty) {
      setState(() { places = []; searched = false; error = null; });
      return;
    }
    try {
      final d = await Api.call('GET', '/places?q=${Uri.encodeQueryComponent(q.trim())}');
      if (!mounted || mine != seq) return;
      setState(() { places = d['places'] as List? ?? []; searched = true; error = null; });
    } on ApiError catch (e) {
      if (mounted && mine == seq) setState(() => error = e.message);
    }
  }

  Future<void> pick(Map p) async {
    try {
      await Api.call('POST', '/areas', {'name': p['name']});
      if (mounted) Navigator.of(context).pop();
    } on ApiError catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Tf.cream,
    appBar: AppBar(backgroundColor: Tf.cream, elevation: 0, title: const Text('بحث عن موقع', style: TextStyle(color: Tf.ink, fontWeight: FontWeight.w800)), iconTheme: const IconThemeData(color: Tf.ink)),
    body: ListView(
      padding: const EdgeInsets.all(18),
      children: [
        const Text('ابحث عن منطقة', style: TextStyle(fontSize: 12, color: Tf.muted)),
        const SizedBox(height: 6),
        TextField(
          controller: ctl,
          onChanged: search,
          decoration: InputDecoration(hintText: 'المعادي', filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none)),
        ),
        const SizedBox(height: 12),
        if (error != null) Text(error!, style: const TextStyle(color: Color(0xFFC2304A))),
        if (searched && places.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('لا توجد نتائج لهذا البحث', textAlign: TextAlign.center, style: TextStyle(color: Tf.muted))),
        if (places.isNotEmpty)
          Container(
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
            child: Column(children: [
              for (final p in places)
                ListTile(
                  title: Text(p['name'].toString()),
                  trailing: const Icon(Icons.chevron_left, size: 18),
                  onTap: () => pick(p as Map),
                ),
            ]),
          ),
      ],
    ),
  );
}

class SavedAreas extends StatelessWidget {
  const SavedAreas({super.key});
  @override
  Widget build(BuildContext c) => AgencyScreen(
    title: 'المناطق المحفوظة',
    load: () async => {...await Api.call('GET', '/areas'), 'risk': await riskModel()},
    content: (c, d, reload) {
      final items = d['areas'] as List? ?? [];
      final risk = (d['risk'] as Map?)?.cast<String, dynamic>();
      return [
        if (items.isEmpty)
          emptyState('لا توجد مناطق محفوظة.')
        else
          for (final a in items)
            Row(children: [
              Expanded(child: Builder(builder: (_) {
                final rk = riskRankFor(risk, '${a['name']}');
                return EdgeCard('${a['name']}', subtitle: rk > 0 ? 'ترتيب نسبي بين المناطق' : 'لا نشاط مسجل تاريخيًا', chip: rk > 0 ? '#$rk' : 'غير متاح', chipColor: rk > 0 && rk <= 3 ? const Color(0xFFFCE0E4) : const Color(0xFFEFE8DF), edge: rk > 0 && rk <= 3 ? const Color(0xFFE5484D) : (rk > 0 ? const Color(0xFFF59E0B) : const Color(0xFF9A8F84)));
              })),
              IconButton(
                tooltip: 'حذف',
                icon: const Icon(Icons.delete_outline, color: Tf.muted),
                onPressed: () async {
                  await openPage(c, SubmitPage(title: 'حذف المنطقة', fields: const [], submit: (_) => Api.call('DELETE', '/areas/${a['id']}')));
                  await reload();
                },
              ),
            ]),
      ];
    },
    bottom: (c, d, reload) => [
      primary('إضافة منطقة', () async {
        await openPage(c, const PlaceSearchPage());
        await reload();
      }),
    ],
  );
}

