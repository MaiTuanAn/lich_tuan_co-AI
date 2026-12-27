import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

Future<(String, Uint8List)?> pick({bool planner = false}) async {
  final el = web.HTMLInputElement()
    ..type = 'file'
    ..accept = planner ? '.docx,.pdf,.xlsx' : '.xlsx';
  final result = Completer<web.File?>();
  el.onChange.first.then((_) {
    if (!result.isCompleted) result.complete(el.files?.item(0));
  });
  el.addEventListener(
    'cancel',
    ((web.Event e) {
      if (!result.isCompleted) result.complete(null);
    }).toJS,
  );
  el.click();
  final file = await result.future;
  if (file == null) return null;
  if (planner && file.name.toLowerCase().endsWith(".docx")) {
    if (file.size > 4194304) throw const FormatException("Word ≤ 4 MB");
  } else if (planner && file.name.toLowerCase().endsWith('.pdf')) {
    if (file.size > 4194304) throw const FormatException('PDF ≤ 4 MB');
  } else if (file.size > 8388608 ||
      !file.name.toLowerCase().endsWith('.xlsx')) {
    throw const FormatException('.xlsx ≤ 8 MB');
  }
  return (file.name, (await file.arrayBuffer().toDart).toDart.asUint8List());
}

void download(String name, Uint8List bytes) {
  final url = web.URL.createObjectURL(web.Blob([bytes.toJS].toJS));
  web.HTMLAnchorElement()
    ..href = url
    ..download = name
    ..click();
  Timer(const Duration(seconds: 5), () => web.URL.revokeObjectURL(url));
}
