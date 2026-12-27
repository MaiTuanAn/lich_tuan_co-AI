import '../../providers/calendar_provider.dart';

import 'package:flutter/material.dart';

import 'dart:typed_data';

import 'package:provider/provider.dart';

import '../models/calendar.dart';
import '../providers/organization_provider.dart';
import '../services/files.dart';
import '../services/excel_import.dart';
import '../services/excel_export.dart';
import 'forms.dart';
import 'designer.dart';

void exportFile(BuildContext c) {
  final p = c.read<OrganizationProvider>();
  try {
    download(
      'calendar-${iso(p.start)}.xlsx',
      exportWeek(
        p.org!['name'],
        p.start,
        p.week ?? {},
        p.template!,
        p.events,
        p.directory,
      ),
    );
  } catch (e) {
    notice(c, '$e');
  }
}

Future<void> importFile(
  BuildContext c, {
  (String, Uint8List)? selectedFile,
  String? selectedSheet,
}) async {
  final p = c.read<OrganizationProvider>();
  final token = p.epoch;
  try {
    final file = selectedFile ?? await pick();
    if (file == null || !c.mounted || token != p.epoch) return;
    final book = Workbook(file.$2);
    var name = selectedSheet ?? book.sheets.keys.first;
    if (book.sheets.length > 1 && selectedSheet == null) {
      final ok = await panel(
        c,
        file.$1,
        (_, _) => [
          choice('Sheet', name, {
            for (final s in book.sheets.keys) s: s,
          }, (s) => name = s!),
        ],
        save: (_) async {},
      );
      if (!ok || !c.mounted) return;
    }
    final fs = p.template!.fields;
    final sheet = book.sheet(name, fs);
    if (sheet.start != null && sheet.start != p.start && selectedFile == null) {
      final move = await confirm(
        c,
        '${p.org!["name"]} · ${l("Chuyển tới tuần trong tệp để xem trước?", "Open the file week for preview?")} ${iso(sheet.start!)}',
      );
      if (!c.mounted || token != p.epoch) return;
      if (move) {
        final original = p.id;
        await p.load(date: sheet.start);
        await WidgetsBinding.instance.endOfFrame;
        final next = p.navigation.currentState?.overlay?.context;
        if (p.epoch == token + 1 &&
            p.id == original &&
            p.id != null &&
            p.template != null &&
            next != null &&
            next.mounted) {
          await importFile(next, selectedFile: file, selectedSheet: name);
        }
        return;
      }
    }
    final dest = '${p.org!['name']} · ${weekTitle(p.start)} · ${iso(p.start)}';
    final ok = await panel(
      c,
      l('Ánh xạ Excel', 'Map columns'),
      (ctx, set) => [
        Text('${file.$1} · $name\n→ $dest'),
        if (sheet.org.isNotEmpty && sheet.org != p.org!['name'] ||
            sheet.start != null && sheet.start != p.start)
          Text(
            '⚠ ${sheet.org} · ${sheet.start == null ? '' : weekTitle(sheet.start!)}',
          ),
        for (final e in sheet.columns.entries)
          Row(
            children: [
              Expanded(
                child: choice(
                  '${e.key} · ${e.value}',
                  sheet.mapping[e.key],
                  {for (final f in fs) f.key: f.label},
                  (v) => set(() {
                    if (v == null) {
                      sheet.mapping.remove(e.key);
                    } else {
                      sheet.mapping[e.key] = v;
                    }
                  }),
                  clear: true,
                ),
              ),
              if (p.id != null && sheet.mapping[e.key] == null)
                IconButton(
                  icon: const Icon(Icons.add),
                  tooltip: l('Đề xuất cột vào nháp', 'Add to draft'),
                  onPressed: () =>
                      designer(ctx, base: p.template, extra: e.value),
                ),
            ],
          ),
      ],
      action: l('Xem trước', 'Preview'),
      save: (ctx) async {
        if (sheet.mapping.values.toSet().length != sheet.mapping.length) {
          throw l('Ánh xạ trùng', 'Duplicate mapping');
        }
        final ignored = sheet.columns.entries
            .where((e) => sheet.mapping[e.key] == null)
            .map((e) => e.value);
        if (ignored.isNotEmpty &&
            !await confirm(
              ctx,
              '${l("Bỏ qua", "Ignore")} ${ignored.join(', ')}?',
            )) {
          throw l('Kiểm tra lại', 'Review mapping');
        }
      },
    );
    if (!ok || !c.mounted || token != p.epoch) return;
    final rows = sheet.rows(p.start, p.directory);
    if (rows.isEmpty || rows.length > 1000) {
      throw FormatException(l('Cần 1–1000 dòng', 'Expected 1–1000 rows'));
    }
    final selected = rows.toSet();
    final messenger = ScaffoldMessenger.of(c);
    List<String> issues(Data r) => errors(r, fs, p.start);
    final existing = p.events.map((r) => fingerprint(r, fs)).toSet();
    await panel(
      c,
      l('Duyệt dữ liệu', 'Review import'),
      (ctx, set) {
        final seen = {...existing};
        final dup = {
          for (final r in rows)
            if (!seen.add(fingerprint(r, fs))) r,
        };
        final bad = rows.where((r) => issues(r).isNotEmpty).length;
        final peers = [...p.events, ...selected];
        return [
          Text(
            '${file.$1} → $dest\n${l("Hợp lệ", "Valid")} ${rows.length - bad} · ${l("Cần sửa", "Invalid")} $bad · ${l("Nghi trùng", "Duplicates")} ${dup.length} · ${l("Bỏ qua", "Skipped")} ${rows.length - selected.length}',
          ),
          SizedBox(
            height: 340,
            child: ListView.builder(
              itemCount: rows.length,
              itemBuilder: (_, i) {
                final r = rows[i];
                final alerts = [
                  ...issues(r),
                  ...r['alerts'],
                  ...p.directory.warnings(r, fs, peers),
                  if (dup.contains(r)) l('Nghi trùng', 'Duplicate'),
                ];
                return Card(
                  child: Column(
                    children: [
                      CheckboxListTile(
                        value: selected.contains(r),
                        onChanged: (v) => set(() {
                          if (v == true) {
                            selected.add(r);
                          } else {
                            selected.remove(r);
                          }
                        }),
                        title: Text(
                          '#${r['source']} · ${r['event_date'] ?? '?'} · ${r['start_time'] ?? '?'} – ${r['end_time'] ?? ''}\n${r['content'] ?? ''}',
                        ),
                        subtitle: alerts.isEmpty
                            ? null
                            : Text('⚠ ${alerts.join(' · ')}'),
                      ),
                      ExpansionTile(
                        title: Text(l('Dữ liệu gốc', 'Source')),
                        children: [
                          SelectableText('${r['raw']}'),
                          for (final f in fs)
                            Text('${f.label}: ${p.directory.display(f, r)}'),
                        ],
                      ),
                      Wrap(
                        children: [
                          TextButton(
                            onPressed: () async {
                              await editEvent(ctx, preview: r);
                              if (ctx.mounted) set(() {});
                            },
                            child: Text(l('Sửa', 'Edit')),
                          ),
                          if (alerts.isNotEmpty &&
                              ctx.read<CalendarProvider>().allowAi)
                            TextButton(
                              onPressed: () async {
                                try {
                                  final response = await p.ask(
                                    'ai-import-excel',
                                    {
                                      'rows': [
                                        {
                                          'source': r['source'],
                                          'cells': {
                                            for (final e
                                                in sheet.mapping.entries)
                                              if (fs
                                                          .firstWhere(
                                                            (f) =>
                                                                f.key ==
                                                                e.value,
                                                          )
                                                          .error(r[e.value]) !=
                                                      null ||
                                                  blank(r[e.value]))
                                                e.value: r['raw'][e.key],
                                          },
                                        },
                                      ],
                                    },
                                  );
                                  if (ctx.mounted && response != null) {
                                    final suggestion = response['rows'][0];
                                    if (await confirm(ctx, '$suggestion') &&
                                        ctx.mounted) {
                                      set(() {
                                        for (final f in fs) {
                                          if (suggestion['values']?[f.key] !=
                                              null) {
                                            r[f.key] =
                                                suggestion['values'][f.key];
                                          }
                                        }
                                      });
                                    }
                                  }
                                } catch (e) {
                                  if (ctx.mounted) {
                                    notice(
                                      ctx,
                                      l('AI không khả dụng', 'AI unavailable'),
                                    );
                                  }
                                }
                              },
                              child: const Text('AI'),
                            ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ];
      },
      width: 900,
      action: l('Xác nhận lưu', 'Confirm import'),
      save: (ctx) async {
        if (selected.isEmpty || selected.any((r) => issues(r).isNotEmpty)) {
          throw l('Sửa hoặc bỏ chọn dòng lỗi', 'Fix or deselect invalid rows');
        }
        final warnings = selected
            .expand(
              (r) => [
                ...r['alerts'],
                ...p.directory.warnings(r, fs, [...selected, ...p.events]),
              ],
            )
            .toSet();
        if (!await confirm(
              ctx,
              '${sheet.org} ${sheet.start == null ? '' : iso(sheet.start!)} → $dest\n${selected.length} ${l("dòng", "rows")}\n${warnings.join('\n')}',
            ) ||
            !ctx.mounted) {
          throw l('Chưa xác nhận', 'Not confirmed');
        }
        final result = await p.write('import', {
          ...p.target,
          'issued_place': sheet.place,
          'issued_on': sheet.issued.isEmpty ? null : sheet.issued,
          'next_week_notes': sheet.notes,
          'confirmed': warnings.isNotEmpty,
          'rows': [
            for (final r in rows)
              if (selected.contains(r)) encodeRow(r, fs),
          ],
        });
        if (messenger.mounted) {
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                '${l("Đã thêm", "Added")} ${result['added']} · ${l("Bỏ qua", "Skipped")} ${rows.length - result['added']}',
              ),
            ),
          );
        }
      },
    );
  } catch (e) {
    if (c.mounted) {
      notice(c, '${l("Không đọc được tệp", "Cannot read file")} · $e');
    }
  }
}
