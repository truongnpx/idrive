<p align="center">
  <img src="Resources/icon-1024.png" width="128" alt="Biểu tượng iDrive">
</p>

<h1 align="center">iDrive</h1>

<p align="center">
  <b>Mọi đám mây, một Finder.</b><br>
  Gắn Google Drive, OneDrive, Dropbox, WebDAV, S3… thành ổ đĩa thật trên macOS.<br>
  Ứng dụng macOS gốc (SwiftUI), không cần kext, không cần mật khẩu quản trị, không thuê bao.
</p>

<p align="center">
  <a href="https://github.com/truongnpx/idrive/releases/latest"><img alt="Bản phát hành mới nhất" src="https://img.shields.io/github/v/release/truongnpx/idrive?style=flat-square&label=t%E1%BA%A3i%20v%E1%BB%81"></a>
  <a href="https://github.com/truongnpx/idrive/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/truongnpx/idrive/actions/workflows/ci.yml/badge.svg"></a>
  <img alt="macOS 13+" src="https://img.shields.io/badge/macOS-13%2B-blue?style=flat-square">
  <img alt="Apple Silicon + Intel" src="https://img.shields.io/badge/Apple%20Silicon%20%2B%20Intel-universal-lightgrey?style=flat-square">
  <a href="LICENSE"><img alt="MIT" src="https://img.shields.io/badge/license-MIT-green?style=flat-square"></a>
</p>

<p align="center">
  <b>Tiếng Việt</b> · <a href="README.en.md">English</a>
</p>

![Bảng điều khiển iDrive](docs/screenshots/dashboard.jpg)

---

## Vì sao iDrive?

Các ứng dụng như Mountain Duck, CloudMounter hay ExpanDrive rất tiện, nhưng thường phải trả phí thuê bao và vẫn phải cài thêm phần mềm của họ. iDrive làm đúng một việc — biến kho lưu trữ đám mây thành ổ đĩa thật — bằng công cụ gốc của macOS và một bộ máy mã nguồn mở nhúng sẵn:

- **Ổ đĩa thật trong Finder.** Mọi ứng dụng trên máy (Terminal, VS Code, Final Cut, Word…) đều đọc/ghi được qua đường dẫn `~/iDriveVolumes/<Tên ổ>` — không cần đồng bộ toàn bộ dữ liệu về đĩa.
- **Không kext, không quyền quản trị.** iDrive chạy một máy chủ WebDAV nội bộ trên `127.0.0.1` (cổng ngẫu nhiên + token bí mật) rồi gắn nó bằng `/sbin/mount_webdav` có sẵn của macOS. Apple Silicon và Intel đều chạy được.
- **Không phụ thuộc dịch vụ của người khác.** Toàn bộ mã nguồn mở, bộ máy rclone được nhúng trong ứng dụng, không có máy chủ trung gian, không có tài khoản iDrive, không thu dữ liệu.
- **Giao diện SwiftUI hiện đại, song ngữ Anh / Việt.** Sáng hay tối đều đẹp, dễ đọc, thao tác nhanh.

## Ảnh chụp màn hình

| Trình duyệt tệp & ổ đĩa | Thêm ổ đĩa |
| --- | --- |
| ![Trình duyệt tệp](docs/screenshots/file-browser.jpg) | ![Thêm ổ đĩa](docs/screenshots/add-drive.jpg) |
| **Truyền tệp** | **Cài đặt** |
| ![Truyền tệp](docs/screenshots/transfers.jpg) | ![Cài đặt](docs/screenshots/settings.jpg) |

> Ảnh chụp màn hình dùng dữ liệu minh họa (hai ổ đĩa mẫu trỏ tới thư mục cục bộ).

## Tính năng

### Ổ đĩa & gắn kết
- Gắn **12 nhà cung cấp** có sẵn: Google Drive, OneDrive, Dropbox, Box, pCloud, Yandex Disk, MEGA, Nextcloud, WebDAV, Amazon S3, Backblaze B2 và SFTP.
- **Đăng nhập OAuth qua trình duyệt** cho Google Drive, OneDrive, Dropbox, Box, pCloud, Yandex Disk; các dịch vụ còn lại nhập thông tin đăng nhập / khóa truy cập trực tiếp.
- **OAuth app riêng** (Client ID / Client secret): bắt buộc với Google Drive (client dùng chung của rclone đã bị Google giới hạn tốc độ đăng nhập và sẽ ngừng hoạt động trong 2026), tùy chọn cho OneDrive.
- **Chỉ gắn một thư mục con** của ổ đĩa (ví dụ `Projects` hoặc `Work/2026`).
- **Tự gắn khi mở ứng dụng**, gắn / ngắt từng ổ hoặc tất cả, mở nhanh trong Finder, sao chép đường dẫn gắn.
- **Chế độ chỉ đọc** cho từng ổ đĩa.
- **Tự kết nối lại**: kiểm tra sức khỏe mỗi 15 giây (tùy chỉnh trong Cài đặt); nếu ổ đĩa bị ngắt, iDrive tự gắn lại; nếu lần gắn đầu thất bại (mạng chập chờn, DNS, token vừa hết hạn…), iDrive tự thử lại với độ trễ tăng dần (5 → 10 → 20 → 40 → 60 giây) thay vì bỏ cuộc.
- **Tích hợp Finder**: bật một lần từ trang tổng quan hoặc **Cài đặt › Điểm kết nối** để tạo `/Volumes/iDrive` (hỏi mật khẩu quản trị một lần). Các ổ đĩa được gắn dưới `/Volumes/iDrive` xuất hiện trong **Finder › Vị trí** như ổ đĩa mạng thật.
- **Dọn dẹp khi khởi động**: tự ngắt các ổ WebDAV còn sót, dừng tiến trình rclone mồ côi và tiến trình `rclone authorize` còn treo từ lần đăng nhập trước (giải phóng cổng 53682 để lần đăng nhập sau không bị kẹt).
- **Dung lượng & đã dùng** của từng ổ lấy từ nhà cung cấp (khi được hỗ trợ).

### Quản lý tệp trực quan
- Trình duyệt tệp hai chế độ: **danh sách** và **lưới**, sắp xếp theo tên / kích thước / ngày sửa, tìm kiếm tức thì.
- **Tải lên** nhiều tệp và cả thư mục, hoặc **kéo thả** tệp / thư mục từ Finder vào trình duyệt tệp; **tải xuống** về thư mục Downloads.
- **Mở tệp** bằng ứng dụng mặc định (tải bản xem trước tạm thời nếu cần), **hiện trong Finder**.
- **Đổi tên**, **xóa** (có xác nhận), **tạo thư mục mới**, sao chép đường dẫn.
- Điều hướng tiến / lùi / lên thư mục cha; **thanh breadcrumb** bấm được; ô tìm kiếm lọc ngay theo tên.

### Truyền tệp
- Hàng đợi tải lên / tải xuống với **tiến độ, tốc độ và thời gian thực** (đọc từ `core/stats` của rclone).
- **Hủy** từng tác vụ, xóa các mục đã xong, giới hạn số tác vụ đồng thời.

### Tối ưu & kiểm soát
- **Chế độ bộ đệm VFS**: Tắt / Tối thiểu / Ghi / Đầy đủ, kèm giải thích ngay trong giao diện.
- **Giới hạn dung lượng bộ đệm** (ví dụ `10G`), **thời gian cache thư mục** (ví dụ `1m`).
- **Giới hạn băng thông** cho từng ổ (ví dụ `10M`, `500K`).
- **Cờ rclone bổ sung** cho người dùng nâng cao.
- **Gốc gắn kết**: mặc định `~/iDriveVolumes` (không cần quyền gì); có thể chọn `/Volumes/iDrive` (hỏi mật khẩu quản trị một lần để tạo thư mục) hoặc thư mục tùy ý.

### Tiện ích hệ thống
- **Biểu tượng trên menu bar** (AppKit gốc): xem nhanh ổ đĩa, gắn / ngắt, mở ứng dụng, chuyển tới Truyền tệp / Cài đặt / Thoát.
- **Thông báo hệ thống** khi kết nối lại thất bại.
- **Khởi chạy cùng đăng nhập** (đăng ký `SMAppService`).
- **Trình xem nhật ký**: nhật ký ứng dụng và nhật ký rclone của từng ổ, sao chép / xóa.
- **Kiểm tra cập nhật** qua GitHub Releases, tự động kiểm tra hoặc thủ công (`iDrive ▸ Kiểm tra cập nhật…`).
- **Giao diện Anh / Việt**, tự động theo ngôn ngữ hệ thống hoặc chọn tay.
- **Dark mode & Light mode** theo hệ thống.

## Nhà cung cấp được hỗ trợ

| Nhà cung cấp | Đăng nhập | Ghi chú |
| --- | --- | --- |
| Google Drive | OAuth qua trình duyệt | **Dùng OAuth client riêng** (Desktop app) — bắt buộc do client dùng chung của rclone bị giới hạn |
| OneDrive | OAuth qua trình duyệt | Tài khoản cá nhân; có thể dùng OAuth app riêng |
| Dropbox | OAuth qua trình duyệt | |
| Box | OAuth qua trình duyệt | |
| pCloud | OAuth qua trình duyệt | |
| Yandex Disk | OAuth qua trình duyệt | |
| MEGA | Email + mật khẩu | |
| Nextcloud | URL máy chủ + tài khoản + mật khẩu ứng dụng | |
| WebDAV | URL + tài khoản + mật khẩu | Dùng cho mọi máy chủ WebDAV |
| Amazon S3 | Access key + secret + region/endpoint | Hỗ trợ S3 tương thích (MinIO, R2, Wasabi…) qua endpoint |
| Backblaze B2 | Account ID/key + application key | |
| SFTP | Host + tài khoản + mật khẩu | |

> Bộ máy rclone bên trong còn hỗ trợ 40+ dịch vụ khác. Bản 1.0 có sẵn các mẫu cấu hình ở trên trong giao diện.

## Cài đặt

### Cách 1: Tải bản dựng sẵn (khuyến nghị)

1. Mở trang **[Releases](https://github.com/truongnpx/idrive/releases/latest)** và tải `iDrive-<phiên bản>.dmg`.
2. Mở tệp DMG, kéo **iDrive.app** vào thư mục **Applications**.
3. Mở iDrive từ Applications.

> **Lưu ý về Gatekeeper:** bản phát hành miễn phí trên GitHub được ký *ad-hoc* (không có chứng chỉ Apple Developer ID), nên lần mở đầu tiên macOS có thể báo *"iDrive không thể mở vì không xác minh được nhà phát triển"*.
> Cách mở: **chuột phải vào iDrive.app › Open › Open**, hoặc chạy một lệnh trong Terminal:
>
> ```bash
> xattr -dr com.apple.quarantine /Applications/iDrive.app
> ```
>
> Nếu bạn có chứng chỉ Developer ID, xem [Tự ký & notarize](#tự-ký--notarize) bên dưới.

**Yêu cầu:** macOS 13 Ventura trở lên, Apple Silicon hoặc Intel (bản phát hành là universal).

### Cách 2: Tự build từ mã nguồn

Yêu cầu: macOS 13+, **Command Line Tools** (`xcode-select --install`) là đủ — không bắt buộc cài Xcode. Riêng `swift test` cần thêm gói `swift-testing` và được SwiftPM tự tải về.

```bash
git clone https://github.com/truongnpx/idrive.git
cd idrive

# Ứng dụng cho kiến trúc máy đang dùng -> dist/iDrive.app
make app

# Hoặc bản universal + DMG -> dist/iDrive-1.0.2.dmg
make release

# Mở thử
open dist/iDrive.app
```

Các lệnh khác:

| Lệnh | Việc làm |
| --- | --- |
| `make engine` | Tải rclone v1.76.1 (đúng kiến trúc máy) vào `Vendor/rclone`, kiểm tra SHA-256 |
| `make universal` | Tải cả arm64 + amd64 rồi `lipo` thành bản universal |
| `make app` | Build nhanh `dist/iDrive.app` cho máy hiện tại |
| `make app-universal` | Build `dist/iDrive.app` universal |
| `make dmg` | Đóng gói DMG từ `dist/iDrive.app` |
| `make release` | Universal app + DMG một lần |
| `make test` | Chạy 32 bài kiểm tra (`swift-testing`) |
| `make clean` | Xóa `.build/`, `dist/`, icon sinh sẵn |

Biến môi trường hữu ích cho `scripts/build-app.sh`:

| Biến | Mặc định | Ý nghĩa |
| --- | --- | --- |
| `VERSION` | `1.0.2` | `CFBundleShortVersionString` |
| `BUILD_NUMBER` | `3` | `CFBundleVersion` |
| `APP_PATH` | `dist/iDrive.app` | Đường dẫn đầu ra |
| `RCLONE_BIN` | `Vendor/rclone` | Tệp rclone đem nhúng |
| `IDRIVE_RCLONE` | — | Biến môi trường lúc chạy: buộc iDrive dùng một rclone khác |

## Bắt đầu nhanh

1. **Thêm ổ đĩa** — bấm nút **＋ Thêm ổ đĩa** ở thanh bên, thanh công cụ hoặc phím `⌘N`.
2. **Chọn nhà cung cấp** trong danh sách bên trái (ví dụ Google Drive).
3. **Đặt tên ổ đĩa** (tên hiển thị trong Finder) và tùy chọn **thư mục gốc** — ví dụ `Projects` nếu chỉ muốn gắn thư mục đó.
4. **Kết nối tài khoản**:
   - Với OneDrive / Dropbox / Box / pCloud / Yandex Disk: bấm **Đăng nhập bằng …**, cửa sổ trình duyệt mở ra, đăng nhập và cấp quyền. iDrive tự nhận kết quả và hiển thị *"Signed in"*.
   - Với Google Drive: dùng OAuth client riêng của bạn như hướng dẫn ngay bên dưới, dán **Client ID** và **Client secret** rồi bấm **Đăng nhập bằng Google Drive**.
   - Với MEGA / Nextcloud / WebDAV / S3 / B2 / SFTP: điền các trường thông tin.
5. Bấm **Tạo ổ đĩa** — ổ đĩa được gắn ngay và xuất hiện tại `~/iDriveVolumes/<Tên ổ>`.

> ### Google Drive: tạo OAuth client riêng (miễn phí, một lần)
>
> Google đang giới hạn tốc độ đăng nhập qua client dùng chung của rclone — trình duyệt có thể báo *“Ứng dụng này hiện đã đạt đến giới hạn tốc độ đăng nhập”*. iDrive vì thế bật sẵn mục **Dùng OAuth client riêng của tôi** cho Google Drive. Cách tạo:
>
> 1. Mở [Google Cloud Console](https://console.cloud.google.com/apis/credentials) → tạo/chọn một project → **APIs & Services › Library** → bật **Google Drive API**.
> 2. **Google Auth Platform / OAuth consent screen**: chọn **External**, điền tên ứng dụng và email; thêm chính bạn vào **Test users** (hoặc bấm **Publish app** nếu muốn token không hết hạn sau 7 ngày).
> 3. **Credentials › Create credentials › OAuth client ID** → Application type **Desktop app** → Create → dán **Client ID** và **Client secret** vào iDrive rồi bấm **Đăng nhập bằng Google Drive**.
>
> Không cần bật thanh toán, không cần chờ Google xác minh cho nhu cầu cá nhân. Hướng dẫn gốc: [rclone.org/drive/#making-your-own-client-id](https://rclone.org/drive/#making-your-own-client-id).

Mở Finder (`⌘⇧G` → dán đường dẫn), hoặc bấm **Ngắt kết nối / Mở trong Finder** trong ứng dụng. Ổ đĩa hoạt động như một ổ WebDAV thật: kéo thả tệp trong Finder, dùng Terminal (`ls`, `cp`, `cat`…), mở bằng mọi ứng dụng.

Để ổ đĩa hiện trong **Finder › Vị trí** (sidebar), bấm **Bật tích hợp Finder** ở banner trang tổng quan (hoặc **Cài đặt › Điểm kết nối › Enable /Volumes mounting**), nhập mật khẩu quản trị một lần. iDrive tạo `/Volumes/iDrive`, chuyển các ổ đang gắn sang đó và tự gắn lại.

### Mẹo sử dụng

- **Tùy chọn nâng cao của từng ổ** nằm ngay trong hộp thoại thêm/sửa ổ: chế độ bộ đệm, giới hạn dung lượng cache, giới hạn băng thông, thư mục cache, chỉ đọc…
- **Xem nhanh ổ đĩa**: nhấp ổ đĩa ở thanh bên để mở trang chi tiết gồm **Tệp** (trình duyệt tệp), **Hoạt động** (thống kê truyền) và **Cài đặt** (sửa ổ đĩa).
- **Chọn nhiều tệp** bằng `⌘`-click hoặc `⇧`-click trong trình duyệt; nhấp đúp để mở thư mục hoặc xem trước tệp; chuột phải để đổi tên, xóa, tải xuống, sao chép đường dẫn, hiện trong Finder. Nút thùng rác ở chân trang xóa các mục đang chọn.
- **Menu bar**: bấm biểu tượng iDrive để gắn/ngắt nhanh hoặc mở ứng dụng. Có thể tắt trong **Cài đặt › Chung**.
- **Bàn phím**: `⌘N` thêm ổ đĩa, `⌘⇧M` gắn/ngắt ổ đang chọn, `⌘R` làm mới, `⌘⇧F` mở trong Finder.
- **Nhật ký**: **Nhật ký** ở thanh bên hiển thị log ứng dụng và log rclone của từng ổ — hữu ích khi cần gỡ lỗi.
- **Di chuyển gốc gắn kết**: vào **Cài đặt › Điểm kết nối**. Chọn `~/iDriveVolumes` (mặc định, không cần quyền), `/Volumes/iDrive` (hỏi mật khẩu quản trị một lần) hoặc thư mục tự chọn.

## Cách hoạt động

```
┌──────────────────────────── iDrive.app ────────────────────────────┐
│  SwiftUI (iDriveKit)                                               │
│  AppModel ── MountService ── TransferCenter ── RemoteBrowser       │
│                  │              │                                  │
│                  ▼              ▼                                  │
│          rclone serve webdav (127.0.0.1:<cổng ngẫu nhiên>/<token>) │
│                  │                                                 │
│                  ▼                                                 │
│          /sbin/mount_webdav  ──▶  ~/iDriveVolumes/<Tên ổ>          │
└────────────────────────────────────────────────────────────────────┘
```

1. iDrive khởi chạy `rclone serve webdav` cho từng ổ đĩa, chỉ lắng nghe trên `127.0.0.1` với cổng và token ngẫu nhiên, kèm cổng `rc` nội bộ để lấy thống kê và hủy truyền.
2. Sau đó gọi `/sbin/mount_webdav` để gắn thành ổ WebDAV thật. Không cần kext, không cần chạy với quyền root, không cần cấp quyền Quyền riêng tư & Bảo mật.
3. Khi ngắt ổ, iDrive tháo gắn (`diskutil unmount`), tắt máy chủ rclone tương ứng và dọn tiến trình.
4. Mọi thao tác đọc/ghi của Finder hay ứng dụng khác đều đi qua rclone, nên nhà cung cấp nào rclone hỗ trợ là iDrive gắn được.

Chi tiết kiến trúc, luồng dữ liệu và các quyết định thiết kế: [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md).

## Dữ liệu & quyền riêng tư

Mọi thứ nằm trong `~/Library/Application Support/iDrive/`:

| Tệp / thư mục | Nội dung |
| --- | --- |
| `drives.json` | Danh sách ổ đĩa (tên, nhà cung cấp, thư mục gốc, tùy chọn) — **không chứa mật khẩu** |
| `settings.json` | Cài đặt ứng dụng |
| `rclone.conf` | Thông tin xác thực nhà cung cấp, quyền `0600` (chỉ chủ tài khoản đọc được) |
| `logs/idrive.log`, `logs/drive-<id>.log` | Nhật ký ứng dụng và rclone |
| `cache/<id>/` | Bộ đệm VFS (có thể xóa an toàn khi đã ngắt ổ) |
| `~/iDriveVolumes/` | Điểm gắn mặc định của các ổ đĩa |

- iDrive **không** gửi dữ liệu đến máy chủ nào của tác giả; không có phân tích, không có telemetry.
- Kết nối mạng duy nhất là tới nhà cung cấp đám mây của bạn và (khi kiểm tra cập nhật) tới `api.github.com`.
- Token OAuth và khóa truy cập nằm trong `rclone.conf` với quyền chỉ chủ sở hữu — hãy bảo vệ tài khoản macOS của bạn như với mọi ứng dụng lưu khóa.
- Ứng dụng bật **App Sandbox?** Không. iDrive cần gọi `mount_webdav`, `diskutil` và ghi vào thư mục do người dùng chọn nên không chạy trong sandbox. Bản phát hành được ký ad-hoc.

### Gỡ cài đặt

```bash
# Ngắt tất cả ổ đĩa trong ứng dụng trước, rồi:
rm -rf /Applications/iDrive.app
rm -rf "$HOME/Library/Application Support/iDrive"
rm -rf "$HOME/iDriveVolumes"
```

(Các thư mục gắn kết sẽ tự bị tháo khi bạn ngắt kết nối hoặc khởi động lại máy.)

## Giới hạn đã biết

- **Chưa notarize** — bản phát hành trên GitHub được ký ad-hoc; lần đầu cần chuột phải › Open hoặc gỡ thuộc tính quarantine. Xem [Tự ký & notarize](#tự-ký--notarize).
- **OAuth:** Google Drive bắt buộc dùng OAuth client riêng (Desktop app) vì client dùng chung của rclone đã bị giới hạn tốc độ và sẽ ngừng hoạt động trong 2026 — iDrive mở sẵn phần nhập Client ID/secret khi chọn Google Drive. OneDrive có thể dùng client riêng trong **Nâng cao**; Dropbox/Box/pCloud/Yandex Disk dùng client mặc định của rclone.
- **Một số tính năng đặc thù của nhà cung cấp chưa được hiển thị** (chia sẻ & phân quyền, Google Docs xuất bản trực tuyến, phiên bản tệp, thùng rác…). Bạn vẫn có thể dùng chúng qua rclone CLI với cùng `rclone.conf`.
- **OneDrive cá nhân** được cấu hình sẵn (`drive_type = personal`); OneDrive for Business chưa có trong danh sách mẫu — có thể thêm qua `rclone.conf` và góp ý để bổ sung.
- **Hiệu năng phụ thuộc macOS WebDAV.** WebDAV là giao thức gốc của macOS cho ổ mạng không cần kext; với tệp lớn nên dùng chế độ bộ đệm *Ghi* hoặc *Đầy đủ*.
- **Nhật ký** chỉ giữ 300 dòng gần nhất trong bộ nhớ; tệp log đầy đủ nằm trong thư mục `logs/`.
- **Bản dịch tiếng Việt** tập trung ở `Sources/iDriveKit/Core/Localizer.swift`; nếu thấy chuỗi nào còn tiếng Anh, cứ mở PR thêm vào từ điển.

## Tự ký & notarize

Nếu bạn có tài khoản Apple Developer:

```bash
# Ký bằng Developer ID + hardened runtime, rồi notarize DMG
codesign --force --deep --options runtime --timestamp \
  --sign "Developer ID Application: Your Name (TEAMID)" dist/iDrive.app
xcrun notarytool submit dist/iDrive-1.0.2.dmg \
  --apple-id "you@example.com" --team-id "TEAMID" --password "app-specific-password" --wait
xcrun stapler staple dist/iDrive-1.0.2.dmg
```

Với quy trình phát hành tự động, hãy thêm bước ký/notarize trước bước tạo DMG trong `.github/workflows/release.yml` (hoặc mở issue để tác giả bổ sung job tùy chọn bằng secrets).

## Phát triển

```bash
swift build                 # build debug
swift test                  # 32 bài kiểm tra swift-testing
make app                    # build bundle .app
scripts/build-app.sh --debug # bundle debug nhanh
make release                # universal + DMG
```

### Cấu trúc mã nguồn

```
Sources/
  iDrive/main.swift              @main App: WindowGroup, Settings, Commands
  iDriveKit/
    App/AppModel.swift           Trạng thái ứng dụng, vòng đời, bootstrap, sức khỏe
    App/AppCommands.swift        Menu lệnh (⌘N, ⌘⇧M, ⌘R, ⌘⇧F, Kiểm tra cập nhật…)
    App/DriveComposer.swift      Logic hộp thoại thêm/sửa ổ (OAuth, form, kiểm tra)
    Core/Format.swift            Định dạng byte, tốc độ, ngày tháng
    Core/Localizer.swift         Từ điển Anh → Việt
    Core/Ports.swift             Cổng TCP trống, token ngẫu nhiên
    Core/Shell.swift             Chạy tiến trình, đọc stdout/stderr theo dòng
    Core/Theme.swift             Màu, biểu tượng, StatTile, thành phần dùng chung
    Models/Drive.swift           Drive, MountOptions, CacheMode, MountState
    Models/Provider.swift        12 nhà cung cấp và trường xác thực
    Models/AppSettings.swift     Cài đặt, đường dẫn ứng dụng
    Services/AppSupport.swift    Nhật ký, thông báo, menu bar AppKit, kiểm tra cập nhật
    Services/DriveStore.swift    Lưu/đọc drives.json
    Services/RcloneEngine.swift  Tìm nhúng, config, OAuth, lsjson, copy streaming
    Services/MountService.swift  serve webdav → mount_webdav → kiểm tra → tháo gắn
    Services/RemoteBrowser.swift Duyệt tệp, tạo thư mục, đổi tên, xóa
    Services/TransferCenter.swift Hàng đợi tải lên/xuống, đồng thời, hủy
    Views/*.swift                Dashboard, DriveDetail, FileBrowser, Transfers,
                                 AddDriveSheet, Settings, Logs, Sidebar, Root
Tests/iDriveKitTests/            CoreTests.swift, ShellTests.swift
scripts/                         build-app.sh, make-dmg.sh, fetch-rclone.sh, make-icon.swift
Resources/                       Info.plist, icon-1024.png, AppIcon.icns
.github/workflows/               ci.yml, release.yml
docs/                            ARCHITECTURE.md, screenshots/
```

### Kiểm thử

```bash
swift test
```

32 bài kiểm tra bao phủ: phân tích token OAuth, giải mã ngày nano giây của rclone, giải mã `RemoteEntry`, phân tích thống kê truyền tải, làm sạch tên ổ đĩa và tránh trùng đường dẫn gắn kết, so sánh phiên bản, định dạng băng thông, đọc/ghi cài đặt (kể cả JSON thiếu trường), tính toàn vẹn danh mục nhà cung cấp, breadcrumb, dịch chuỗi và dự phòng tiếng Anh, trạng thái truyền tải, chế độ bộ đệm; chẩn đoán lỗi khởi động mount (DNS, token hết hạn, rate limit Google) và thông báo tiếng Việt; yêu cầu OAuth client riêng cho Google Drive; dọn tiến trình `rclone authorize` mồ côi và hủy đăng nhập; cùng các bài chạy tiến trình thật (`/bin/echo`, `rclone version`, tiến trình trợ giúp OAuth giả lập). CI chạy trên GitHub Actions macOS mỗi khi push lên `main` hoặc mở pull request.

### Phát hành phiên bản mới

```bash
git tag v1.0.2
git push origin v1.0.2
```

Workflow **Release** (`.github/workflows/release.yml`) sẽ:

1. Chạy `swift test`.
2. Tải rclone v1.76.1 cho cả arm64 và amd64, kiểm tra SHA-256, `lipo` thành bản universal.
3. Build `dist/iDrive.app` universal (app + rclone đều universal), ký ad-hoc.
4. Tạo `dist/iDrive-<version>.dmg` kèm `.sha256`.
5. Tạo GitHub Release với DMG và tệp checksum.

Có thể chạy thủ công qua tab **Actions › Release › Run workflow** và nhập số phiên bản.

## Lộ trình

- [ ] Mẫu OneDrive for Business, Google Shared Drives, S3-compatible khác (R2, Wasabi, MinIO)
- [ ] Tự cập nhật trong ứng dụng (Sparkle) cho bản phát hành có ký Developer ID
- [ ] Đồng bộ hai chiều chọn lọc và quy tắc loại trừ theo ổ
- [ ] Biểu tượng trạng thái theo từng ổ trong menu bar
- [ ] Thêm bản dịch tiếng Nhật / Trung / Tây Ban Nha

## Đóng góp

Mọi issue và pull request đều được chào đón! Nếu bạn thêm nhà cung cấp mới, hãy cập nhật `ProviderCatalog` trong `Sources/iDriveKit/Models/Provider.swift` và bổ sung chuỗi tiếng Việt trong `Localizer.swift`. Trước khi gửi PR, hãy chạy `swift test` và `make app` để chắc chắn mọi thứ vẫn build sạch.

Nếu iDrive hữu ích với bạn, hãy tặng repo một ⭐ — đó là động lực để dự án tiếp tục được cập nhật.

## Giấy phép

[MIT](LICENSE) © 2026 truongnpx.

iDrive sử dụng [rclone](https://rclone.org) (MIT) làm bộ máy đồng bộ, được nhúng trong ứng dụng.
