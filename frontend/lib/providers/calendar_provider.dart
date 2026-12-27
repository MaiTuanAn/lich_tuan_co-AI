import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syncfusion_flutter_calendar/calendar.dart';

import '../core/app_strings.dart';
import '../models/category_model.dart';
import '../models/ai_suggestion_model.dart';
import '../models/event_model.dart';
import '../services/ai_service.dart';
import '../services/auth_service.dart';
import '../services/category_repository.dart';
import '../services/event_repository.dart';

class CalendarProvider extends ChangeNotifier {
  final AuthService _auth = AuthService();
  final AiService _ai = AiService();
  final EventRepository _eventRepo = EventRepository();
  final CategoryRepository _categoryRepo = CategoryRepository();
  final CalendarController calendarController = CalendarController();

  // 1. Trạng thái Đăng nhập & Giao diện
  // "Đã đăng nhập" = có tài khoản thật. Khách ẩn danh vẫn có phiên nhưng isLoggedIn = false.
  bool _isLoggedIn = false;
  String _userName = 'Khách';
  String _userEmail = '';
  ThemeMode _themeMode = ThemeMode.light;
  bool _isChenBackground = false; // nền ảnh Chen (dùng bảng màu tối)
  bool _isChatSidebarOpen = false;
  bool _isLoading = false;
  bool _isAiThinking = false;
  DateTime _focusedDate = DateTime.now();

  // 2. Cấu hình Cài đặt (Settings State) - chưa lưu lên cloud, sẽ làm ở bước sau
  // Ngôn ngữ giao diện: 'Tiếng Việt' hoặc 'English' (lưu trên trình duyệt để F5 không mất)
  String _appLanguage = 'Tiếng Việt';
  String get appLanguage => _appLanguage;
  set appLanguage(String value) {
    _appLanguage = value;
    AppStrings.setLanguage(value);
    _saveLanguage(value);
  }

  Locale get locale => AppStrings.locale;

  Future<void> _loadLanguage() async {
    try {
      final saved = (await SharedPreferences.getInstance()).getString(
        'appLanguage',
      );
      if (saved != null) {
        _appLanguage = saved;
        AppStrings.setLanguage(saved);
      }
    } catch (e) {
      debugPrint('Không đọc được ngôn ngữ đã lưu: $e');
    }
  }

  Future<void> _saveLanguage(String value) async {
    try {
      await (await SharedPreferences.getInstance()).setString(
        'appLanguage',
        value,
      );
    } catch (e) {
      debugPrint('Không lưu được ngôn ngữ: $e');
    }
  }

  String dateFormat = 'DD/MM/YYYY';
  bool use24HourFormat = true;
  bool startOnBoot = false;
  String defaultViewName = 'Week';
  String startDayOfWeek = 'Monday';
  String timezone = 'Asia/Ho_Chi_Minh (GMT+7)';
  String defaultDuration = '60 mins';
  bool _allowAi = false;
  bool get allowAi => _allowAi;

  Future<void> saveAiPermission(bool value) async {
    final user = _auth.currentUser;
    if (user == null || user.isAnonymous) throw StateError('Sign in');
    await _auth.saveAiPermission(user.id, value);
    if (_auth.currentUser?.id != user.id) return;
    _allowAi = value;
    notifyListeners();
  }

  bool useCustomApiKey = false;
  bool conflictAutoResolution = true;
  bool smartSlotSuggestions = true;
  String aiResponseStyle = 'Concise / Brief';
  bool desktopPushNoti = true;
  bool soundAlerts = true;
  String defaultReminder = '15 minutes before event';
  bool dailyBriefing = true;
  bool conflictAlerts = true;

  // 3. Danh mục & sự kiện: tải từ Supabase (không còn hard-code)
  final List<CategoryModel> _categories = [];
  List<EventModel> get allEvents => List.unmodifiable(_allEvents);
  Future<void> savePlan(List<Map<String, dynamic>> rows) async {
    final user = _auth.currentUser?.id;
    final saved = await _eventRepo.createPlan([
      for (final row in rows)
        {
          'title': row['content'],
          'description': row['location'] ?? '',
          'category_id': _categoryIdByName(row['category'] ?? ''),
          for (final key in ['start_time', 'end_time'])
            key: DateTime.parse("${row['event_date']}T${row[key]}")
                .toUtc()
                .toIso8601String(),
        },
    ]);
    if (user != _auth.currentUser?.id) return;
    _allEvents.addAll(saved);
    notifyListeners();
  }

  List<EventModel> _allEvents = [];

  final List<Map<String, dynamic>> chatMessages = [
    {
      'isUser': false,
      'text': 'Xin chào! Tôi là Trợ lý AI. Tôi có thể tìm khung giờ trống không trùng lịch và tự động lên lịch cho bạn.',
    },
  ];

  // Getters
  bool get isLoggedIn => _isLoggedIn;
  String get userName => _userName;
  String get userEmail => _userEmail;
  ThemeMode get themeMode => _themeMode;
  bool get isDarkMode => _themeMode == ThemeMode.dark;
  bool get isChenBackground => _isChenBackground;
  bool get isChatSidebarOpen => _isLoggedIn && _isChatSidebarOpen;
  bool get isLoading => _isLoading;
  bool get isAiThinking => _isAiThinking;
  DateTime get focusedDate => _focusedDate;
  List<CategoryModel> get categories => _categories;

  // Lọc sự kiện theo các danh mục đang bật
  List<EventModel> get filteredEvents {
    final hidden = _categories
        .where((c) => !c.isVisible)
        .map((c) => c.name)
        .toSet();
    return _allEvents.where((e) => !hidden.contains(e.category)).toList();
  }

  int countEventsByCategory(String categoryName) {
    return _allEvents.where((e) => e.category == categoryName).length;
  }

  Color getColorForCategory(String categoryName) {
    for (final c in _categories) {
      if (c.name == categoryName) return c.color;
    }
    return _categories.isNotEmpty
        ? _categories.first.color
        : const Color(0xFF2563EB);
  }

  String? _categoryIdByName(String name) {
    for (final c in _categories) {
      if (c.name == name) return c.id;
    }
    return _categories.isNotEmpty ? _categories.first.id : null;
  }

  // ---------------------------------------------------------------------------
  // KHỞI TẠO: gọi 1 lần khi mở app (MainLayoutScreen.initState)
  // Khôi phục phiên đăng nhập; chưa có thì tạo khách ẩn danh; rồi tải dữ liệu.
  // ---------------------------------------------------------------------------
  Future<void> bootstrap() async {
    await _runWithLoading(() async {
      await _loadLanguage();
      await _auth.ensureSession();
      await _reloadAll();
    });
  }

  /// Tải lại danh mục + sự kiện (nút làm mới trong hồ sơ cũng gọi hàm này)
  Future<void> loadEvents() async {
    await _runWithLoading(_reloadAll);
  }

  Future<void> _reloadAll() async {
    await _syncUserState();
    final cats = await _categoryRepo.fetchAll();
    _categories
      ..clear()
      ..addAll(cats);
    _allEvents = await _eventRepo.fetchAll();
  }

  Future<void> _syncUserState() async {
    final user = _auth.currentUser;
    _isLoggedIn = user != null && !user.isAnonymous;
    _allowAi = false;
    if (user != null && !user.isAnonymous) {
      try {
        final allowed = await _auth.readAiPermission(user.id);
        if (_auth.currentUser?.id != user.id) return;
        _allowAi = allowed;
      } catch (e) {
        debugPrint('Không tải được cài đặt AI: $e');
      }
    }
    _userEmail = _isLoggedIn ? (user?.email ?? '') : '';
    _userName = _isLoggedIn
        ? (await _auth.fetchFullName() ?? _userEmail)
        : 'Khách';
    _isChatSidebarOpen = _isLoggedIn;
  }

  Future<void> _runWithLoading(Future<void> Function() job) async {
    _isLoading = true;
    notifyListeners();
    try {
      await job();
    } catch (e) {
      debugPrint('Lỗi tải dữ liệu: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // --- XÁC THỰC (UI bắt lỗi và hiển thị message tiếng Việt) ---
  Future<void> registerAccount({
    required String fullName,
    required String email,
    required String password,
  }) async {
    await _auth.signUp(fullName: fullName, email: email, password: password);
    await loadEvents();
  }

  Future<void> loginAccount({
    required String email,
    required String password,
  }) async {
    await _auth.signIn(email: email, password: password);
    await loadEvents();
  }

  Future<void> changeUserPassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    await _auth.changePassword(
      oldPassword: oldPassword,
      newPassword: newPassword,
    );
  }

  Future<void> logoutToGuestMode() async {
    chatMessages.removeRange(1, chatMessages.length); // giữ lại lời chào đầu
    await _auth.signOutToGuest();
    await loadEvents();
  }

  // --- GIAO DIỆN (THEME & SIDEBAR) ---
  void setThemeMode(ThemeMode mode) {
    _themeMode = mode;
    _isChenBackground = false;
    notifyListeners();
  }

  /// Nền ảnh Chen: giữ bảng màu tối để chữ dễ đọc trên ảnh.
  void setChenBackground() {
    _themeMode = ThemeMode.dark;
    _isChenBackground = true;
    notifyListeners();
  }

  void toggleChatSidebar() {
    if (!_isLoggedIn) return;
    _isChatSidebarOpen = !_isChatSidebarOpen;
    notifyListeners();
  }

  // --- DANH MỤC (lưu lên cloud) ---
  void toggleCategoryVisibility(String name) {
    final idx = _categories.indexWhere((c) => c.name == name);
    if (idx == -1) return;
    final cat = _categories[idx];
    cat.isVisible = !cat.isVisible;
    notifyListeners();
    _categoryRepo
        .setVisible(cat.id, cat.isVisible)
        .catchError((e) => debugPrint('Lỗi lưu danh mục: $e'));
  }

  void selectAllCategories() {
    for (final c in _categories) {
      c.isVisible = true;
    }
    notifyListeners();
    _categoryRepo.showAll().catchError(
      (e) => debugPrint('Lỗi lưu danh mục: $e'),
    );
  }

  Future<void> addCategory(String name, Color color) async {
    final clean = name.trim();
    if (clean.isEmpty) return;
    if (_categories.any((c) => c.name.toLowerCase() == clean.toLowerCase()))
      return;
    try {
      final created = await _categoryRepo.add(clean, color);
      _categories.add(created);
      notifyListeners();
    } catch (e) {
      debugPrint('Lỗi tạo danh mục: $e');
    }
  }

  // --- ĐIỀU HƯỚNG LỊCH TUẦN ---
  void goToToday() {
    _focusedDate = DateTime.now();
    calendarController.displayDate = _focusedDate;
    notifyListeners();
  }

  void goToPreviousWeek() {
    calendarController.backward!();
    _focusedDate = calendarController.displayDate ?? DateTime.now();
    notifyListeners();
  }

  void goToNextWeek() {
    calendarController.forward!();
    _focusedDate = calendarController.displayDate ?? DateTime.now();
    notifyListeners();
  }

  void jumpToDate(DateTime date) {
    _focusedDate = date;
    calendarController.displayDate = date;
    notifyListeners();
  }

  // --- CRUD SỰ KIỆN (lỗi được ném lên cho UI hiển thị) ---
  Future<void> addNewEvent({
    required String title,
    required DateTime startTime,
    required DateTime endTime,
    required String category,
    String description = '',
  }) async {
    final created = await _eventRepo.create(
      title: title,
      startTime: startTime,
      endTime: endTime,
      categoryId: _categoryIdByName(category),
      description: description,
    );
    _allEvents.add(created);
    notifyListeners();
  }

  Future<void> editEvent({
    required String id,
    required String title,
    required DateTime startTime,
    required DateTime endTime,
    required String category,
    String description = '',
  }) async {
    final updated = await _eventRepo.update(
      id: id,
      title: title,
      startTime: startTime,
      endTime: endTime,
      categoryId: _categoryIdByName(category),
      description: description,
    );
    final idx = _allEvents.indexWhere((e) => e.id == id);
    if (idx != -1) {
      _allEvents[idx] = updated;
      notifyListeners();
    }
  }

  Future<void> removeEvent(String id) async {
    await _eventRepo.delete(id);
    _allEvents.removeWhere((e) => e.id == id);
    notifyListeners();
  }

  // --- CHAT AI (gọi Edge Function ai-chat -> Gemini + thuật toán tìm giờ trống) ---
  int get _defaultDurationMinutes =>
      int.tryParse(defaultDuration.split(' ').first) ?? 60;

  Future<void> sendUserChatMessage(String text) async {
    final clean = text.trim();
    if (!allowAi || clean.isEmpty || _isAiThinking) return;

    chatMessages.add({'isUser': true, 'text': clean});
    _isAiThinking = true;
    notifyListeners();

    try {
      final reply = await _ai.ask(
        message: clean,
        events: _allEvents,
        categories: _categories.map((c) => c.name).toList(),
        defaultDurationMinutes: _defaultDurationMinutes,
        style: aiResponseStyle,
      );
      chatMessages.add({
        'isUser': false,
        'text': reply.text,
        if (reply.suggestions.isNotEmpty) 'suggestions': reply.suggestions,
      });
    } catch (e) {
      chatMessages.add({
        'isUser': false,
        'text': 'Xin lỗi, ${e.toString().replaceAll('Exception: ', '')}',
      });
    } finally {
      _isAiThinking = false;
      notifyListeners();
    }
  }

  /// Người dùng bấm "Schedule" trên một gợi ý: tạo sự kiện thật.
  /// Database vẫn kiểm tra trùng lịch lần cuối (phòng khi lịch vừa thay đổi).
  Future<void> acceptAiSuggestion(
    Map<String, dynamic> message,
    AiSuggestion suggestion,
  ) async {
    try {
      await addNewEvent(
        title: suggestion.title,
        startTime: suggestion.start,
        endTime: suggestion.end,
        category: suggestion.category,
      );
      message.remove('suggestions');
      chatMessages.add({
        'isUser': false,
        'text': 'Đã thêm "${suggestion.title}" vào lịch của bạn.',
      });
    } catch (e) {
      chatMessages.add({
        'isUser': false,
        'text': 'Chưa thêm được: ${e.toString().replaceAll('Exception: ', '')}',
      });
    }
    notifyListeners();
  }

  /// Người dùng bấm "Cancel": bỏ các gợi ý của tin nhắn này.
  void dismissAiSuggestions(Map<String, dynamic> message) {
    message.remove('suggestions');
    notifyListeners();
  }

  void notifySettingsUpdated() {
    notifyListeners();
  }
}
