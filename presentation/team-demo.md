# CineBook — Kịch bản demo chung

TV1 chuẩn bị một database mới có tên `CineBook_Test_TV1_<suffix>`, chạy đủ các bước trong [hướng dẫn database](../database/README.md), map login riêng vào cinebook_app_role rồi [build và chạy JAR](../README.md#local-setup). Dùng cửa sổ với **profile trình duyệt riêng** cho mỗi role. Mật khẩu seed demo nằm trong hướng dẫn database. Chọn khoảng báo cáo bao gồm ngày giao dịch theo giờ Việt Nam.

| Thứ tự | Người trình bày và tài khoản | Thao tác | Kết quả cần chỉ ra |
|---|---|---|---|
| 1 | TV1, guest | Mở health/database. Mở trực tiếp /admin/index.html rồi đăng nhập admin. | connected = true, tên database đúng và guest được chuyển đến login. |
| 2 | TV2, admin | Chọn Lịch chiếu. Tạo Interstellar, ROOM-01, lúc 15:30 vào một ngày trống cách hiện tại 7 ngày. Đặt giá 75.000/110.000 ₫. | Ghi ShowtimeId mới. Nếu trùng lịch, chọn ngày/giờ trống khác đủ khoảng nghỉ. |
| 3 | TV3, customer01 | Chọn đúng phim, suất, A01 STANDARD. Chọn SUCCESS, mua một vé. Mở lịch sử và chi tiết. | Ghi BookingId, vé CONFIRMED, một PAYMENT 75.000 ₫. |
| 4 | TV4, admin | Xem báo cáo đúng ngày giao dịch. | So với trước khi mua, tổng thu và thuần tăng 75.000 ₫, phim giữ đúng hạng SQL. |
| 5 | TV3, customer01 rồi staff01 | Trong chi tiết xác nhận hủy cả booking. Ở quầy chọn customer02, tải lại danh sách ghế, mua lại đúng A01 cho suất vừa tạo. | Booking cũ còn vé CANCELLED và REFUND 75.000 ₫. Booking mới có vé CONFIRMED và một PAYMENT 75.000 ₫. |
| 6 | TV4 rồi TV1 | Tải lại báo cáo, đối chiếu hai BookingId, cùng ShowtimeId và SeatId. Đăng xuất. | Chênh lệch tổng thu +150.000, hoàn +75.000, thuần +75.000 ₫. Một vé có hiệu lực cho ghế này. |

Nếu mất kết nối sau khi gửi yêu cầu mua, mở lịch sử trước khi thử lại để tránh bán thêm vé. Nếu hạ tầng chưa phục hồi, dùng bằng chứng đã ghi và nói rõ đó là lần chạy trước. [TV2 — lịch chiếu và ràng buộc](tv2-cinema-management-demo.md) · [TV3 — luồng vé và ảnh hoàn tiền](../docs/evidence/tv3-day7-demo-and-defense.md) · [TV4 — dòng tiền và ảnh báo cáo](../docs/evidence/tv4-day4-reporting-ui.md).

TV4 trình bày phần đo truy vấn và khôi phục trong 4 phút. TV1 có thể dùng trực tiếp [bảng logical reads trước/sau](../docs/performance-report.md) và [số liệu đối soát sau restore](../docs/evidence/tv4-final-verification.md) cho slide chung.
