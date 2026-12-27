import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../models/calendar.dart';
import 'excel_import.dart';

String fullDay(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
Uint8List exportWeek(
  String name,
  DateTime start,
  Data week,
  Template template,
  Rows events,
  Directory dir,
) {
  final zip = Archive();
  void add(String path, String text) {
    final bytes = utf8.encode(text);
    zip.addFile(ArchiveFile(path, bytes.length, bytes));
  }

  const ns = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
  const rel =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  const pkg = 'http://schemas.openxmlformats.org/package/2006/relationships';
  const mime = 'application/vnd.openxmlformats-officedocument.spreadsheetml';
  add(
    '[Content_Types].xml',
    '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="$mime.sheet.main+xml"/><Override PartName="/xl/styles.xml" ContentType="$mime.styles+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="$mime.worksheet+xml"/></Types>',
  );
  add(
    '_rels/.rels',
    '<Relationships xmlns="$pkg"><Relationship Id="rId1" Type="$rel/officeDocument" Target="xl/workbook.xml"/></Relationships>',
  );
  add(
    'xl/workbook.xml',
    '<workbook xmlns="$ns" xmlns:r="$rel"><sheets><sheet name="Active" sheetId="1" r:id="rId1"/></sheets></workbook>',
  );
  add(
    'xl/_rels/workbook.xml.rels',
    '<Relationships xmlns="$pkg"><Relationship Id="rId1" Type="$rel/worksheet" Target="worksheets/sheet1.xml"/><Relationship Id="rId2" Type="$rel/styles" Target="styles.xml"/></Relationships>',
  );
  final border = [
    'left',
    'right',
    'top',
    'bottom',
  ].map((s) => '<$s style="thin"/>').join();
  add(
    'xl/styles.xml',
    '''<styleSheet xmlns="$ns"><fonts count="2"><font><sz val="11"/><name val="Times New Roman"/></font><font><b/><sz val="12"/><name val="Times New Roman"/></font></fonts>
 <fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills>
 <borders count="2"><border/><border>$border</border></borders>
 <cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>
 <cellXfs count="4">${[for (int i = 0; i < 4; i++) '<xf numFmtId="0" fontId="${i % 2}" fillId="0" borderId="${i ~/ 2}" xfId="0" applyAlignment="1" applyBorder="1"><alignment horizontal="${i == 2 ? 'left' : 'center'}" vertical="center" wrapText="1"/></xf>'].join()}</cellXfs>
 <cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>''',
  );
  final cells = <int, Map<int, String>>{}, merges = <String>[];
  void put(
    int y,
    int x,
    String s, {
    int? right,
    int? bottom,
    int style = 2,
    bool number = false,
    bool boolean = false,
  }) {
    final a = '${col(x)}$y', b = '${col(right ?? x)}${bottom ?? y}';
    if (a != b) merges.add('<mergeCell ref="$a:$b"/>');
    final value = const HtmlEscape(HtmlEscapeMode.element)
        .convert(s.replaceAll(RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f]'), ''));
    final body = number
        ? 't="n"><v>$value</v>'
        : boolean
        ? 't="b"><v>${value == 'true' ? 1 : 0}</v>'
        : 't="inlineStr"><is><t xml:space="preserve">$value</t></is>';
    (cells[y] ??= {})[x] = '<c r="$a" s="$style" $body</c>';
  }

  final fs = template.visible;
  final admin =
      template.data['administrative'] == true &&
      fs.map((f) => f.key).join(',') ==
          preset(0).where((f) => f.visible).map((f) => f.key).join(',');
  final last = admin ? 15 : fs.length - 1;
  final end = start.add(const Duration(days: 6));
  put(2, 1, name, right: admin ? 5 : last, style: 1);
  if (admin) {
    put(1, 9, 'CỘNG HÒA XÃ HỘI CHỦ NGHĨA VIỆT NAM', right: 15, style: 1);
    put(2, 9, 'Độc lập - Tự do - Hạnh phúc', right: 15, style: 1);
    final d = DateTime.tryParse('${week['issued_on']}');
    put(
      3,
      9,
      '${week['issued_place'] ?? ''}${d == null ? '' : ', ngày ${d.day} tháng ${d.month} năm ${d.year}'}',
      right: 15,
      style: 0,
    );
  }
  put(
    5,
    admin ? 5 : 0,
    'LỊCH CÔNG TÁC TUẦN ${weekTitle(start).split(' ').last.split('/').first}',
    right: admin ? 10 : last,
    style: 1,
  );
  put(
    6,
    admin ? 5 : 0,
    '(Từ ngày ${fullDay(start)} đến ngày ${fullDay(end)})',
    right: admin ? 10 : last,
    style: 0,
  );
  const spans = [0, 2, 3, 4, 7, 9, 11, 14, 16];
  for (final (i, f) in fs.indexed) {
    if (admin && i == 1) continue;
    put(
      9,
      admin ? spans[i] : i,
      f.label,
      right: admin ? spans[i == 0 ? 2 : i + 1] - 1 : i,
      style: 3,
    );
  }
  int y = 10;
  for (int d = 0; d < 7; d++) {
    final day = start.add(Duration(days: d));
    final rows = events.where((r) => r['event_date'] == iso(day)).toList();
    final begin = y;
    final groups = admin
        ? [
            ...sessions,
            if (rows.any((r) => !sessions.contains(r['session']))) '',
          ]
        : [''];
    for (final group in groups) {
      final items = rows
          .where((r) => !admin || (r['session'] ?? '') == group)
          .toList();
      if (admin && items.isEmpty) items.add({});
      if (admin) put(y, 2, group, bottom: y + items.length - 1);
      for (final r in items) {
        for (final (i, f) in fs.indexed) {
          if (admin && i < 2) continue;
          var s = dir.display(f, r, excel: true);
          if (f.key == 'start_time' &&
              !fs.any((a) => a.key == 'end_time') &&
              !blank(r['end_time'])) {
            s += ' - ${r['end_time']}';
          }
          put(
            y,
            admin ? spans[i] : i,
            s,
            right: admin ? spans[i + 1] - 1 : i,
            number: r[f.key] is num,
            boolean: r[f.key] is bool,
          );
        }
        y++;
      }
    }
    if (admin) {
      put(
        begin,
        0,
        '${d == 6 ? 'Chủ nhật' : 'Thứ ${d + 2}'}\n${fullDay(day).substring(0, 5)}',
        right: 1,
        bottom: y - 1,
      );
    }
  }
  put(
    y,
    0,
    'Lịch dự kiến tuần sau: ${week['next_week_notes'] ?? ''}',
    right: last,
    style: 3,
  );
  final body = StringBuffer();
  for (final i in cells.keys.toList()..sort()) {
    final line = cells[i]!;
    body.write('<row r="$i" ht="${i > 9 ? 64 : 26}" customHeight="1">');
    for (final x in line.keys.toList()..sort()) {
      body.write(line[x]);
    }
    body.write('</row>');
  }
  final widths = [
    for (int i = 0; i <= last; i++)
      '<col min="${i + 1}" max="${i + 1}" width="${admin ? [7, 7, 5, 16, 15, 15, 15, 10, 10, 16, 16, 9, 9, 9, 10, 10][i] : 24}" customWidth="1"/>',
  ].join();
  add(
    'xl/worksheets/sheet1.xml',
    '<worksheet xmlns="$ns"><cols>$widths</cols><sheetData>$body</sheetData><mergeCells count="${merges.length}">${merges.join()}</mergeCells></worksheet>',
  );
  return Uint8List.fromList(ZipEncoder().encode(zip)!);
}
