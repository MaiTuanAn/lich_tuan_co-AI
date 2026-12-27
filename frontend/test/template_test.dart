import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/organization/models/calendar.dart';
import 'package:frontend/organization/services/excel_import.dart';
import 'package:frontend/organization/services/template_inference.dart';
import 'package:frontend/organization/services/excel_export.dart';

void main() {
  test(
    'Unknown Excel headers survive incomplete AI suggestions and renaming',
    () {
      final data = {
        1: {'A': 'Report'},
        4: {'A': 'Ngày', 'B': 'Giờ', 'C': 'Chuyên đề', 'D': 'Thiết bị'},
        5: {'A': '2026-05-04', 'B': '8g', 'C': 'A', 'D': 'X'},
      };
      expect(suggestHeader(data), 4);
      final fields = suggestedFields(data[4]!.values.toList(), [
        {'index': 2, 'binding': 'content', 'type': 'textarea'},
      ]);
      fields.firstWhere((f) => f.key == 'content').label = 'Nội dung';
      final row = Sheet(
        data,
        fields,
      ).rows(DateTime.utc(2026, 5, 4), Directory([], [])).single;
      expect(row['content'], 'A');
      expect(row['column_4'], 'X');
      expect(fields.where((f) => f.fixed), hasLength(4));
    },
  );
  final fields = preset(1)
    ..add(Field('projector', 'Máy chiếu', 'checkbox', true));
  final day = DateTime.utc(2026, 5, 4);
  final dir = Directory([], [
    for (final code in ['F101', 'F102'])
      {
        'code': code,
        'resource_type': 'room',
        'id': 'id-$code',
        'capacity': code == 'F101' ? 60 : 80,
        'is_active': true,
      },
  ]);
  final row = <String, dynamic>{
    'event_date': iso(day),
    'start_time': '08:00',
    'end_time': '09:00',
    'room': 'id-F101',
    'content': 'Lý',
    'student_count': 45,
    'projector': false,
  };
  test('11 field types, required, ranges, aliases, false/0', () {
    final values = <String, dynamic>{
      'text': 'test',
      'textarea': 'line',
      'number': 0,
      'date': iso(day),
      'time': '00:00',
      'dropdown': 'x',
      'multi_select': ['x'],
      'checkbox': false,
      'user': 'a',
      'url': 'https://example.test',
      'reference': 'b',
    };
    for (final type in types) {
      final f = Field('key', 'Title', type, true, true, [], ['x']);
      expect(Field.from(f.json()).error(values[type]), isNull, reason: type);
      expect(f.error(null), isNotNull);
    }
    expect(
      Field('n', 'n', 'number', false, true, [], [], {'max': 5}).error(6),
      isNotNull,
    );
    final sheet = Sheet({
      1: {'A': 'GV', 'B': 'SL sinh viên', 'C': 'Phòng học', 'D': 'Máy chiếu'},
      2: {'A': 'A', 'B': '0', 'C': 'F101', 'D': 'false'},
    }, fields);
    final r = sheet.rows(day, dir).single;
    expect(r['lecturer'], 'A');
    expect(r['projector'], false);
    expect(r['room'], 'id-F101');
    expect(encodeRow(r, fields)['custom_fields']['student_count'], 0);
  });
  test(
    'Capacity, adjacency, simultaneous rooms, missing end and snapshots',
    () {
      expect(dir.warnings(row, fields, []), isEmpty);
      expect(
        dir.warnings({...row, 'student_count': 65}, fields, []).single,
        contains('F102'),
      );
      expect(dir.warnings({...row, 'end_time': null}, fields, []), isNotEmpty);
      expect(
        dir.warnings(row, fields, [
          {...row},
        ]),
        isNotEmpty,
      );
      expect(
        dir.warnings(row, fields, [
          {...row, 'start_time': '09:00', 'end_time': '10:00'},
        ]),
        isEmpty,
      );
      expect(
        dir.warnings(row, fields, [
          {...row, 'room': 'id-F102'},
        ]),
        isEmpty,
      );
      expect(
        dir.display(fields.firstWhere((f) => f.key == 'room'), {
          ...row,
          'resource_snapshot': {
            'room': {'code': 'F101', 'capacity': 55},
          },
        }),
        contains('55'),
      );
    },
  );
  test(
    'Reordered school workbook resolves resources and preserves booleans',
    () {
      final fs = fields.reversed.toList();
      final file = exportWeek('School', day, {}, Template({}, fs), [row], dir);
      final sheet = Workbook(file).sheet('Active', fs);
      expect(
        fingerprint(sheet.rows(day, dir).single, fs),
        fingerprint(row, fs),
      );
    },
  );
}
