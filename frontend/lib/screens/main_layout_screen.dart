import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/calendar_provider.dart';
import '../organization/providers/organization_provider.dart';
import '../organization/widgets/screen.dart';
import '../widgets/ai_chat_sidebar.dart';
import '../widgets/mobile_bottom_bar.dart';
import '../widgets/top_header_bar.dart';
import '../widgets/vertical_taskbar.dart';
import '../widgets/weekly_grid_view.dart';

class MainLayoutScreen extends StatefulWidget {
  const MainLayoutScreen({super.key});

  @override
  State<MainLayoutScreen> createState() => _MainLayoutScreenState();
}

class _MainLayoutScreenState extends State<MainLayoutScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<CalendarProvider>().bootstrap();
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CalendarProvider>();
    final isDark = provider.isDarkMode;
    final work = context.watch<CalendarMode>().active && provider.isLoggedIn;
    // Keep the calendar controller, scroll position and unfinished chat mounted.
    return Stack(fit: StackFit.expand, children: [
      Offstage(
        offstage: work,
        child: TickerMode(enabled: !work, child: _personalLayout(provider, isDark)),
      ),
      if (work) const OrganizationScreen(),
    ]);
  }

  Widget _personalLayout(CalendarProvider provider, bool isDark) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final isMobile = width < 600;
        final isCompactTablet = width >= 600 && width < 850;

        final background =
            isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9);

        // Điện thoại: chỉ hiển thị một màn hình tại một thời điểm.
        // Khi mở AI, khung chat chiếm toàn bộ vùng nội dung.
        if (isMobile) {
          return Scaffold(
            backgroundColor: background,
            body: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  const TopHeaderBar(),
                  Expanded(
                    child: provider.isChatSidebarOpen
                        ? const AiChatSidebar()
                        : const WeeklyGridView(),
                  ),
                ],
              ),
            ),
            bottomNavigationBar: const MobileBottomBar(),
          );
        }

        // Tablet nhỏ: giữ taskbar bên trái, nhưng không ép lịch và AI
        // nằm cạnh nhau khi không đủ chiều rộng.
        return Scaffold(
          backgroundColor: background,
          body: Row(
            children: [
              const VerticalTaskbar(),
              Expanded(
                child: Column(
                  children: [
                    const TopHeaderBar(),
                    Expanded(
                      child: Row(
                        children: [
                          if (provider.isChatSidebarOpen && isCompactTablet)
                            const Expanded(child: AiChatSidebar())
                          else ...[
                            const Expanded(child: WeeklyGridView()),
                            if (provider.isChatSidebarOpen)
                              const AiChatSidebar(),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
