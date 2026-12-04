# Chính sách quyền riêng tư – Karaoke Gia Đình

*Cập nhật: 04/12/2026*

Karaoke Gia Đình ("ứng dụng") là ứng dụng hát karaoke cho Android TV và điện thoại. Trang này nói rõ ứng dụng dùng những dữ liệu nào và gửi chúng đi đâu.

## Tóm tắt

- Không cần tài khoản, không đăng nhập.
- Nhà phát triển **không thu thập** và không có máy chủ lưu dữ liệu cá nhân của bạn.
- Hàng chờ, bài yêu thích, bài đã hát và cài đặt chỉ được lưu **trên thiết bị của bạn**.
- Video được phát bằng trình phát YouTube chính thức, nên YouTube và Google nhận dữ liệu theo chính sách của họ (xem bên dưới).

## Dữ liệu lưu trên thiết bị

| Dữ liệu | Mục đích | Gửi đi đâu |
|---|---|---|
| Hàng chờ, bài yêu thích, lịch sử bài đã hát | Giữ lại khi tắt app | Không gửi đi |
| Tên người chọn bài (gõ trên trang điện thoại, không bắt buộc) | Hiện ai đã chọn bài trong hàng chờ | Chỉ trong mạng Wi-Fi nhà bạn, giữa điện thoại và TV |
| Cài đặt (YouTube API key nếu bạn tự nhập, chữ thêm khi tìm kiếm, mã PIN) | Để app hoạt động theo ý bạn | Không gửi đi (API key chỉ gửi kèm yêu cầu tìm kiếm tới YouTube) |
| Danh sách bài hát đã tải | Dùng khi chưa có mạng | Không gửi đi |

Xoá dữ liệu: gỡ ứng dụng hoặc chọn *Xoá dữ liệu* của ứng dụng trong Cài đặt Android.

## Kết nối mạng của ứng dụng

1. **YouTube (Google).** Ứng dụng dùng **YouTube API Services**: trình phát YouTube nhúng để phát video và YouTube Data API để tìm bài. Khi đó YouTube/Google nhận địa chỉ IP, thông tin thiết bị và nội dung tìm kiếm, và có thể hiện quảng cáo trong video. Khi dùng ứng dụng, bạn đồng ý với [Điều khoản dịch vụ của YouTube](https://www.youtube.com/t/terms). Dữ liệu này do Google xử lý theo [Chính sách quyền riêng tư của Google](https://policies.google.com/privacy).
2. **GitHub.** Ứng dụng tải danh sách bài hát mới từ GitHub (raw.githubusercontent.com). Bản cài từ GitHub còn kiểm tra phiên bản mới qua api.github.com. GitHub thấy địa chỉ IP của thiết bị khi tải; ứng dụng không gửi thêm dữ liệu nào khác. Xem [chính sách của GitHub](https://docs.github.com/site-policy/privacy-policies/github-general-privacy-statement).
3. **Trang chọn bài bằng điện thoại.** TV mở một máy chủ nhỏ trong mạng Wi-Fi nhà bạn (cổng 8080) để điện thoại cùng mạng chọn bài. Trang này cần mã PIN hiện trên TV, và không truy cập được từ Internet. Kết nối dùng HTTP trong mạng nội bộ, không mã hoá.

Ứng dụng không dùng quảng cáo riêng, không dùng công cụ phân tích hay theo dõi, không truy cập danh bạ, vị trí, micro hay camera.

## Trẻ em

Ứng dụng dành cho cả gia đình nhưng không nhắm riêng tới trẻ em. Nội dung video đến từ YouTube; cha mẹ nên đi cùng khi trẻ nhỏ tìm bài trên YouTube.

## Thay đổi

Khi chính sách thay đổi, trang này sẽ được cập nhật và ghi lại ngày ở đầu trang.

## Liên hệ

Câu hỏi về quyền riêng tư: **[email liên hệ của nhà phát triển]**

---

## Privacy Policy (English summary)

Karaoke Gia Đình needs no account and the developer collects no personal data. The queue, favourites, history and settings stay on your device. The app uses **YouTube API Services** (embedded YouTube player and YouTube Data API); by using the app you agree to the [YouTube Terms of Service](https://www.youtube.com/t/terms), and Google handles that data under the [Google Privacy Policy](https://policies.google.com/privacy). The song list is downloaded from GitHub. A small server on your home Wi-Fi (port 8080, protected by a PIN shown on the TV) lets phones on the same network pick songs. No ads of our own, no analytics, no access to contacts, location, microphone or camera. Uninstall the app or clear its data to delete everything. Contact: **[developer contact email]**.
