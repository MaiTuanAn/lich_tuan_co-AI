import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../models/calendar.dart';

String col(int n) {
  var s = '';
  for (n++; n > 0; n = (n - 1) ~/ 26) {
    s = String.fromCharCode(65 + (n - 1) % 26) + s;
  }
  return s;
}

List<String> times(String raw) {
  final value = double.tryParse(raw);
  String time(int h, int m) =>
      '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  if (value != null && value >= 0 && value < 1) {
    final minutes = (value * 1440).round();
    return [time(minutes ~/ 60, minutes % 60)];
  }
  return norm(raw).split(RegExp(r'\s*(?:-|–|đến)\s*')).map((s) {
    final m = RegExp(r'^(\d{1,2})\s*(?:(?:giờ|g|h|:)\s*(\d{1,2})?)?$')
        .firstMatch(s);
    return m == null ? s : time(int.parse(m[1]!), int.parse(m[2] ?? '0'));
  }).toList();
}

class Workbook {
  final Archive zip;
  late final Map<String, String> sheets;
  XmlDocument read(String path) =>
      XmlDocument.parse(utf8.decode(zip.findFile(path)!.content as List<int>));
  Workbook._(this.zip) {
    final targets = {
      for (final r in read(
        'xl/_rels/workbook.xml.rels',
      ).findAllElements('Relationship'))
        r.getAttribute('Id'): r.getAttribute('Target')!,
    };
    sheets = {
      for (final s in read('xl/workbook.xml').findAllElements('sheet'))
        s.getAttribute('name')!: Uri.parse('file:///xl/')
            .resolve(targets[s.getAttribute('r:id')]!)
            .path
            .substring(1),
    };
  }
  factory Workbook(List<int> bytes) {
    if (bytes.length > 8 * 1024 * 1024) throw const FormatException('> 8 MB');
    final z = ZipDecoder().decodeBytes(bytes);
    if (z.files.length > 500 ||
        z.files.fold<int>(0, (n, f) => n + f.size) > 32000000) {
      throw const FormatException('> 32 MB');
    }
    return Workbook._(z);
  }
  Map<int, Map<String, String>> readRows(String name) {
    final shared = zip.findFile('xl/sharedStrings.xml') == null
        ? <String>[]
        : read('xl/sharedStrings.xml')
              .findAllElements('si')
              .map((s) => s.innerText)
              .toList();
    final doc = read(sheets[name]!);
    final cells = <int, Map<String, String>>{};
    for (final r in doc.findAllElements('row')) {
      final i = int.parse(r.getAttribute('r')!);
      if (i > 3000) throw const FormatException('> 3000 rows');
      final line = <String, String>{};
      for (final cell in r.findElements('c')) {
        final key = cell.getAttribute('r')!.replaceAll(RegExp('[0-9]'), '');
        var v =
            cell.getElement('v')?.innerText ??
            cell.getElement('is')?.innerText ??
            '';
        if (cell.getAttribute('t') == 's') v = shared[int.parse(v)];
        if (cell.getAttribute('t') == 'b') v = v == '1' ? 'true' : 'false';
        if (cell.getElement('f') != null) v = '⚠ formula';
        if (v.trim().isNotEmpty) line[key] = v.trim();
      }
      cells[i] = line;
    }
    return cells;
  }

  Sheet sheet(String name, List<Field> fields) {
    final cells = readRows(name);
    final doc = read(sheets[name]!);
    final result = Sheet(cells, fields);
    for (final m in doc.findAllElements('mergeCell')) {
      final match = RegExp(r'^([A-Z]+)(\d+):[A-Z]+(\d+)$')
          .firstMatch(m.getAttribute('ref')!);
      if (match == null) continue;
      final start = int.parse(match[2]!), end = int.parse(match[3]!);
      if (start <= result.header ||
          end > 3000 ||
          !['session', 'event_date'].contains(result.mapping[match[1]])) {
        continue;
      }
      for (int i = start + 1; i <= end; i++) {
        if (cells[i] != null && cells[start]?[match[1]] != null) {
          cells[i]![match[1]!] = cells[start]![match[1]]!;
        }
      }
    }
    return result;
  }
}

class Sheet {
  final Map<int, Map<String, String>> cells;
  final List<Field> fields;
  final mapping = <String, String>{};
  int header = 0;
  String org = '', notes = '', place = '', issued = '';
  DateTime? start;
  Map<String, String> get columns => cells[header]!;
  bool matches(Field f, String v) =>
      [f.key, f.label, ...f.aliases].any((x) => norm(x) == norm(v));
  Sheet(this.cells, this.fields) {
    var best = 0;
    for (final entry in cells.entries.take(80)) {
      final n = entry.value.values
          .where((v) => fields.any((f) => matches(f, v)))
          .length;
      if (n > best) {
        best = n;
        header = entry.key;
      }
    }
    if (header == 0) {
      throw FormatException(l('Không thấy tiêu đề', 'Header missing'));
    }
    for (final e in columns.entries) {
      final hits = fields.where((f) => matches(f, e.value));
      if (hits.length == 1) mapping[e.key] = hits.first.key;
    }
    if (mapping['A'] == 'event_date' &&
        mapping['D'] == 'start_time' &&
        !columns.containsKey('C') &&
        fields.any((f) => f.key == 'session')) {
      columns['C'] = 'Buổi';
      mapping['C'] = 'session';
    }
    final top = cells.entries
        .where((e) => e.key < header)
        .expand((e) => e.value.values)
        .join(' ');
    final match = RegExp(r'(\d{1,2})/(\d{1,2})/(\d{4})').firstMatch(top);
    if (match != null) {
      start = monday(
        DateTime.utc(
          int.parse(match[3]!),
          int.parse(match[2]!),
          int.parse(match[1]!),
        ),
      );
    }
    if (header > 2) {
      org = cells[2]?['B'] ?? '';
      final m = RegExp(r'^(.*), ngày (\d+) tháng (\d+) năm (\d+)')
          .firstMatch(cells[3]?['J'] ?? '');
      if (m != null) {
        place = m[1]!;
        issued = iso(
          DateTime.utc(int.parse(m[4]!), int.parse(m[3]!), int.parse(m[2]!)),
        );
      }
    }
  }
  String date(String s, DateTime target) {
    final serial = int.tryParse(s);
    if (serial != null && serial > 10000 && serial < 100000) {
      return iso(DateTime.utc(1899, 12, 30 + serial));
    }
    final m = RegExp(r'(\d{1,2})/(\d{1,2})(?:/(\d{4}))?').firstMatch(s);
    if (m == null) return s;
    for (int i = 0; i < 7; i++) {
      final d = (start ?? target).add(Duration(days: i));
      if (d.day == int.parse(m[1]!) &&
          d.month == int.parse(m[2]!) &&
          (m[3] == null || d.year == int.parse(m[3]!))) {
        return iso(d);
      }
    }
    if (m[3] != null) {
      final d = DateTime.utc(
        int.parse(m[3]!),
        int.parse(m[2]!),
        int.parse(m[1]!),
      );
      if (d.month == int.parse(m[2]!) && d.day == int.parse(m[1]!)) {
        return iso(d);
      }
    }
    return s;
  }

  Rows rows(DateTime target, Directory dir, {bool copyWeek = false}) {
    final out = <Data>[];
    for (final entry in cells.entries.where((e) => e.key > header)) {
      final raw = entry.value;
      if (raw.values.isEmpty) continue;
      if (norm(raw.values.first).startsWith('lịch dự kiến tuần sau')) {
        notes = raw.values.first.split(':').skip(1).join(':').trim();
        break;
      }
      if (raw.keys.every(
        (k) => ['event_date', 'session'].contains(mapping[k]),
      )) {
        continue;
      }
      final r = <String, dynamic>{'source': entry.key, 'raw': raw};
      final alerts = <String>[];
      for (final m in mapping.entries) {
        final s = raw[m.key];
        if (s == null) continue;
        final f = fields.firstWhere((x) => x.key == m.value);
        dynamic v = s;
        if (f.type == 'time') {
          final t = times(s);
          v = t.first;
          if (f.key == 'start_time' && t.length == 2) r['end_time'] = t.last;
          if (t.length > 2) alerts.add(s);
        } else if (f.type == 'date') {
          v = date(s, target);
        } else if (f.type == 'number') {
          v = num.tryParse(s) ?? s;
        } else if (f.type == 'checkbox') {
          v = bool.tryParse(norm(s)) ?? ({'1': true, '0': false}[s] ?? s);
        } else if (f.type == 'multi_select') {
          v = s.split(',').map((x) => x.trim()).toList();
        } else if (f.type == 'user' || f.type == 'reference') {
          final ref = f.type == 'reference';
          final matches = (ref ? dir.resources : dir.members).where(
            (a) =>
                (norm(a[ref ? 'code' : 'display_name']) == norm(s) ||
                    ref && isRoom(a) && norm(a['name']) == norm(s)) &&
                (!ref ||
                    a['resource_type'] == f.rules['resource_type'] &&
                        a['is_active'] == true),
          );
          if (matches.length == 1) {
            v = matches.first[ref ? 'id' : 'user_id'];
          } else {
            alerts.add('${f.label} · $s');
            v = null;
          }
        }
        if (r[f.key] != null && r[f.key] != v) alerts.add('${f.label} · $s');
        if (s.startsWith('⚠')) alerts.add(s);
        r[f.key] = v;
      }
      for (final e in columns.entries.where(
        (x) => ['sức chứa', 'capacity'].contains(norm(x.value)),
      )) {
        for (final f in fields.where((f) => f.type == 'reference')) {
          final cap = dir.resource(r[f.key])?['capacity'];
          if (raw[e.key] != null && raw[e.key] != '$cap') {
            alerts.add('${e.value}: ${raw[e.key]} ≠ $cap');
          }
        }
      }
      r['alerts'] = alerts;
      out.add(r);
    }
    if (copyWeek) shiftWeek(out, target, start: start);
    return out;
  }
}

DateTime? shiftWeek(Rows out, DateTime target, {DateTime? start}) {
  final dates = <Data, DateTime>{};
  for (final row in out) {
    final value = row['event_date'];
    if (value is! String) continue;
    final d = DateTime.tryParse(value);
    if (d != null && iso(d) == value) dates[row] = d;
  }
  final weeks = dates.values.map(monday).toSet();
  final source = start ?? (weeks.length == 1 ? weeks.single : null);
  for (final entry in dates.entries) {
    if (monday(entry.value) == source) {
      entry.key['event_date'] = iso(
        target.add(Duration(days: entry.value.weekday - 1)),
      );
    }
  }
  return source;
}
