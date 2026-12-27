import '../organization/widgets/forms.dart';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_strings.dart';
import '../providers/calendar_provider.dart';
import '../organization/providers/organization_provider.dart';
import 'event_form_dialog.dart';
import 'auth_account_dialogs.dart';
import 'settings_modal.dart';

/// Thanh điều hướng chỉ dùng trên màn hình điện thoại (rộng dưới 600px).
/// Các thao tác vẫn gọi lại CalendarProvider và dialog hiện có của dự án.
class MobileBottomBar extends StatelessWidget {
  final OrganizationProvider? work;
  final VoidCallback? onFilter;
  const MobileBottomBar({super.key, this.work, this.onFilter});

  void _showCategoriesDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (dialogContext) => Consumer<CalendarProvider>(
        builder: (context, provider, _) {
          return AlertDialog(
            title: Text(tr('Categories & Calendars')),
            content: SizedBox(
              width: 360,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 360),
                child: ListView(
                  shrinkWrap: true,
                  children: provider.categories.map((category) {
                    final count = provider.countEventsByCategory(category.name);
                    return SwitchListTile(
                      value: category.isVisible,
                      activeTrackColor: category.color,
                      title: Text(category.name),
                      subtitle: Text('$count ${tr('events')}'),
                      onChanged: (_) =>
                          provider.toggleCategoryVisibility(category.name),
                    );
                  }).toList(),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: provider.selectAllCategories,
                child: Text(tr('Select All')),
              ),
              TextButton(
                onPressed: () {
                  Navigator.pop(dialogContext);
                  showDialog(
                    context: context,
                    builder: (_) => const CreateCategoryDialog(),
                  );
                },
                child: Text(tr('Add New Category (+)')),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(tr('Đóng')),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CalendarProvider>();
    final isDark = provider.isDarkMode;
    final selectedColor = isDark
        ? Colors.indigoAccent
        : const Color(0xFF3730A3);

    return SafeArea(
      top: false,
      child: Container(
        height: 64,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0F172A) : Colors.white,
          border: Border(
            top: BorderSide(
              color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
            ),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _NavItem(
              icon: Icons.calendar_month_rounded,
              label: tr('Lịch'),
              selected: work == null && !provider.isChatSidebarOpen,
              selectedColor: selectedColor,
              onTap: () {
                if (work != null) {
                  context.read<CalendarMode>().switchMode();
                  return;
                }
                if (provider.isChatSidebarOpen) {
                  provider.toggleChatSidebar();
                }
              },
            ),
            _NavItem(
              icon: Icons.domain_outlined,
              label: tr('Cơ quan'),
              selected: work != null,
              selectedColor: selectedColor,
              highlighted: provider.isLoggedIn,
              onTap: provider.isLoggedIn
                  ? context.read<CalendarMode>().switchMode
                  : () => showDialog(
                      context: context,
                      builder: (_) => const LoginRegisterDialog(),
                    ),
            ),
            _NavItem(
              icon: Icons.add_circle_outline_rounded,
              label: tr('Tạo lịch'),
              selected: false,
              selectedColor: selectedColor,
              onTap: () {
                if (work != null) {
                  if (work!.template != null) editEvent(context);
                  return;
                }
                showDialog(
                  context: context,
                  builder: (_) => const EventFormDialog(),
                );
              },
            ),
            _NavItem(
              icon: Icons.tune_rounded,
              label: tr('Bộ lọc'),
              selected: false,
              selectedColor: selectedColor,
              onTap: onFilter ?? () => _showCategoriesDialog(context),
            ),
            _NavItem(
              icon: Icons.auto_awesome_rounded,
              label: 'AI',
              selected: work?.chat ?? provider.isChatSidebarOpen,
              selectedColor: selectedColor,
              onTap: () {
                if (work != null) {
                  work!.toggleChat();
                  return;
                }
                if (!provider.isLoggedIn) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(tr('Vui lòng đăng nhập để sử dụng AI')),
                    ),
                  );
                  return;
                }
                if (!provider.isChatSidebarOpen) {
                  provider.toggleChatSidebar();
                }
              },
            ),
            _NavItem(
              icon: Icons.settings_outlined,
              label: tr('Cài đặt'),
              selected: false,
              selectedColor: selectedColor,
              onTap: () {
                showDialog(
                  context: context,
                  builder: (_) => const SettingsModal(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.selectedColor,
    required this.onTap,
    this.highlighted = true,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final Color selectedColor;
  final VoidCallback onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = !highlighted
        ? (isDark ? Colors.white30 : Colors.black26)
        : selected
        ? selectedColor
        : (isDark ? Colors.white70 : Colors.blueGrey.shade700);

    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 22, color: color),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
