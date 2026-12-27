import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../organization/models/calendar.dart';
import '../organization/providers/organization_provider.dart';
import '../organization/services/excel_import.dart';
import '../providers/calendar_provider.dart';

Data extractDocument(String name, Uint8List bytes) {
  final lower = name.toLowerCase();
  if (lower.endsWith('.pdf')) return {'pdf': base64Encode(bytes)};
  String text;
  if (lower.endsWith('.docx')) {
    final zip = ZipDecoder().decodeBytes(bytes);
    final doc = zip.findFile('word/document.xml');
    if (doc == null || doc.size > 16000000) throw const FormatException('Word');
    final xml = XmlDocument.parse(utf8.decode(doc.content as List<int>));
    text = xml
        .findAllElements('w:p')
        .map((p) => p.findAllElements('w:t').map((t) => t.innerText).join())
        .join('\n');
  } else {
    final book = Workbook(bytes);
    text = jsonEncode({
      for (final sheet in book.sheets.keys)
        sheet: book.readRows(sheet).values.toList(),
    });
  }
  if (text.trim().isEmpty || text.length > 100000) {
    throw const FormatException('Tệp trống hoặc quá dài');
  }
  return {'document': text};
}

Rows personalWeek(CalendarProvider calendar, DateTime start) {
  final first = DateTime(start.year, start.month, start.day);
  final last = DateTime(first.year, first.month, first.day + 7);
  return [
    for (final e in calendar.allEvents)
      if (e.startTime.isBefore(last) && e.endTime.isAfter(first))
        {
          'content': e.title,
          'start': e.startTime.toIso8601String(),
          'end': e.endTime.toIso8601String(),
          'location': e.description,
        },
  ];
}

String? planError(
  Rows rows,
  DateTime start,
  OrganizationProvider? org,
  Rows personal,
) {
  final fields = org?.template?.fields ?? preset(0);
  final occupied = [
    for (final e in personal)
      (DateTime.parse(e['start']), DateTime.parse(e['end'])),
  ];
  for (final event in org?.events ?? <Data>[]) {
    final from = DateTime.parse(
      "${event['event_date']}T${event['start_time']}",
    );
    final to = blank(event['end_time'])
        ? DateTime(from.year, from.month, from.day + 1)
        : DateTime.parse("${event['event_date']}T${event['end_time']}");
    occupied.add((from, to));
  }
  for (final row in rows) {
    final issues = errors(row, fields, start);
    if (issues.isNotEmpty || blank(row['end_time'])) {
      return "${row['content']} · ${issues.isEmpty ? 'Thiếu giờ kết thúc' : issues.join(', ')}";
    }
    final from = DateTime.parse("${row['event_date']}T${row['start_time']}");
    final to = DateTime.parse("${row['event_date']}T${row['end_time']}");
    if (occupied.any((slot) => from.isBefore(slot.$2) && to.isAfter(slot.$1))) {
      return "Trùng giờ hoặc thiếu giờ kết thúc trong lịch cũ · ${row['content']}";
    }
    occupied.add((from, to));
    if (org == null) continue;
    final count = row['headcount'] ?? row['student_count'];
    for (final room in org.directory.resources.where(isRoom)) {
      if (row['room'] == room['id'] ||
          norm(row['location']) == norm(room['code']) ||
          (!blank(room['name']) &&
              norm(row['location']) == norm(room['name']))) {
        if (room['is_active'] != true) {
          return "Phòng ngừng sử dụng · ${room['code']}";
        }
        if (count is num &&
            room['capacity'] != null &&
            count > room['capacity']) {
          return "Vượt sức chứa · ${room['code']}";
        }
      }
    }
    final warnings = org.directory.warnings(row, fields, org.events);
    if (warnings.isNotEmpty) return warnings.join(' · ');
  }
  return null;
}
