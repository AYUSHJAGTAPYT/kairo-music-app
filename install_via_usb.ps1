$adb = "C:\Users\rutuj\AppData\Local\Android\Sdk\platform-tools\adb.exe"
$clientApk = "c:\Users\rutuj\Documents\antigravity\intelligent-heisenberg\legit_spotify_app\build\app\outputs\flutter-apk\app-release.apk"
$adminApk = "c:\Users\rutuj\Documents\antigravity\intelligent-heisenberg\spotify_admin_app\build\app\outputs\flutter-apk\app-release.apk"

Write-Host "========================================================" -ForegroundColor Green
Write-Host "  SPOTIFY & SPOTIFY ADMIN - AUTO USB INSTALLER" -ForegroundColor Green
Write-Host "========================================================" -ForegroundColor Green
Write-Host ""
Write-Host "Checking for connected Android phone via ADB..." -ForegroundColor Yellow
Write-Host "(Ensure USB Debugging is ON in Developer Options)" -ForegroundColor Cyan
Write-Host ""

while ($true) {
    $devices = & $adb devices | Where-Object { $_ -match "\bdevice\b" }
    if ($devices) {
        Write-Host "[CONNECTED] Android device detected:" -ForegroundColor Green
        & $adb devices
        break
    }
    Write-Host "[WAITING] Connect phone via USB cable and allow USB debugging prompt... (retrying in 3s)" -ForegroundColor DarkGray
    Start-Sleep -Seconds 3
}

Write-Host "`n--------------------------------------------------------" -ForegroundColor Cyan
Write-Host "1/2: Installing Spotify Client App (83.2 MB)..." -ForegroundColor Cyan
Write-Host "--------------------------------------------------------" -ForegroundColor Cyan
& $adb install -r -d $clientApk

Write-Host "`n--------------------------------------------------------" -ForegroundColor Cyan
Write-Host "2/2: Installing Spotify Admin App (66.2 MB)..." -ForegroundColor Cyan
Write-Host "--------------------------------------------------------" -ForegroundColor Cyan
& $adb install -r -d $adminApk

Write-Host "`n========================================================" -ForegroundColor Green
Write-Host "INSTALLATION COMPLETE! Launching Spotify..." -ForegroundColor Green
Write-Host "========================================================" -ForegroundColor Green
& $adb shell monkey -p com.example.legit_spotify_app -c android.intent.category.LAUNCHER 1
