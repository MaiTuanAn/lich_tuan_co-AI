import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:frontend/widgets/auth_account_dialogs.dart';
import 'package:frontend/services/week_planner.dart';
import 'package:frontend/widgets/ai_chat_sidebar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:frontend/core/app_strings.dart';
import 'package:frontend/organization/models/calendar.dart';
import 'package:frontend/organization/providers/organization_provider.dart';
import 'package:frontend/organization/services/repository.dart';
import 'package:frontend/organization/widgets/screen.dart';
import 'package:frontend/organization/widgets/designer.dart';
import 'package:frontend/organization/widgets/forms.dart';
import 'package:frontend/providers/calendar_provider.dart';
import 'package:frontend/widgets/mobile_bottom_bar.dart';
import 'package:frontend/widgets/vertical_taskbar.dart';

class SignedIn extends CalendarProvider {
  @override
  bool get isLoggedIn => true;
}

class WeekNavigationProvider extends OrganizationProvider {
  WeekNavigationProvider() : super(OrganizationRepository());
  Data? cleared;
  Data? imported;
  @override
  Future<dynamic> write(String op, Data data) async {
    if (op == 'import') {
      imported = data;
      return {'added': 1};
    }
    expect(op, 'clear_week');
    cleared = data;
    return 2;
  }

  @override
  Future<void> load({String? select, DateTime? date}) async {
    start = date!;
    update();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Chat attachment waits for explicit confirmation before import', (
    tester,
  ) async {
    final work = WeekNavigationProvider()
      ..org = {'id': 'a', 'name': 'Demo'}
      ..start = DateTime.utc(2026, 12, 28)
      ..template = Template({'id': 't'}, preset(0));
    work.messages.add({
      'isUser': false,
      'text': 'Đề xuất',
      'week': iso(work.start),
      'planFile': 'week.xlsx',
      'plan': <Data>[
        {
          'event_date': iso(work.start),
          'start_time': '08:00',
          'session': 'S',
          'content': 'Họp',
        },
      ],
    });
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<OrganizationProvider>.value(value: work),
          ChangeNotifierProvider<CalendarProvider>.value(value: SignedIn()),
        ],
        child: MaterialApp(
          home: Scaffold(body: AiChatSidebar(work: work)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đưa vào lịch (1)'));
    await tester.pumpAndSettle();
    for (final action in ['Đóng', 'Đồng ý']) {
      await tester.tap(find.text('Xác nhận lưu'));
      await tester.pumpAndSettle();
      expect(work.imported, isNull);
      await tester.tap(find.text(action).last);
      await tester.pumpAndSettle();
    }
    expect(work.imported?['start_date'], '2026-12-28');
    expect(work.imported?['rows'].single['content'], 'Họp');
  });
  test('Edits replace saved templates and deletion hides older versions', () {
    Template version(int v, String status) =>
        Template({'family_id': 'a', 'version': v, 'status': status}, []);
    final first = version(1, 'published');
    final edited = version(2, 'published');
    expect(currentTemplates([edited, first]), [edited]);
    expect(currentTemplates([first, version(2, 'archived')]), isEmpty);
  });
  testWidgets(
    'Work menu opens an ISO week and leaves sidebar actions in the sidebar',
    (tester) async {
      final work = WeekNavigationProvider()
        ..org = {'id': 'a', 'name': 'Demo'}
        ..start = DateTime.utc(2026, 5, 4)
        ..template = Template({
          'id': 't',
          'name': 'Schedule',
          'version': 1,
        }, preset(0));
      work.orgs = [work.org!];
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<OrganizationProvider>.value(value: work),
            ChangeNotifierProvider<CalendarProvider>.value(value: SignedIn()),
            ChangeNotifierProvider.value(value: CalendarMode()),
          ],
          child: const MaterialApp(home: OrganizationCalendar()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Tạo cơ quan'), findsOneWidget);
      await tester.tap(find.byTooltip('Xóa cơ quan'));
      await tester.pumpAndSettle();
      expect(find.text('Xóa cơ quan “Demo”?'), findsOneWidget);
      await tester.tap(find.text('Đóng'));
      await tester.pumpAndSettle();
      expect(work.id, 'a');
      await tester.tap(find.byType(PopupMenuButton<VoidCallback>));
      await tester.pumpAndSettle();
      for (final label in [
        'Tạo cơ quan',
        'Tài nguyên',
        'Bộ lọc',
        'Nhập Excel',
        'Xuất Excel',
        'Đổi mẫu tuần',
        'Thông tin tuần',
      ]) {
        expect(find.text(label), findsNothing);
      }
      await tester.tap(find.text('Đi đến tuần'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Tuần 20 '));
      await tester.pumpAndSettle();
      expect(work.start, DateTime.utc(2026, 5, 11));
      expect(find.textContaining('Tuần 20/2026'), findsOneWidget);
      expect(find.byKey(ValueKey(work.start)), findsOneWidget);
      work.week = {'id': 'w'};
      work.events = [
        {'id': '1'},
        {'id': '2'},
      ];
      work.query = 'hidden';
      for (final action in ['Đóng', 'Xóa 2 công việc']) {
        await tester.tap(find.byType(PopupMenuButton<VoidCallback>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Xóa nội dung cả tuần'));
        await tester.pumpAndSettle();
        expect(find.text('2026-05-11 – 2026-05-17'), findsOneWidget);
        expect(work.cleared, isNull);
        await tester.tap(find.text(action));
        await tester.pumpAndSettle();
      }
      expect(work.cleared, {
        'start_date': '2026-05-11',
        'template_id': 't',
        'week_id': 'w',
        'event_ids': ['1', '2'],
      });
    },
  );
  test('Word attachment preserves activity and time across runs', () {
    final xml = utf8.encode(
      '<w:document xmlns:w="urn:word"><w:p><w:r><w:t>Họp </w:t></w:r><w:r><w:t>90 phút</w:t></w:r></w:p></w:document>',
    );
    final zip = Archive()
      ..addFile(ArchiveFile('word/document.xml', xml.length, xml));
    final bytes = Uint8List.fromList(ZipEncoder().encode(zip)!);
    expect(extractDocument('lich.docx', bytes)['document'], 'Họp 90 phút');
  });
  testWidgets('Guest opens login from work icon', (tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: CalendarProvider(),
        child: const MaterialApp(home: Scaffold(body: VerticalTaskbar())),
      ),
    );
    await tester.tap(find.byIcon(Icons.domain_outlined));
    await tester.pumpAndSettle();
    expect(find.byType(LoginRegisterDialog), findsOneWidget);
  });
  test('Weekly plan rejects conflicts and insufficient capacity', () {
    final org = OrganizationProvider(OrganizationRepository());
    org.directory = Directory([], [
      {
        'id': 'a',
        'resource_type': 'room',
        'code': 'P1',
        'capacity': 20,
        'is_active': true,
      },
    ]);
    final row = <String, dynamic>{
      'content': 'Meeting',
      'event_date': '2026-05-04',
      'start_time': '08:00',
      'end_time': '09:00',
      'location': 'P1',
      'headcount': 30,
    };
    final start = DateTime.utc(2026, 5, 4);
    expect(planError([row], start, org, []), contains('Vượt sức chứa'));
    row['headcount'] = 20;
    expect(planError([row], start, org, []), isNull);
    expect(planError([row, row], start, org, []), contains('Trùng giờ'));
    expect(
      planError(
        [row],
        start,
        null,
        [
          {'start': '2026-05-04T08:30', 'end': '2026-05-04T09:30'},
        ],
      ),
      contains('Trùng giờ'),
    );
  });
  testWidgets('Blank names are rejected before writing', (tester) async {
    final p = OrganizationProvider(OrganizationRepository());
    p.org = {'id': 'a', 'name': 'Demo'};
    p.directory = Directory([
      {'role': 'admin', 'display_name': 'Test', 'user_id': 'user'},
    ], []);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: p,
        child: const MaterialApp(home: Scaffold(body: Text('Demo'))),
      ),
    );
    final c = tester.element(find.text('Demo'));
    for (final create in [true, false]) {
      organization(c, create: create);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), '   ');
      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();
      expect(find.text('Vui lòng nhập tên cơ quan.'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'Test');
      await tester.pump();
      expect(find.text('Vui lòng nhập tên cơ quan.'), findsNothing);
      await tester.tap(find.text('Đóng'));
      await tester.pumpAndSettle();
    }
  });
  for (final size in [
    const Size(360, 800),
    const Size(390, 844),
    const Size(844, 390),
    const Size(768, 1024),
    const Size(1366, 768),
  ]) {
    testWidgets('Responsive $size', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      final p = OrganizationProvider(OrganizationRepository());
      p.org = {'id': 'a', 'name': 'Cơ quan có tên rất dài ' * 6};
      p.orgs = [p.org!];
      p.template = Template({
        'id': 't',
        'name': 'School',
        'version': 1,
      }, preset(1));
      p.events = [
        {
          'event_date': iso(p.start),
          'start_time': '08:00',
          'content': 'Nội dung ' * 20,
        },
      ];
      final mode = CalendarMode();
      final personal = SignedIn();
      for (final en in [false, true]) {
        AppStrings.lang = en ? 'en' : 'vi';
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider.value(value: p),
              ChangeNotifierProvider.value(value: mode),
              ChangeNotifierProvider<CalendarProvider>.value(value: personal),
            ],
            child: MaterialApp(
              theme: en ? ThemeData.dark() : ThemeData.light(),
              home: Consumer<CalendarMode>(
                builder: (context, m, _) => m.active
                    ? const OrganizationCalendar()
                    : Scaffold(
                        bottomNavigationBar: size.width < 600
                            ? const MobileBottomBar()
                            : null,
                        body: size.width >= 600
                            ? const VerticalTaskbar()
                            : null,
                      ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Icons.domain_outlined));
        await tester.pumpAndSettle();
        expect(find.byType(WeekView), findsOneWidget);
        await tester.tap(
          find.byIcon(
            size.width < 600 ? Icons.auto_awesome_rounded : Icons.auto_awesome,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(AiChatSidebar), findsOneWidget);
        await tester.tap(find.byIcon(Icons.close));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byIcon(
            size.width < 600 ? Icons.add_circle_outline_rounded : Icons.add,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
        final startLabel = find.text(l('Bắt đầu *', 'Start *'));
        final endLabel = find.text(l('Kết thúc', 'End'));
        expect(tester.getCenter(startLabel).dy, tester.getCenter(endLabel).dy);
        expect(
          tester.getCenter(startLabel).dx,
          lessThan(tester.getCenter(endLabel).dx),
        );
        await tester.tap(find.text(l('Đóng', 'Close')));
        await tester.pumpAndSettle();
        createTemplate(tester.element(find.byType(WeekView)));
        await tester.pumpAndSettle();
        expect(
          find.text(
            l(
              'Tạo mẫu trống từ Excel (chỉ lấy cột)',
              'Create blank template from Excel (columns only)',
            ),
          ),
          findsOneWidget,
        );
        await tester.tap(find.text(l('Tạo mẫu thủ công', 'Create manually')));
        await tester.pumpAndSettle();
        expect(find.byType(ReorderableListView), findsOneWidget);
        await tester.tap(find.text(l('Đóng', 'Close')).last);
        await tester.pumpAndSettle();
        await tester.tap(find.text(l('Đóng', 'Close')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byIcon(
            size.width < 600
                ? Icons.calendar_month_rounded
                : Icons.calendar_today_rounded,
          ),
        );
        await tester.pumpAndSettle();
        expect(mode.active, false);
        expect(tester.takeException(), isNull);
      }
      AppStrings.lang = 'vi';
    });
  }
}
