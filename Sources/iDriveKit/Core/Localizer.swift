import Foundation
import SwiftUI

public enum AppLanguage: String, CaseIterable, Codable, Identifiable, Sendable {
    case system
    case english
    case vietnamese

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .system: return "System"
        case .english: return "English"
        case .vietnamese: return "Tiếng Việt"
        }
    }
}

/// Tiny, dependency-free localization layer.
///
/// English strings are the keys. That keeps the source readable and means a
/// missing translation degrades to English instead of showing a raw key.
public final class Localizer: ObservableObject {
    public static let shared = Localizer()

    @Published public private(set) var language: AppLanguage = .system

    private static let vietnamese: [String: String] = [
        // General
        "Dashboard": "Tổng quan",
        "Drives": "Ổ đĩa",
        "Transfers": "Truyền tệp",
        "Activity": "Hoạt động",
        "Settings": "Cài đặt",
        "Logs": "Nhật ký",
        "Add Drive": "Thêm ổ đĩa",
        "Add a drive": "Thêm ổ đĩa",
        "Cancel": "Huỷ",
        "Done": "Xong",
        "Save": "Lưu",
        "Close": "Đóng",
        "Delete": "Xoá",
        "Remove": "Gỡ bỏ",
        "Rename": "Đổi tên",
        "Edit": "Sửa",
        "Refresh": "Làm mới",
        "Retry": "Thử lại",
        "Continue": "Tiếp tục",
        "Back": "Quay lại",
        "Copy": "Sao chép",
        "Copied": "Đã sao chép",
        "Search": "Tìm kiếm",
        "Name": "Tên",
        "Size": "Kích thước",
        "Kind": "Loại",
        "Modified": "Sửa đổi",
        "Path": "Đường dẫn",
        "Status": "Trạng thái",
        "Version": "Phiên bản",
        "General": "Chung",
        "Advanced": "Nâng cao",
        "Performance": "Hiệu năng",
        "Engine": "Bộ máy",
        "About": "Giới thiệu",
        "Learn more": "Tìm hiểu thêm",
        "Open": "Mở",
        "Open in Finder": "Mở trong Finder",
        "Reveal in Finder": "Hiện trong Finder",
        "Copy path": "Sao chép đường dẫn",
        "Upload": "Tải lên",
        "Download": "Tải xuống",
        "New folder": "Thư mục mới",
        "Folder": "Thư mục",
        "File": "Tệp",
        "Empty folder": "Thư mục trống",
        "This folder is empty": "Thư mục này trống",
        "Loading…": "Đang tải…",
        "Never": "Chưa bao giờ",
        "Just now": "Vừa xong",
        "Unknown": "Không rõ",
        "None": "Không",
        "On": "Bật",
        "Off": "Tắt",
        "Yes": "Có",
        "No": "Không",
        "Automatic": "Tự động",

        // Mounting
        "Mount": "Kết nối",
        "Unmount": "Ngắt kết nối",
        "Mounting…": "Đang kết nối…",
        "Unmounting…": "Đang ngắt kết nối…",
        "Mounted": "Đã kết nối",
        "Unmounted": "Chưa kết nối",
        "Failed": "Lỗi",
        "Reconnect": "Kết nối lại",
        "Mount point": "Điểm kết nối",
        "Mounted at %@": "Đã kết nối tại %@",
        "Could not mount %@": "Không thể kết nối %@",
        "Could not unmount %@": "Không thể ngắt kết nối %@",
        "Read-only": "Chỉ đọc",
        "Read & write": "Đọc và ghi",
        "Auto-mount at launch": "Tự kết nối khi mở app",
        "Auto-mount at login": "Tự kết nối khi đăng nhập",
        "Reconnect automatically": "Tự động kết nối lại",
        "Mounted drives": "Ổ đĩa đã kết nối",

        // Dashboard
        "All your clouds, one Finder.": "Mọi đám mây, một Finder.",
        "Mount Google Drive, OneDrive, Dropbox and more as real volumes on your Mac.":
            "Gắn Google Drive, OneDrive, Dropbox… thành ổ đĩa thật trên máy Mac.",
        "Total cloud storage": "Dung lượng",
        "Active transfers": "Đang truyền",
        "No drives yet": "Chưa có ổ đĩa nào",
        "Connect your first cloud drive to get started.":
            "Kết nối ổ đĩa đám mây đầu tiên để bắt đầu.",
        "Quick actions": "Thao tác nhanh",
        "System status": "Trạng thái hệ thống",
        "Engine ready": "Bộ máy sẵn sàng",
        "Engine missing": "Thiếu bộ máy",
        "Storage used": "Đã dùng",
        "Free": "Còn trống",
        "Used": "Đã dùng",
        "of %@": "trên %@",

        // Drive detail
        "Files": "Tệp",
        "Overview": "Tổng quan",
        "Provider": "Nhà cung cấp",
        "Remote folder": "Thư mục gốc",
        "Cache mode": "Chế độ bộ đệm",
        "Bandwidth limit": "Giới hạn băng thông",
        "Unlimited": "Không giới hạn",
        "Directory cache": "Bộ đệm thư mục",
        "Drive settings": "Cài đặt ổ đĩa",
        "Remove drive?": "Gỡ ổ đĩa?",
        "This removes the drive from iDrive and deletes its saved credentials. Your files in the cloud are not touched.":
            "Ổ đĩa sẽ bị gỡ khỏi iDrive và thông tin đăng nhập bị xoá. Tệp trên đám mây không bị ảnh hưởng.",
        "Unmount before removing": "Hãy ngắt kết nối trước khi gỡ",

        // Add drive
        "Choose a provider": "Chọn nhà cung cấp",
        "Connect account": "Kết nối tài khoản",
        "Sign in with %@": "Đăng nhập bằng %@",
        "Waiting for browser…": "Đang chờ trình duyệt…",
        "Finish signing in to %@ in your browser.": "Hoàn tất đăng nhập %@ trong trình duyệt.",
        "Signed in": "Đã đăng nhập",
        "Not signed in": "Chưa đăng nhập",
        "Sign out": "Đăng xuất",
        "Drive name": "Tên ổ đĩa",
        "Give this drive a name": "Đặt tên cho ổ đĩa",
        "Mount options": "Tuỳ chọn kết nối",
        "Create drive": "Tạo ổ đĩa",
        "Creating…": "Đang tạo…",
        "Credentials": "Thông tin đăng nhập",
        "Required": "Bắt buộc",
        "Optional": "Tuỳ chọn",
        "Advanced options": "Tuỳ chọn nâng cao",
        "Client ID": "Client ID",
        "Client secret": "Client secret",
        "Use your own OAuth app (optional)": "Dùng OAuth app riêng (tuỳ chọn)",
        "Authorize in browser": "Cấp quyền trong trình duyệt",

        // Providers
        "Personal cloud storage": "Lưu trữ đám mây cá nhân",
        "Microsoft 365 cloud storage": "Lưu trữ Microsoft 365",
        "File hosting": "Lưu trữ tệp",
        "Object storage": "Lưu trữ đối tượng",
        "Any WebDAV server": "Mọi máy chủ WebDAV",
        "SFTP over SSH": "SFTP qua SSH",
        "Self-hosted cloud": "Đám mây tự vận hành",
        "Encrypted cloud storage": "Lưu trữ mã hoá",

        // Transfers
        "No transfers yet": "Chưa có lượt truyền nào",
        "Uploads and downloads will appear here.": "Tải lên và tải xuống sẽ hiện ở đây.",
        "Completed": "Đã xong",
        "In progress": "Đang chạy",
        "Queued": "Đang chờ",
        "Cancelled": "Đã huỷ",
        "Speed": "Tốc độ",
        "Clear completed": "Xoá mục đã xong",
        "Transferring %@": "Đang truyền %@",

        // Settings
        "Language": "Ngôn ngữ",
        "Appearance follows the system.": "Giao diện theo hệ thống.",
        "Launch iDrive at login": "Mở iDrive khi đăng nhập",
        "Show menu bar icon": "Hiện biểu tượng trên menu bar",
        "Notifications": "Thông báo",
        "Notify when a mount fails": "Thông báo khi kết nối lỗi",
        "Mount location": "Vị trí kết nối",
        "Home folder": "Thư mục người dùng",
        "/Volumes (system)": "/Volumes (hệ thống)",
        "Custom folder…": "Thư mục tuỳ chọn…",
        "Mounting under /Volumes requires a one-time administrator approval.":
            "Kết nối trong /Volumes cần bạn cấp quyền quản trị một lần.",
        "Enable /Volumes mounting": "Bật kết nối trong /Volumes",
        "Administrator approval granted.": "Đã được cấp quyền quản trị.",
        "Health check interval": "Chu kỳ kiểm tra kết nối",
        "Default cache mode": "Chế độ bộ đệm mặc định",
        "Default bandwidth limit": "Giới hạn băng thông mặc định",
        "Cache size limit": "Giới hạn bộ đệm",
        "Concurrent transfers": "Số tệp truyền song song",
        "Config file": "Tệp cấu hình",
        "Reveal config file": "Hiện tệp cấu hình",
        "Engine version": "Phiên bản bộ máy",
        "Check for updates": "Kiểm tra cập nhật",
        "You're up to date": "Bạn đang dùng bản mới nhất",
        "Update available": "Có bản cập nhật",
        "Built with a native SwiftUI interface and an embedded sync engine. No account, no telemetry, no subscription.":
            "Giao diện SwiftUI native cùng bộ máy đồng bộ nhúng sẵn. Không tài khoản, không telemetry, không phí thuê bao.",
        "License": "Giấy phép",
        "Source code": "Mã nguồn",
        "Check engine": "Kiểm tra bộ máy",
        "Engine path": "Đường dẫn bộ máy",

        // Cache modes
        "Minimal": "Tối thiểu",
        "Writes": "Ghi",
        "Full": "Đầy đủ",

        // Errors
        "Something went wrong": "Đã xảy ra lỗi",
        "Engine not found": "Không tìm thấy bộ máy",
        "The bundled sync engine is missing. Reinstall iDrive or run `make engine` in the source tree.":
            "Thiếu bộ máy đồng bộ đi kèm. Hãy cài lại iDrive hoặc chạy `make engine` trong mã nguồn.",
        "This drive is read-only.": "Ổ đĩa này chỉ đọc.",
        "Name is required": "Cần nhập tên",
        "A drive with this name already exists": "Đã có ổ đĩa cùng tên",
        "Port already in use": "Cổng đang được dùng",
        "Permission denied": "Không đủ quyền",
        "Operation timed out": "Hết thời gian chờ",
        "Network error": "Lỗi mạng",
        "The cloud provider did not respond in time. Check your connection and try again.":
            "Nhà cung cấp đám mây không phản hồi kịp. Hãy kiểm tra kết nối và thử lại.",
        "Could not find your OneDrive. Make sure OneDrive is set up for this Microsoft account and try again.":
            "Không tìm thấy OneDrive của bạn. Hãy chắc chắn tài khoản Microsoft đã kích hoạt OneDrive rồi thử lại.",
        "The sync engine returned no result.": "Bộ máy đồng bộ không trả về kết quả.",
        "Sign-in cancelled": "Đã huỷ đăng nhập",
        "Sign-in failed": "Đăng nhập thất bại",
        "Not connected": "Chưa kết nối",
        "Files are read-only until the drive is mounted.": "Chỉ đọc tệp khi ổ đĩa đã được kết nối.",
        "Unmount the drive to change these settings.": "Hãy ngắt kết nối để thay đổi các cài đặt này.",
        "This may take a moment.": "Việc này có thể mất một chút thời gian.",
        "Selected": "Đã chọn",
        "Nothing matches your search.": "Không có kết quả phù hợp.",
        "Upload files or drag them here.": "Tải tệp lên hoặc kéo thả vào đây.",
        "This removes the selected items from the cloud. This cannot be undone.":
            "Các mục đã chọn sẽ bị xoá khỏi đám mây. Không thể hoàn tác.",
        "This drive no longer exists.": "Ổ đĩa này không còn tồn tại.",
        "Quit iDrive": "Thoát iDrive",
        "Optional. Mount only a subfolder of this drive.":
            "Tuỳ chọn. Chỉ kết nối một thư mục con của ổ đĩa này.",
        "Sign in again": "Đăng nhập lại",
        "Business file hosting": "Lưu trữ tệp doanh nghiệp",
        "Cloud storage": "Lưu trữ đám mây",
        "Email": "Email",
        "Password": "Mật khẩu",
        "App password": "Mật khẩu ứng dụng",
        "Username": "Tên đăng nhập",
        "Server URL": "Địa chỉ máy chủ",
        "Vendor": "Nhà cung cấp",
        "Region": "Khu vực",
        "Endpoint": "Endpoint",
        "Access key ID": "Access key ID",
        "Secret access key": "Secret access key",
        "Account ID or key": "Account ID hoặc key",
        "Application key": "Application key",
        "Host": "Máy chủ",
        "Port": "Cổng",
        "Business": "Doanh nghiệp",

        // Finder integration
        "Show drives in Finder": "Hiển thị ổ đĩa trong Finder",
        "Mount under /Volumes/iDrive so Finder lists each drive as a real volume. One-time administrator approval is required.":
            "Gắn ổ đĩa dưới /Volumes/iDrive để Finder liệt kê mỗi ổ đĩa như một ổ đĩa thật. Chỉ cần cấp quyền quản trị một lần.",
        "Enable Finder integration": "Bật tích hợp Finder",
        "Not now": "Để sau",
        "Finder shows drives mounted here under Locations.":
            "Finder sẽ hiển thị các ổ đĩa gắn ở đây trong mục Vị trí.",
        "The drive is not mounted yet.": "Ổ đĩa chưa được kết nối.",

        // Sign-in recovery
        "Another sign-in is still open. Close it and try again.":
            "Một cửa sổ đăng nhập khác vẫn đang mở. Hãy đóng nó và thử lại.",
        "Sign-in timed out. Please try again.": "Hết thời gian đăng nhập. Hãy thử lại.",
        "Sign-in timed out": "Hết thời gian đăng nhập",
        "Port 53682 is already in use by another app. Close it and try again.":
            "Cổng 53682 đang bị ứng dụng khác chiếm dụng. Hãy đóng ứng dụng đó và thử lại.",
        "Could not read the sign-in token. Please try again.":
            "Không đọc được mã đăng nhập. Hãy thử lại.",
        "The drive did not finish mounting in time. Check your connection and try again.":
            "Ổ đĩa không kết nối xong trong thời gian cho phép. Hãy kiểm tra kết nối và thử lại.",
        "The sign-in for this drive has expired. Open the drive and sign in again.":
            "Phiên đăng nhập của ổ đĩa này đã hết hạn. Hãy mở ổ đĩa và đăng nhập lại.",
        "Network error. Check your connection and try again.":
            "Lỗi mạng. Hãy kiểm tra kết nối và thử lại.",
        "The sync engine stopped immediately.": "Bộ máy đồng bộ dừng ngay khi khởi động.",
        "The volume was disconnected.": "Ổ đĩa đã bị ngắt kết nối.",

        // Google Drive OAuth client setup
        "Google limits sign-ins through rclone's shared client. Use your own free Google Cloud OAuth client (Desktop app).":
            "Google giới hạn đăng nhập qua client dùng chung của rclone. Hãy dùng OAuth client miễn phí của riêng bạn trên Google Cloud (loại Desktop app).",
        "1. Enable the Google Drive API in Google Cloud Console.\n2. Configure the OAuth consent screen (External) and add yourself as a test user or publish the app.\n3. Create an OAuth client ID → Desktop app, then paste the Client ID and secret below.":
            "1. Bật Google Drive API trong Google Cloud Console.\n2. Cấu hình màn hình đồng ý OAuth (External), thêm chính bạn làm người dùng thử hoặc xuất bản ứng dụng.\n3. Tạo OAuth client ID → Desktop app, rồi dán Client ID và secret vào bên dưới.",
        "Open Google Cloud Console": "Mở Google Cloud Console",
        "Use my own OAuth client": "Dùng OAuth client riêng của tôi",
        "Use my own OAuth client (optional)": "Dùng OAuth client riêng của tôi (tùy chọn)",
        "Enter both the Client ID and Client secret to sign in.":
            "Nhập đầy đủ Client ID và Client secret để đăng nhập.",
        "The shared client may fail with “This app has reached its sign-in rate limit”.":
            "Client dùng chung có thể báo lỗi “Ứng dụng này đã đạt giới hạn tốc độ đăng nhập”.",
        "Google Drive rate-limited rclone's shared sign-in client. Turn on “Use my own OAuth client” and enter a Google Cloud Desktop app Client ID and secret.":
            "Google Drive đã giới hạn tốc độ client đăng nhập dùng chung của rclone. Hãy bật “Dùng OAuth client riêng của tôi” và nhập Client ID cùng secret của ứng dụng Google Cloud Desktop.",
        "Enter both the OAuth Client ID and Client secret.":
            "Nhập đầy đủ OAuth Client ID và Client secret.",
    ]

    private init() {}

    public func apply(_ language: AppLanguage) {
        self.language = language
    }

    public var resolved: AppLanguage {
        switch language {
        case .system:
            let code = Locale.preferredLanguages.first ?? "en"
            return code.hasPrefix("vi") ? .vietnamese : .english
        case .english, .vietnamese:
            return language
        }
    }

    public var locale: Locale {
        Locale(identifier: resolved == .vietnamese ? "vi_VN" : "en_US")
    }

    public func t(_ english: String) -> String {
        guard resolved == .vietnamese else { return english }
        return Self.vietnamese[english] ?? english
    }

    public func t(_ english: String, _ arguments: CVarArg...) -> String {
        String(format: t(english), locale: locale, arguments: arguments)
    }
}
