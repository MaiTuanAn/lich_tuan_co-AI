import 'dart:convert';

import '../../core/app_strings.dart';

typedef Data = Map<String, dynamic>;
typedef Rows = List<Data>;
String l(String vi, String en) => AppStrings.lang == 'en' ? en : vi;
String iso(DateTime d) => d.toIso8601String().substring(0, 10);
DateTime today() {
  final d = DateTime.now().toUtc().add(const Duration(hours: 7));
  return DateTime.utc(d.year, d.month, d.day);
}

DateTime monday(DateTime d) =>
    DateTime.utc(d.year, d.month, d.day - d.weekday + 1);
String weekTitle(DateTime day) {
  final th = monday(day).add(const Duration(days: 3));
  final first = monday(DateTime.utc(th.year, 1, 4));
  return '${l("Tuần", "Week")} ${th.difference(first).inDays ~/ 7 + 1}/${th.year}';
}

String shortDay(DateTime d) => '${d.day}/${d.month}';
String clock(dynamic v) => v == null ? '' : v.toString().substring(0, 5);
String norm(dynamic v) =>
    '$v'.toLowerCase().trim().replaceAll(RegExp(r'\s+'), ' ');
bool blank(dynamic v) =>
    v == null || v is String && v.trim().isEmpty || v is List && v.isEmpty;
const core = ['event_date', 'start_time', 'end_time', 'content'];
const types = [
  'text',
  'textarea',
  'number',
  'date',
  'time',
  'dropdown',
  'multi_select',
  'checkbox',
  'user',
  'url',
  'reference',
];
const sessions = ['S', 'C', 'T'];

class Field {
  final String key;
  String label, type;
  bool required, visible;
  List<String> aliases, options;
  Data rules;
  Field(
    this.key,
    this.label, [
    this.type = 'text',
    this.required = false,
    this.visible = true,
    this.aliases = const [],
    this.options = const [],
    this.rules = const {},
  ]);
  bool get fixed => core.contains(key);
  factory Field.from(Data d) => Field(
    d['field_key'],
    d['field_label'],
    d['field_type'],
    d['is_required'],
    d['is_visible'],
    List<String>.from(d['excel_aliases']),
    List<String>.from(d['options']),
    Data.from(d['validation_rules']),
  );
  Data json() => {
    'field_key': key,
    'field_label': label,
    'field_type': type,
    'is_required': required,
    'is_visible': visible,
    'excel_aliases': aliases,
    'options': options,
    'validation_rules': rules,
  };
  String? error(dynamic v) {
    if (blank(v)) return required ? l('Bắt buộc', 'Required') : null;
    final s = '$v';
    final valid = switch (type) {
      'number' =>
        v is num &&
            (rules['min'] == null || v >= rules['min']) &&
            (rules['max'] == null || v <= rules['max']),
      'time' => RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(s),
      'date' => DateTime.tryParse(s) != null && iso(DateTime.parse(s)) == s,
      'checkbox' => v is bool,
      'dropdown' => options.contains(v),
      'multi_select' => v is List && v.every(options.contains),
      'url' =>
        Uri.tryParse(s)?.hasAuthority == true &&
            RegExp(r'^https?://').hasMatch(s),
      _ => v is String,
    };
    return valid && (rules['length'] == null || s.length <= rules['length'])
        ? null
        : l('Không hợp lệ', 'Invalid');
  }
}

List<Field> preset(int i) => [
  Field('event_date', 'Ngày', 'date', true, true, ['Thứ', 'Date']),
  if (i != 2) Field('session', 'Buổi', 'dropdown', false, true, [], sessions),
  Field('start_time', 'Thời gian', 'time', true, true, [
    'Giờ',
    'Bắt đầu',
    'Start',
  ]),
  Field('end_time', 'Kết thúc', 'time', false, i != 0, ['End']),
  Field(
    'content',
    ['Nội dung', 'Môn học', 'Nội dung trực'][i],
    'textarea',
    true,
    true,
    ['Content'],
  ),
  if (i == 0) ...[
    Field('chairperson', 'Chủ trì'),
    Field('participants', 'Thành phần', 'textarea'),
    Field('location', 'Địa điểm'),
    Field('preparation_unit', 'Đơn vị chuẩn bị'),
  ],
  if (i == 1) ...[
    Field('lecturer', 'Giảng viên', 'text', false, true, ['GV']),
    Field(
      'room',
      'Phòng học',
      'reference',
      false,
      true,
      ['Phòng'],
      [],
      {'resource_type': 'room', 'count_key': 'student_count'},
    ),
    Field(
      'student_count',
      'Sĩ số',
      'number',
      false,
      true,
      ['SL sinh viên'],
      [],
      {'min': 0},
    ),
    Field('class_code', 'Lớp'),
    Field('mode', 'Hình thức học'),
  ],
  if (i == 2) ...[
    Field('shift', 'Ca trực'),
    Field('doctor', 'Bác sĩ'),
    Field('department', 'Khoa'),
    Field('duty_room', 'Phòng trực', 'reference', false, true, [], [], {
      'resource_type': 'room',
    }),
    Field('nurse', 'Điều dưỡng'),
  ],
];

class Template {
  final Data data;
  final List<Field> fields;
  Template(this.data, this.fields);
  factory Template.from(Data d) {
    final fs = Rows.from(d['template_fields'])
      ..sort((a, b) => a['display_order'].compareTo(b['display_order']));
    return Template(d, fs.map(Field.from).toList());
  }
  String get title => '${data["name"]} · v${data["version"]}';
  String get id => data['id'];
  bool get published => data['status'] == 'published';
  List<Field> get visible => fields.where((f) => f.visible).toList();
}

Data flatten(Data row) => {
  ...row,
  ...?row['custom_fields'] as Data?,
  'start_time': clock(row['start_time']),
  'end_time': clock(row['end_time']),
};
Data encodeRow(Data row, List<Field> fields) => {
  for (final k in ['id', 'updated_at', 'source', ...core])
    if (row[k] != null) k: blank(row[k]) ? null : row[k],
  'custom_fields': {
    for (final f in fields)
      if (!f.fixed && !blank(row[f.key])) f.key: row[f.key],
  },
};
String fingerprint(Data row, List<Field> fields) => jsonEncode([
  for (final f in fields)
    f.key == 'content'
        ? norm(row[f.key])
        : blank(row[f.key])
        ? null
        : row[f.key] is List
        ? (List<String>.from(row[f.key])..sort())
        : row[f.key] is String
        ? (row[f.key] as String).trim().replaceAll(RegExp(r'\s+'), ' ')
        : row[f.key],
]);
List<String> errors(Data row, List<Field> fields, DateTime start) => [
  for (final f in fields)
    if (f.error(row[f.key]) case final String msg) '${f.label} · $msg',
  if (DateTime.tryParse('${row['event_date']}') case final DateTime d)
    if (monday(d) != start) l('Ngoài tuần', 'Outside week'),
  if (!blank(row['end_time']) &&
      '${row['end_time']}'.compareTo('${row['start_time']}') <= 0)
    l('Giờ kết thúc phải sau giờ bắt đầu', 'End must follow start'),
];

bool isRoom(Data r) =>
    const {'room', 'classroom', 'meeting_room'}.contains(r['resource_type']);

class Directory {
  final Rows members, resources;
  Directory(this.members, this.resources);
  Data? resource(dynamic id) =>
      resources.where((r) => r['id'] == id).firstOrNull;
  String display(Field f, Data row, {bool excel = false}) {
    final v = row[f.key];
    if (blank(v)) return '';
    if (f.type == 'user') {
      return members
              .where((m) => m['user_id'] == v)
              .firstOrNull?['display_name'] ??
          '$v';
    }
    if (f.type == 'reference') {
      final r = row['resource_snapshot']?[f.key] ?? resource(v);
      if (r == null) return '$v';
      return '${r['code']}${excel || r['capacity'] == null ? '' : ' (${r['capacity']})'}';
    }
    return v is List ? v.join(', ') : '$v';
  }

  List<String> warnings(Data row, List<Field> fields, Iterable<Data> others) {
    final out = <String>[];
    final h = int.tryParse('${row['start_time']}'.split(':').first);
    if (h != null &&
        sessions.contains(row['session']) &&
        row['session'] !=
            (h < 12
                ? 'S'
                : h < 18
                ? 'C'
                : 'T')) {
      out.add(l('Giờ khác buổi', 'Session mismatch'));
    }
    for (final f in fields.where(
      (f) => f.type == 'reference' && !blank(row[f.key]),
    )) {
      final r = resource(row[f.key]);
      if (r == null || r['is_active'] != true) {
        out.add('${f.label} · ?');
        continue;
      }
      final n = row[f.rules['count_key']];
      final peers = others.where(
        (o) =>
            !identical(o, row) &&
            (row['id'] == null || o['id'] != row['id']) &&
            o['event_date'] == row['event_date'],
      );
      bool taken(dynamic id) => peers.any(
        (o) =>
            fields.any((g) => g.type == 'reference' && o[g.key] == id) &&
            (blank(o['end_time']) ||
                blank(row['end_time']) ||
                ('${o['start_time']}'.compareTo('${row['end_time']}') < 0 &&
                    '${row['start_time']}'.compareTo('${o['end_time']}') < 0)),
      );
      bool small(Data a) =>
          n is num && a['capacity'] != null && n > a['capacity'];
      final reason = <String>[
        if (small(r)) l('Vượt sức chứa', 'Over capacity'),
        if (blank(row['end_time']) ||
            peers.any((o) => blank(o['end_time']) && o.containsValue(r['id'])))
          l('Thiếu giờ kết thúc', 'Missing end time')
        else if (taken(r['id']))
          l('Trùng giờ', 'Overlap'),
      ];
      if (reason.isNotEmpty) {
        final available = resources
            .where(
              (a) =>
                  a['id'] != r['id'] &&
                  a['is_active'] == true &&
                  a['resource_type'] == r['resource_type'] &&
                  !small(a) &&
                  (n == null || a['capacity'] != null) &&
                  !blank(row['end_time']) &&
                  !taken(a['id']),
            )
            .map((a) => a['code']);
        out.add(
          '${r['code']} · ${reason.join(', ')}${available.isEmpty ? '' : ' → ${available.join(', ')}'}',
        );
      }
    }
    return out;
  }
}

// Filter archived versions last so deleting a template cannot revive an older version.
List<Template> currentTemplates(Iterable<Template> versions) {
  final latest = <String, Template>{};
  for (final t in versions) {
    final family = t.data['family_id'] ?? t.id;
    final previous = latest[family];
    if (previous == null || t.data['version'] > previous.data['version']) {
      latest[family] = t;
    }
  }
  String created(Template t) => t.data['created_at'] ?? '';
  return latest.values.where((t) => t.data['status'] != 'archived').toList()
    ..sort((a, b) => created(b).compareTo(created(a)));
}
