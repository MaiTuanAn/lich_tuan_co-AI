import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/calendar.dart';
import '../providers/organization_provider.dart';
import '../services/template_inference.dart';
import 'forms.dart';
import 'infer_template.dart';

List<String> split(String text) => text
    .split(',')
    .map((x) => x.trim())
    .where((x) => x.isNotEmpty)
    .toSet()
    .toList();
Future<Field?> properties(
  BuildContext c,
  List<Field> fields, [
  Field? original,
]) async {
  var key = original?.key ?? '';
  final f = original == null ? Field('', '') : Field.from(original.json());
  final rules = Data.from(f.rules);
  final ok = await panel(
    c,
    l('Thuộc tính cột', 'Field settings'),
    (_, set) => [
      if (original == null || original.key.isEmpty)
        input('Key', key, (s) => key = s.trim(), hint: 'field_key')
      else
        Text(key),
      input(l('Nhãn', 'Label'), f.label, (s) => f.label = s),
      if (original == null ||
          original.key.isEmpty ||
          original.key.startsWith('column_'))
        choice(l('Kiểu', 'Type'), f.type, {
          for (final t in types) t: t,
        }, (v) => set(() => f.type = v!)),
      if (!f.fixed)
        SwitchListTile(
          title: Text(l('Bắt buộc', 'Required')),
          value: f.required,
          onChanged: (v) => set(() {
            f.required = v;
            if (v) f.visible = true;
          }),
        ),
      if (!f.required)
        SwitchListTile(
          title: Text(l('Hiển thị', 'Visible')),
          value: f.visible,
          onChanged: (v) => set(() => f.visible = v),
        ),
      input(
        l('Bí danh Excel', 'Excel aliases'),
        f.aliases.join(', '),
        (s) => f.aliases = split(s),
      ),
      if (['dropdown', 'multi_select'].contains(f.type))
        input(
          l(
            'Mã lựa chọn (phân cách bằng dấu phẩy)',
            'Option codes (comma separated)',
          ),
          f.options.join(', '),
          (s) => f.options = split(s),
        ),
      if (f.type == 'reference') ...[
        input(
          l('Loại tài nguyên', 'Resource type'),
          rules['resource_type'],
          (v) => rules['resource_type'] = v,
        ),
        choice(
          l('Trường kiểm tra sức chứa', 'Capacity check field'),
          rules['count_key'],
          {
            for (final a in fields)
              if (a.type == 'number') a.key: a.label,
          },
          (v) {
            if (v == null) {
              rules.remove('count_key');
            } else {
              rules['count_key'] = v;
            }
          },
          clear: true,
        ),
      ],
      for (final k in f.type == 'number' ? ['min', 'max'] : ['length'])
        input(k, rules[k], (s) {
          if (s.isEmpty) {
            rules.remove(k);
          } else {
            rules[k] = num.tryParse(s) ?? s;
          }
        }),
    ],
    save: (_) async {
      if (!RegExp(r'^[a-z][a-z0-9_]{0,62}$').hasMatch(key) ||
          fields.any((a) => a != original && a.key == key) ||
          f.label.trim().isEmpty) {
        throw l('Kiểm tra khóa và nhãn', 'Check key and label');
      }
      f.rules = rules;
    },
  );
  return ok ? Field.from({...f.json(), 'field_key': key}) : null;
}

Future<void> designer(
  BuildContext c, {
  Template? base,
  String? extra,
  (String, List<Field>)? inferred,
}) async {
  final p = c.read<OrganizationProvider>();
  final fields =
      inferred?.$2 ??
      base?.fields.map((f) => Field.from(f.json())).toList() ??
      [for (final k in core) Field.from(knownFields[k]!.json())];
  String name = inferred?.$1 ?? base?.data['name'] ?? '';
  if (extra != null) {
    final proposed = await properties(c, fields, Field('', extra));
    if (proposed == null || !c.mounted) return;
    fields.add(proposed);
  }
  bool mobile = false;
  await panel(
    c,
    base == null
        ? l('Tạo mẫu lịch', 'Create calendar template')
        : l('Sửa mẫu lịch', 'Edit calendar template'),
    (ctx, set) => [
      if (inferred != null)
        Text(
          l(
            'Chỉ lưu cấu trúc cột. Không nhập sự kiện từ tệp.',
            'Save columns only. No events will be imported.',
          ),
        ),
      input(l('Tên mẫu', 'Template name'), name, (v) => name = v),
      SizedBox(
        height: 310,
        child: ReorderableListView.builder(
          itemCount: fields.length,
          onReorderItem: (from, to) =>
              set(() => fields.insert(to, fields.removeAt(from))),
          itemBuilder: (context, i) {
            final f = fields[i];
            return ListTile(
              key: ValueKey(f.key),
              title: Text('${f.label}${f.required ? ' *' : ''}'),
              subtitle: Text(
                [
                  f.key,
                  f.type,
                  if (!f.visible) l('Ẩn trên lịch', 'Hidden on calendar'),
                ].join(' · '),
              ),
              leading: f.fixed
                  ? const Icon(Icons.lock_outline)
                  : IconButton(
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: () => set(() => fields.removeAt(i)),
                    ),
              onTap: () async {
                final next = await properties(ctx, fields, f);
                if (next != null && ctx.mounted) set(() => fields[i] = next);
              },
            );
          },
        ),
      ),
      OutlinedButton(
        onPressed: () async {
          final f = await properties(ctx, fields);
          if (f != null && ctx.mounted) set(() => fields.add(f));
        },
        child: Text(l('Thêm cột', 'Add field')),
      ),
      SwitchListTile(
        value: mobile,
        title: Text(l('Xem trước điện thoại', 'Mobile preview')),
        onChanged: (v) => set(() => mobile = v),
      ),
      if (mobile)
        Card(
          child: Column(
            children: [
              for (final f in fields)
                if (f.visible)
                  ListTile(title: Text(f.label), subtitle: Text(f.type)),
            ],
          ),
        )
      else
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final f in fields)
                if (f.visible) Chip(label: Text(f.label)),
            ],
          ),
        ),
    ],
    save: (_) async {
      if (name.trim().isEmpty) throw l('Nhập tên mẫu', 'Enter a template name');
      await p.write('template', {
        'id': base?.id,
        'name': name.trim(),
        'action': extra == null ? 'publish' : 'draft',
        'administrative': base?.data['administrative'] ?? false,
        'fields': fields.map((f) => f.json()).toList(),
      });
    },
  );
}

Future<void> createTemplate(BuildContext c) async {
  await panel(
    c,
    l('Tạo mẫu lịch', 'Create calendar template'),
    (ctx, _) => [
      FilledButton.icon(
        icon: const Icon(Icons.edit_outlined),
        label: Text(l('Tạo mẫu thủ công', 'Create manually')),
        onPressed: () => designer(ctx),
      ),
      OutlinedButton.icon(
        icon: const Icon(Icons.table_chart_outlined),
        label: Text(
          l(
            'Tạo mẫu trống từ Excel (chỉ lấy cột)',
            'Create blank template from Excel (columns only)',
          ),
        ),
        onPressed: () async {
          final result = await inferTemplate(ctx);
          if (result != null && ctx.mounted) {
            await designer(ctx, inferred: result);
          }
        },
      ),
    ],
  );
}

Future<void> savedTemplates(BuildContext c) async {
  final p = c.read<OrganizationProvider>();
  await panel(
    c,
    l('Mẫu lịch đã lưu', 'Saved calendar templates'),
    (ctx, _) => [
      if (p.templates.isEmpty)
        Text(l('Chưa có mẫu lịch nào.', 'No saved templates yet.')),
      for (final t in p.templates)
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t.data['name'], style: Theme.of(ctx).textTheme.titleMedium),
            Wrap(
              children: [
                TextButton.icon(
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(l('Sửa', 'Edit')),
                  onPressed: () => designer(ctx, base: t),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.delete_outline),
                  label: Text(l('Xóa', 'Delete')),
                  onPressed: () => panel(
                    ctx,
                    l('Xóa mẫu lịch', 'Delete calendar template'),
                    (_, _) => [
                      Text(
                        l(
                          'Xóa mẫu “${t.data['name']}”? Các tuần đã tạo vẫn được giữ nguyên.',
                          'Delete “${t.data['name']}”? Existing weeks will be preserved.',
                        ),
                      ),
                    ],
                    destructive: true,
                    action: l('Xóa', 'Delete'),
                    save: (_) async {
                      await p.write('template', {
                        'id': t.id,
                        'action': 'archive',
                      });
                    },
                  ),
                ),
              ],
            ),
            const Divider(),
          ],
        ),
      FilledButton.icon(
        icon: const Icon(Icons.add),
        label: Text(l('Tạo', 'Create')),
        onPressed: () => createTemplate(ctx),
      ),
    ],
  );
}
