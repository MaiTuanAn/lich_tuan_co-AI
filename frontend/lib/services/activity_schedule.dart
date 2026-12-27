import 'dart:typed_data';

import '../organization/models/calendar.dart';
import '../organization/services/excel_import.dart';

List<Field> activityFields(bool matrix) => [
  Field('event_date', 'Ngày', 'date', true),
  Field('start_time', 'Bắt đầu', 'time', true),
  Field('end_time', 'Kết thúc', 'time'),
  Field('content', 'Hoạt động', 'textarea', true, true, ['Tên hoạt động']),
  Field('location', 'Phòng', 'text', true, true, ['Tên phòng']),
  if (matrix) Field('participants', 'Người tham gia', 'textarea'),
  Field('duration_hours', 'Thời lượng (giờ)', 'number', false, false),
  Field('headcount', 'Số người tham gia', 'number', false, false),
  if (!matrix)
    Field('capacity', 'Sức chứa', 'number', false, false, ['Sức chứa (người)']),
];

// Recognize the workbook layout independently of scheduling. Creating a template does not require a feasible schedule.
List<Field>? activityTemplate(Map<int, Map<String, String>> rows) {
  final lines = rows.values.where((r) => r.isNotEmpty);
  if (lines.isEmpty) return null;
  final header = {for (final e in lines.first.entries) norm(e.value): e.key};
  final capacity = header.containsKey('sức chứa (người)');
  const required = {
    'tên hoạt động',
    'thời lượng (giờ)',
    'tên phòng',
    'số người tham gia',
  };
  if (!header.keys.toSet().containsAll(required) ||
      header.length != required.length + (capacity ? 1 : 0)) {
    return null;
  }
  final matrix = lines
      .skip(1)
      .any((r) => norm(r[header['tên hoạt động']]) == 'người');
  if (matrix && capacity) return null;
  return activityFields(!capacity);
}

class ActivitySchedule {
  final Rows rows;
  final bool matrix;
  ActivitySchedule(this.rows, this.matrix);

  List<Field> get fields => activityFields(matrix);

  Data payload(DateTime start, String name) {
    final schema = fields;
    return {
      'start_date': iso(start),
      'template': {
        'name': name,
        'action': 'publish',
        'fields': schema.map((f) => f.json()).toList(),
      },
      'rows': [for (final r in rows) encodeRow(r, schema)],
    };
  }
}

class _Activity {
  final String name;
  final int hours, count;
  final List<String> rooms;
  final Set<String> people;
  _Activity(this.name, this.hours, this.count, this.rooms, this.people);
}

typedef _Slot = ({int day, int hour, String room, _Activity task});

ActivitySchedule? scheduleWorkbook(
  Uint8List bytes,
  DateTime start,
  Rows resources,
) {
  final book = Workbook(bytes);
  if (book.sheets.length != 1) return null;
  final lines = book
      .readRows(book.sheets.keys.single)
      .values
      .where((r) => r.isNotEmpty)
      .toList();
  if (lines.isEmpty) return null;
  final header = {for (final e in lines.first.entries) norm(e.value): e.key};
  final activity = header['tên hoạt động'];
  final duration = header['thời lượng (giờ)'];
  final room = header['tên phòng'];
  final count = header['số người tham gia'];
  final capacity = header['sức chứa (người)'];
  if (activity == null || duration == null || room == null || count == null) {
    return null;
  }
  final split = lines.indexWhere((r) => norm(r[activity]) == 'người');
  final matrix = split >= 0;
  if (matrix == (capacity != null)) {
    throw const FormatException(
      'Cần bảng sức chứa hoặc ma trận người tham gia.',
    );
  }
  final entries = lines.sublist(1, matrix ? split : lines.length);
  int number(String? value) {
    final n = int.tryParse(value ?? '');
    if (n == null || n < 1) throw FormatException('Số không hợp lệ: $value');
    return n;
  }

  final rooms = <String, int>{};
  if (capacity != null) {
    for (final r in entries) {
      if (r[room] != null) rooms[r[room]!] = number(r[capacity]);
    }
  }
  final available = rooms.keys.toList()
    ..sort((a, b) => rooms[a]!.compareTo(rooms[b]!));
  final tasks = <_Activity>[];
  for (final r in entries) {
    final name = r[activity];
    if (name == null && r[duration] == null && r[count] == null) continue;
    if (name == null || tasks.any((t) => t.name == name)) {
      throw const FormatException('Thiếu hoặc trùng tên hoạt động');
    }
    final people = <String>{};
    if (matrix) {
      final columns = lines[split].entries.where((e) => e.value == name);
      if (columns.length != 1) {
        throw FormatException('Thiếu hoặc trùng cột $name');
      }
      for (final person in lines.skip(split + 1)) {
        final mark = person[columns.single.key];
        if (mark == null) continue;
        if (norm(mark) != 'x' || blank(person[activity])) {
          throw FormatException('Dữ liệu tham gia không hợp lệ: $name');
        }
        people.add(person[activity]!);
      }
    }
    final n = matrix ? people.length : number(r[count]);
    final options = matrix
        ? [if (r[room] != null) r[room]!]
        : available.where((key) => rooms[key]! >= n).toList();
    options.removeWhere(
      (key) => resources
          .where(isRoom)
          .any(
            (res) =>
                (norm(res['code']) == norm(key) ||
                    norm(res['name']) == norm(key)) &&
                (res['is_active'] != true ||
                    (res['capacity'] != null && res['capacity'] < n)),
          ),
    );
    if (options.isEmpty) {
      throw FormatException('Không có phòng phù hợp cho $name');
    }
    tasks.add(_Activity(name, number(r[duration]), n, options, people));
  }
  if (tasks.isEmpty || tasks.length > 150) {
    throw const FormatException('Cần từ 1 đến 150 hoạt động');
  }
  tasks.sort((a, b) => b.hours.compareTo(a.hours));
  final slots = <_Slot>[];
  // Spread long activities over the week before filling the remaining gaps.
  int attempts = 0;
  bool place(int i) {
    if (i == tasks.length) return true;
    final task = tasks[i];
    for (final hour in [8, 9, 7, 10, 6, for (int h = 11; h < 22; h++) h]) {
      if (hour + task.hours > 22) continue;
      for (int offset = 0; offset < 7; offset++) {
        final day = (i + offset) % 7;
        if (++attempts > 30000) return false;
        final overlap = slots
            .where(
              (s) =>
                  s.day == day &&
                  s.hour < hour + task.hours &&
                  hour < s.hour + s.task.hours,
            )
            .toList();
        if (overlap.any((s) => s.task.people.any(task.people.contains))) {
          continue;
        }
        final free = task.rooms
            .where((r) => !overlap.any((s) => norm(s.room) == norm(r)))
            .firstOrNull;
        if (free == null) continue;
        slots.add((day: day, hour: hour, room: free, task: task));
        if (place(i + 1)) return true;
        slots.removeLast();
      }
    }
    return false;
  }

  if (!place(0)) {
    throw const FormatException(
      'Không tìm được lịch đủ hoạt động trong tuần từ 06:00 đến 22:00.',
    );
  }
  slots.sort((a, b) => (a.day * 24 + a.hour).compareTo(b.day * 24 + b.hour));
  String time(int h) => "${h.toString().padLeft(2, '0')}:00";
  return ActivitySchedule([
    for (final s in slots)
      {
        'event_date': iso(start.add(Duration(days: s.day))),
        'start_time': time(s.hour),
        'end_time': time(s.hour + s.task.hours),
        'content': s.task.name,
        'location': s.room,
        'headcount': s.task.count,
        'duration_hours': s.task.hours,
        if (matrix)
          'participants': s.task.people.join(', ')
        else
          'capacity': rooms[s.room],
      },
  ], matrix);
}
