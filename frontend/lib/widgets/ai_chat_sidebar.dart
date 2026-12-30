import 'settings_modal.dart';

import 'dart:typed_data';

import '../organization/models/calendar.dart';
import '../organization/providers/organization_provider.dart';
import '../organization/services/files.dart';
import '../organization/services/excel_import.dart';
import '../organization/services/repository.dart';
import '../organization/widgets/forms.dart';
import '../organization/widgets/designer.dart';
import '../organization/widgets/infer_template.dart';
import '../organization/widgets/excel.dart';
import '../services/week_planner.dart';
import '../services/activity_schedule.dart';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../core/app_strings.dart';

import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/ai_suggestion_model.dart';
import '../providers/calendar_provider.dart';

class AiChatSidebar extends StatefulWidget {
  final OrganizationProvider? work;
  const AiChatSidebar({super.key, this.work});

  @override
  State<AiChatSidebar> createState() => _AiChatSidebarState();
}

class _AiChatSidebarState extends State<AiChatSidebar> {
  final TextEditingController _controller = TextEditingController();

  (String, Uint8List)? attachment;
  bool pending = false;
  final scroll = ScrollController();
  @override
  void dispose() {
    scroll.dispose();
    _controller.dispose();
    super.dispose();
  }

  void refresh() {
    if (!mounted) return;
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scroll.hasClients) scroll.jumpTo(scroll.position.maxScrollExtent);
    });
  }

  Future<void> attach() async {
    try {
      final file = await pick(planner: true);
      if (mounted && file != null) setState(() => attachment = file);
    } catch (e) {
      if (mounted) notice(context, '$e');
    }
  }

  Future<void> _openAiSettings() => showDialog<void>(
    context: context,
    builder: (_) => const SettingsModal(openAi: true),
  );

  Future<void> _send(CalendarProvider provider) async {
    final org = widget.work;
    final messages = org?.messages ?? provider.chatMessages;
    final question = _controller.text.trim();
    if (pending ||
        provider.isAiThinking ||
        (question.isEmpty && attachment == null)) {
      return;
    }
    if (!provider.allowAi) {
      await _openAiSettings();
      return;
    }
    if (org == null &&
        attachment == null &&
        RegExp(
          r'^(tìm (khung )?giờ trống|find (a )?free slot)',
          caseSensitive: false,
        ).hasMatch(question)) {
      provider.sendUserChatMessage(question);
      _controller.clear();
      return;
    }
    final start = org?.start ?? monday(provider.focusedDate);
    final file = attachment;
    final text = [
      if (question.isNotEmpty) question,
      if (file != null) '📎 ${file.$1}',
    ].join(' ');
    pending = true;
    final previous = messages.reversed
        .where((m) => m['week'] == iso(start))
        .take(8)
        .toList()
        .reversed;
    final request = <String, dynamic>{
      'isUser': true,
      'text': text,
      'week': iso(start),
    };
    messages.add(request);
    refresh();
    try {
      if (org != null &&
          file != null &&
          file.$1.toLowerCase().endsWith('.xlsx')) {
        final epoch = org.epoch;
        final mode = await showDialog<String>(
          context: context,
          useRootNavigator: false,
          builder: (ctx) => SimpleDialog(
            title: Text(file.$1),
            children: [
              for (final option in {
                'template': l(
                  'Tạo mẫu trống, chỉ lấy cột',
                  'Blank template, columns only',
                ),
                if (org.template != null)
                  'copy': l(
                    'Nhập hoặc sao chép lịch đã có',
                    'Import or copy an existing schedule',
                  ),
                'plan': l('Xếp lịch mới từ dữ liệu', 'Plan a new schedule'),
              }.entries)
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(ctx, option.key),
                  child: Text(option.value),
                ),
            ],
          ),
        );
        if (mode != 'plan') messages.remove(request);
        if (!mounted || mode == null || org.epoch != epoch) return;
        if (mode == 'template') {
          final inferred = await inferTemplate(context, selectedFile: file);
          if (mounted && inferred != null && org.epoch == epoch) {
            await designer(context, inferred: inferred);
          }
          return;
        }
        if (mode == 'copy') {
          await importFile(context, selectedFile: file);
          return;
        }
        final schedule = scheduleWorkbook(
          file.$2,
          start,
          org.directory.resources,
        );
        if (schedule != null) {
          if (org.events.isNotEmpty) {
            throw const FormatException(
              'Hãy chọn một tuần trống để tạo mẫu và xếp lịch từ file này.',
            );
          }
          for (final old in messages) {
            old.remove('plan');
            old.remove('activitySchedule');
          }
          final name = file.$1.substring(0, file.$1.lastIndexOf('.'));
          messages.add({
            'isUser': false,
            'week': iso(start),
            'plan': schedule.rows,
            'activitySchedule': schedule,
            'templateName': name,
            'text': [
              'Mẫu $name · ${schedule.rows.length} hoạt động',
              schedule.fields
                  .where((f) => f.visible)
                  .map((f) => f.label)
                  .join(' · '),
              schedule.matrix
                  ? 'Giữ phòng theo file, tránh trùng người. File không có sức chứa.'
                  : 'Chọn phòng đủ chỗ. File không có danh sách người để kiểm tra trùng người.',
              'Xếp theo dữ liệu Excel trong khung 06:00–22:00, không áp dụng yêu cầu bổ sung trong tin nhắn.',
              for (final row in schedule.rows)
                "${row['event_date']}  ${row['start_time']} – ${row['end_time']}\n${row['content']} · Phòng ${row['location']}${schedule.matrix ? ' · Người: ${row['participants']}' : ''}",
            ].join('\n\n'),
          });
          _controller.clear();
          attachment = null;
          return;
        }
      }
      final data = await OrganizationRepository().ask('plan-week', {
        'start': iso(start),
        'now': DateTime.now().toIso8601String(),
        'style': provider.aiResponseStyle,
        'defaultDuration': provider.defaultDuration,
        'question': question.isEmpty
            ? 'Xếp lịch tuần từ tệp đính kèm'
            : question,
        'history': [
          for (final message in previous)
            {'text': message['text'], 'user': message['isUser']},
        ],
        if (file != null) ...extractDocument(file.$1, file.$2),
        if (org != null) ...{
          'org': org.id,
          'fields': org.template!.fields.map((f) => f.json()).toList(),
          'resources': org.directory.resources
              .where((r) => r['is_active'] == true)
              .toList(),
          'events': [
            for (final e in org.events)
              {for (final f in org.template!.fields) f.key: e[f.key]},
          ],
        } else ...{
          'events': personalWeek(provider, start),
          'categories': provider.categories.map((c) => c.name).toList(),
        },
      });
      if (!mounted || !messages.contains(request)) return;
      final rows = Rows.from(data['rows']);
      final fromFile = org != null && file != null;
      final sourceWeek = fromFile ? shiftWeek(rows, start) : null;
      final problem = planError(
        rows,
        start,
        org,
        org == null ? personalWeek(provider, start) : [],
      );
      final detail = [
        for (final row in rows)
          "${row['event_date']}  ${row['start_time']} – ${row['end_time']}\n${row['content']}\n${[for (final f in org?.template?.fields ?? preset(0))
            if (!f.fixed && f.key != 'headcount' && !blank(row[f.key])) org?.directory.display(f, row) ?? row[f.key], if (row['headcount'] != null) '${row['headcount']} người'].join(' · ')}",
      ];
      if (rows.isNotEmpty) {
        for (final old in messages) {
          old.remove('plan');
        }
      }
      messages.add({
        'isUser': false,
        'week': iso(start),
        'text': [
          data['reply'],
          if (sourceWeek != null && sourceWeek != start)
            'Đã chuyển gợi ý từ tuần ${iso(sourceWeek)} sang tuần ${iso(start)}, giữ nguyên thứ và giờ. Chưa lưu.',
          ...detail,
          if (problem != null) '⚠ $problem',
        ].join('\n\n'),
        if (rows.isNotEmpty && (problem == null || fromFile)) 'plan': rows,
        if (fromFile) 'planFile': file.$1,
      });
      _controller.clear();
      attachment = null;
    } catch (e) {
      if (mounted) {
        messages.remove(request);
        notice(
          context,
          e is FormatException
              ? '$e'
              : 'Không lập được lịch. Kiểm tra kết nối hoặc thử lại.',
        );
      }
    } finally {
      pending = false;
      refresh();
    }
  }

  Future<void> save(CalendarProvider provider, Data message) async {
    if (pending) return;
    final org = widget.work;
    final start = org?.start ?? monday(provider.focusedDate);
    if (message['week'] != iso(start)) {
      notice(context, 'Hãy mở lại tuần ${message['week']}');
      return;
    }
    final schedule = message['activitySchedule'];
    final epoch = org?.epoch;
    final rows = message['plan'] as Rows;
    if (org != null && message['planFile'] != null) {
      final preview = <Data>[
        for (final (i, row) in rows.indexed)
          {
            for (final f in org.template!.fields) f.key: row[f.key],
            'source': i + 1,
            'raw': row,
            'alerts': <String>[],
          },
      ];
      if (await reviewImport(context, preview, message['planFile'])) {
        message.remove('plan');
        refresh();
      }
      return;
    }
    if (!await confirm(
          context,
          '${org?.org?["name"] ?? "Lịch cá nhân"} · ${weekTitle(start)}\n${iso(start)} – ${iso(start.add(const Duration(days: 6)))}\n${schedule is ActivitySchedule ? "Tạo mẫu và thêm" : "Thêm"} ${rows.length} công việc vào lịch?',
        ) ||
        !mounted)
      return;
    if (org?.epoch != epoch ||
        (org?.start ?? monday(provider.focusedDate)) != start ||
        !(org?.messages ?? provider.chatMessages).contains(message)) {
      notice(context, 'Lịch đã thay đổi. Hãy kiểm tra lại tuần đang xem.');
      return;
    }
    if (schedule is ActivitySchedule && org != null) {
      setState(() => pending = true);
      try {
        await org.write(
          'activity_schedule',
          schedule.payload(start, message['templateName']),
        );
        message.remove('plan');
      } on PostgrestException catch (e) {
        final reason = switch (e.message) {
          'Week already has events' => 'Tuần đã có lịch. Hãy chọn tuần trống.',
          'Activity conflict' =>
            'Kiểm tra trùng phòng, người tham gia hoặc sức chứa.',
          'Forbidden' => 'Tài khoản không có quyền tạo mẫu cho cơ quan này.',
          _ when e.code == 'PGRST202' => 'Máy chủ chưa có hàm lưu mẫu và lịch.',
          _ => '${e.message} (${e.code})',
        };
        if (mounted) notice(context, 'Không lưu được mẫu và lịch. $reason');
      } catch (_) {
        if (mounted) {
          notice(
            context,
            'Chưa xác nhận được kết quả lưu. Hãy tải lại tuần để kiểm tra.',
          );
        }
      } finally {
        pending = false;
        refresh();
      }
      return;
    }
    final problem = planError(
      rows,
      start,
      org,
      org == null ? personalWeek(provider, start) : [],
    );
    if (problem != null) {
      notice(context, problem);
      return;
    }
    setState(() => pending = true);
    try {
      if (org == null) {
        await provider.savePlan(rows);
      } else {
        await org.write('plan', {
          ...org.target,
          'rows': [
            for (final row in rows)
              encodeRow({
                for (final f in org.template!.fields) f.key: row[f.key],
              }, org.template!.fields),
          ],
        });
      }
      message.remove('plan');
      message['text'] += '\nĐã lưu lịch.';
    } catch (e) {
      if (mounted) {
        notice(
          context,
          'Không lưu được lịch. Hãy kiểm tra lại giờ và các trường dữ liệu.',
        );
      }
    } finally {
      pending = false;
      refresh();
    }
  }

  static const List<String> _weekdays = [
    'Thứ Hai',
    'Thứ Ba',
    'Thứ Tư',
    'Thứ Năm',
    'Thứ Sáu',
    'Thứ Bảy',
    'Chủ nhật',
  ];

  String _formatRange(DateTime s, DateTime e) {
    final day =
        '${tr(_weekdays[s.weekday - 1])}, ${DateFormat('dd/MM').format(s)}';
    final time = DateFormat('HH:mm');
    return '$day · ${time.format(s)} – ${time.format(e)}';
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CalendarProvider>();
    final messages = widget.work?.messages ?? provider.chatMessages;

    final isDark = provider.isDarkMode;

    final isPhone = MediaQuery.sizeOf(context).width < 600;

    return Container(
      width: isPhone ? double.infinity : 340,
      margin: EdgeInsets.only(
        left: isPhone ? 6 : 0,
        right: isPhone ? 6 : 12,
        bottom: isPhone ? 6 : 12,
      ),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.white10 : const Color(0xFFCBD5E1),
        ),
      ),
      child: Column(
        children: [
          // Header AI Assistant + Nút đóng X
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                const Icon(
                  Icons.auto_awesome,
                  color: Colors.indigoAccent,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text(
                  tr('AI Assistant'),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  tooltip: tr('Ẩn khung chat AI'),
                  onPressed:
                      widget.work?.toggleChat ?? provider.toggleChatSidebar,
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          if (!provider.allowAi)
            TextButton(
              onPressed: _openAiSettings,
              child: Text(tr('Cài đặt trợ lý AI')),
            ),
          // Danh sách tin nhắn & các gợi ý khung giờ do AI đề xuất
          Expanded(
            child: ListView.builder(
              controller: scroll,
              padding: const EdgeInsets.all(16),
              itemCount:
                  messages.length + (pending || provider.isAiThinking ? 1 : 0),
              itemBuilder: (context, index) {
                // Dòng "đang suy nghĩ" ở cuối danh sách
                if (index == messages.length) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      children: [
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          tr('Đang tìm khung giờ phù hợp...'),
                          style: TextStyle(
                            fontSize: 12.5,
                            color: isDark ? Colors.white70 : Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  );
                }

                final msg = messages[index];
                final isUser = msg['isUser'] as bool;
                final suggestions =
                    (msg['suggestions'] as List<AiSuggestion>?) ??
                    const <AiSuggestion>[];

                return Column(
                  crossAxisAlignment: isUser
                      ? CrossAxisAlignment.end
                      : CrossAxisAlignment.start,
                  children: [
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isUser
                            ? Colors.indigo.shade600
                            : (isDark
                                  ? const Color(0xFF334155)
                                  : const Color(0xFFE2E8F0)),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        tr(msg['text'] as String),
                        style: TextStyle(
                          color: isUser
                              ? Colors.white
                              : (isDark ? Colors.white : Colors.black87),
                          fontSize: 13.5,
                        ),
                      ),
                    ),

                    // Mỗi khung giờ trống là một thẻ riêng, bấm Schedule để tạo sự kiện thật
                    if (msg['plan'] != null)
                      FilledButton(
                        onPressed: pending ? null : () => save(provider, msg),
                        child: Text(
                          msg['activitySchedule'] != null
                              ? 'Lưu mẫu và lịch tuần'
                              : 'Đưa vào lịch (${msg["plan"].length})',
                        ),
                      ),
                    for (final s in suggestions)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF0F172A)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: Colors.indigo.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.title,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                                color: isDark ? Colors.white : Colors.black87,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _formatRange(s.start, s.end),
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: Colors.grey,
                              ),
                            ),
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: () =>
                                  provider.acceptAiSuggestion(msg, s),
                              child: Text(tr('Schedule')),
                            ),
                          ],
                        ),
                      ),

                    if (suggestions.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: TextButton(
                          onPressed: () => provider.dismissAiSuggestions(msg),
                          child: Text(tr('Cancel')),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),

          if (attachment != null)
            InputChip(
              label: Text(attachment!.$1, overflow: TextOverflow.ellipsis),
              onDeleted: pending
                  ? null
                  : () => setState(() => attachment = null),
            ),
          // Ô nhập lệnh chat
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _controller,
              readOnly: pending,
              onSubmitted: (_) => _send(provider),
              decoration: InputDecoration(
                hintText: tr('Ask AI assistant...'),
                filled: true,
                fillColor: isDark
                    ? const Color(0xFF0F172A)
                    : const Color(0xFFF1F5F9),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Word (.docx), PDF, Excel (.xlsx)',
                      icon: const Icon(Icons.attach_file, size: 20),
                      onPressed: pending ? null : attach,
                    ),
                    IconButton(
                      icon: const Icon(Icons.send_rounded, size: 20),
                      onPressed: () => _send(provider),
                    ),
                  ],
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
