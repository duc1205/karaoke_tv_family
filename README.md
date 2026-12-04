# Karaoke Gia Đình — Android TV

App karaoke cho TV gia đình, dùng giống máy ở quán karaoke Việt Nam:

- **Danh sách bài có mã 5 số** (10001, 10002…). Bấm phím số trên remote, hoặc dùng bàn phím số trên màn hình (cho điện thoại và remote không có phím số), rồi OK là bài vào hàng chờ.
- **Tìm như sổ bài ở quán:** gõ chữ cái đầu của tên bài (`nnca` → *Nơi Này Có Anh*), tên bài không dấu, hoặc chọn **Ca sĩ** để xem hết bài của một người.
- **Tìm và hát trực tiếp từ YouTube.** App tự thêm chữ "karaoke" vào từ khoá, và phát bằng trình phát YouTube chính thức (IFrame) nhúng trong app.
- **Chọn bài bằng điện thoại.** Quét mã QR trên TV, điện thoại mở trang web để tìm bài, chọn bài, ưu tiên bài, qua bài, tạm dừng. Không cần cài app, không cần tài khoản; chỉ cần điện thoại bắt cùng Wi-Fi với TV.
- **Hàng chờ** gồm các thao tác ưu tiên (hát tiếp), lên đầu, xoá, hát ngay. Hàng chờ được lưu lại khi tắt app.
- **Yêu thích** và **Đã hát** của gia đình.
- **Tự cập nhật nhạc mới.** TV kiểm tra danh sách mới khi mở app và sau đó cứ 6 giờ một lần. Ngoài ra có tab "Mới trên YouTube".
- **Tự cập nhật app.** Khi có bản mới trên GitHub Releases, TV hỏi "Có phiên bản mới, cập nhật?", tự tải và mở trình cài đặt của Android. Hàng chờ, yêu thích và cài đặt được giữ nguyên.
- **Tự xử lý video lỗi.** Nếu video bị xoá, bị chặn nhúng, hoặc quá 15 giây chưa chạy, app tự tìm một bản khác của cùng bài; không được thì chuyển sang bài tiếp theo.

## Dùng remote TV

| Phím | Khi đang xem danh sách | Khi đang hát toàn màn hình |
|---|---|---|
| Phím số 0–9 | Nhập mã bài | Nhập mã bài |
| ▲ ▼ ◀ ▶ | Di chuyển | ▲/▼/◀: mở danh sách · ▶: qua bài |
| OK | Chọn bài (thêm vào hàng chờ) | Tạm dừng / phát tiếp |
| Back | Ẩn danh sách, quay lại xem video | Mở danh sách |
| ⏯ ⏭ ⏮ (nếu remote có) | Dừng/phát · qua bài · hát lại | như cột bên |

Trên mỗi dòng bài hát, bấm ▶ để tới nút **Ưu tiên** (⤒) và **Yêu thích** (♥).

## Cài lên Android TV

```bash
flutter build apk --release
# Bật "Gỡ lỗi ADB" trên TV (Cài đặt → Thông tin → bấm 7 lần vào Bản dựng → Tuỳ chọn nhà phát triển)
adb connect <IP-của-TV>:5555
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

Cách khác: chép file APK sang TV bằng app "Send Files to TV" hoặc USB, rồi mở bằng trình quản lý file. App hiện ở hàng ứng dụng của Android TV và Google TV (có banner riêng), đồng thời chạy được trên TV box Android và điện thoại.

## Phát hành bản app mới (TV tự cập nhật)

APK được ký bằng khoá riêng `android/keystore/karaoke-release.jks`. Khoá này **không có trên GitHub** (đã gitignore), hãy sao lưu cả thư mục `android/keystore/` vào nơi an toàn. Mất khoá thì các TV không cập nhật được nữa: phải gỡ app rồi cài lại.

Cài đặt một lần: vào repo GitHub → *Settings → Secrets and variables → Actions*, thêm 2 secret:

| Secret | Giá trị |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | nội dung file `android/keystore/KEYSTORE_BASE64.txt` |
| `ANDROID_KEYSTORE_PASSWORD` | nội dung file `android/keystore/KEYSTORE_PASSWORD.txt` |

Mỗi lần phát hành: đổi `version:` trong `pubspec.yaml`, merge vào `main`, rồi tạo tag:

```bash
git tag v1.2.0 && git push origin v1.2.0
```

Workflow [release.yml](.github/workflows/release.yml) chạy test, build APK đã ký, rồi đăng lên GitHub Releases. Các TV thấy bản mới trong lần kiểm tra tiếp theo (khi mở app, hoặc 6 giờ một lần), hoặc khi bấm *Điện thoại & Cài đặt → Phiên bản app*.

Lần đầu cập nhật, Android hỏi quyền **"Cho phép cài ứng dụng từ nguồn này"** cho Karaoke Gia Đình: bật lên, bấm Back rồi chọn Cập nhật lần nữa. Google Play Protect có thể cảnh báo vì app không có trên Play Store; chọn cài đặt.

**TV đang cài bản cũ (≤ 1.0.0, ký bằng khoá debug)** phải gỡ app một lần rồi cài bản mới, vì khoá ký đã đổi. Từ bản 1.1.0 trở đi thì app tự cập nhật.

## Danh sách bài và cập nhật nhạc mới

```
catalog/sources/*.txt     ← bạn sửa file này: mỗi dòng "Tên bài | Ca sĩ"
catalog/songs.json        ← sinh tự động: mã bài + video YouTube đã kiểm tra
catalog/manifest.json     ← số phiên bản; TV so sánh để biết có bài mới
assets/catalog/songs.json ← bản đóng gói sẵn trong APK (dùng khi chưa có mạng)
```

**Thêm bài:** thêm dòng vào `catalog/sources/*.txt` rồi chạy:

```bash
dart run tool/build_catalog.dart              # gán mã mới, tìm video karaoke có cho nhúng
dart run tool/build_catalog.dart --recheck    # kiểm tra lại mọi video, thay video đã chết
dart run tool/build_catalog.dart --harvest    # lấy thêm bài từ các kênh karaoke YouTube (cần API key)
```

- **Mã bài cố định.** Bài đã có mã thì giữ mã đó mãi, bài mới nhận số tiếp theo. Vì vậy có thể in sổ bài hát cho cả nhà mà không lo mã bị đổi.
- Script chỉ chọn video thoả cả ba điều kiện: tên bài khớp, có chữ karaoke/beat, và chủ kênh cho phép nhúng (kiểm tra qua oEmbed).
- Khi có API key, mỗi lần chạy tìm tối đa **60 bài** (mỗi lượt tìm tốn 100 trên 10.000 đơn vị quota/ngày, chừa phần còn lại cho TV). Bài mới thêm được tìm trước; danh sách lớn sẽ có đủ video sau vài ngày. Đổi giới hạn bằng `--max-search=N`.
- **Lấy thêm bài từ YouTube (`--harvest`).** Mỗi ngày workflow chạy khoảng 30 câu tìm trong [catalog/harvest_queries.txt](catalog/harvest_queries.txt) (theo thể loại, ca sĩ, nhạc sĩ), làm sạch tên bài trong tiêu đề video, bỏ liên khúc và bài không có chữ tiếng Việt. Một bài chỉ được thêm khi **ít nhất 2 kênh khác nhau** cùng đăng; bài mới thấy ở 1 kênh nằm chờ trong `catalog/candidates.json`.
- Xoá một dòng khỏi `catalog/sources` là xoá bài đó khỏi danh sách; mã của nó không bao giờ được cấp lại (`lastCode` trong `songs.json`).
- Bài nào không tìm được video thì để trống. Khi có người hát bài đó, TV sẽ tự tìm.

**Đưa lên mạng để mọi TV tự cập nhật:** tạo repo GitHub (mặc định app đọc
`https://raw.githubusercontent.com/duc1205/karaoke_tv_family/main/catalog/manifest.json`, đổi được trong *Điện thoại & Cài đặt → Nguồn cập nhật*) rồi push lên nhánh `main`.
Workflow [.github/workflows/update-catalog.yml](.github/workflows/update-catalog.yml) chạy mỗi ngày lúc 6 giờ sáng (giờ Việt Nam), và chạy ngay khi bạn sửa `catalog/sources`. Nó tìm video cho bài mới, thay video chết, thêm bài mới trên YouTube rồi tự commit. TV sẽ nhận bài mới trong lần kiểm tra kế tiếp.

## Tìm kiếm YouTube: có và không có API key

| | Không key (mặc định) | Có YouTube Data API key |
|---|---|---|
| Cài đặt | Không cần gì | Tạo key miễn phí ở Google Cloud, nhập trong *Cài đặt* |
| Giới hạn | YouTube có thể chặn tạm nếu tìm dồn dập (khi thử nghiệm đã bị chặn sau khoảng 30 lượt tìm liên tục) | Khoảng 100 lượt tìm/ngày với quota miễn phí |
| Kết quả | Có thể lẫn video bị chặn nhúng (app tự bỏ qua) | Chỉ hiện video cho phép nhúng |

App lưu kết quả tìm trong 6 giờ, nên TV và điện thoại tìm cùng một bài sẽ không tốn thêm lượt. Với script tạo danh mục, đặt biến `YOUTUBE_API_KEY` nếu muốn dùng key. Trên GitHub thì thêm vào *Settings → Secrets*, rồi truyền vào workflow.

## Kiến trúc

```
lib/
  main.dart                     khởi tạo dịch vụ, giữ màn hình luôn sáng
  models/song.dart              Song (bài trong danh mục), VideoHit, QueueItem
  services/
    catalog_service.dart        danh mục: bản đóng gói, bản tải về, tìm không dấu
    youtube_search.dart         tìm YouTube (Data API hoặc youtube_explode), cache
    karaoke_controller.dart     hàng chờ, đang hát, ưu tiên, lỗi → tìm bản khác, lưu trạng thái
    remote_server.dart          server HTTP trên TV (shelf): trang điện thoại + API + trang player
  ui/
    shell.dart                  video toàn màn hình + lớp chọn bài phủ lên, phím remote
    pages.dart                  Danh sách, YouTube, Bài mới, Hàng chờ, Yêu thích, Cài đặt
    dialogs.dart                nhập mã bài, ô tìm kiếm (chỉ bật bàn phím khi cần)
    widgets/youtube_view.dart   WebView + YouTube IFrame API, tự tải lại khi treo
assets/remote/index.html        trang web cho điện thoại
assets/remote/player.html       trang player (phục vụ tại http://127.0.0.1:8080/player)
android/.../MainActivity.kt     chặn WebView nhận focus để phím remote luôn về Flutter
third_party/youtube_explode_dart  bản vá: bản gốc 3.1.0 lỗi đọc ngày "Streamed…" làm hỏng mọi lượt tìm
tool/build_catalog.dart         tạo/cập nhật danh mục
```

**Vì sao trang player chạy qua server nội bộ?** Từ năm 2025, YouTube từ chối phát video nhúng khi không có referrer (lỗi 152/153). Nếu nạp HTML thẳng vào WebView thì không có referrer, nên video bị chặn. Phục vụ trang qua `http://127.0.0.1` thì trang có địa chỉ nguồn thật.

**Chọn bài qua Internet (không cần chung Wi-Fi).** Máy chủ trung gian [relay/src/index.js](relay/src/index.js) chạy trên Cloudflare Workers (Durable Objects, gói miễn phí), cấu hình ở [wrangler.jsonc](wrangler.jsonc). Cloudflare Workers Builds tự deploy mỗi lần push lên `main`. TV mở một WebSocket tới `/tv/<mã phòng>`; điện thoại mở `https://…/r/<mã phòng>` (nằm trong mã QR); mỗi lệnh từ điện thoại được chuyển qua WebSocket tới TV và chạy bằng đúng API bên dưới. Mã phòng ngẫu nhiên do TV tạo, có thể đổi trong *Điện thoại & Cài đặt*. Địa chỉ máy chủ đặt trong *Cài đặt → Máy chủ để chọn bài qua Internet*, hoặc gắn sẵn khi build: `--dart-define=RELAY_URL=https://….workers.dev`. Khi không kết nối được, mã QR quay về địa chỉ trong nhà.

**API cho điện thoại** (`http://<IP-TV>:8080`): `GET /api/state`, `GET /api/catalog?q=&genre=`, `GET /api/youtube?q=`, `POST /api/queue {code | videoId,title, priority, by}`, `POST /api/queue/<id>/top`, `DELETE /api/queue/<id>`, `POST /api/control/next|toggle|replay`.

## Lưu ý

- Video được phát bằng trình phát YouTube chính thức, nên quảng cáo vẫn hiện bình thường. App không tải video về máy. Cách tìm kiếm không cần key là đọc trang kết quả của YouTube; cách này nằm ngoài điều khoản chính thức của YouTube và có thể hỏng khi YouTube đổi giao diện. Muốn dùng đường chính thức thì dùng API key.
- Trang điện thoại không có mật khẩu. Ai bắt cùng Wi-Fi nhà bạn cũng mở được trang này.
- Đã chạy thử trên giả lập Android (điện thoại, xoay ngang): phát video, tự tìm video theo mã bài, phím ▶ qua bài, nhập mã bằng phím số, chọn bài qua API điện thoại, khôi phục hàng chờ. **Chưa thử trên Android TV thật.**

## Tham khảo

- [nojukuramu/KaraokeNatin](https://github.com/nojukuramu/KaraokeNatin) (MIT): YouTube IFrame trên Android TV, giao thức điều khiển bằng điện thoại.
- [maxlindnerhtl/karaoke-party](https://github.com/maxlindnerhtl/karaoke-party) (GPL-3.0, chỉ tham khảo ý tưởng): xếp hạng kết quả ưu tiên "karaoke", tiết kiệm quota.
- [anon123434/karaoke-beat-arcade](https://github.com/anon123434/karaoke-beat-arcade) (MIT): ghép nối QR, tìm kiếm không dấu, đánh dấu ngày thêm bài.
- [tkdlabs/karaoke-tv](https://github.com/tkdlabs/karaoke-tv) (MIT): kinh nghiệm Android TV (giữ màn hình sáng, phím remote).
- [gbmerrall/karaoke-jukebox](https://github.com/gbmerrall/karaoke-jukebox) (không có license, chỉ đọc ý tưởng): workflow canary kiểm tra hằng ngày.
- Thêm: [PiKaraoke](https://github.com/vicwomg/pikaraoke), [OpenHomeKaraoke](https://github.com/Khamphang/OpenHomeKaraoke), [SmartTube](https://github.com/yuliskov/SmartTube) (client YouTube cho Android TV), [Frank Karaoke](https://akitaonrails.com/en/2026/04/05/turning-youtube-into-a-karaoke-app-frank-karaoke/) (chấm điểm giọng hát).
