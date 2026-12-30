import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/calendar.dart';
import '../providers/organization_provider.dart';
import '../../widgets/vertical_taskbar.dart';
import '../../widgets/mobile_bottom_bar.dart';
import '../../widgets/weekly_grid_view.dart';
import '../../widgets/ai_chat_sidebar.dart';
import 'forms.dart';
import 'excel.dart';
import 'designer.dart';

class OrganizationScreen extends StatelessWidget {
  const OrganizationScreen({super.key});
  @override
  Widget build(BuildContext context) => Consumer<OrganizationProvider>(
    builder: (context, p, _) => Navigator(
      key: p.navigation,
      onGenerateRoute: (_) =>
          MaterialPageRoute(builder: (_) => const OrganizationCalendar()),
    ),
  );
}

class OrganizationCalendar extends StatelessWidget {
  const OrganizationCalendar({super.key});
  @override
  Widget build(BuildContext c) {
    final p = c.watch<OrganizationProvider>();
    final t = p.template;
    final back = c.read<CalendarMode>().switchMode;
    final phone = MediaQuery.sizeOf(c).width < 600;
    final onFilter = t == null ? null : () => filter(c, p);
    return Scaffold(
      bottomNavigationBar: phone
          ? MobileBottomBar(work: p, onFilter: onFilter)
          : null,
      body: SafeArea(
        child: Row(
          children: [
            if (!phone) VerticalTaskbar(work: p, onFilter: onFilter),
            Expanded(
              child: Column(
                children: [
                  Material(
                    color: Theme.of(c).colorScheme.surfaceContainerLow,
                    child: Row(
                      children: [
                        const SizedBox(width: 16),
                        Expanded(
                          child: p.org == null
                              ? Text(l('Lịch cơ quan', 'Work calendar'))
                              : DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    isExpanded: true,
                                    value: p.id,
                                    items: [
                                      for (final o in p.orgs)
                                        DropdownMenuItem(
                                          value: o['id'] as String,
                                          child: Text(
                                            o['name'],
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                    ],
                                    onChanged: (v) => p.load(select: v),
                                  ),
                                ),
                        ),
                        IconButton(
                          onPressed: p.busy ? null : () => p.load(),
                          icon: const Icon(Icons.refresh),
                          tooltip: l('Tải lại', 'Reload'),
                        ),
                        if (t != null)
                          IconButton(
                            tooltip: p.grid ? 'Dạng bảng' : 'Lưới tuần',
                            icon: Icon(
                              p.grid
                                  ? Icons.table_rows_outlined
                                  : Icons.calendar_view_week,
                            ),
                            onPressed: () {
                              p.grid = !p.grid;
                              p.update();
                            },
                          ),
                        if (!p.busy && p.id != null)
                          PopupMenuButton<VoidCallback>(
                            onSelected: (fn) => fn(),
                            itemBuilder: (_) {
                              PopupMenuItem<VoidCallback> item(
                                String a,
                                String b,
                                VoidCallback action,
                              ) => PopupMenuItem(
                                value: action,
                                child: Text(l(a, b)),
                              );
                              return [
                                item(
                                  'Thông tin cơ quan',
                                  'Organization settings',
                                  () => organization(c),
                                ),
                                item(
                                  'Tạo mẫu lịch',
                                  'Create calendar template',
                                  () => createTemplate(c),
                                ),
                                item(
                                  'Mẫu lịch đã lưu',
                                  'Saved calendar templates',
                                  () => savedTemplates(c),
                                ),
                                if (t != null)
                                  item(
                                    'Đi đến tuần',
                                    'Go to week',
                                    () => goToWeek(c, p),
                                  ),
                                if (p.events.isNotEmpty && p.week != null)
                                  item(
                                    'Xóa nội dung cả tuần',
                                    'Clear all events this week',
                                    () => clearWeek(c),
                                  ),
                                if (phone) ...[
                                  item(
                                    'Tạo cơ quan',
                                    'New organization',
                                    () => organization(c, create: true),
                                  ),
                                  item(
                                    'Xóa cơ quan',
                                    'Delete organization',
                                    () => deleteOrganization(c),
                                  ),
                                  item(
                                    'Tài nguyên',
                                    'Resources',
                                    () => resources(c),
                                  ),
                                  if (t != null) ...[
                                    item(
                                      'Nhập Excel',
                                      'Import Excel',
                                      () => importFile(c),
                                    ),
                                    item(
                                      'Xuất Excel',
                                      'Export Excel',
                                      () => exportFile(c),
                                    ),
                                  ],
                                ],
                              ];
                            },
                          ),
                      ],
                    ),
                  ),
                  if (p.busy) const LinearProgressIndicator(),
                  if (!p.busy && t == null)
                    Expanded(
                      child: Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            children: [
                              Text(
                                p.error ??
                                    (p.org == null
                                        ? l(
                                            'Tạo cơ quan để bắt đầu xếp lịch.',
                                            'Create an organization to start scheduling.',
                                          )
                                        : l(
                                            'Tạo và lưu mẫu lịch để bắt đầu.',
                                            'Create and save a calendar template.',
                                          )),
                              ),
                              if (phone && p.error == null && p.org == null)
                                FilledButton(
                                  onPressed: () =>
                                      organization(c, create: true),
                                  child: Text(
                                    l('Tạo cơ quan', 'Create organization'),
                                  ),
                                ),
                              if (p.id != null)
                                FilledButton(
                                  onPressed: () => createTemplate(c),
                                  child: Text(
                                    l(
                                      'Tạo mẫu lịch',
                                      'Create calendar template',
                                    ),
                                  ),
                                ),
                              TextButton(
                                onPressed: back,
                                child: Text(
                                  l('Lịch cá nhân', 'Personal calendar'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (t != null)
                    Expanded(
                      child: LayoutBuilder(
                        builder: (ctx, box) {
                          final wide = box.maxWidth >= 850;
                          final calendar = Column(
                            children: [
                              Row(
                                children: [
                                  IconButton(
                                    onPressed: () => p.load(
                                      date: p.start.subtract(
                                        const Duration(days: 7),
                                      ),
                                    ),
                                    icon: const Icon(Icons.chevron_left),
                                  ),
                                  Expanded(
                                    child: TextButton(
                                      onPressed: () =>
                                          p.load(date: monday(today())),
                                      child: Text(
                                        '${weekTitle(p.start)} · ${shortDay(p.start)} – ${shortDay(p.start.add(const Duration(days: 6)))}',
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    onPressed: () => p.load(
                                      date: p.start.add(
                                        const Duration(days: 7),
                                      ),
                                    ),
                                    icon: const Icon(Icons.chevron_right),
                                  ),
                                ],
                              ),
                              Expanded(child: WeekView(p: p)),
                            ],
                          );
                          if (!p.chat) return calendar;
                          if (!wide) return AiChatSidebar(work: p);
                          return Row(
                            children: [
                              Expanded(child: calendar),
                              const VerticalDivider(width: 1),
                              AiChatSidebar(work: p),
                            ],
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> goToWeek(BuildContext c, OrganizationProvider p) async {
    final selected = await showDialog<DateTime>(
      context: c,
      useRootNavigator: false,
      builder: (_) => WeekPicker(start: p.start),
    );
    if (selected == null || !c.mounted) return;
    if (MediaQuery.sizeOf(c).width < 918) p.chat = false;
    if (selected == p.start) {
      p.update();
      return;
    }
    await p.load(date: selected);
  }

  Future<void> filter(BuildContext c, OrganizationProvider p) async {
    var query = p.query, filter = p.filter;
    final options = {for (final f in p.template!.visible) f.key: f.label};
    await panel(
      c,
      l('Bộ lọc', 'Filter'),
      (_, _) => [
        choice(
          l('Tìm theo', 'Search in'),
          filter,
          options,
          (v) => filter = v ?? '',
          clear: true,
        ),
        input(l('Tìm kiếm', 'Search'), query, (s) => query = s),
      ],
      action: l('Áp dụng', 'Apply'),
      save: (_) async {
        p.query = query;
        p.filter = filter;
        p.update();
      },
    );
  }
}

class WeekPicker extends StatefulWidget {
  final DateTime start;
  const WeekPicker({super.key, required this.start});
  @override
  State<WeekPicker> createState() => _WeekPickerState();
}

class _WeekPickerState extends State<WeekPicker> {
  late int year = widget.start.add(const Duration(days: 3)).year;
  @override
  Widget build(BuildContext context) {
    final first = monday(DateTime.utc(year, 1, 4));
    final next = monday(DateTime.utc(year + 1, 1, 4));
    final count = next.difference(first).inDays ~/ 7;
    final selected = widget.start.difference(first).inDays ~/ 7;
    const height = 52.0;
    return AlertDialog(
      title: Text(l('Đi đến tuần', 'Go to week')),
      content: SizedBox(
        width: 350,
        height: 400,
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left),
                  tooltip: l('Năm trước', 'Previous year'),
                  onPressed: year > 1900 ? () => setState(() => year--) : null,
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      '$year',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right),
                  tooltip: l('Năm sau', 'Next year'),
                  onPressed: year < 9999 ? () => setState(() => year++) : null,
                ),
              ],
            ),
            Expanded(
              child: ListView.builder(
                controller: controller,
                itemExtent: height,
                itemCount: count,
                itemBuilder: (_, index) {
                  final start = first.add(Duration(days: index * 7));
                  final end = start.add(const Duration(days: 6));
                  return ListTile(
                    selected: index == selected,
                    selectedTileColor: Theme.of(context)
                        .colorScheme
                        .primaryContainer,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    title: Text(
                      "${l('Tuần', 'Week')} ${index + 1}  ·  ${shortDay(start)} – ${shortDay(end)}",
                      style: const TextStyle(fontSize: 14),
                    ),
                    onTap: () => Navigator.pop(context, start),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, monday(today())),
          child: Text(l('Tuần này', 'This week')),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l('Đóng', 'Close')),
        ),
      ],
    );
  }

  late final controller = ScrollController(
    keepScrollOffset: false,
    initialScrollOffset:
        (widget.start.difference(monday(DateTime.utc(year, 1, 4))).inDays ~/ 7 -
                2)
            .clamp(0, 46) *
        52.0,
  );
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }
}

class WeekView extends StatelessWidget {
  final OrganizationProvider p;
  const WeekView({super.key, required this.p});
  @override
  Widget build(BuildContext c) {
    if (p.grid) return WeeklyGridView(work: p);
    final fs = p.template!.visible;
    final rows = p.filtered;
    final session = fs.any((f) => f.key == 'session');
    String show(Field f, Data r) =>
        p.directory.display(f, r) +
        (f.key == 'start_time' &&
                !fs.any((g) => g.key == 'end_time') &&
                !blank(r['end_time'])
            ? ' – ${r['end_time']}'
            : '');
    final groups = <(DateTime, String, Rows)>[];
    for (int i = 0; i < 7; i++) {
      final d = p.start.add(Duration(days: i));
      final day = rows.where((e) => e['event_date'] == iso(d)).toList();
      if (!session || day.isEmpty) {
        groups.add((d, '', day));
        continue;
      }
      final keys = day.map((e) => '${e['session'] ?? ''}').toSet();
      for (final k in {...sessions, ...keys}.where(keys.contains)) {
        groups.add((
          d,
          k,
          day.where((e) => (e['session'] ?? '') == k).toList(),
        ));
      }
    }
    String heading(DateTime d, String k) =>
        '${MaterialLocalizations.of(c).formatFullDate(d)}  ${{"S": l("Sáng", "Morning"), "C": l("Chiều", "Afternoon"), "T": l("Tối", "Evening")}[k] ?? k}';
    final theme = Theme.of(c);
    Widget cell(String text, Field f, {bool header = false}) => Container(
      width: f.key == 'content' ? 300 : 160,
      padding: const EdgeInsets.all(10),
      child: Text(text, style: header ? theme.textTheme.titleSmall : null),
    );
    return LayoutBuilder(
      builder: (ctx, box) {
        final mobile = box.maxWidth < 600;
        final notes = Text(
          '${l("Lịch dự kiến tuần sau", "Next week")}\n${p.week?['next_week_notes'] ?? ''}',
        );
        if (mobile) {
          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              Text(p.template!.title),
              for (final (d, k, items) in groups) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(heading(d, k)),
                  trailing: p.id != null
                      ? IconButton(
                          onPressed: () => editEvent(c, day: d),
                          icon: const Icon(Icons.add),
                        )
                      : null,
                ),
                for (final r in items)
                  Card(
                    child: ExpansionTile(
                      title: Text(
                        '${r['start_time']} · ${r['content']}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      children: [
                        for (final f in fs)
                          ListTile(
                            title: Text(f.label),
                            subtitle: Text(show(f, r)),
                          ),
                        if (p.id != null)
                          TextButton(
                            onPressed: () => editEvent(c, event: r),
                            child: Text(l('Chỉnh sửa', 'Edit')),
                          ),
                      ],
                    ),
                  ),
              ],
              notes,
            ],
          );
        }
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: fs
                .fold<double>(
                  0,
                  (sum, f) => sum + (f.key == 'content' ? 300 : 160),
                )
                .clamp(box.maxWidth, double.infinity),
            child: ListView(
              children: [
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Text(p.template!.title),
                ),
                Row(
                  children: [
                    for (final f in fs) cell(f.label, f, header: true),
                  ],
                ),
                for (final (d, k, items) in groups) ...[
                  Material(
                    color: theme.colorScheme.secondaryContainer,
                    child: InkWell(
                      onTap: p.id != null ? () => editEvent(c, day: d) : null,
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Text(
                          heading(d, k),
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                    ),
                  ),
                  for (final r in items) ...[
                    InkWell(
                      onTap: p.id != null ? () => editEvent(c, event: r) : null,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [for (final f in fs) cell(show(f, r), f)],
                      ),
                    ),
                    const Divider(height: 1),
                  ],
                ],
                Padding(padding: const EdgeInsets.all(16), child: notes),
              ],
            ),
          ),
        );
      },
    );
  }
}
