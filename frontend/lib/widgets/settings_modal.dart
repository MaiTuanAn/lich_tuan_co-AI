import 'package:flutter/material.dart';
import '../core/app_strings.dart';
import 'package:provider/provider.dart';
import '../providers/calendar_provider.dart';

class SettingsModal extends StatefulWidget {
  final bool openAi;
  const SettingsModal({super.key, this.openAi = false});

  @override
  State<SettingsModal> createState() => _SettingsModalState();
}

class _SettingsModalState extends State<SettingsModal> {
  late int _selectedTabIndex = widget.openAi ? 2 : 0;
  bool? _allowAi;
  bool _saving = false;

  Future<void> _save(CalendarProvider provider) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      if (_allowAi != null && _allowAi != provider.allowAi) {
        await provider.saveAiPermission(_allowAi!);
      }
      if (!mounted) return;
      provider.notifySettingsUpdated();
      Navigator.pop(context);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr('Không lưu được cài đặt AI.'))));
    }
  }

  final List<String> _tabs = [
    'General',
    'Calendar & Timezone',
    'AI Assistant',
    'Notifications',
  ];

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CalendarProvider>();
    final isDark = provider.isDarkMode;

    final screen = MediaQuery.sizeOf(context);
    final compactScreen = screen.width < 760 || screen.height < 540;
    return Dialog(
      insetPadding: compactScreen
          ? const EdgeInsets.symmetric(horizontal: 12, vertical: 12)
          : const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Container(
        width: 680,
        height: 460,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.circular(18),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 640 || constraints.maxHeight < 420;
            return compact
                ? _buildCompactLayout(provider)
                : Row(
          children: [
            // Cột Menu 4 Tab bên trái (Không có Account)
            Container(
              width: 210,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                borderRadius: const BorderRadius.horizontal(left: Radius.circular(18)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('Settings'),
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 20),
                  ...List.generate(_tabs.length, (index) {
                    final isSelected = _selectedTabIndex == index;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => setState(() => _selectedTabIndex = index),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? const Color(0xFFC7D2FE)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            tr(_tabs[index]),
                            style: TextStyle(
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                              color: isSelected
                                  ? const Color(0xFF1E1B4B)
                                  : (isDark ? Colors.white70 : Colors.black87),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),

            // Khu vực Nội dung bên phải
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Tiêu đề Tab + Nút đóng X
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(child: Text(
                          tr('{tab} Settings').replaceAll('{tab}', tr(_tabs[_selectedTabIndex])),
                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                        )),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                    const Divider(height: 24),

                    // Nội dung theo từng Tab
                    Expanded(
                      child: SingleChildScrollView(
                        child: _buildTabContent(provider),
                      ),
                    ),

                    // Nút Cancel & Save Changes ở đáy
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: Text(tr('Cancel')),
                        ),
                        const SizedBox(width: 12),
                        FilledButton(
                          onPressed: _saving ? null : () => _save(provider),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF1E3A8A),
                            foregroundColor: Colors.white,
                          ),
                          child: Text(tr('Save Changes')),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
                );
          },
        ),
      ),
    );
  }

  Widget _buildCompactLayout(CalendarProvider provider) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(tr('Settings'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
              IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
            ],
          ),
          DropdownButton<int>(
            isExpanded: true,
            value: _selectedTabIndex,
            items: List.generate(_tabs.length, (index) => DropdownMenuItem<int>(
              value: index, child: Text(tr(_tabs[index])),
            )),
            onChanged: (index) {
              if (index != null) setState(() => _selectedTabIndex = index);
            },
          ),
          const Divider(),
          _buildTabContent(provider),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 12,
            runSpacing: 8,
            children: [
              TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Cancel'))),
              FilledButton(
                onPressed: _saving ? null : () => _save(provider),
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1E3A8A), foregroundColor: Colors.white),
                child: Text(tr('Save Changes')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTabContent(CalendarProvider provider) {
    switch (_selectedTabIndex) {
      case 0:
        return _buildGeneralTab(provider);
      case 1:
        return _buildCalendarTimezoneTab(provider);
      case 2:
        return _buildAiAssistantTab(provider);
      case 3:
      default:
        return _buildNotificationsTab(provider);
    }
  }

  // TAB 1: GENERAL (Chuyển đổi Light Mode / Dark Mode tức thì)
  Widget _buildGeneralTab(CalendarProvider provider) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr('Application Theme'), style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 10),
        LayoutBuilder(builder: (context, constraints) {
          final columns = constraints.maxWidth >= 360 ? 3 : 1;
          final cardWidth = (constraints.maxWidth - (columns - 1) * 12) / columns;
          return Wrap(spacing: 12, runSpacing: 8, children: [
            SizedBox(width: cardWidth, child: _themeCard(
              title: tr('Light Mode'),
              icon: Icons.wb_sunny_outlined,
              selected: provider.themeMode == ThemeMode.light && !provider.isChenBackground,
              onTap: () => provider.setThemeMode(ThemeMode.light),
            )),
            SizedBox(width: cardWidth, child: _themeCard(
              title: tr('Dark Mode'),
              icon: Icons.nightlight_round,
              selected: provider.themeMode == ThemeMode.dark && !provider.isChenBackground,
              onTap: () => provider.setThemeMode(ThemeMode.dark),
            )),
            SizedBox(width: cardWidth, child: _themeCard(
              title: tr('Chen Background'),
              icon: Icons.image_outlined,
              selected: provider.isChenBackground,
              onTap: () => provider.setChenBackground(),
              previewAsset: 'assets/images/chen_bg.png',
            )),
          ]);
        }),
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(child: Text(tr('App Language'))),
            DropdownButton<String>(
              value: provider.appLanguage,
              items: ['Tiếng Việt', 'English']
                  .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                  .toList(),
              onChanged: (v) => setState(() => provider.appLanguage = v!),
            ),
          ],
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(child: Text(tr('Date Format'))),
            DropdownButton<String>(
              value: provider.dateFormat,
              items: ['DD/MM/YYYY', 'MM/DD/YYYY', 'YYYY-MM-DD']
                  .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                  .toList(),
              onChanged: (v) => setState(() => provider.dateFormat = v!),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Use 24-Hour Time Format (14:00)')),
          value: provider.use24HourFormat,
          onChanged: (v) => setState(() => provider.use24HourFormat = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Start App on System Boot')),
          value: provider.startOnBoot,
          onChanged: (v) => setState(() => provider.startOnBoot = v),
        ),
      ],
    );
  }

  Widget _themeCard({
    required String title,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
    String? previewAsset,
  }) {
    return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? Colors.indigo : Colors.grey.shade400,
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            children: [
              if (previewAsset != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Image.asset(previewAsset, width: 56, height: 28, fit: BoxFit.cover),
                )
              else
                Icon(icon, size: 26),
              const SizedBox(height: 6),
              Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
    );
  }

  // TAB 2: CALENDAR & TIMEZONE
  Widget _buildCalendarTimezoneTab(CalendarProvider provider) {
    return Column(
      children: [
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: provider.defaultViewName,
          decoration: InputDecoration(labelText: tr('Default View'), border: OutlineInputBorder()),
          items: ['Week', 'Day', 'Month'].map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
          onChanged: (v) => setState(() => provider.defaultViewName = v!),
        ),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: provider.startDayOfWeek,
          decoration: InputDecoration(labelText: tr('Start Day of Week'), border: OutlineInputBorder()),
          items: ['Monday', 'Sunday'].map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
          onChanged: (v) => setState(() => provider.startDayOfWeek = v!),
        ),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: provider.timezone,
          decoration: InputDecoration(labelText: tr('Timezone'), border: OutlineInputBorder()),
          items: ['Asia/Ho_Chi_Minh (GMT+7)', 'UTC (GMT+0)']
              .map((e) => DropdownMenuItem(value: e, child: Text(e)))
              .toList(),
          onChanged: (v) => setState(() => provider.timezone = v!),
        ),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: provider.defaultDuration,
          decoration: InputDecoration(labelText: tr('Default Event Duration'), border: OutlineInputBorder()),
          items: ['30 mins', '60 mins', '90 mins']
              .map((e) => DropdownMenuItem(value: e, child: Text(e)))
              .toList(),
          onChanged: (v) => setState(() => provider.defaultDuration = v!),
        ),
      ],
    );
  }

  // TAB 3: AI ASSISTANT (Bảo mật API Key phía Backend + BYOK)
  Widget _buildAiAssistantTab(CalendarProvider provider) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Cho phép gửi dữ liệu đến AI')),
          subtitle: Text(tr('Áp dụng cho lịch cá nhân và tất cả cơ quan. Gemini nhận nội dung chat, tệp đính kèm và dữ liệu lịch cần thiết.')),
          value: _allowAi ?? provider.allowAi,
          onChanged: provider.isLoggedIn && !_saving ? (v) => setState(() => _allowAi = v) : null,
        ),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade300),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  const Icon(Icons.radio_button_checked, color: Colors.indigo),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tr('System Managed (Default)'), style: TextStyle(fontWeight: FontWeight.bold)),
                        Text(tr('Connected securely via Backend Server'), style: TextStyle(fontSize: 12, color: Colors.grey)),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.green.shade100,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(tr('Active'), style: TextStyle(color: Colors.green.shade800, fontSize: 12, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
              const Divider(),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('Use Custom API Key (BYOK - Advanced)'), style: TextStyle(fontSize: 13.5)),
                value: provider.useCustomApiKey,
                onChanged: (v) => setState(() => provider.useCustomApiKey = v),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Conflict Auto-Resolution')),
          value: provider.conflictAutoResolution,
          onChanged: (v) => setState(() => provider.conflictAutoResolution = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Smart Free Slot Suggestions')),
          value: provider.smartSlotSuggestions,
          onChanged: (v) => setState(() => provider.smartSlotSuggestions = v),
        ),
      ],
    );
  }

  // TAB 4: NOTIFICATIONS
  Widget _buildNotificationsTab(CalendarProvider provider) {
    return Column(
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Desktop Push Notifications')),
          value: provider.desktopPushNoti,
          onChanged: (v) => setState(() => provider.desktopPushNoti = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Sound Alerts')),
          value: provider.soundAlerts,
          onChanged: (v) => setState(() => provider.soundAlerts = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Daily Morning Briefing (07:30 AM)')),
          value: provider.dailyBriefing,
          onChanged: (v) => setState(() => provider.dailyBriefing = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Conflict Alerts')),
          subtitle: Text(tr('Instant alert when overlapping schedules detected')),
          value: provider.conflictAlerts,
          onChanged: (v) => setState(() => provider.conflictAlerts = v),
        ),
      ],
    );
  }
}
