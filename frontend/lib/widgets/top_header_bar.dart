import 'package:flutter/material.dart';
import '../core/app_strings.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../providers/calendar_provider.dart';
import 'auth_account_dialogs.dart';

class TopHeaderBar extends StatelessWidget {
  const TopHeaderBar({super.key});

  void _openLogin(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => const LoginRegisterDialog(initialIsLogin: true),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CalendarProvider>();
    final isDark = provider.isDarkMode;
    final monthTitle = toBeginningOfSentenceCase(
      DateFormat('MMMM yyyy', AppStrings.lang).format(provider.focusedDate),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 600;
        final foreground = isDark ? Colors.white : const Color(0xFF0F172A);

        return Container(
          height: compact ? 54 : 62,
          padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 24),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
          ),
          child: Row(
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: compact ? 132 : 300),
                child: Text(
                  monthTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 15 : 22,
                    fontWeight: FontWeight.bold,
                    color: foreground,
                  ),
                ),
              ),
              SizedBox(width: compact ? 0 : 12),
              IconButton(
                visualDensity: compact ? VisualDensity.compact : VisualDensity.standard,
                padding: EdgeInsets.zero,
                constraints: BoxConstraints(
                  minWidth: compact ? 32 : 40,
                  minHeight: compact ? 36 : 40,
                ),
                icon: Icon(Icons.chevron_left, size: compact ? 20 : 22),
                tooltip: tr('Tuần trước'),
                onPressed: compact
                    ? () => provider.jumpToDate(
                          provider.focusedDate.subtract(const Duration(days: 7)),
                        )
                    : provider.goToPreviousWeek,
              ),
              IconButton(
                visualDensity: compact ? VisualDensity.compact : VisualDensity.standard,
                padding: EdgeInsets.zero,
                constraints: BoxConstraints(
                  minWidth: compact ? 32 : 40,
                  minHeight: compact ? 36 : 40,
                ),
                icon: Icon(Icons.chevron_right, size: compact ? 20 : 22),
                tooltip: tr('Tuần sau'),
                onPressed: compact
                    ? () => provider.jumpToDate(
                          provider.focusedDate.add(const Duration(days: 7)),
                        )
                    : provider.goToNextWeek,
              ),
              const Spacer(),
              if (provider.isLoggedIn && !compact)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.sync,
                        size: 15,
                        color: isDark ? Colors.tealAccent : Colors.teal.shade700,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        tr('Syncing with cloud'),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                    ],
                  ),
                ),
              if (!provider.isLoggedIn)
                compact
                    ? IconButton(
                        tooltip: tr('Đăng nhập'),
                        onPressed: () => _openLogin(context),
                        icon: const Icon(Icons.login_rounded),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          FilledButton.tonal(
                            onPressed: () => _openLogin(context),
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFFBFDBFE),
                              foregroundColor: const Color(0xFF1E3A8A),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 12,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                              ),
                            ),
                            child: Text(
                              tr('Đăng nhập'),
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                          const SizedBox(width: 10),
                          OutlinedButton.icon(
                            onPressed: () {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    tr('Đang dùng Chế độ Khách (Dữ liệu lưu trên máy này)'),
                                    textAlign: TextAlign.center,
                                  ),
                                  behavior: SnackBarBehavior.floating,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(24),
                                  ),
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                            },
                            icon: const Icon(
                              Icons.check_circle,
                              size: 16,
                              color: Color(0xFF16A34A),
                            ),
                            label: Text(tr('Khách')),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: foreground,
                              side: const BorderSide(
                                color: Color(0xFF60A5FA),
                                width: 1.5,
                              ),
                              backgroundColor: isDark
                                  ? const Color(0xFF1E293B)
                                  : const Color(0xFFDBEAFE).withValues(alpha: 0.4),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 12,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                              ),
                            ),
                          ),
                        ],
                      ),
            ],
          ),
        );
      },
    );
  }
}
