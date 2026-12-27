# Lịch cơ quan

Ứng dụng mở Lịch cá nhân trước. Chọn biểu tượng tòa nhà trên thanh dọc hoặc **Cơ quan** ở thanh dưới để tải module. Mũi tên quay lại đưa bạn về lịch riêng. Tuần, bộ lọc, dữ liệu, hội thoại và đề xuất AI cá nhân không dùng chung với lịch cơ quan.

## Chạy thử an toàn

Dùng Flutter 3.47.8, Dart 3.13.7 và một Supabase riêng cho thử nghiệm. Cấu hình mặc định của Flutter đã trỏ tới một project có sẵn. Truyền rõ hai biến của project thử nghiệm khi chạy ứng dụng. Không lưu khóa vào Git. Không sử dụng service role trong Flutter.

1. Chuẩn bị Supabase local bằng Docker và CLI hoặc project test trống. Bật đăng nhập email. Để thử đúng luồng khách của app gốc, bật đăng nhập ẩn danh riêng trên môi trường test. Giá trị trong `supabase/config.jsonc` hiện là false. Module cơ quan từ chối khách tại DB và Edge Function.
2. Trên DB test mới, áp dụng hai migration gốc trước. Tiếp theo chạy lần lượt `20261226090000_create_organization_calendar.sql`, `20261226090100_organization_rls_policies.sql`, `20261226090200_organization_functions.sql`. Với local đang chạy dùng `supabase migration up --local`. Kiểm tra project đích trước khi chạy. Giữ nguyên các migration gốc đã áp dụng.
3. Runtime Edge sử dụng `SUPABASE_URL`, `SUPABASE_ANON_KEY` và JWT của người gọi. Khi cần Gemini, cấu hình secret `GEMINI_API_KEY` và tùy chọn `GEMINI_MODEL`, `GEMINI_FALLBACK_MODEL`. Dùng `supabase functions serve` tại máy phát triển. Với project test được cho phép, triển khai từng hàm bằng `supabase functions deploy ai-import-excel --project-ref <test-ref>` và `supabase functions deploy ai-organization-chat --project-ref <test-ref>`. Không thay đổi hàm ai-chat.
4. Trong PowerShell đặt biến môi trường SUPABASE_URL và SUPABASE_PUBLISHABLE_KEY của project test. Chạy từ thư mục frontend.

```powershell
flutter pub get
flutter run -d chrome --dart-define="SUPABASE_URL=$env:SUPABASE_URL" --dart-define="SUPABASE_PUBLISHABLE_KEY=$env:SUPABASE_PUBLISHABLE_KEY"
flutter build web --dart-define="SUPABASE_URL=$env:SUPABASE_URL" --dart-define="SUPABASE_PUBLISHABLE_KEY=$env:SUPABASE_PUBLISHABLE_KEY"
```

## Sử dụng

### Tạo mẫu khi đã có Excel hoặc PDF

Quản trị viên vào **Mẫu lịch → Tạo mẫu từ Excel hoặc PDF**. Có thể bắt đầu ngay cả khi chưa có mẫu nào. Cần triển khai phiên bản mới của `ai-import-excel` để dùng Gemini. Tại thư mục gốc chạy `supabase functions deploy ai-import-excel --project-ref <test-ref>` cho dự án thử nghiệm. Tính năng này dùng lại cấu hình Gemini và quyền hiện có, không cần migration mới.

- **Excel (.xlsx, tối đa 8 MiB)**. Chọn sheet và kiểm tra hàng tiêu đề. Khi bật AI, chỉ tên cột được gửi đến Gemini. Nếu AI chưa khả dụng, ứng dụng vẫn nhận diện tại máy và giữ các cột lạ để duyệt.
- **PDF (tối đa 4 MiB)**. Bật Gemini trong **Thông tin cơ quan**. Ứng dụng hỏi xác nhận trước khi gửi toàn bộ PDF để phân tích. Chỉ chọn tài liệu được phép chia sẻ. Nên dùng bản mẫu đã bỏ thông tin nhạy cảm. Nếu kết quả thiếu cột, thêm thủ công ở bước thiết kế.

Kiểm tra vai trò từng cột, đặc biệt là ngày, giờ bắt đầu và nội dung. Có thể chọn cột tùy chỉnh hoặc bỏ qua. Bấm **Tiếp tục thiết kế**, chạm cột để sửa nhãn, kiểu của cột tùy chỉnh, bí danh và ràng buộc. Chỉ khi bấm **Lưu** mới ghi mẫu. Mặc định mẫu ở dạng nháp. Bật **Phát hành khi lưu** để dùng ngay. Sau đó dùng **Nhập Excel** để duyệt các công việc. PDF chỉ dùng để gợi ý mẫu.

### Quản lý lịch

1. Đăng nhập bằng tài khoản đã đăng ký. Chọn **Cơ quan → Tạo cơ quan**. Người tạo là admin. Chọn tên cơ quan để chuyển giữa các đơn vị.
2. Trong menu ⋮ chọn **Thành viên**, nhập email tài khoản có sẵn và chọn vai trò. Admin quản lý thành viên, mẫu, tài nguyên. Editor lập lịch và nhập Excel. Member xem, xuất và hỏi lịch. Không thể hạ quyền hoặc xóa admin cuối cùng.
3. Trong **Mẫu lịch** chọn Hành chính, Trường học hoặc Bệnh viện. Chạm cột để đổi nhãn, thêm bí danh, lựa chọn hoặc giới hạn. Dùng khóa chữ thường không dấu, bắt đầu bằng chữ cái, ví dụ `projector`. Kéo đổi thứ tự. Bật **Phát hành khi lưu**. Mẫu đầu tiên được đặt mặc định. Sửa mẫu đã phát hành tạo phiên bản mới. Chọn ⋮ bên cạnh mẫu để nhân bản, chọn mặc định hoặc lưu trữ.
4. Trong **Tài nguyên**, tạo loại `room`, mã F101, sức chứa 60. Mẫu Trường học dùng `room` và so sánh sức chứa với `student_count`. Cảnh báo cần được duyệt. Thiếu giờ kết thúc sẽ không đủ dữ liệu để kết luận trùng.
5. Chọn tuần bằng hai mũi tên hoặc **Chọn ngày trong tuần**. Chạm tiêu đề tuần để về tuần hiện tại. Tuần bắt đầu vào thứ Hai theo giờ Việt Nam. Vào **Thông tin tuần** để chọn mẫu cho tuần mới, nhập ngày ban hành dạng YYYY-MM-DD, địa danh và ghi chú. Xem tuần trống không tự ghi dữ liệu. Admin có thể **Đổi mẫu tuần** và xem các trường có nguy cơ mất dữ liệu trước khi xác nhận.
6. Nhấn dấu cộng để lập lịch. Nhập giờ HH:mm, để trống giờ kết thúc nếu chưa biết. Chạm dòng công việc để sửa hoặc xóa. Trên điện thoại mở rộng thẻ trước. Thành viên khác dùng nút tải lại để nhận thay đổi. Không có đồng bộ Realtime.
7. Trên web, chọn **Nhập Excel** hoặc kẹp giấy trong chat cơ quan. Chọn sheet, kiểm tra tên cơ quan, tuần, cặp cột và bí danh. Chọn dấu gạch để bỏ qua cột và xác nhận. Admin có thể tạo bản nháp từ cột chưa biết, phát hành rồi nhập lại. Duyệt cảnh báo, sửa hoặc bỏ chọn dòng. Xác nhận lần cuối mới ghi cả đợt. Lỗi ghi sẽ hoàn tác đợt đó. Nhập lại bỏ qua dòng trùng. **Xuất Excel** tải toàn bộ tuần theo phiên bản đang dùng.
8. Hỏi “Hôm nay cơ quan có những cuộc họp nào?” hoặc “F101 còn trống từ 8h đến 10h thứ Hai không?”. Mặc định chỉ lọc nội bộ trên máy chủ. Admin quyết định cho phép Gemini trong thông tin cơ quan. Khi bật, câu hỏi và cấu hình trường hoặc ô cần trợ giúp được gửi ra ngoài. Không gửi toàn bộ lịch cho Gemini. Có thể lọc thủ công khi dịch vụ không khả dụng.

## Kiểm thử

Từ thư mục gốc, kiểm tra SQL trong PostgreSQL chạy bằng PGlite biệt lập. Script tạo auth giả lập trong bộ nhớ, áp dụng toàn bộ migration theo thứ tự và chạy kiểm thử trong giao dịch. Không dùng script giả lập trên project thật.

```powershell
npm.cmd install --prefix "$env:TEMP\schedulai-check" @electric-sql/pglite@0.6.4 deno --no-audit --no-fund
$env:NODE_PATH="$env:TEMP\schedulai-check\node_modules"
node supabase/tests/verify.cjs
& "$env:TEMP\schedulai-check\node_modules\deno\deno.exe" test supabase/functions/organization_test.ts
git diff --check
Set-Location frontend
flutter analyze
flutter test --dart-define="WORKBOOK=C:\path\to\sample.xlsx"
```

Không truyền WORKBOOK thì chỉ ca nghiệm thu tệp riêng được bỏ qua. Bộ thử còn lại dùng dữ liệu giả. Widget test kiểm tra năm kích thước màn hình. Test hồi quy cá nhân dùng HTTP giả lập. Trước khi phát hành cần thử hai tài khoản thật trên Supabase test, kiểm tra quyền qua API, thử tải tệp trong trình duyệt và mở bằng Excel, kiểm tra Gemini với dữ liệu thử đã được phép.

## Giới hạn và quay lại phiên bản trước

- Bộ đọc XLSX dùng archive và xml, hỗ trợ tối đa 8 MiB tệp, 32 MB theo kích thước khai báo sau giải nén, 3.000 hàng nguồn và 1.000 dòng mỗi đợt. Không chạy công thức hoặc macro. Mẫu hành chính mặc định dùng bố cục gộp ô riêng. Mẫu tùy chỉnh thay đổi cấu trúc cột dùng bảng động. Bố cục tự sinh có thể khác bản gốc về kiểu chữ, độ rộng và chiều cao dòng.
- Hàm AI giới hạn 20 lần mỗi 10 phút trên từng instance. Phản hồi liệt kê tối đa 40 dòng. Dữ liệu tạm của phiên được xóa khi đổi phạm vi. Kiểm tra lại quyền định kỳ 45 giây khi đang mở lịch cơ quan và khi gọi máy chủ.
- Để quay lại, dùng bản frontend đã kiểm thử trước đó hoặc build từ một bản sao revision trước thay đổi. Giữ nguyên thư mục làm việc có chỉnh sửa chưa commit. Ngừng gọi hai Edge Function mới. Giữ nguyên bảy bảng, dữ liệu, RLS và migration để có thể khôi phục module sau này. Không xóa bảng, không reset Git hoặc database.
