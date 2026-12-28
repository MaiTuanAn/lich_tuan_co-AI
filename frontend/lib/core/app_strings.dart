import 'dart:ui' show Locale;

/// Bảng dịch Việt - Anh của giao diện.
/// Khóa là đúng chuỗi gốc trong code; chuỗi không có trong bảng sẽ được giữ nguyên.
/// Dùng hàm tr('...') ở bất kỳ đâu (kể cả hàm static), widget sẽ tự đổi khi người dùng đổi ngôn ngữ.
class AppStrings {
  AppStrings._();

  /// 'vi' hoặc 'en'
  static String lang = 'vi';

  /// Nhận tên hiển thị trong Settings: 'Tiếng Việt' hoặc 'English'
  static void setLanguage(String displayName) {
    lang = displayName == 'English' ? 'en' : 'vi';
  }

  static Locale get locale => Locale(lang);

  static String t(String key) => (lang == 'en' ? _en : _vi)[key] ?? key;

  static const Map<String, String> _vi = {
    "General": "Chung",
    "Calendar & Timezone": "Lịch & Múi giờ",
    "AI Assistant": "Trợ lý AI",
    "Notifications": "Thông báo",
    "Settings": "Cài đặt",
    "{tab} Settings": "Cài đặt {tab}",
    "Cancel": "Hủy",
    "Save Changes": "Lưu thay đổi",
    "Application Theme": "Giao diện ứng dụng",
    "Light Mode": "Chế độ sáng",
    "Dark Mode": "Chế độ tối",
    "System Default": "Theo hệ thống",
    "App Language": "Ngôn ngữ ứng dụng",
    "Date Format": "Định dạng ngày",
    "Use 24-Hour Time Format (14:00)": "Dùng định dạng giờ 24h (14:00)",
    "Start App on System Boot": "Khởi động cùng hệ thống",
    "Default View": "Chế độ xem mặc định",
    "Start Day of Week": "Ngày bắt đầu tuần",
    "Timezone": "Múi giờ",
    "Default Event Duration": "Thời lượng sự kiện mặc định",
    "System Managed (Default)": "Hệ thống quản lý (mặc định)",
    "Connected securely via Backend Server": "Kết nối an toàn qua máy chủ",
    "Active": "Đang hoạt động",
    "Use Custom API Key (BYOK - Advanced)": "Dùng khóa API riêng (nâng cao)",
    "Conflict Auto-Resolution": "Tự động xử lý trùng lịch",
    "Smart Free Slot Suggestions": "Gợi ý khung giờ trống thông minh",
    "Desktop Push Notifications": "Thông báo đẩy trên máy tính",
    "Sound Alerts": "Âm thanh cảnh báo",
    "Daily Morning Briefing (07:30 AM)": "Tóm tắt buổi sáng hằng ngày (07:30)",
    "Conflict Alerts": "Cảnh báo trùng lịch",
    "Instant alert when overlapping schedules detected": "Báo ngay khi phát hiện lịch bị chồng",
    "Go to Today": "Về hôm nay",
    "Categories & Calendars": "Danh mục & Lịch",
    "Select All": "Chọn tất cả",
    "Add New Category (+)": "Thêm danh mục mới (+)",
    "events": "sự kiện",
    "Syncing with cloud": "Đang đồng bộ với đám mây",
    "Cloud Sync Status: Synced": "Trạng thái đồng bộ: Đã đồng bộ",
    "Sync Now": "Đồng bộ ngay",
    "Log Out (Đăng xuất)": "Đăng xuất",
    "Create New Category": "Tạo danh mục mới",
    "Category Name": "Tên danh mục",
    "Color": "Màu sắc",
    "Đổi mật khẩu (Change Password)": "Đổi mật khẩu",
    "Ask AI assistant...": "Hỏi trợ lý AI...",
    "Schedule": "Lên lịch",
    "Đang dùng Chế độ Khách (Dữ liệu lưu trên máy này)": "Đang dùng chế độ Khách (lịch gắn với tài khoản ẩn danh)",
  };

  static const Map<String, String> _en = {
    'Cơ quan': 'Work',
    "Tuần trước": "Previous week",
    "Tuần sau": "Next week",
    "Đăng nhập": "Log in",
    "Khách": "Guest",
    "Đang dùng Chế độ Khách (Dữ liệu lưu trên máy này)": "Guest mode (calendar tied to an anonymous account)",
    "Chọn ngày tháng nhanh": "Quick date picker",
    "Bộ lọc Danh mục & Nhãn màu": "Category & color filters",
    "Cho phép gửi dữ liệu đến AI": "Allow sending data to AI",
    "Áp dụng cho lịch cá nhân và tất cả cơ quan. Gemini nhận nội dung chat, tệp đính kèm và dữ liệu lịch cần thiết.": "Applies to your personal calendar and all organizations. Gemini receives chat messages, attachments and relevant calendar data.",
    "Không lưu được cài đặt AI.": "Could not save AI settings.",
    "Cài đặt trợ lý AI": "AI assistant settings",
    "Xóa cơ quan": "Delete organization",
    "Tạo cơ quan": "New organization",
    "Tài nguyên": "Resources",
    "Cài đặt hệ thống": "System settings",
    "Vui lòng nhập tiêu đề sự kiện!": "Please enter an event title!",
    "Chỉnh sửa Sự kiện": "Edit event",
    "Tạo Sự kiện Mới": "New event",
    "Tên sự kiện *": "Event title *",
    "Danh mục": "Category",
    "Bắt đầu": "Start",
    "Kết thúc": "End",
    "Ghi chú / Link họp": "Notes / Meeting link",
    "Xóa": "Delete",
    "Lưu thay đổi": "Save changes",
    "Tạo sự kiện": "Create event",
    "Vui lòng nhập địa chỉ Email!": "Please enter your email!",
    "Email không đúng định dạng (VD: tenban@gmail.com)": "Invalid email format (e.g. yourname@gmail.com)",
    "Vui lòng nhập mật khẩu!": "Please enter a password!",
    "Mật khẩu phải có ít nhất 8 ký tự!": "Password must be at least 8 characters!",
    "Mật khẩu phải bao gồm cả chữ cái và chữ số!": "Password must include letters and digits!",
    "Vui lòng đồng ý với Điều khoản dịch vụ!": "Please accept the Terms of Service!",
    "Đăng nhập để mở khóa Trợ lý AI và đồng bộ lịch": "Log in to unlock the AI assistant and sync your calendar",
    "Tạo tài khoản miễn phí để sử dụng Trợ lý Lịch AI": "Create a free account to use the AI calendar assistant",
    "Họ và tên *": "Full name *",
    "Vui lòng nhập họ và tên (tối thiểu 2 ký tự)": "Please enter your full name (at least 2 characters)",
    "Mật khẩu *": "Password *",
    "Ít nhất 8 ký tự, bao gồm cả chữ và số": "At least 8 characters, including letters and digits",
    "Xác nhận mật khẩu *": "Confirm password *",
    "Vui lòng nhập lại mật khẩu xác nhận!": "Please re-enter your password!",
    "Mật khẩu xác nhận không khớp!": "Passwords do not match!",
    "Ghi nhớ đăng nhập": "Remember me",
    "Quên mật khẩu?": "Forgot password?",
    "Tôi đồng ý với Điều khoản dịch vụ và Chính sách bảo mật": "I agree to the Terms of Service and Privacy Policy",
    "Đăng ký tài khoản": "Create account",
    "Chưa có tài khoản? ": "Don't have an account? ",
    "Đã có tài khoản? ": "Already have an account? ",
    "Đăng ký ngay": "Sign up now",
    "Đổi mật khẩu thành công!": "Password changed successfully!",
    "Quản lý Tài khoản": "Account",
    "Mật khẩu hiện tại": "Current password",
    "Nhập mật khẩu hiện tại": "Enter your current password",
    "Mật khẩu mới (ít nhất 8 ký tự chữ & số)": "New password (at least 8 characters, letters & digits)",
    "Cập nhật mật khẩu": "Update password",
    "Ví dụ: Tập Gym & Thể Thao": "e.g. Gym & Sports",
    "Tạo danh mục": "Create category",
    "Log Out (Đăng xuất)": "Log out",
    "Đổi mật khẩu (Change Password)": "Change password",
    "Ẩn khung chat AI": "Hide AI chat",
    "Đang tìm khung giờ phù hợp...": "Finding a suitable time slot...",
    "Thứ Hai": "Monday",
    "Thứ Ba": "Tuesday",
    "Thứ Tư": "Wednesday",
    "Thứ Năm": "Thursday",
    "Thứ Sáu": "Friday",
    "Thứ Bảy": "Saturday",
    "Chủ nhật": "Sunday",
    "Xin chào! Tôi là Trợ lý AI. Tôi có thể tìm khung giờ trống không trùng lịch và tự động lên lịch cho bạn.": "Hello! I'm your AI assistant. I can find conflict-free time slots and schedule events for you.",
  };
}

String tr(String key) => AppStrings.t(key);
