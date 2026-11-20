@echo off
title Install Spotify Apps via USB
echo ========================================================
echo   SPOTIFY & SPOTIFY ADMIN - AUTO USB INSTALLER
echo ========================================================
echo.
echo Checking for connected Android device via ADB...
echo (Make sure USB Debugging is ENABLED in Developer Options on your phone)
echo.

:WAIT_LOOP
"C:\Users\rutuj\AppData\Local\Android\Sdk\platform-tools\adb.exe" get-state >nul 2>&1
if errorlevel 1 (
    echo [WAITING] Please connect your Android phone via USB and tap 'Allow USB debugging'...
    timeout /t 3 >nul
    goto WAIT_LOOP
)

echo.
echo [CONNECTED] Device detected!
"C:\Users\rutuj\AppData\Local\Android\Sdk\platform-tools\adb.exe" devices
echo.

echo --------------------------------------------------------
echo 1/2: Installing Spotify Client App (83.2 MB)...
echo --------------------------------------------------------
"C:\Users\rutuj\AppData\Local\Android\Sdk\platform-tools\adb.exe" install -r -d "c:\Users\rutuj\Documents\antigravity\intelligent-heisenberg\legit_spotify_app\build\app\outputs\flutter-apk\app-release.apk"
if errorlevel 1 (
    echo [ERROR] Failed to install client app.
) else (
    echo [SUCCESS] Spotify Client App installed!
)

echo.
echo --------------------------------------------------------
echo 2/2: Installing Spotify Admin App (66.2 MB)...
echo --------------------------------------------------------
"C:\Users\rutuj\AppData\Local\Android\Sdk\platform-tools\adb.exe" install -r -d "c:\Users\rutuj\Documents\antigravity\intelligent-heisenberg\spotify_admin_app\build\app\outputs\flutter-apk\app-release.apk"
if errorlevel 1 (
    echo [ERROR] Failed to install admin app.
) else (
    echo [SUCCESS] Spotify Admin App installed!
)

echo.
echo ========================================================
echo INSTALLATION COMPLETE!
echo Launching Spotify Client App on device...
echo ========================================================
"C:\Users\rutuj\AppData\Local\Android\Sdk\platform-tools\adb.exe" shell monkey -p com.example.legit_spotify_app -c android.intent.category.LAUNCHER 1 >nul 2>&1

pause
