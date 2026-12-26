# Responsive UI patch cho SchedulAI

## Nội dung
Thay thế 4 file Dart hiện có và thêm 1 file mới:
- `lib/screens/main_layout_screen.dart` (thay thế)
- `lib/widgets/top_header_bar.dart` (thay thế)
- `lib/widgets/weekly_grid_view.dart` (thay thế)
- `lib/widgets/ai_chat_sidebar.dart` (thay thế)
- `lib/widgets/mobile_bottom_bar.dart` (thêm mới)

## Breakpoint đang dùng
- Mobile: rộng dưới 600 logical pixels. Hiển thị lịch theo ngày; AI chiếm toàn bộ vùng nội dung; điều hướng ở cạnh dưới.
- Tablet nhỏ: 600–849 px. Dùng taskbar dọc; khi mở AI, AI chiếm vùng nội dung.
- Tablet rộng/Desktop: từ 850 px. Lịch tuần và AI có thể hiển thị cạnh nhau.

## Cách cài
1. Sao lưu thư mục `frontend/lib` hiện tại.
2. Giải nén ZIP này.
3. Mở thư mục `frontend` của dự án gốc.
4. Chép thư mục `lib` trong ZIP vào `frontend`, chọn ghi đè các file được hỏi.
5. Kiểm tra file mới `frontend/lib/widgets/mobile_bottom_bar.dart` đã được thêm.
6. Mở Terminal tại thư mục `frontend`, chạy:
   `flutter pub get`
   `dart format lib`
   `flutter analyze`
   `flutter run`

Không cần sửa `pubspec.yaml` vì patch chỉ dùng các package đã có trong dự án.

## Hoàn tác
Nếu có lỗi, chép lại thư mục `lib` đã sao lưu ở bước 1.

## Ghi chú
- Patch giữ lại CalendarProvider, dữ liệu, dịch vụ AI, đăng nhập và các dialog hiện có.
- Trên điện thoại, lịch chuyển sang chế độ xem một ngày; dùng nút tuần trước/tuần sau trên thanh đầu để chuyển ngày/tuần theo controller hiện tại.
- AI vẫn yêu cầu đăng nhập như logic sẵn có.
- Các màn hình thiết bị nên kiểm thử ở nhiều chiều rộng: 360, 390, 430, 768, 1024 và 1366 px.
