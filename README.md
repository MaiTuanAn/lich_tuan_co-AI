# SchedulAI

Ứng dụng Flutter quản lý lịch tuần cá nhân và lịch cơ quan. Supabase cung cấp xác thực, PostgreSQL và các Edge Function tích hợp Gemini.

[Bản web trên Vercel](https://chendan16-lichtuanai.vercel.app)

## Kiến trúc hiện tại

[main.dart](frontend/lib/main.dart) khởi tạo Supabase và đăng ký ba đối tượng quản lý trạng thái bằng Provider. Ứng dụng mở lịch cá nhân trước. `CalendarMode` chuyển màn hình, còn hai provider lưu riêng tuần đang xem và dữ liệu của từng chế độ.

```mermaid
flowchart TD
    UI[Flutter · MainLayoutScreen] --> Mode{CalendarMode}
    Mode --> CP[CalendarProvider]
    Mode --> OP[OrganizationProvider]
    CP --> Personal[EventRepository · CategoryRepository]
    OP --> Org[OrganizationRepository]
    Personal --> DB[(PostgreSQL · RLS)]
    Org --> RPC[RPC lịch cơ quan]
    RPC --> DB
    CP --> AI[AIService]
    AI --> Edge[Supabase Edge Functions]
    Org --> Edge
    Edge --> DB
    Edge --> Gemini[Gemini]
```

Sơ đồ mô tả các luồng chính. Thanh chat cá nhân cũng gọi `plan-week` qua `OrganizationRepository.ask` khi lập kế hoạch từ tài liệu.

| Thành phần | Trách nhiệm |
|---|---|
| [core](frontend/lib/core) | Cấu hình Supabase, màu giao diện và chuỗi tiếng Việt, tiếng Anh |
| [screens](frontend/lib/screens) và [widgets](frontend/lib/widgets) | Bố cục theo kích thước màn hình, lưới tuần, biểu mẫu, cài đặt và chat |
| [CalendarProvider](frontend/lib/providers/calendar_provider.dart) và [services](frontend/lib/services) | Phiên đăng nhập, lịch cá nhân, danh mục, xử lý tài liệu và đề xuất AI |
| [organization](frontend/lib/organization) | Trạng thái lịch cơ quan, mẫu cột, tài nguyên, dữ liệu tuần, đọc và xuất Excel |
| [Migrations](supabase/migrations) | Cấu trúc bảng, ràng buộc dữ liệu, chính sách truy cập theo hàng (RLS) và hàm PostgreSQL gọi qua RPC |
| [Edge Functions](supabase/functions) | Xử lý yêu cầu AI ở máy chủ. Mã dùng chung nằm trong `_shared/` |

## Dữ liệu và quyền truy cập

- **Lịch cá nhân** dùng Supabase Auth với tài khoản đăng ký hoặc phiên khách ẩn danh nếu máy chủ cho phép. Các bảng `profiles`, `user_settings`, `categories`, `events` và `chat_messages` thuộc phạm vi cá nhân. PostgreSQL kiểm tra trùng giờ khi ghi sự kiện.
- **Lịch cơ quan** yêu cầu tài khoản đăng ký. Theo [migration giới hạn quyền](supabase/migrations/20261226090300_private_calendars.sql), chỉ người tạo có quyền quản trị và truy cập lịch đó. Bảng `organization_members` vẫn tồn tại để giữ các tham chiếu cũ.
- **Mẫu và tuần** thuộc `organizations`. Hai bảng `calendar_templates` và `template_fields` mô tả các cột. Dữ liệu tuần nằm trong `organization_weeks` và `organization_events`. Phòng và tài nguyên khác nằm trong `organization_resources`.
- **Xếp lịch hoạt động từ Excel** dùng [activity_schedule.dart](frontend/lib/services/activity_schedule.dart) để nhận diện dữ liệu và xếp lịch. RPC `org_activity_schedule` lưu mẫu và các sự kiện trong cùng một giao dịch. Thư mục mẫu `lich_acceptance/` chỉ lưu trên máy.

## Trợ lý AI

| Edge Function | Luồng sử dụng |
|---|---|
| [ai-chat](supabase/functions/ai-chat) | Hiểu yêu cầu cá nhân và tìm giờ trống bằng `slots.ts` |
| [plan-week](supabase/functions/plan-week) | Đề xuất lịch tuần từ tài liệu. [week_planner.dart](frontend/lib/services/week_planner.dart) trích văn bản DOCX, đọc các sheet XLSX hoặc mã hóa PDF để gửi đi |
| [ai-organization-chat](supabase/functions/ai-organization-chat) | Tra cứu lịch trong phạm vi cơ quan đang chọn |
| [ai-import-excel](supabase/functions/ai-import-excel) | Hỗ trợ ghép cột khi nhập Excel và nhận diện mẫu từ Excel hoặc PDF |

Kiểm tra quyền AI của tài khoản và cài đặt Gemini của cơ quan trước khi thử. Khi phân tích PDF, toàn bộ tệp có thể được gửi đến Gemini. Chỉ dùng tài liệu được phép chia sẻ.

## Chạy trên máy phát triển

Cần Flutter SDK và Chrome. Để chạy Supabase tại máy, cài thêm Supabase CLI và Docker. Nếu đã có dự án thử nghiệm với đủ migration và Edge Function, chuyển thẳng đến bước chạy Flutter.

### 1. Chuẩn bị Supabase

Tại thư mục gốc, khởi động Supabase và áp dụng toàn bộ migration theo thứ tự tên tệp. Với cơ sở dữ liệu local đang chạy, dùng `supabase migration up --local` để cập nhật.

```powershell
supabase start
supabase migration up --local
supabase status
supabase functions serve
```

Dùng URL API và khóa công khai từ `supabase status`. Bật đăng nhập email và bật Anonymous Sign-in nếu cần thử chế độ khách. Để thử Gemini, đặt `GEMINI_API_KEY` trong môi trường Edge Functions. Có thể chọn mô hình qua `GEMINI_MODEL` và `GEMINI_FALLBACK_MODEL`. Giữ khóa Gemini và service role ở máy chủ.

### 2. Chạy Flutter Web

Mở PowerShell khác tại thư mục gốc. [AppConfig](frontend/lib/core/app_config.dart) có cấu hình mặc định trỏ tới dự án có sẵn. Truyền cả hai giá trị dưới đây để dùng đúng môi trường thử nghiệm.

```powershell
Set-Location frontend
flutter pub get
$env:SUPABASE_URL = Read-Host "Supabase API URL"
$env:SUPABASE_PUBLISHABLE_KEY = Read-Host "Supabase publishable hoặc anon key"
$defines = @("--dart-define=SUPABASE_URL=$env:SUPABASE_URL", "--dart-define=SUPABASE_PUBLISHABLE_KEY=$env:SUPABASE_PUBLISHABLE_KEY")
flutter run -d chrome @defines
```

## Kiểm thử

Trong thư mục `frontend/`, chạy `flutter analyze` và `flutter test`. [Bộ kiểm thử Flutter](frontend/test) bao gồm lịch cá nhân, giao diện cơ quan, mẫu và xếp lịch hoạt động.

Từ thư mục gốc, chạy `deno test supabase/functions/organization_test.ts` cho Edge Functions và `node supabase/tests/verify.cjs` cho SQL. Script Node dùng PGlite trong bộ nhớ, chạy các migration trước các tệp SQL kiểm thử. Nếu có tài liệu nội bộ, xem phần kiểm thử trong `docs/LICH_CO_QUAN.md`.

## Triển khai web

1. Kiểm tra dự án Supabase đích bằng `supabase migration list --linked`. Sau khi xác nhận đúng dự án, áp dụng migration còn thiếu bằng `supabase db push`. Cấu hình secret Gemini và triển khai bốn hàm trong bảng trên bằng `supabase functions deploy <tên-hàm>`.
2. Trong `frontend/`, tạo lại `$defines` với URL và khóa công khai của môi trường đích rồi chạy `flutter build web --release @defines`.
3. Đưa nội dung `frontend/build/web/` vào thư mục `deploy/` dành cho Vercel, giữ cấu hình `.vercel/` hiện có. Chạy `npx vercel` trong `deploy/` để kiểm tra bản xem trước và `npx vercel --prod` khi phát hành.
