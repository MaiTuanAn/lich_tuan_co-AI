import 'dart:io' as io;

import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/services/activity_schedule.dart';
import 'package:frontend/organization/services/excel_import.dart';
import 'package:frontend/organization/services/excel_export.dart';
import 'package:frontend/organization/models/calendar.dart';

void main() {
  const dir = String.fromEnvironment('ACTIVITY_DIR');
  for (final matrix in [false, true]) {
    for (final n in [1, 2]) {
      final file = 'du_lieu_${matrix ? "tham_gia_" : ""}$n.xlsx';
      test(file, () async {
        final bytes = await io.File('$dir/$file').readAsBytes();
        final start = DateTime.utc(2026, 12, 28);
        final schedule = scheduleWorkbook(bytes, start, [])!;
        final raw = Workbook(bytes).readRows('Dữ liệu');
        final inferred = activityTemplate(raw)!;
        expect(
          inferred.map((f) => f.json()),
          schedule.fields.map((f) => f.json()),
        );
        expect(inferred.where((f) => !f.visible).map((f) => f.key), [
          'duration_hours',
          'headcount',
          if (!matrix) 'capacity',
        ]);
        final rows = schedule.rows;
        expect(rows.length, matrix ? 10 : 23);
        expect(schedule.fields.where((f) => f.visible).map((f) => f.key), [
          ...core,
          'location',
          if (matrix) 'participants',
        ]);
        expect(schedule.payload(start, file)['rows'], hasLength(rows.length));
        final output = exportWeek(
          file,
          start,
          {},
          Template({}, schedule.fields),
          rows,
          Directory([], []),
        );
        final exported = Workbook(output).readRows('Active');
        expect(
          exported[9]!.values,
          schedule.fields.where((f) => f.visible).map((f) => f.label),
        );
        expect(
          exported.values.where((r) => r.containsKey('D')).length,
          rows.length + 1,
        );
        const folder = String.fromEnvironment('SCHEDULE_OUTPUT');
        if (folder.isNotEmpty) {
          await io.Directory(folder).create(recursive: true);
          await io.File('$folder/lich_$file').writeAsBytes(output);
        }
        for (int j = 2; j <= (matrix ? 11 : 24); j++) {
          final source = raw[j]!;
          final row = rows.singleWhere((r) => r['content'] == source['A']);
          expect(row['duration_hours'], int.parse(source['B']!));
          expect(errors(row, schedule.fields, start), isEmpty);
          int hour(String key) => int.parse(row[key].substring(0, 2));
          expect(
            hour('end_time') - hour('start_time'),
            int.parse(source['B']!),
          );
          if (matrix) {
            expect(row['location'], source['C']);
            final col = String.fromCharCode(64 + j);
            final participants = [
              for (int i = 15; i <= 24; i++)
                if (raw[i]![col] == 'x') raw[i]!['A'],
            ];
            expect(row['participants'], participants.join(', '));
            expect(row['headcount'], participants.length);
          } else {
            final room = raw.values.singleWhere(
              (r) => r['E'] == row['location'],
            );
            expect(row['headcount'], int.parse(source['C']!));
            expect(
              int.parse(room['F']!),
              greaterThanOrEqualTo(row['headcount']),
            );
          }
          for (final other in rows) {
            if (row == other ||
                row['event_date'] != other['event_date'] ||
                row['start_time'].compareTo(other['end_time']) >= 0 ||
                other['start_time'].compareTo(row['end_time']) >= 0) {
              continue;
            }
            expect(row['location'], isNot(other['location']));
            if (matrix) {
              expect(
                (row['participants'] as String)
                    .split(', ')
                    .toSet()
                    .intersection(
                      (other['participants'] as String).split(', ').toSet(),
                    ),
                isEmpty,
              );
            }
          }
        }
      }, skip: dir.isEmpty);
    }
  }
}
