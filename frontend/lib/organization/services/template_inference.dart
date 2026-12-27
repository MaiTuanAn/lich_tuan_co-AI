import '../models/calendar.dart';

final knownFields = {
  for (final i in [2, 1, 0])
    for (final f in preset(i))
      if (f.type != 'reference') f.key: f,
};
String guess(String label) {
  final name = norm(label);
  for (final f in knownFields.values) {
    if ([f.label, f.key, ...f.aliases].any((s) => norm(s) == name)) {
      return f.key;
    }
  }
  return const {
        'giờ bắt đầu': 'start_time',
        'giờ kết thúc': 'end_time',
        'công việc': 'content',
        'môn học': 'content',
        'nội dung trực': 'content',
        'hoạt động': 'content',
        'ngày tháng': 'event_date',
        'ngày công tác': 'event_date',
      }[name] ??
      'other';
}

int suggestHeader(Map<int, Map<String, String>> rows) {
  int best = 0, score = -1;
  for (final e in rows.entries) {
    final labels = e.value.values;
    final rank =
        labels.where((s) => guess(s) != 'other').length * 10 +
        labels
            .where((s) => s.length < 45 && RegExp('[a-zA-Z]').hasMatch(s))
            .length;
    if (labels.isNotEmpty && rank > score) {
      score = rank;
      best = e.key;
    }
  }
  return best;
}

List<String> headerLabels(Map<int, Map<String, String>> rows, int header) {
  final line = rows[header]!;
  final labels = line.values.toList();
  if (guess(line['A'] ?? '') == 'event_date' &&
      guess(line['D'] ?? '') == 'start_time' &&
      !line.containsKey('C') &&
      rows.entries.any(
        (r) => r.key > header && sessions.contains(r.value['C']),
      )) {
    labels.insert(1, 'Buổi');
  }
  return labels;
}

List<Field> suggestedFields(List<String> labels, Rows suggestions) {
  final byIndex = {for (final s in suggestions) s['index']: s};
  final fields = <Field>[];
  for (final (i, label) in labels.indexed) {
    final hint = byIndex[i];
    final local = guess(label);
    final key = local != 'other' ? local : hint?['binding'] ?? 'other';
    final known = knownFields[key];
    if (known != null && !fields.any((f) => f.key == key)) {
      final f = Field.from(known.json());
      f.aliases = {...f.aliases, f.label, label}.toList();
      f.label = label;
      f.visible = true;
      fields.add(f);
    } else {
      final type = hint?['type'] ?? 'text';
      fields.add(
        Field(
          'column_${i + 1}',
          label,
          types.contains(type) ? type : 'text',
          false,
          true,
          [label],
        ),
      );
    }
  }
  for (final key in core) {
    if (!fields.any((f) => f.key == key)) {
      final f = Field.from(knownFields[key]!.json());
      f.visible = key != 'end_time';
      fields.add(f);
    }
  }
  return fields;
}
