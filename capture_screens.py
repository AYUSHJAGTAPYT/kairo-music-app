import subprocess
import time
import os

adb_path = r"C:\Users\rutuj\AppData\Local\Android\Sdk\platform-tools\adb.exe"
device = "RZGL70CPS8F"

def adb(cmd):
    full_cmd = f'"{adb_path}" -s {device} {cmd}'
    res = subprocess.run(full_cmd, shell=True, capture_output=True, text=True)
    return res

os.makedirs(r"replica\screens", exist_ok=True)

# 1. Tap Your Library
print("Capturing Library...")
adb("shell input tap 540 2230")
time.sleep(2)
adb("shell screencap -p /sdcard/lib.png")
adb("pull /sdcard/lib.png replica/screens/real_spotify_library.png")
adb("shell uiautomator dump /sdcard/lib_dump.xml")
adb("pull /sdcard/lib_dump.xml replica/screens/real_spotify_library_dump.xml")

# 2. Tap Now Playing Bar
print("Capturing Now Playing...")
adb("shell input tap 540 2061")
time.sleep(2)
adb("shell screencap -p /sdcard/np.png")
adb("pull /sdcard/np.png replica/screens/real_spotify_nowplaying.png")
adb("shell uiautomator dump /sdcard/np_dump.xml")
adb("pull /sdcard/np_dump.xml replica/screens/real_spotify_nowplaying_dump.xml")

# 3. Dismiss Now Playing (swipe down or back)
adb("shell input keyevent 4")
time.sleep(1)

# 4. Tap Create
print("Capturing Create...")
adb("shell input tap 972 2230")
time.sleep(2)
adb("shell screencap -p /sdcard/create.png")
adb("pull /sdcard/create.png replica/screens/real_spotify_create.png")
adb("shell uiautomator dump /sdcard/create_dump.xml")
adb("pull /sdcard/create_dump.xml replica/screens/real_spotify_create_dump.xml")

# Dismiss create
adb("shell input keyevent 4")
time.sleep(1)

# 5. Tap Home then Profile
print("Capturing Profile...")
adb("shell input tap 108 2230")
time.sleep(1)
adb("shell input tap 91 168")
time.sleep(2)
adb("shell screencap -p /sdcard/prof.png")
adb("pull /sdcard/prof.png replica/screens/real_spotify_profile.png")
adb("shell uiautomator dump /sdcard/prof_dump.xml")
adb("pull /sdcard/prof_dump.xml replica/screens/real_spotify_profile_dump.xml")

print("All screens captured successfully!")
