import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/calendar.dart';
import '../providers/organization_provider.dart';

typedef Refresh = void Function(VoidCallback);
typedef Parts = List<Widget> Function(BuildContext, Refresh);
void notice(BuildContext c, String message) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(message)));
Future<bool> panel(
  BuildContext c,
  String title,
  Parts parts, {
  Future<void> Function(BuildContext)? save,
  String? action,
  bool destructive = false,
  double width = 560,
  GlobalKey<FormState>? formKey,
}) async {
  String? error;
  bool waiting = false;
  return await showDialog<bool>(
        context: c,
        useRootNavigator: false,
        builder: (dialog) => StatefulBuilder(
          builder: (ctx, set) {
            return AlertDialog(
              insetPadding: const EdgeInsets.all(12),
              scrollable: true,
              title: Text(title),
              content: SizedBox(
                width: width,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ...parts(ctx, set),
                    if (error != null)
                      Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(ctx).colorScheme.error,
                        ),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: waiting ? null : () => Navigator.pop(ctx),
                  child: Text(l('Đóng', 'Close')),
                ),
                if (save != null)
                  FilledButton(
                    style: destructive
                        ? FilledButton.styleFrom(
                            backgroundColor: Theme.of(ctx).colorScheme.error,
                            foregroundColor: Theme.of(ctx).colorScheme.onError,
                          )
                        : null,
                    onPressed: waiting
                        ? null
                        : () async {
                            if (formKey?.currentState?.validate() == false) {
                              return;
                            }
                            set(() {
                              waiting = true;
                              error = null;
                            });
                            try {
                              await save(ctx);
                              if (ctx.mounted) Navigator.pop(ctx, true);
                            } catch (e) {
                              if (ctx.mounted) {
                                set(() {
                                  error = e.toString();
                                  waiting = false;
                                });
                              }
                            }
                          },
                    child: Text(waiting ? '…' : action ?? l('Lưu', 'Save')),
                  ),
              ],
            );
          },
        ),
      ) ??
      false;
}

Future<bool> confirm(BuildContext c, String prompt) => panel(
  c,
  l('Xác nhận', 'Confirm'),
  (_, _) => [Text(prompt)],
  save: (_) async {},
  action: l('Đồng ý', 'Confirm'),
);
Widget input(
  String title,
  dynamic value,
  ValueChanged<String> on, {
  int lines = 1,
  String? hint,
  FormFieldValidator<String>? validator,
  Key? key,
}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 6),
  child: TextFormField(
    key: key,
    validator: validator,
    autovalidateMode: AutovalidateMode.onUserInteraction,
    initialValue: value?.toString() ?? '',
    minLines: lines,
    maxLines: lines == 1 ? 1 : null,
    decoration: InputDecoration(
      labelText: title,
      hintText: hint,
      border: const OutlineInputBorder(),
      floatingLabelBehavior: FloatingLabelBehavior.always,
    ),
    onChanged: on,
  ),
);
Widget choice(
  String title,
  dynamic value,
  Map<String, String> items,
  ValueChanged<String?> on, {
  bool clear = false,
}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 6),
  child: DropdownButtonFormField<String>(
    isExpanded: true,
    initialValue: items.containsKey(value) ? value : null,
    decoration: InputDecoration(
      labelText: title,
      border: const OutlineInputBorder(),
    ),
    items: [
      if (clear) const DropdownMenuItem(value: '', child: Text('—')),
      for (final i in items.entries)
        DropdownMenuItem(
          value: i.key,
          child: Text(i.value, overflow: TextOverflow.ellipsis),
        ),
    ],
    onChanged: (s) => on(s == '' ? null : s),
  ),
);
Widget dynamicField(Field f, Data row, Directory dir, Refresh set) {
  final v = row[f.key];
  final label = switch (f.key) {
    'start_time' => l('Bắt đầu', 'Start'),
    'end_time' => l('Kết thúc', 'End'),
    _ => f.label,
  };
  final title = label + (f.required ? ' *' : '');
  void change(dynamic s) => set(() {
    row[f.key] = s;
  });
  if (f.type == 'checkbox') {
    return CheckboxListTile(
      title: Text(title),
      tristate: true,
      value: v is bool ? v : null,
      onChanged: change,
    );
  }
  if (f.type == 'multi_select') {
    return Wrap(
      spacing: 6,
      children: [
        Text(title),
        for (final o in f.options)
          FilterChip(
            label: Text(o),
            selected: v is List && v.contains(o),
            onSelected: (yes) {
              final selected = v is List ? v.toSet() : <dynamic>{};
              yes ? selected.add(o) : selected.remove(o);
              change(f.options.where(selected.contains).toList());
            },
          ),
      ],
    );
  }
  if (['reference', 'user', 'dropdown'].contains(f.type)) {
    final items = <String, String>{
      if (f.type == 'reference')
        for (final r in dir.resources)
          if (r['is_active'] == true &&
              r['resource_type'] == f.rules['resource_type'])
            r['id']: '${resourceLabel(r)} ${r['capacity'] ?? ''}',
      if (f.type == 'user')
        for (final m in dir.members) m['user_id']: m['display_name'],
      for (final o in f.options)
        if (f.type == 'dropdown') o: o,
    };
    return choice(title, v, items, change, clear: !f.required);
  }
  return input(
    title,
    v,
    (s) => change(f.type == 'number' ? num.tryParse(s) ?? s : s),
    lines: f.type == 'textarea' ? 3 : 1,
    hint: f.type == 'date'
        ? 'YYYY-MM-DD'
        : f.type == 'time'
        ? 'HH:mm'
        : null,
  );
}

Future<void> editEvent(
  BuildContext c, {
  Data? event,
  Data? preview,
  DateTime? day,
}) async {
  final p = c.read<OrganizationProvider>(), fs = p.template!.fields;
  final end = fs.where((f) => f.key == 'end_time').firstOrNull;
  final r = <String, dynamic>{
    if (preview == null) 'event_date': iso(day ?? p.start),
    if (day != null && !day.isUtc)
      'start_time':
          '${day.hour.toString().padLeft(2, "0")}:${day.minute.toString().padLeft(2, "0")}',
    ...?event,
    ...?preview,
  }..remove('resource_snapshot');
  await panel(
    c,
    l('Công việc', 'Event'),
    (ctx, set) => [
      for (final f in fs)
        if (f.key == 'start_time' && end != null)
          Row(
            children: [
              Expanded(child: dynamicField(f, r, p.directory, set)),
              const SizedBox(width: 12),
              Expanded(child: dynamicField(end, r, p.directory, set)),
            ],
          )
        else if (f.key != 'end_time' && (f.visible || f.fixed))
          dynamicField(f, r, p.directory, set),
      for (final w in p.directory.warnings(r, fs, p.events)) Text('⚠ $w'),
      if (event != null)
        TextButton.icon(
          icon: const Icon(Icons.delete_outline),
          label: Text(l('Xóa', 'Delete')),
          onPressed: () async {
            if (await confirm(ctx, l('Xóa công việc?', 'Delete this event?')) &&
                ctx.mounted) {
              try {
                await p.write('delete', {...p.target, 'id': event['id']});
              } catch (e) {
                if (ctx.mounted) notice(ctx, '$e');
              }
            }
          },
        ),
    ],
    save: (ctx) async {
      final issues = errors(r, fs, p.start);
      if (issues.isNotEmpty) throw issues.join('\n');
      if (preview != null) {
        preview.addAll(r);
        return;
      }
      final alerts = p.directory.warnings(r, fs, p.events);
      if (alerts.isNotEmpty && !await confirm(ctx, alerts.join('\n'))) {
        throw l('Chưa xác nhận', 'Not confirmed');
      }
      if (!ctx.mounted) return;
      await p.write('save', {
        ...p.target,
        'confirmed': alerts.isNotEmpty,
        'rows': [encodeRow(r, fs)],
      });
    },
  );
}

Future<void> clearWeek(BuildContext context) async {
  final p = context.read<OrganizationProvider>();
  if (p.week == null || p.events.isEmpty || p.busy) return;
  final epoch = p.epoch;
  final start = p.start;
  final ids = [for (final event in p.events) event['id']];
  final data = {...p.target, 'week_id': p.week!['id'], 'event_ids': ids};
  await panel(
    context,
    l('Xóa nội dung cả tuần?', 'Clear all events this week?'),
    (_, _) => [
      Text('${p.org?['name']} · ${weekTitle(start)}'),
      Text('${iso(start)} – ${iso(start.add(const Duration(days: 6)))}'),
      Text(
        l(
          'Xóa vĩnh viễn ${ids.length} công việc, kể cả các mục đang bị bộ lọc ẩn. Mẫu lịch, thông tin tuần và các tuần khác vẫn được giữ nguyên.',
          'Permanently delete all ${ids.length} events, including filtered events. The template, week details and other weeks will be kept.',
        ),
      ),
    ],
    destructive: true,
    action: l('Xóa ${ids.length} công việc', 'Delete ${ids.length} events'),
    save: (_) async {
      try {
        if (epoch != p.epoch || start != p.start) {
          throw StateError('Week changed');
        }
        await p.write('clear_week', data);
      } catch (_) {
        throw l(
          'Chưa xác nhận được kết quả xóa. Hãy tải lại tuần để kiểm tra.',
          'Could not confirm deletion. Reload the week to check.',
        );
      }
    },
  );
}

Future<void> deleteOrganization(BuildContext context) async {
  final provider = context.read<OrganizationProvider>();
  final id = provider.id;
  if (id == null) return;
  final String name = provider.org!['name'];
  await panel(
    context,
    l('Xóa cơ quan “$name”?', 'Delete “$name”?'),
    (_, _) => [
      Text(
        l(
          'Toàn bộ lịch tuần, sự kiện, mẫu lịch và tài nguyên của cơ quan này sẽ bị xóa vĩnh viễn.',
          'All weekly schedules, events, templates and resources for this organization will be permanently deleted.',
        ),
      ),
    ],
    action: l('Xóa cơ quan', 'Delete organization'),
    destructive: true,
    save: (_) async {
      try {
        await provider.deleteOrganization(id, name);
      } catch (_) {
        throw l(
          'Không thể xóa cơ quan. Hãy tải lại danh sách và thử lại.',
          'Could not delete the organization. Refresh the list and try again.',
        );
      }
    },
  );
}

Future<void> organization(BuildContext c, {bool create = false}) async {
  final p = c.read<OrganizationProvider>();
  final form = GlobalKey<FormState>();
  String name = create ? '' : p.org!['name'];
  await panel(
    c,
    create
        ? l('Tạo cơ quan', 'Create organization')
        : l('Cơ quan', 'Organization'),
    (ctx, set) => [
      Form(
        key: form,
        child: input(
          l('Tên cơ quan', 'Organization name'),
          name,
          (v) => name = v,
          validator: (value) => (value ?? '').trim().isEmpty
              ? l('Vui lòng nhập tên cơ quan.', 'Enter the organization name.')
              : null,
        ),
      ),
    ],
    formKey: form,
    save: (_) async {
      await p.write(create ? 'create' : 'settings', {
        'name': name.trim(),
        if (create)
          'template': {
            'name': l('Lịch tuần', 'Weekly schedule'),
            'action': 'publish',
            'administrative': true,
            'fields': [
              ...preset(0),
              Field('headcount', 'Số người', 'number'),
            ].map((f) => f.json()).toList(),
          },
      });
    },
  );
}

String resourceLabel(Data r) => norm(r['name']) == norm(r['code'])
    ? r['name']
    : "${r['code']} · ${r['name']}";

Future<void> resources(BuildContext c) async {
  final p = c.read<OrganizationProvider>();
  Future<void> edit(BuildContext ctx, [Data? item]) async {
    final form = GlobalKey<FormState>();
    final r = <String, dynamic>{
      'resource_type': 'room',
      'is_active': true,
      ...?item,
    };
    await panel(
      ctx,
      l('Tài nguyên', 'Resource'),
      (_, set) => [
        Form(
          key: form,
          child: Column(
            children: [
              choice(
                isRoom(r)
                    ? l('Loại phòng', 'Room type')
                    : l('Loại tài nguyên', 'Resource type'),
                r['resource_type'],
                {
                  for (final a in p.directory.resources)
                    a['resource_type']: a['resource_type'],
                  for (final t in p.templates)
                    for (final f in t.fields)
                      if (f.type == 'reference')
                        f.rules['resource_type']: f.rules['resource_type'],
                  'room': l('Phòng', 'Room'),
                  if (p.templates.any(
                    (t) => t.fields.any(
                      (f) => f.rules['resource_type'] == 'classroom',
                    ),
                  ))
                    'classroom': l('Phòng học', 'Classroom'),
                  if (p.templates.any(
                    (t) => t.fields.any(
                      (f) => f.rules['resource_type'] == 'meeting_room',
                    ),
                  ))
                    'meeting_room': l('Phòng họp', 'Meeting room'),
                  'car': l('Xe', 'Vehicle'),
                  'equipment': l('Thiết bị', 'Equipment'),
                },
                (v) => set(() => r['resource_type'] = v!),
              ),
              if (!isRoom(r))
                input(
                  l('Mã', 'Code'),
                  r['code'],
                  (v) => r['code'] = v,
                  key: const ValueKey('code'),
                ),
              input(
                isRoom(r) ? l('Tên phòng', 'Room name') : l('Tên', 'Name'),
                r['name'],
                (v) => r['name'] = v,
                key: const ValueKey('name'),
                validator: (v) => blank(v)
                    ? (isRoom(r)
                          ? l('Vui lòng nhập tên phòng.', 'Enter a room name.')
                          : l('Vui lòng nhập tên.', 'Enter a name.'))
                    : null,
              ),
              input(
                l('Sức chứa', 'Capacity'),
                r['capacity'],
                (v) => r['capacity'] = v.isEmpty ? null : v,
                validator: (v) =>
                    !blank(v) && (int.tryParse(v!.trim()) ?? -1) < 0
                    ? l(
                        'Nhập số nguyên không âm.',
                        'Enter a non-negative integer.',
                      )
                    : null,
              ),
            ],
          ),
        ),
        if (item != null)
          SwitchListTile(
            title: Text(l('Đang sử dụng', 'Active')),
            value: r['is_active'],
            onChanged: (v) => set(() => r['is_active'] = v),
          ),
      ],
      formKey: form,
      save: (_) async {
        final name = r['name'].toString().trim();
        final legacy =
            item != null &&
            isRoom(item) &&
            norm(item['name']) != norm(item['code']);
        final code = isRoom(r) ? (legacy ? item['code'] : name) : r['code'];
        if (blank(code)) throw l('Vui lòng nhập mã.', 'Enter a code.');
        if (p.directory.resources.any(
          (a) =>
              a['id'] != r['id'] &&
              (norm(a['code']) == norm(code) ||
                  isRoom(r) && isRoom(a) && norm(a['name']) == norm(name)),
        )) {
          throw l(
            'Tên hoặc mã đã được sử dụng.',
            'Name or code already in use.',
          );
        }
        await p.write('resource', {...r, 'code': code, 'name': name});
      },
    );
  }

  await panel(
    c,
    l('Danh mục tài nguyên', 'Resources'),
    (ctx, _) => [
      for (final r in p.directory.resources)
        ListTile(
          title: Text(isRoom(r) ? r['name'] : resourceLabel(r)),
          subtitle: Text('${r['resource_type']} · ${r['capacity'] ?? '—'}'),
          trailing: Icon(r['is_active'] ? Icons.edit : Icons.block),
          onTap: () => edit(ctx, r),
        ),
      FilledButton(
        onPressed: () => edit(ctx),
        child: Text(l('Thêm tài nguyên', 'Add resource')),
      ),
    ],
  );
}
