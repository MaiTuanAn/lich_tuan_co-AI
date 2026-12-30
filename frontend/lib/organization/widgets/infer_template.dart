import 'dart:typed_data';

import '../../providers/calendar_provider.dart';
import '../../services/activity_schedule.dart';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/calendar.dart';
import '../providers/organization_provider.dart';
import '../services/excel_import.dart';
import '../services/files.dart';
import '../services/template_inference.dart';
import 'forms.dart';

Future<(String, List<Field>)?> inferTemplate(
  BuildContext c, {
  (String, Uint8List)? selectedFile,
}) async {
  final p = c.read<OrganizationProvider>();
  final epoch = p.epoch;
  try {
    final file = selectedFile ?? await pick();
    if (file == null || !c.mounted || epoch != p.epoch) return null;
    final allowed = c.read<CalendarProvider>().allowAi;
    var ai = allowed;
    final book = Workbook(file.$2);
    var sheet = book.sheets.keys.first;
    if (book.sheets.length > 1) {
      if (!await panel(
        c,
        file.$1,
        (_, _) => [
          choice('Sheet', sheet, {
            for (final s in book.sheets.keys) s: s,
          }, (s) => sheet = s!),
        ],
        save: (_) async {},
      )) {
        return null;
      }
    }
    if (!c.mounted) return null;
    final rows = book.readRows(sheet)..removeWhere((_, r) => r.isEmpty);
    if (rows.isEmpty) throw l('Trang tính trống', 'Empty sheet');
    final activityFields = activityTemplate(rows);
    if (activityFields != null) {
      return (file.$1.substring(0, file.$1.lastIndexOf('.')), activityFields);
    }
    var header = suggestHeader(rows);
    final headerOk = await panel(
      c,
      l('Chọn hàng tiêu đề', 'Select header row'),
      (_, set) => [
        Text('${file.$1} · $sheet'),
        choice(l('Dòng Excel', 'Excel row'), '$header', {
          for (final e in rows.entries) '${e.key}': '${e.key}',
        }, (s) => set(() => header = int.parse(s!))),
        Text(rows[header]!.values.join(' · ')),
        if (allowed)
          SwitchListTile(
            value: ai,
            onChanged: (v) => set(() => ai = v),
            title: Text(
              l(
                'Gửi các tiêu đề trên đến Gemini',
                'Send these headers to Gemini',
              ),
            ),
          )
        else
          Text(
            l(
              'Nhận diện tại máy. Có thể bật Gemini trong Cài đặt → Trợ lý AI.',
              'Local suggestions. Enable Gemini in Settings → AI Assistant for AI.',
            ),
          ),
      ],
      action: l('Phân tích', 'Analyze'),
      save: (_) async {},
    );
    if (!headerOk) return null;
    final labels = headerLabels(rows, header);
    if (!c.mounted || epoch != p.epoch) return null;
    Rows hints = [];
    var fallback = false;
    if (ai) {
      final messenger = ScaffoldMessenger.of(c);
      final bar = messenger.showSnackBar(
        SnackBar(
          content: Text(l('Đang nhận diện cột…', 'Detecting columns…')),
          duration: const Duration(seconds: 45),
        ),
      );
      try {
        final result = await p.ask('ai-import-excel', {
          'mode': 'template',
          'headers': labels,
        });
        if (result == null) return null;
        hints = Rows.from(result['columns'])
          ..sort((a, b) => a['index'].compareTo(b['index']));
      } catch (_) {
        fallback = true;
      } finally {
        bar.close();
      }
    }
    if (!c.mounted || epoch != p.epoch) return null;
    final fs = suggestedFields(labels, hints);
    final source = fs.take(labels.length).toList();
    final bindings = source
        .map((f) => knownFields.containsKey(f.key) ? f.key : 'other')
        .toList();
    final options = {
      'other': l('Cột tùy chỉnh', 'Custom field'),
      'skip': l('Bỏ qua', 'Skip'),
      for (final f in knownFields.values) f.key: f.label,
    };
    final ok = await panel(
      c,
      l('Xác nhận các cột', 'Review columns'),
      (_, set) => [
        Text(file.$1),
        if (fallback)
          Text(
            l(
              'AI chưa khả dụng. Đang dùng gợi ý tại máy.',
              'AI unavailable. Using local suggestions.',
            ),
          ),
        for (final (i, label) in labels.indexed)
          choice(
            label,
            bindings[i],
            options,
            (v) => set(() => bindings[i] = v!),
          ),
        for (final k
            in core
                .take(4)
                .where((k) => k != 'end_time' && !bindings.contains(k)))
          Text(
            '⚠ ${knownFields[k]!.label} · ${l("Chưa khớp, sẽ thêm trường bắt buộc", "Unmatched, will add required field")}',
          ),
      ],
      action: l('Tiếp tục thiết kế', 'Continue to designer'),
      save: (_) async {
        final unique = bindings.where((k) => k != 'other' && k != 'skip');
        if (unique.length != unique.toSet().length) {
          throw l(
            'Có hai cột cùng vai trò. Hãy chọn lại.',
            'Duplicate role. Review the mapping.',
          );
        }
        if (bindings.every((k) => k == 'skip')) {
          throw l('Chọn ít nhất một cột', 'Select at least one column');
        }
      },
    );
    if (!ok || !c.mounted) return null;
    final result = <Field>[];
    for (final (i, key) in bindings.indexed) {
      if (key == 'skip') continue;
      final f = key == 'other'
          ? Field(
              'column_${i + 1}',
              labels[i],
              source[i].type == 'dropdown' ? 'text' : source[i].type,
            )
          : Field.from(knownFields[key]!.json());
      f.aliases = {...f.aliases, f.label, labels[i]}.toList();
      f.label = labels[i];
      f.visible = true;
      result.add(f);
    }
    for (final k in core) {
      if (!bindings.contains(k)) result.add(Field.from(knownFields[k]!.json()));
    }
    return (file.$1.substring(0, file.$1.lastIndexOf('.')), result);
  } catch (e) {
    if (c.mounted) {
      await panel(
        c,
        l('Không thể nhận diện mẫu', 'Cannot detect template'),
        (_, _) => [Text('$e')],
      );
    }
    return null;
  }
}
