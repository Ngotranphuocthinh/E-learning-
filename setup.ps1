# NotiHub Flutter - tu dong cai dat va chay
# Cach dung: bam dup CHAY_APP.bat  (hoac: .\setup.ps1 -Device android)
param([string]$Device = "chrome")

$ErrorActionPreference = "Continue"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $root

function Step($t) { Write-Host ""; Write-Host "==> $t" -ForegroundColor Cyan }
function Fail($t) { Write-Host ""; Write-Host "LOI: $t" -ForegroundColor Red; exit 1 }
function Refresh-Path { $env:Path = [Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [Environment]::GetEnvironmentVariable("Path","User") }

Write-Host "==============================================" -ForegroundColor Green
Write-Host "   NotiHub Flutter - cai dat va chay tu dong" -ForegroundColor Green
Write-Host "==============================================" -ForegroundColor Green

# 1. Git (Flutter bat buoc can Git)
Step "Kiem tra Git"
if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
  Write-Host "Chua co Git. Dang cai bang winget..." -ForegroundColor Yellow
  if (Get-Command winget -ErrorAction SilentlyContinue) {
    winget install --id Git.Git -e --accept-source-agreements --accept-package-agreements
    Refresh-Path
  }
  if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Fail "Khong cai duoc Git. Tai tai https://git-scm.com, cai xong thi chay lai CHAY_APP.bat"
  }
}
git --version

# 2. Flutter SDK
Step "Kiem tra Flutter"
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
  Fail "Chua co Flutter SDK trong PATH. Cai theo https://docs.flutter.dev/get-started/install/windows roi chay lai."
}
flutter --version

# 3. Server Node.js (mo cua so rieng)
Step "Bat server NotiHub (Node.js)"
if (Get-Command node -ErrorAction SilentlyContinue) {
  $serverDir = Join-Path $root "server"
  Start-Process powershell -ArgumentList "-NoExit", "-Command", "Set-Location '$serverDir'; node server.js"
  Write-Host "Server dang chay o cua so moi: http://localhost:8080" -ForegroundColor Green
  Start-Sleep -Seconds 2
} else {
  Write-Host "Chua co Node.js -> app van mo nhung se bao 'Mat ket noi'. Cai Node tai https://nodejs.org" -ForegroundColor Yellow
}

# 4. Tao cac thu muc nen tang con thieu (khong ghi de lib/)
Step "Tao thu muc android / web / windows"
if (-not (Test-Path "android") -or -not (Test-Path "web") -or -not (Test-Path "windows")) {
  flutter create . --project-name notihub_flutter --org com.example --platforms android,web,windows
  if ($LASTEXITCODE -ne 0) { Fail "flutter create that bai. Xem thong bao phia tren." }
} else { Write-Host "Da co san, bo qua." }

$testFile = Join-Path $root "test\widget_test.dart"
if (Test-Path $testFile) { Remove-Item $testFile -Force; Write-Host "Da xoa test\widget_test.dart (file mau khong dung)" }

# 5. Cho phep Android ket noi ws:// (khong ma hoa)
Step "Sua AndroidManifest.xml"
$manifest = Join-Path $root "android\app\src\main\AndroidManifest.xml"
if (Test-Path $manifest) {
  $m = [IO.File]::ReadAllText($manifest)
  $changed = $false
  if ($m -notmatch "android.permission.INTERNET") {
    $m = ([regex]'<application').Replace($m, "<uses-permission android:name=`"android.permission.INTERNET`" />`r`n    <application", 1)
    $changed = $true
  }
  if ($m -notmatch "usesCleartextTraffic") {
    $m = ([regex]'<application').Replace($m, "<application`r`n        android:usesCleartextTraffic=`"true`"", 1)
    $changed = $true
  }
  if ($changed) { [IO.File]::WriteAllText($manifest, $m, (New-Object System.Text.UTF8Encoding $false)); Write-Host "Da them quyen INTERNET va cleartext." }
  else { Write-Host "Da sua tu truoc, bo qua." }
}

# 6. Tai thu vien
Step "flutter pub get"
flutter pub get
if ($LASTEXITCODE -ne 0) { Fail "pub get that bai (kiem tra mang Internet)." }

# 7. Chay app
Step "Chay app tren: $Device"
Write-Host "Bam r de tai lai nhanh, q de thoat." -ForegroundColor Gray
flutter run -d $Device
