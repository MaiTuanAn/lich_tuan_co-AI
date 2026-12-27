import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/providers/calendar_provider.dart';
import 'package:frontend/organization/providers/organization_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Switching calendars preserves personal state without a backend', () {
    final personal = CalendarProvider();
    final mode = CalendarMode();
    final date = DateTime(2026, 5, 7);
    personal.jumpToDate(date);
    final history = personal.chatMessages.toList();
    expect(mode.active, false);
    mode.switchMode();
    mode.switchMode();
    expect(personal.focusedDate, date);
    expect(personal.chatMessages, history);
    expect(personal.isChatSidebarOpen, false);
    expect(personal.defaultDuration, '60 mins');
    personal.dispose();
    mode.dispose();
  });
}
