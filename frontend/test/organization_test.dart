import 'dart:io' as io;

import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/organization/models/calendar.dart';
import 'package:frontend/organization/services/excel_import.dart';
import 'package:frontend/organization/services/template_inference.dart';
import 'package:frontend/organization/services/excel_export.dart';

void main() {
  final dir = Directory([], []);
  final start = DateTime.utc(2026, 5, 4);
  test('ISO week and time formats', () {
    expect(weekTitle(DateTime.utc(2025, 12, 29)), endsWith('1/2026'));
    expect(times('7g30 - 9g30'), ['07:30', '09:30']);
    expect(times('09 giờ 00'), ['09:00']);
    expect(times('8g đến 11g'), ['08:00', '11:00']);
    expect(times('0.5'), ['12:00']);
  });
  for (final i in [0, 1, 2]) {
    test('Template $i roundtrip', () {
      final fs = preset(i);
      final rows = <Data>[
        {
          'event_date': iso(start),
          'start_time': '08:00',
          'end_time': '09:00',
          'content': '=Phòng họp 1',
          'session': 'S',
          'student_count': 0,
        },
      ];
      final file = exportWeek(
        'Org',
        start,
        {},
        Template({'administrative': i == 0}, fs),
        rows,
        dir,
      );
      final sheet = Workbook(file).sheet('Active', fs);
      final read = sheet.rows(start, dir);
      expect(read.length, 1);
      expect(fingerprint(read.first, fs), fingerprint(rows.first, fs));
    });
  }
  const path = String.fromEnvironment('WORKBOOK');
  test('Local workbook acceptance', () async {
    final fs = preset(0);
    final book = Workbook(await io.File(path).readAsBytes());
    final raw = book.readRows('Active');
    final header = suggestHeader(raw);
    expect(header, 9);
    final inferred = suggestedFields(headerLabels(raw, header), []);
    expect(inferred.map((f) => f.key), unorderedEquals(fs.map((f) => f.key)));
    final sheet = book.sheet('Active', inferred);
    expect(sheet.start, start);
    final rows = sheet.rows(start, dir);
    expect(rows.length, 25);
    final target = DateTime.utc(2026, 12, 28);
    final copied = sheet.rows(target, dir, copyWeek: true);
    expect(copied.length, rows.length);
    expect(copied.expand((r) => errors(r, inferred, target)), isEmpty);
    for (final (i, row) in rows.indexed) {
      final day = DateTime.parse(row['event_date']).weekday;
      expect(copied[i], {
        ...row,
        'event_date': iso(target.add(Duration(days: day - 1))),
      });
      expect(
        inferred.map((f) => f.json()).toString(),
        isNot(contains(row['content'])),
      );
    }
    expect(rows.expand((r) => errors(r, fs, start)), isEmpty);
    Data at(int i) => rows.firstWhere((r) => r['source'] == i);
    expect(at(25)['session'], 'T');
    expect(dir.warnings(at(25), fs, rows), isNotEmpty);
    expect([
      for (int i = 32; i < 36; i++) at(i)['start_time'],
    ], everyElement('08:00'));
    expect(at(38)['end_time'], '15:00');
    final again = Workbook(
      exportWeek(
        'Test',
        start,
        {},
        Template({'administrative': true}, fs),
        rows,
        dir,
      ),
    ).sheet('Active', fs).rows(start, dir);
    expect(
      again.map((r) => fingerprint(r, fs)).toList(),
      rows.map((r) => fingerprint(r, fs)).toList(),
    );
  }, skip: path.isEmpty);
}
