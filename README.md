# NotiHub Flutter – gói hoàn chỉnh

Gói này gồm **app Flutter** và **server WebSocket (Node.js)**.

## Chạy nhanh

1. Giải nén file zip, ví dụ vào `C:\Users\Admin\Downloads\NotiHub_Flutter`.
2. **Bấm đúp `CHAY_APP.bat`.**

Script sẽ tự làm lần lượt:

| Bước | Việc |
|---|---|
| 1 | Kiểm tra Git (chưa có thì tự cài bằng winget) |
| 2 | Kiểm tra Flutter SDK |
| 3 | Bật server `server/server.js` ở một cửa sổ riêng (cổng 8080) |
| 4 | Tạo thư mục `android`, `web`, `windows` bằng `flutter create .` |
| 5 | Thêm quyền INTERNET và `usesCleartextTraffic` vào AndroidManifest |
| 6 | `flutter pub get` |
| 7 | `flutter run -d chrome` |

Chạy trên máy ảo Android thay cho Chrome: mở PowerShell trong thư mục này và gõ

```
.\setup.ps1 -Device android
```

Trong app, vào **Cài đặt** và đặt địa chỉ server là `ws://10.0.2.2:8080`. Đây là địa chỉ mặc định khi chạy trên Android.

## Cần có sẵn trên máy

- **Flutter SDK** – https://docs.flutter.dev/get-started/install/windows
- **Node.js** (để chạy server) – https://nodejs.org
- **Git** – script tự cài nếu máy có winget

## Mở bằng VS Code

**File → Open Folder…**, chọn thư mục này, đúng thư mục có `pubspec.yaml`. Sau lần chạy `CHAY_APP.bat` đầu tiên, bấm **F5** và chọn:

- **NotiHub Flutter (Chrome)** để chạy app
- **NotiHub server (Node.js)** để chạy server

## Cấu trúc

```
NotiHub_Flutter/
├── CHAY_APP.bat        Bấm đúp để chạy
├── setup.ps1           Script cài đặt và chạy
├── pubspec.yaml
├── lib/                Code Flutter
│   ├── main.dart, hub.dart, models.dart
│   └── screens/        Hộp thư, Soạn, Trạng thái, Phân tích, Cài đặt
└── server/             Server WebSocket (Node.js, không cần cài thư viện)
    ├── server.js
    └── public/         Bản web của NotiHub (http://localhost:8080)
```

## Lệnh trong cửa sổ server

```
Tiêu đề | Nội dung              gửi Push tới tất cả
sms: Tiêu đề | Nội dung         chọn kênh
@Nhóm 21 Tiêu đề | Nội dung     gửi theo nhóm
/list   /devices   /clear   /help
```
