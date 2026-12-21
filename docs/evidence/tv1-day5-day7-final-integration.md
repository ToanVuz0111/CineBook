# TV1 — Tích hợp, hồi quy và bàn giao Day 5–7

**Ngày chạy 21/12/2026.** HEAD ban đầu và origin/develop sau hai lần fetch đều là `34f2519a0b421658068b05fd6cba9380a51d6c9e`. Day 5–6 chạy ở SHA này. Day 7 chạy lại trên checkout sạch `a3aa4ba920a11ca94bb693df093fa16d39aee6ee`, cùng mã ứng dụng và có hướng dẫn bàn giao mới. Windows 11, Oracle Java 25, Maven Wrapper 3.10.2, SQL Server 17.0.1165.4, Chrome headless. Các ngày và giá dưới đây là dữ liệu của lần chạy.

## Day 5 và Day 7 — Hai vòng trình duyệt với JAR thật

Mỗi vòng tạo database mới, chạy 14 script theo [database/README.md](../../database/README.md), tạo SQL login tạm với mật khẩu sinh lúc chạy, map database user vào cinebook_app_role. Từ backend chạy `.\mvnw.cmd -o package`, sau đó `java -jar target/cinebook-0.0.1-SNAPSHOT.jar` với cấu hình thử nghiệm localhost, cổng 18961 và timeout phiên một phút. Cờ offline dùng Maven cache đã có trên máy. Trước khi thao tác, /api/health/database trả HTTP 200, connected=true và chính xác tên DB ở bảng. ADMIN, STAFF và hai CUSTOMER đăng nhập qua form trong bốn profile Chrome độc lập.

| Lượt | Database báo trên health | ShowtimeId / SeatId | BookingId online → tại quầy |
|---|---|---|---|
| Day 5 | CineBook_Test_TV1_D5_20261221_150112 | 19 / 1 | 2 → 3 |
| Day 7 | CineBook_Test_TV1_D7_20261221_150413 | 19 / 1 | 1 → 2 |

Trong cả hai lượt, ADMIN tạo suất Interstellar, ROOM-01 lúc 15:30 ngày 28/12/2026. CUSTOMER customer01 chọn A01 STANDARD, mua online, mở lịch sử rồi mở chi tiết có PAYMENT. ADMIN tải báo cáo. Khách xác nhận hủy trong chi tiết và thấy “Refund confirmed”; lịch sử hiển thị CANCELLED. STAFF staff01 tải lại ghế và bán lại A01 cho customer02. SQL xác nhận vé cũ CANCELLED vẫn thuộc customer01, vé mới CONFIRMED thuộc customer02 với StaffId 4.

| Mốc trên UI ADMIN | Tổng thu | Hoàn | Thuần |
|---|---:|---:|---:|
| Trước khi mua | 0 | 0 | 0 |
| Sau PAYMENT online | 75.000 | 0 | 75.000 |
| Sau REFUND | 75.000 | 75.000 | 0 |
| Sau PAYMENT tại quầy | 150.000 | 75.000 | 75.000 |

Mỗi DB kết thúc với 2 booking, 2 vé lịch sử, 1 vé hiệu lực và 3 dòng Payments. Dưới đây là hai truy vấn để đối chiếu trong **đúng DB của lượt chạy**.

```sql
SELECT b.BookingId, u.Username, b.StaffId, t.ShowtimeId, t.SeatId, t.Status, t.Price
FROM dbo.Tickets t JOIN dbo.Bookings b ON b.BookingId=t.BookingId
JOIN dbo.Users u ON u.UserId=b.CustomerId ORDER BY b.BookingId;
SELECT BookingId, PaymentType, Amount FROM dbo.Payments ORDER BY PaymentId;
```

**Các ca âm trên Day 5 đều đạt.**

- Chọn FAILURE cho A01. UI báo “Simulated payment failed. No tickets were issued.” SQL vẫn có 0 booking, 0 vé, 0 payment.
- STAFF đã chọn A01 khi còn trống. Sau khi customer01 mua, STAFF gửi yêu cầu cũ. UI báo ghế đã hết, SQL vẫn chỉ có 1 booking, 1 vé hiệu lực, 1 payment. Sau khi chủ vé hủy, bán lại thành công.
- Customer02 mở chi tiết và gửi hủy booking của customer01 bằng CSRF hợp lệ. Cả hai trả 403. Chủ booking sau đó vẫn hủy được.
- Customer02 chọn một ghế, để phiên nhàn rỗi 65 giây rồi bấm mua. UI chuyển tới /login.html?expired. Số booking/vé/payment/vé hiệu lực vẫn là 2/2/3/1.

## Day 6 — Hồi quy và vòng đời phiên

Ma trận 32 cặp method/path P0 trong SecurityFoundationTests chạy lại với guest và từng role. Bộ test dùng CSRF hợp lệ khi kiểm tra quyền ghi, kiểm tra riêng thiếu token, các URL trang riêng và người có nhiều role. [Ma trận và quyền SQL](tv1-day4-integration.md). Trên trình duyệt thật, guest mở trang riêng được chuyển tới login và refresh sau login giữ phiên. Qua HTTP thật, session ID đổi sau login, logout bằng token trước login nhận 403 và /me vẫn nhận 200. Logout với token mới nhận 204 rồi /me nhận 401. Khi setup account vô hiệu hóa customer02 trong DB Day 5, phiên hiện tại nhận 401; sau khi bật lại tài khoản, phiên cũ vẫn nhận 401.

| Lệnh từ backend (Maven Wrapper, -o) | DB / cờ môi trường | PASS | FAIL / ERROR | SKIP |
|---|---|---:|---:|---:|
| package Day 5, test mặc định Day 6, package Day 7 (mỗi lệnh) | Không bật cờ fixture | 96 | 0 | 15 |
| test -Dtest=SqlServerRegistrationTests,CinemaSqlServerTests,ShowtimeSqlServerTests | CineBook_Test / CINEBOOK_SQL_TESTS=true | 7 | 0 | 0 |
| test -Dtest=BookingSqlServerTests | CineBook_Test_TV3_20261221_150251 / CINEBOOK_BOOKING_SQL_TESTS=true | 2 | 0 | 0 |
| test -Dtest=SqlServerReportingTests | CineBook_Reporting_Test / CINEBOOK_REPORTING_TESTS=true | 5 | 0 | 0 |
| test -Dtest=BookingRevenueSqlServerTests | CineBook_TV4_Recon_20261221_150251 / CINEBOOK_RECON_TESTS=true | 1 | 0 | 0 |

15 test SQL được bỏ qua theo điều kiện môi trường trong lượt mặc định, rồi chạy đủ trong bốn nhóm riêng. Fixture báo cáo cố định đã có phòng TV4-RECON. Fixture TV3 và TV4_Recon được tạo mới. Chỉ account fixture TV1/2 nhận DELETE dọn dữ liệu và account fixture TV3 nhận UPDATE trên hai cột theo README. Login cho JAR và cho reporting chỉ có runtime role. Các login tạm được xóa sau khi chạy.

## Phạm vi đã xác nhận và phần còn chờ

- Develop đã có [PR #15](https://github.com/ToanVuz0111/CineBook/pull/15) với UI/đối soát TV4 Day 4, [PR #16](https://github.com/ToanVuz0111/CineBook/pull/16) với xác minh booking TV3 Day 5–7 và [PR #17](https://github.com/ToanVuz0111/CineBook/pull/17) với kiểm thử và hướng dẫn TV2 Day 5–7. Khi kiểm tra, GitHub không trả PR mở nào nhắm vào develop. Chưa thấy bằng chứng đo hiệu năng và backup/restore Day 5–7 của TV4 trong SHA này. Khi có commit mới, ghi SHA mới và chạy lại từ mốc develop nêu trên trước khi chốt release.
- Không tái hiện lỗi P0 cần sửa trong ứng dụng. Đã sửa hướng dẫn build/chạy chính JAR, đối chiếu tên DB trên health, chọn tên DB test mới và chạy riêng fixture TV4_Recon.
- [Kịch bản theo người trình bày, role và phương án dự phòng](../../presentation/team-demo.md). Hai lượt tổng duyệt kỹ thuật tự động đã chạy. Buổi tổng duyệt có đủ bốn người và file video dự phòng chưa được xác nhận. Luồng P0 trên SHA đã nêu đủ điều kiện demo; Team Leader quyết định bản phát hành sau khi đối chiếu phần còn chờ.
