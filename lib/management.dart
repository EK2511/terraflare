import 'package:flutter/material.dart';
import 'api.dart';
import 'admin_maint.dart';
import 'design.dart';
import 'admin_flow.dart';
import 'admin_accounts.dart';
import 'admin_settings.dart';
import 'admin_health.dart';
import 'admin_logs.dart';
import 'admin_home.dart';
import 'admin_account.dart';
import 'admin_reports.dart';
import 'flow.dart';
import 'agency.dart';
import 'roles.dart';

class ManagementHome extends StatefulWidget {
  final AppFlow flow;
  const ManagementHome(this.flow, {super.key});
  @override
  State<ManagementHome> createState() => _ManagementHomeState();
}

class _ManagementHomeState extends State<ManagementHome> {
  int selected = 0;
  bool get admin => Api.user?['role'] == 'admin';
  Future<void> logout() async {
    if (!await confirm(context, 'تسجيل الخروج', 'إنهاء الجلسة على هذا الجهاز؟')) return;
    await Api.logout();
    widget.flow.history.clear();
    widget.flow.go(const Loc('shared', 11), push: false);
  }

  @override
  Widget build(BuildContext context) {
    final titles = admin
        ? ['الرئيسية', 'الحسابات', 'النظام', 'الإعدادات', 'التقارير']
        : ['الرئيسية', 'التوقعات', 'الحوادث', 'الموارد', 'الجهة'];
    final pages = <Widget>[
      admin ? AdminHomeTab(onAccount: () => openPage(context, AdminAccountPage(onLogout: logout)), goAccounts: () => setState(() => selected = 1), goSystem: () => setState(() => selected = 2), goSettings: () => setState(() => selected = 3), goLogs: () => openPage(context, const AuditPage())) : AgencyHome(goAlerts: () => setState(() => selected = 1), goIncidents: () => setState(() => selected = 2)),
      admin ? const AccountsOverview() : const AgencyForecastTab(),
      admin ? const SystemHealthPage() : const AgencyIncidents(),
      admin ? SettingsHub(maintenance: () => const MaintenancePage()) : const AgencyResourcesHub(),
      admin ? const AdminReportsHub() : AgencyOrgPage(onLogout: logout),
    ];
    return PopScope(
      canPop: selected == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) setState(() => selected = 0);
      },
      child: Scaffold(
        body: KeyedSubtree(
          key: ValueKey('${admin ? 'admin' : 'agency'}:$selected'),
          child: pages[selected],
        ),
        bottomNavigationBar: PillNav(
          selected: selected,
          onSelected: (i) => setState(() => selected = i),
          labels: titles,
          height: admin ? 60 : 73,
          hMargin: admin ? 14 : 13,
          icons: admin
              ? const [
                  Icons.home_outlined,
                  Icons.person_outline,
                  Icons.show_chart,
                  Icons.tune,
                  Icons.bar_chart,
                ]
              : const [
                  Icons.home_outlined,
                  Icons.auto_awesome,
                  Icons.description_outlined,
                  Icons.inventory_2_outlined,
                  Icons.apartment_outlined,
                ],
        ),
      ),
    );
  }
}

Future<void> detailSheet(BuildContext c, String title, List<Widget> contents) =>
    showModalBottomSheet<void>(
      context: c,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (c) => FractionallySizedBox(
        heightFactor: .85,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            12,
            20,
            24 + MediaQuery.viewInsetsOf(c).bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [sectionTitle(title), ...contents],
          ),
        ),
      ),
    );

class UsersPage extends StatefulWidget {
  final String initialFilter;
  const UsersPage({super.key, this.initialFilter = 'all'});
  @override
  State<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<UsersPage> {
  String query = '';
  late String filter = widget.initialFilter;
  final search = TextEditingController();
  bool searching = false;
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) => DataPage(
    title: searching ? 'بحث الحسابات' : 'الحسابات',
    actions: [IconButton(tooltip: 'بحث', onPressed: () => setState(() { searching = !searching; if (!searching) { search.clear(); query = ''; } }), icon: const Icon(Icons.search))],
    load: () => Api.call('GET', '/admin/users'),
    content: (c, d, reload) {
      final all = (d['users'] as List? ?? []);
      final users = all
          .where(
            (u) =>
                (filter == 'all' || u['status'] == filter) &&
                '${u['name']} ${u['email']} ${u['phone']}'.toLowerCase().contains(query.toLowerCase()),
          )
          .toList();
      return [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final e in {
              'active': 'نشط',
              'suspended': 'موقوف',
              'closed': 'مغلق',
              'all': 'الكل',
            }.entries)
              ChoiceChip(
                label: Text(e.value),
                labelPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                selected: filter == e.key,
                showCheckmark: false,
                selectedColor: const Color(0xFFC2542A),
                backgroundColor: Colors.white,
                labelStyle: TextStyle(color: filter == e.key ? Colors.white : const Color(0xFF1B1612), fontWeight: FontWeight.w800, fontVariations: const [FontVariation('wght', 800)]),
                onSelected: (_) => setState(() => filter = e.key),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (searching)
          TextField(
            controller: search,
            autofocus: true,
            decoration: const InputDecoration(hintText: 'بحث الحسابات', prefixIcon: Icon(Icons.search)),
            onChanged: (v) => setState(() => query = v),
          ),
        const SizedBox(height: 8),
        if (users.isEmpty && query.isEmpty)
          const Padding(padding: EdgeInsets.only(top: 56), child: Text('لا توجد عناصر تطابق هذا الفلتر', textAlign: TextAlign.center, style: TextStyle(color: Tf.muted, fontSize: 13)))
        else if (users.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Column(children: [
              Stack(alignment: Alignment.center, children: [
                for (final r in const [(150.0, .10), (124.0, .18)])
                  Container(width: r.$1, height: r.$1, decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFFF5A623).withValues(alpha: r.$2))),
                Container(
                  width: 92,
                  height: 92,
                  decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [Color(0xFFF7B731), Color(0xFFE08A00)], begin: Alignment.topRight, end: Alignment.bottomLeft)),
                  child: const Icon(Icons.warning_amber_rounded, color: Colors.white, size: 46),
                ),
              ]),
              const SizedBox(height: 18),
              const Text('لا نتائج', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, fontVariations: [FontVariation('wght', 800)])),
              const SizedBox(height: 6),
              const Text('جرّب اسمًا أو بريدًا آخر', style: TextStyle(color: Tf.muted)),
              const SizedBox(height: 18),
              GradientButton('مسح البحث', () {
                search.clear();
                setState(() {
                  query = '';
                  filter = 'all';
                });
              }),
            ]),
          )
        else
          ...users.map(
            (u) => EdgeCard(
              shown(u['name']),
              subtitle: roleLabel(u['role']),
              chip: statusName(u['status']),
              chipColor: u['status'] == 'active'
                  ? const Color(0xFFDDF5E8)
                  : u['status'] == 'suspended'
                  ? const Color(0xFFFCE0E4)
                  : const Color(0xFFEFE8DF),
              edge: statusEdge(u['status']),
              onTap: () async {
                await Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => AccountDetailPage(Map<String, dynamic>.from(u as Map))));
                await reload();
              },
            ),
          ),
      ];
    },
  );
}

class AccountsOverview extends StatelessWidget {
  const AccountsOverview({super.key});
  @override
  Widget build(BuildContext c) => DataPage(
    title: 'الحسابات',
    load: () async {
      final h = await Api.call('GET', '/admin/health');
      final u = await Api.call('GET', '/admin/users');
      final list = (u['users'] as List? ?? []);
      return {
        ...h,
        'pending': list.where((x) => x['status'] == 'pending').length,
        'active': list.where((x) => x['status'] == 'active').length,
      };
    },
    subtitle: 'القسم 1 · الحسابات والصلاحيات',
    content: (c, d, reload) => [
      const SizedBox(height: 4),
      Row(
        children: [
          Expanded(child: StatCard('${d['pending'] ?? 0}', 'طلبات معلقة')),
          const SizedBox(width: 12),
          Expanded(child: StatCard('${d['active'] ?? 0}', 'حسابات نشطة')),
        ],
      ),
      const SizedBox(height: 10),
      EdgeCard(
        'طلبات التسجيل',
        subtitle: 'أدوار رسمية بانتظار القرار',
        chip: '${d['pending'] ?? 0}',
        onTap: () => openPage(c, const RegistrationRequests()),
      ),
      EdgeCard(
        'الحسابات',
        subtitle: 'إدارة الأدوار والصلاحيات',
        chip: '${d['users']}',
        chipColor: const Color(0xFFD9F2E5),
        edge: const Color(0xFF2E9E6B),
        onTap: () => openPage(c, const UsersPage()),
      ),
    ],
  );
}

class HealthPage extends StatelessWidget {
  final VoidCallback? onAccount;
  const HealthPage({super.key, this.onAccount});
  @override
  Widget build(BuildContext c) => DataPage(
    title: 'لوحة النظام',
    subtitle: 'الرئيسية · حالة التشغيل',
    load: () => Api.call('GET', '/admin/health'),
    content: (c, d, reload) => [
      const SizedBox(height: 4),
      Row(
        children: [
          Expanded(child: StatCard('${d['incidents'] ?? 0}', 'حوادث')),
          const SizedBox(width: 10),
          Expanded(child: StatCard('${d['open'] ?? 0}', 'مفتوحة')),
          const SizedBox(width: 10),
          Expanded(child: StatCard('${d['uptimeSec'] ?? 0}', 'ثانية تشغيل')),
        ],
      ),
      const SizedBox(height: 10),
      if (onAccount != null) EdgeCard('حسابي', subtitle: 'الملف الشخصي وتسجيل الخروج', edge: const Color(0xFF9A8F84), onTap: onAccount),
      EdgeCard(
        'التقارير',
        subtitle: 'نتائج الاستجابة والتشغيل',
        edge: const Color(0xFF9A8F84),
        onTap: () => openPage(c, const OperationsReport(admin: true)),
      ),
      EdgeCard(
        'سجلات التدقيق',
        subtitle: 'كل قرار إداري مسجل',
        edge: const Color(0xFF9A8F84),
        onTap: () => openPage(c, const AuditPage()),
      ),
      EdgeCard(
        'النسخ والصيانة',
        subtitle: 'نسخ احتياطي للبيانات',
        edge: const Color(0xFF9A8F84),
        onTap: () => openPage(c, const MaintenancePage()),
      ),
      block([
        sectionTitle('التكاملات'),
        const Text(
          'API وقاعدة JSON يعملان ضمن هذا السيرفر. مراقبة البنية الخارجية وتكامل الأقمار الصناعية والذكاء الاصطناعي غير موصولة. لا تعرض الشاشة مؤشرات صحة وهمية لهذه الخدمات.',
        ),
      ]),
    ],
  );
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});
  @override
  Widget build(BuildContext c) => DataPage(
    title: 'إعدادات النظام',
    load: () => Api.call('GET', '/admin/settings'),
    content: (c, d, reload) {
      final s = d['settings'] as Map;
      return [
        block([
          fact('نطاق التنبيه بالكيلومتر', s['alertRadiusKm']),
          fact('ثقة عالية', s['confidenceHigh']),
          fact('ثقة متوسطة', s['confidenceMedium']),
          fact('ثقة منخفضة', s['confidenceLow']),
          const Text(
            'هذه قيم مخزنة. لا تعني أن GPS أو تنبيهات جغرافية أو نموذج AI موصول.',
          ),
        ]),
        primary('تعديل العتبات', () async {
          await openPage(
            c,
            SubmitPage(
              title: 'تعديل عتبات النظام',
              fields: [
                for (final e in {
                  'alertRadiusKm': 'نطاق التنبيه بالكيلومتر',
                  'confidenceHigh': 'حد الثقة العالية',
                  'confidenceMedium': 'حد الثقة المتوسطة',
                  'confidenceLow': 'حد الثقة المنخفضة',
                }.entries)
                  FieldSpec(
                    e.key,
                    e.value,
                    initial: s[e.key].toString(),
                    keyboard: TextInputType.number,
                  ),
              ],
              submit: (v) => Api.call('PUT', '/admin/settings', {
                for (final e in v.entries) e.key: double.tryParse(e.value),
              }),
            ),
          );
          await reload();
        }),
      ];
    },
  );
}

class AgencyDashboard extends StatelessWidget {
  const AgencyDashboard({super.key});
  @override
  Widget build(BuildContext c) => DataPage(
    title: Api.user?['name']?.toString() ?? 'الجهة الحكومية',
    subtitle: 'ممثل الجهة الحكومية · الرئيسية',
    load: () => Api.call('GET', '/agency/summary'),
    content: (c, d, reload) => [
      const SizedBox(height: 4),
      Row(
        children: [
          Expanded(child: StatCard('${d['incidents'] ?? 0}', 'حوادث مسجلة')),
          const SizedBox(width: 10),
          Expanded(child: StatCard('${d['pendingResources'] ?? 0}', 'طلبات دعم')),
          const SizedBox(width: 10),
          Expanded(child: StatCard('${d['closed'] ?? 0}', 'حوادث مغلقة')),
        ],
      ),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFFBE4D6),
          borderRadius: BorderRadius.circular(18),
        ),
        child: const Text(
          'توقعات الذكاء الاصطناعي غير متاحة. تعرض التحذيرات ما نشره المسؤولون فقط، وليست تنبؤًا آليًا أو رصد أقمار صناعية.',
          style: TextStyle(fontSize: 12, height: 1.6),
        ),
      ),
      const SizedBox(height: 6),
      EdgeCard(
        'الحوادث والتنسيق',
        subtitle: 'متابعة الحوادث والبحث',
        chip: '${d['incidents'] ?? 0}',
        onTap: () => openPage(c, const SearchIncidents()),
      ),
      EdgeCard(
        'الموارد والدعم',
        subtitle: 'طلبات الموارد من الميدان',
        chip: '${d['pendingResources'] ?? 0}',
        edge: const Color(0xFFE8A020),
        chipColor: const Color(0xFFFCEBC8),
        onTap: () => openPage(c, const AgencyResources()),
      ),
      EdgeCard(
        'نتائج الاستجابة',
        subtitle: 'تقرير التشغيل',
        edge: const Color(0xFF9A8F84),
        onTap: () => openPage(c, const OperationsReport()),
      ),
      EdgeCard(
        'التوقعات والتحذيرات',
        subtitle: 'تحذيرات منشورة من المسؤولين',
        edge: const Color(0xFFD64560),
        onTap: () => openPage(c, const AgencyAlerts()),
      ),
    ],
  );
}

class SearchIncidents extends StatefulWidget {
  const SearchIncidents({super.key});
  @override
  State<SearchIncidents> createState() => _SearchIncidentsState();
}

class _SearchIncidentsState extends State<SearchIncidents> {
  String query = '', filter = 'all';
  @override
  Widget build(BuildContext c) => DataPage(
    title: 'الحوادث والتنسيق',
    load: () => Api.call('GET', '/incidents'),
    content: (c, d, reload) {
      final items = (d['incidents'] as List? ?? [])
          .where(
            (i) =>
                (filter == 'all' || i['status'] == filter) &&
                '${i['seq']} ${i['area']}'.contains(query),
          )
          .toList();
      return [
        TextField(
          decoration: const InputDecoration(
            labelText: 'بحث بالمنطقة أو رقم الحادث',
            prefixIcon: Icon(Icons.search),
          ),
          onChanged: (v) => setState(() => query = v),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final s in [
              'all',
              'new',
              'verified',
              'dispatched',
              'controlled',
              'closed',
            ])
              FilterChip(
                label: Text(s == 'all' ? 'الكل' : statusName(s)),
                selected: s == filter,
                onSelected: (_) => setState(() => filter = s),
              ),
          ],
        ),
        if (items.isEmpty)
          emptyState('لا توجد حوادث مطابقة.')
        else
          ...items.map(
            (i) => Card(
              child: ListTile(
                title: Text('#${i['seq']} · ${shown(i['area'])}'),
                subtitle: Text(statusName(i['status'])),
                trailing: const Icon(Icons.more_horiz),
                onTap: () => detailSheet(c, 'الحادث #${i['seq']}', [
                  fact('الحالة', statusName(i['status'])),
                  fact('الوصف', i['notes']),
                  fact('الخطورة', statusName(i['severity'])),
                  primary(
                    'التفاصيل وسجل الاستجابة',
                    () => openPage(
                      c,
                      IncidentDetail(id: i['id'], role: 'agency'),
                    ),
                  ),
                  primary('تسجيل تنسيق أو خطة دعم', () async {
                    Navigator.pop(c);
                    await openPage(
                      c,
                      SubmitPage(
                        title: 'تنسيق دعم الحادث',
                        fields: const [
                          FieldSpec('department', 'الجهة المنسق معها'),
                          FieldSpec('plan', 'الخطة أو الدعم المطلوب', lines: 4),
                        ],
                        submit: (v) => Api.call(
                          'POST',
                          '/agency/incidents/${i['id']}/coordination',
                          v,
                        ),
                      ),
                    );
                    await reload();
                  }),
                ]),
              ),
            ),
          ),
      ];
    },
  );
}

class AgencyResources extends StatelessWidget {
  const AgencyResources({super.key});
  @override
  Widget build(BuildContext c) => DataPage(
    title: 'الموارد والدعم',
    load: () => Api.call('GET', '/resources'),
    content: (c, d, reload) {
      final items = d['resources'] as List? ?? [];
      return [
        const Text(
          'سجل تنسيق وتوفير موارد داخل النموذج. لا يشتري موارد ولا يرسل فرقًا خارج التطبيق.',
        ),
        if (items.isEmpty)
          emptyState('لا توجد طلبات موارد.')
        else
          ...items.map(
            (r) => block([
              sectionTitle('${r['type']} × ${r['quantity']}'),
              fact('الحالة', statusName(r['status'])),
              fact('تفاصيل الطلب', r['notes']),
              if (r['status'] == 'accepted')
                primary('تسجيل توفير الموارد', () async {
                  await openPage(
                    c,
                    SubmitPage(
                      title: 'توفير الموارد',
                      fields: const [
                        FieldSpec('notes', 'تفاصيل التوفير', lines: 3),
                      ],
                      submit: (v) => Api.call(
                        'POST',
                        '/agency/resources/${r['id']}/fulfill',
                        v,
                      ),
                    ),
                  );
                  await reload();
                }),
            ]),
          ),
      ];
    },
  );
}

class AgencyAlerts extends StatelessWidget {
  const AgencyAlerts({super.key});
  @override
  Widget build(BuildContext c) => DataPage(
    title: 'التحذيرات والتنسيق',
    load: () => Api.call('GET', '/alerts'),
    content: (c, d, reload) {
      final items = d['alerts'] as List? ?? [];
      return [
        primary('نشر تحذير للمنطقة', () async {
          await openPage(c, const AlertForm());
          await reload();
        }),
        const Text('هذه تحذيرات يكتبها المسؤولون، وليست توقعات AI.'),
        if (items.isEmpty)
          emptyState('لا توجد تحذيرات.')
        else
          ...items.map(
            (a) => block([
              sectionTitle(
                a['id'] == 'AL-demo' ? 'تنبيه تجريبي' : shown(a['title']),
              ),
              Text(shown(a['body'])),
              fact('المنطقة', a['area']),
              fact('الخطورة', statusName(a['severity'])),
              if (a['id'] == 'AL-demo')
                const Text('بيانات نموذجية ثابتة، لا يوجد تحديد موقع حي.'),
            ]),
          ),
      ];
    },
  );
}

class OperationsReport extends StatelessWidget {
  final bool admin;
  const OperationsReport({super.key, this.admin = false});
  @override
  Widget build(BuildContext c) => DataPage(
    title: 'تقرير العمليات',
    load: () => Api.call('GET', '/agency/report'),
    content: (c, d, reload) => [
      block([
        sectionTitle('ملخص من البيانات المسجلة'),
        fact('عدد الحوادث', d['incidents']),
        fact('المهام', d['dispatches']),
        fact('مهام مغلقة', d['closedDispatches']),
        fact('طلبات الموارد', d['resources']),
      ]),
      sectionTitle('التنسيق المسجل'),
      if ((d['coordination'] as List? ?? []).isEmpty)
        emptyState('لا توجد خطط تنسيق مسجلة.')
      else
        ...(d['coordination'] as List).map(
          (x) => block([
            fact('الجهة', x['department']),
            fact('الخطة', x['plan']),
            fact('الوقت', stamp(x['at'])),
          ]),
        ),
      const Text(
        'ملخص داخل التطبيق فقط. لا توجد مقارنة أقمار صناعية أو تقييم AI تلقائي.',
      ),
    ],
  );
}
